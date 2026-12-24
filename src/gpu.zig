//! The type every app uses. The backend is a comptime parameter, so each call goes straight to it.
//!
//! ```zig
//! const Gpu = zender.Gpu(Backend); // from another package, or your own
//! var gpu: Gpu = try .init(allocator, io, .{});
//! defer gpu.deinit();
//!
//! var frame = try gpu.beginFrame();
//! var pass = frame.computePass("squares");
//! try pass.setPipeline(pipeline);
//! try pass.setBindGroup(0, group, &.{});
//! pass.dispatch(.{ .x = 64 });
//! pass.end();
//! try gpu.endFrame();
//! ```
//!
//! To choose a backend at startup, switch once at the top of the app and run all of it with that `Gpu` type.

const std = @import("std");
const Capabilities = @import("Capabilities.zig");
const contract = @import("contract.zig");
const desc = @import("desc.zig");
const frames = @import("frame.zig");
const handles = @import("handle.zig");
const command = @import("command.zig");
const modern = @import("modern.zig");
const bind_group = @import("bind_group.zig");
const Reloader = @import("Reloader.zig");
const Shader = @import("shader.zig").Shader;
const surface = @import("surface.zig");
const Rows = @import("format.zig").Rows;
const TextureFormat = @import("format.zig").TextureFormat;

const Handle = handles.Handle;

/// Use it from one thread. Encoders from `createEncoder` can be recorded on others.
pub fn Gpu(comptime Backend: type) type {
    comptime contract.check(Backend);
    return struct {
        const Self = @This();

        pub const capabilities: Capabilities = Backend.capabilities;
        pub const Encoder = command.Encoder(Backend);
        pub const ComputePass = command.ComputePass(Backend);
        pub const RenderPass = command.RenderPass(Backend);

        /// On the heap, so that it may point to itself while `Gpu` moves.
        backend: *Backend,
        resources: handles.Resources(Backend),
        frames: frames.Frames(Backend),
        samplers: std.ArrayList(CachedSampler),
        /// The window's image while it is acquired. The handle stays the same from frame to frame.
        surface_texture: Handle(.texture),
        is_acquired: bool,
        texture_table: if (capabilities.texture_table) modern.texture_table.TextureTable else void,
        reloader: Reloader,
        allocator: std.mem.Allocator,

        const CachedSampler = struct { options: desc.Sampler, handle: Handle(.sampler) };

        /// What `init` takes.
        pub const Options = struct {
            device: desc.Device = .{},
            /// In bytes, for what `upload` and `alloc` hand out in the frames in flight. A multiple of
            /// `Capabilities.alignment`.
            upload_size: u64 = 16 * 1024 * 1024,
            /// What only this backend has.
            native: Backend.Options = .{},
        };

        /// Upload memory for `T`s, until the end of the frame. Write it, never read it.
        pub fn Slice(comptime T: type) type {
            return struct {
                items: []T,
                /// Where the GPU finds it: the dynamic offset for `setBindGroup`, or a place for copies and draws.
                buffer: Handle(.buffer),
                offset: u32,
            };
        }

        /// The caller calls `deinit`.
        pub fn init(allocator: std.mem.Allocator, io: std.Io, options: Options) !Self {
            const backend = try allocator.create(Backend);
            errdefer allocator.destroy(backend);
            try backend.init(allocator, io, options.device, options.native);
            errdefer backend.deinit();

            var self: Self = .{
                .backend = backend,
                .resources = .{},
                .frames = undefined,
                .samplers = .empty,
                .surface_texture = .none,
                .is_acquired = false,
                .texture_table = undefined,
                .reloader = .init(allocator),
                .allocator = allocator,
            };
            errdefer self.resources.deinit(allocator, backend);
            const ring = try self.add(.buffer, Backend.createBuffer, .{desc.Buffer{
                .size = options.upload_size,
                .memory = .upload,
                .label = "zender uploads",
            }});
            self.frames = .init(allocator, ring, options.upload_size);
            errdefer self.frames.deinit();

            if (capabilities.texture_table) {
                self.texture_table = .{
                    .layout = try self.add(.bind_group_layout, Backend.textureTableLayout, .{}),
                    .group = try self.add(.bind_group, Backend.textureTable, .{}),
                };
                const missing = try self.createTexture(.{
                    .format = .rgba8_unorm,
                    .width = 1,
                    .contents = &.{ 255, 0, 255, 255 },
                    .label = "missing",
                });
                // lint: allow(missing_errdefer) `resources` owns every texture
                std.debug.assert(try self.textureIndex(missing) == .missing);
            }
            return self;
        }

        /// Waits for the GPU, then destroys everything that was created.
        pub fn deinit(self: *Self) void {
            self.waitIdle() catch |err| std.log.scoped(.zender_gpu).warn("the GPU did not become idle: {t}", .{err});
            self.frames.deinit();
            self.resources.deinit(self.allocator, self.backend);
            self.samplers.deinit(self.allocator);
            self.reloader.deinit();
            self.backend.deinit();
            self.allocator.destroy(self.backend);
            self.* = undefined;
        }

        /// The backend itself, with all it can do.
        pub fn native(self: *Self) *Backend {
            return self.backend;
        }

        /// Whether this GPU has a feature the backend implements.
        pub fn supports(self: *const Self, comptime feature: Capabilities.Feature) bool {
            return @field(capabilities, @tagName(feature)) and self.backend.supports(feature);
        }

        /// Whether shaders can sample or write the format, or passes draw into it.
        pub fn supportsFormat(self: *const Self, format: TextureFormat, use: enum { sampled, storage, target }) bool {
            return self.backend.supportsFormat(format, @tagName(use));
        }

        // Resources

        /// With its contents, which may be freed right after. Destroy it with `destroy`.
        pub fn createBuffer(self: *Self, what: desc.Buffer) !Handle(.buffer) {
            var sized = what;
            sized.size = std.mem.alignForward(u64, if (what.size > 0) what.size else what.contents.len, 4);
            std.debug.assert(sized.size > 0 and what.contents.len <= sized.size);
            const handle = try self.add(.buffer, Backend.createBuffer, .{sized});
            errdefer self.destroy(handle) catch {};
            if (what.contents.len == 0) return handle;

            const buffer = try self.resources.get(handle);
            // A new buffer is not in use, so memory the CPU can reach needs no copy.
            if (buffer.mapped) |mapped| {
                @memcpy(mapped[0..what.contents.len], what.contents);
                self.backend.flush(buffer, 0, std.mem.alignForward(u64, what.contents.len, 4));
            } else try self.copyInto(handle, 0, what.contents);
            return handle;
        }

        /// Takes effect before the next work that is submitted, also during a frame. Frames in flight still see the old
        /// contents, unless the buffer is `upload` memory. `offset` and the length are multiples of 4.
        pub fn writeBuffer(self: *Self, handle: Handle(.buffer), offset: u64, bytes: []const u8) !void {
            const buffer = try self.resources.get(handle);
            std.debug.assert(offset % 4 == 0 and bytes.len % 4 == 0 and offset + bytes.len <= buffer.size);
            if (buffer.memory != .upload) return self.copyInto(handle, offset, bytes);
            @memcpy(buffer.mapped.?[@intCast(offset)..][0..bytes.len], bytes);
            self.backend.flush(buffer, offset, bytes.len);
        }

        /// Submits what was uploaded so far and waits for the GPU: for tools and tests. Not during a frame, not between
        /// `upload` and the frame that uses it, and not on the web: see `startReadBuffer`.
        pub fn readBuffer(self: *Self, handle: Handle(.buffer), offset: u64, out: []u8) !void {
            const staging = try self.createBuffer(.{ .size = out.len, .memory = .readback, .label = "readback" });
            defer self.destroy(staging) catch {};
            const encoder = try self.beginRead();
            const target = try self.resources.get(staging);
            encoder.copyBuffer(try self.resources.get(handle), offset, target, 0, target.size);
            @memcpy(out, (try self.endRead(staging))[0..out.len]);
            self.backend.unmap(try self.resources.get(staging));
        }

        /// Passes and shaders find the contents ready in the next work that is submitted.
        pub fn createTexture(self: *Self, what: desc.Texture) !Handle(.texture) {
            const handle = try self.add(.texture, Backend.createTexture, .{what});
            errdefer self.destroy(handle) catch {};
            try self.frames.open(self.backend, &self.resources);
            (try self.frames.uploads(self.backend)).initTexture(try self.resources.get(handle));
            if (what.contents.len > 0) try self.writeTexture(handle, .{}, what.contents);
            return handle;
        }

        /// Takes effect before the next work that is submitted. `texels` are tightly packed.
        pub fn writeTexture(self: *Self, handle: Handle(.texture), region: desc.Region, texels: []const u8) !void {
            const size, const rows = try self.layoutOf(handle, region);
            std.debug.assert(texels.len == @as(u64, rows.bytes) * rows.count * size[2]);
            const staged = try self.stage(@as(u64, rows.pitch) * rows.count * size[2]);
            copyRows(staged.bytes, rows.pitch, texels, rows.bytes, rows.bytes);
            staged.flush(self.backend);
            const encoder = try self.frames.uploads(self.backend);
            encoder.copyBufferToTexture(staged.buffer, staged.offset, try self.resources.get(handle), region);
        }

        /// Like `readBuffer`, tightly packed.
        pub fn readTexture(self: *Self, handle: Handle(.texture), region: desc.Region, out: []u8) !void {
            const size, const rows = try self.layoutOf(handle, region);
            std.debug.assert(out.len == @as(u64, rows.bytes) * rows.count * size[2]);
            const staging = try self.createBuffer(.{
                .size = @as(u64, rows.pitch) * rows.count * size[2],
                .memory = .readback,
                .label = "readback",
            });
            defer self.destroy(staging) catch {};
            const encoder = try self.beginRead();
            encoder.copyTextureToBuffer(try self.resources.get(handle), region, try self.resources.get(staging), 0);
            copyRows(out, rows.bytes, try self.endRead(staging), rows.pitch, rows.bytes);
            self.backend.unmap(try self.resources.get(staging));
        }

        /// A copy for the CPU that the GPU makes in a frame. Give it to `finishRead` or `cancelRead`.
        pub const Readback = struct {
            staging: Handle(.buffer),
            /// The frame that copies.
            frame: u64,
            /// What `finishRead` writes, in bytes.
            size: u64,
            /// Null for buffers.
            rows: ?Rows,
        };

        /// Copies `size` bytes for the CPU after the work recorded in `encoder` so far. Never waits, so it works on the
        /// web too. `offset` and `size` are multiples of 4.
        pub fn startReadBuffer(
            self: *Self,
            encoder: *Encoder,
            handle: Handle(.buffer),
            offset: u64,
            size: u64,
        ) !Readback {
            std.debug.assert(self.frames.is_recording);
            const staging = try self.createBuffer(.{ .size = size, .memory = .readback, .label = "readback" });
            errdefer self.destroy(staging) catch {};
            try encoder.copyBuffer(handle, offset, staging, 0, size);
            return .{ .staging = staging, .frame = self.frames.number, .size = size, .rows = null };
        }

        /// Like `startReadBuffer`. `finishRead` packs the rows tightly.
        pub fn startReadTexture(
            self: *Self,
            encoder: *Encoder,
            handle: Handle(.texture),
            region: desc.Region,
        ) !Readback {
            std.debug.assert(self.frames.is_recording);
            const size, const rows = try self.layoutOf(handle, region);
            const staging = try self.createBuffer(.{
                .size = @as(u64, rows.pitch) * rows.count * size[2],
                .memory = .readback,
                .label = "readback",
            });
            errdefer self.destroy(staging) catch {};
            try encoder.copyTextureToBuffer(handle, region, staging, 0);
            return .{
                .staging = staging,
                .frame = self.frames.number,
                .size = @as(u64, rows.bytes) * rows.count * size[2],
                .rows = rows,
            };
        }

        /// Once the GPU made the copy, writes it to `out`, which holds `readback.size` bytes, and returns true: the
        /// readback is used up. False before: ask again in a later frame.
        pub fn finishRead(self: *Self, readback: Readback, out: []u8) !bool {
            std.debug.assert(out.len == readback.size);
            // Its frame was not submitted yet.
            if (readback.frame >= self.frames.number) return false;
            const staging = try self.resources.get(readback.staging);
            // Later frames of the slot have later tickets, which only makes the answer late.
            const ticket = self.frames.tickets[@intCast(readback.frame % frames.in_flight)];
            const bytes = try self.backend.tryMap(staging, ticket) orelse return false;
            if (readback.rows) |rows|
                copyRows(out, rows.bytes, bytes, rows.pitch, rows.bytes)
            else
                @memcpy(out, bytes[0..out.len]);
            self.backend.unmap(staging);
            try self.destroy(readback.staging);
            return true;
        }

        /// For a readback that will not be finished.
        pub fn cancelRead(self: *Self, readback: Readback) !void {
            try self.destroy(readback.staging);
        }

        /// Makes every mip level from level 0, after the uploads so far. The texture needs `sampled` and `target`.
        pub fn generateMips(self: *Self, handle: Handle(.texture)) !void {
            const texture = try self.resources.get(handle);
            std.debug.assert(texture.info.sampled and texture.info.target);
            try self.frames.open(self.backend, &self.resources);
            try (try self.frames.uploads(self.backend)).generateMips(texture);
        }

        /// Every texture and sampler, to bind once. Modern tier.
        pub fn textureTable(self: *const Self) modern.texture_table.TextureTable {
            comptime Capabilities.require(Backend, .texture_table);
            return self.texture_table;
        }

        /// Where shaders find the texture in the table. It needs `sampled`. Modern tier.
        pub fn textureIndex(
            self: *const Self,
            handle: Handle(.texture),
        ) handles.Error!modern.texture_table.TextureIndex {
            comptime Capabilities.require(Backend, .texture_table);
            return @fromBackingInt((try self.resources.get(handle)).sampledIndex());
        }

        /// A sampler with these options. Made the first time and shared from then on: ask freely, never destroy it.
        pub fn sampler(self: *Self, options: desc.Sampler) !Handle(.sampler) {
            for (self.samplers.items) |cached| if (std.meta.eql(cached.options, options)) return cached.handle;
            try self.samplers.ensureUnusedCapacity(self.allocator, 1);
            const handle = try self.add(.sampler, Backend.createSampler, .{options});
            self.samplers.appendAssumeCapacity(.{ .options = options, .handle = handle });
            return handle;
        }

        /// Where shaders find the sampler in the table. Modern tier.
        pub fn samplerIndex(
            self: *const Self,
            handle: Handle(.sampler),
        ) handles.Error!modern.texture_table.SamplerIndex {
            comptime Capabilities.require(Backend, .texture_table);
            return @fromBackingInt((try self.resources.get(handle)).index);
        }

        /// Compiles the shaders, which takes long: at load time, not during a frame.
        pub fn createGraphicsPipeline(self: *Self, what: desc.GraphicsPipeline) !Handle(.graphics_pipeline) {
            return self.addPipeline(.graphics, .graphics_pipeline, Backend.createGraphics, what);
        }

        /// Modern tier, and only where `supports(.mesh_shaders)`: otherwise `error.Unsupported`.
        pub fn createMeshPipeline(self: *Self, what: desc.MeshPipeline) !Handle(.graphics_pipeline) {
            comptime Capabilities.require(Backend, .mesh_shaders);
            if (!self.supports(.mesh_shaders)) return error.Unsupported;
            return self.addPipeline(.mesh, .graphics_pipeline, Backend.createMesh, what);
        }

        /// Compiles the shader, which takes long: at load time, not during a frame.
        pub fn createComputePipeline(self: *Self, what: desc.ComputePipeline) !Handle(.compute_pipeline) {
            return self.addPipeline(.compute, .compute_pipeline, Backend.createCompute, what);
        }

        /// Makes every pipeline from `source` again with `code`, which may go afterwards. Their handles stay, and frames
        /// in flight finish with the old ones. On an error the ones not made yet stay as they were. Not during a frame.
        /// Returns how many there were.
        pub fn reloadShader(self: *Self, source: *const Shader.Source, code: Shader) !usize {
            std.debug.assert(!self.frames.is_recording);
            var count: usize = 0;
            for (self.reloader.records.items) |record| switch (record) {
                inline else => |known, kind| {
                    if (known.what.shader.source != source) continue;
                    var what = known.what;
                    what.shader = code;
                    // Destroyed since.
                    _ = self.resources.get(known.handle) catch continue;
                    const pool = @TypeOf(known.handle).kind;
                    const create = switch (kind) {
                        .graphics => Backend.createGraphics,
                        .mesh => if (capabilities.mesh_shaders) Backend.createMesh else unreachable, // none was made
                        .compute => Backend.createCompute,
                    };
                    const fresh = try self.add(pool, create, .{ &self.resources, what });
                    // The old one leaves under the new handle.
                    std.mem.swap(
                        handles.Resources(Backend).Object(pool),
                        try self.resources.get(fresh),
                        try self.resources.get(known.handle),
                    );
                    try self.destroy(fresh);
                    count += 1;
                },
            };
            return count;
        }

        /// Builds it with the next submission. The buffers must live until then. Modern tier, and only where
        /// `supports(.ray_queries)`: otherwise `error.Unsupported`.
        pub fn createMeshAcceleration(self: *Self, mesh: modern.ray_query.Mesh) !Handle(.acceleration) {
            const handle = try self.createAcceleration(.{ .mesh = mesh });
            errdefer self.destroy(handle) catch {};
            const scratch = try self.createBuffer(.{
                .size = (try self.resources.get(handle)).scratch_size,
                .label = "acceleration scratch",
            });
            defer self.destroy(scratch) catch {};
            try self.frames.open(self.backend, &self.resources);
            const encoder = try self.frames.uploads(self.backend);
            try encoder.buildMesh(
                &self.resources,
                try self.resources.get(handle),
                mesh,
                try self.resources.get(scratch),
            );
            return handle;
        }

        /// Room for `max_instances`. `encoder.buildScene` fills it, usually every frame.
        pub fn createSceneAcceleration(self: *Self, max_instances: u32) !Handle(.acceleration) {
            return self.createAcceleration(.{ .scene = max_instances });
        }

        /// For `ray_query.Instance.mesh`.
        pub fn accelerationAddress(self: *const Self, handle: Handle(.acceleration)) handles.Error!u64 {
            comptime Capabilities.require(Backend, .ray_queries);
            return (try self.resources.get(handle)).address();
        }

        /// Share it between all pipelines that can.
        pub fn createBindGroupLayout(self: *Self, what: bind_group.Layout) !Handle(.bind_group_layout) {
            return self.add(.bind_group_layout, Backend.createBindGroupLayout, .{what});
        }

        /// Create it once and keep it. Destroy it before or with what is in it.
        pub fn createBindGroup(self: *Self, what: bind_group.Group) !Handle(.bind_group) {
            return self.add(.bind_group, Backend.createBindGroup, .{ &self.resources, what });
        }

        /// Takes a handle of any kind. It is stale from now on, and the object is freed once no frame uses it.
        pub fn destroy(self: *Self, handle: anytype) (handles.Error || std.mem.Allocator.Error)!void {
            return self.frames.bury(&self.resources, handle);
        }

        // Frames

        /// Waits until the GPU has room for another frame, and starts recording it. End it with `endFrame`.
        pub fn beginFrame(self: *Self) !Encoder {
            std.debug.assert(!self.frames.is_recording);
            try self.frames.open(self.backend, &self.resources);
            const encoder = try self.frames.begin(self.backend, true);
            self.frames.is_recording = true;
            return .{ .native = encoder, .resources = &self.resources };
        }

        /// Another encoder for this frame, for another thread. Its work runs after that of the encoders made before it.
        /// Nothing may be created or destroyed while it records.
        pub fn createEncoder(self: *Self) !Encoder {
            std.debug.assert(self.frames.is_recording);
            return .{ .native = try self.frames.begin(self.backend, false), .resources = &self.resources };
        }

        /// Submits the frame, and shows the window's image if it was acquired. `error.SurfaceLost`: call `closeWindow`
        /// and `openWindow`.
        pub fn endFrame(self: *Self) !void {
            std.debug.assert(self.frames.is_recording);
            const is_acquired = self.is_acquired;
            self.is_acquired = false;
            defer self.frames.advance();
            try self.frames.submit(self.backend, &self.resources);
            if (is_acquired) try self.backend.present();
        }

        /// Memory for `count` `T`s that this frame reads. `error.UploadRingFull`: raise `Options.upload_size`.
        pub fn alloc(self: *Self, comptime T: type, count: usize) !Slice(T) {
            try self.frames.open(self.backend, &self.resources);
            const size = count * @sizeOf(T);
            const offset = self.frames.ring.alloc(size, Capabilities.alignment) orelse return error.UploadRingFull;
            const buffer = try self.resources.get(self.frames.ring_buffer);
            const bytes: []align(@alignOf(T)) u8 = @alignCast(buffer.mapped.?[@intCast(offset)..][0..size]);
            return .{
                .items = std.mem.bytesAsSlice(T, bytes),
                .buffer = self.frames.ring_buffer,
                .offset = @intCast(offset),
            };
        }

        /// `alloc` for one value, copied.
        pub fn upload(self: *Self, value: anytype) !Slice(@TypeOf(value)) {
            const slice = try self.alloc(@TypeOf(value), 1);
            slice.items[0] = value;
            return slice;
        }

        /// How long the labeled passes of an earlier frame took, in the order they ran. Empty without
        /// `desc.Device.timings`. Valid until the next `beginFrame`.
        pub fn timings(self: *const Self) []const desc.Timing {
            return self.backend.timings.items;
        }

        /// Waits for all that was submitted.
        pub fn waitIdle(self: *Self) !void {
            for (self.frames.tickets) |ticket| try self.backend.wait(ticket);
        }

        // Window

        /// The window's next image, to draw into during this frame. Null when there is nothing to draw into, as while
        /// the window is minimized: then skip drawing. Not while a pass is open.
        pub fn acquire(self: *Self) !?Handle(.texture) {
            std.debug.assert(self.frames.is_recording and !self.is_acquired);
            const texture = try self.backend.acquire() orelse return null;
            self.is_acquired = true;
            if (self.surface_texture == Handle(.texture).none) {
                try self.resources.texture.reserve(self.allocator);
                self.surface_texture = self.resources.texture.add(texture);
            } else (try self.resources.get(self.surface_texture)).* = texture;

            const first = &self.frames.encoders.items[@intFromBool(self.frames.has_uploads)];
            first.initTexture(try self.resources.get(self.surface_texture));
            return self.surface_texture;
        }

        /// For the pipelines that draw into the window. Fixed once the window is open.
        pub fn surfaceFormat(self: *const Self) TextureFormat {
            return self.backend.surfaceFormat();
        }

        /// The window's size in pixels. Call it on every window event, or every frame: without a change it is free.
        pub fn resize(self: *Self, width: u32, height: u32) void {
            self.backend.resize(width, height);
        }

        /// After `closeWindow`. Pass the first window to `init`, so that a GPU is chosen that can draw into it.
        pub fn openWindow(self: *Self, window: surface.Window) !void {
            try self.backend.openWindow(window);
        }

        /// Waits for the GPU and lets go of the window. Everything else stays.
        pub fn closeWindow(self: *Self) !void {
            std.debug.assert(!self.is_acquired);
            try self.waitIdle();
            self.backend.closeWindow();
        }

        // Private

        /// Creates an object and puts it in its pool.
        fn add(self: *Self, comptime kind: handles.Kind, comptime create: anytype, args: anytype) !Handle(kind) {
            const pool = &@field(self.resources, @tagName(kind));
            try pool.reserve(self.allocator);
            return pool.add(try @call(.auto, create, .{self.backend} ++ args));
        }

        /// Creates a pipeline and remembers how, for `reloadShader`.
        fn addPipeline(
            self: *Self,
            comptime record: std.meta.Tag(Reloader.Record),
            comptime kind: handles.Kind,
            comptime create: anytype,
            what: anytype,
        ) !Handle(kind) {
            const handle = try self.add(kind, create, .{ &self.resources, what });
            errdefer self.destroy(handle) catch {};
            try self.reloader.remember(record, handle, what);
            return handle;
        }

        fn createAcceleration(self: *Self, what: modern.ray_query.Source) !Handle(.acceleration) {
            comptime Capabilities.require(Backend, .ray_queries);
            if (!self.supports(.ray_queries)) return error.Unsupported;
            return self.add(.acceleration, Backend.createAcceleration, .{what});
        }

        /// Upload memory for one copy in this frame's uploads.
        const Staged = struct {
            bytes: []u8,
            buffer: *Backend.Buffer,
            offset: u64,
            /// Not from the ring, which is flushed as a whole.
            is_temporary: bool,

            fn flush(staged: Staged, backend: *Backend) void {
                if (staged.is_temporary) backend.flush(staged.buffer, staged.offset, staged.bytes.len);
            }
        };

        /// Valid until the next `create...`. What does not fit in the ring gets a buffer of its own.
        fn stage(self: *Self, size: u64) !Staged {
            try self.frames.open(self.backend, &self.resources);
            const from_ring = self.frames.ring.alloc(size, Capabilities.alignment);
            const own: desc.Buffer = .{ .size = size, .memory = .upload, .label = "staging" };
            const handle = if (from_ring != null)
                self.frames.ring_buffer
            else
                try self.add(.buffer, Backend.createBuffer, .{own});
            const buffer = try self.resources.get(handle);
            if (from_ring == null) try self.destroy(handle);
            const offset = from_ring orelse 0;
            return .{
                .bytes = buffer.mapped.?[@intCast(offset)..][0..@intCast(size)],
                .buffer = buffer,
                .offset = offset,
                .is_temporary = from_ring == null,
            };
        }

        /// Pads `bytes` with zeros to a multiple of 4.
        fn copyInto(self: *Self, handle: Handle(.buffer), offset: u64, bytes: []const u8) !void {
            if (bytes.len == 0) return;
            const staged = try self.stage(std.mem.alignForward(u64, bytes.len, 4));
            @memcpy(staged.bytes[0..bytes.len], bytes);
            @memset(staged.bytes[bytes.len..], 0);
            staged.flush(self.backend);
            const encoder = try self.frames.uploads(self.backend);
            encoder.copyBuffer(staged.buffer, staged.offset, try self.resources.get(handle), offset, staged.bytes.len);
        }

        fn beginRead(self: *Self) !*Backend.Encoder {
            std.debug.assert(!self.frames.is_recording);
            try self.frames.open(self.backend, &self.resources);
            return self.frames.uploads(self.backend);
        }

        /// Unmap `staging` afterwards.
        fn endRead(self: *Self, staging: Handle(.buffer)) ![]const u8 {
            try self.frames.submit(self.backend, &self.resources);
            try self.backend.wait(self.frames.tickets[self.frames.currentSlot()]);
            self.frames.advance();
            return self.backend.map(try self.resources.get(staging));
        }

        fn layoutOf(
            self: *const Self,
            handle: Handle(.texture),
            region: desc.Region,
        ) handles.Error!struct { [3]u32, Rows } {
            const info = &(try self.resources.get(handle)).info;
            const size = region.size orelse info.mipSize(region.mip);
            return .{ size, info.format.rows(size[0], size[1]) };
        }
    };
}

fn copyRows(dst: []u8, dst_pitch: u32, src: []const u8, src_pitch: u32, row_bytes: u32) void {
    if (dst_pitch == src_pitch) return @memcpy(dst, src[0..dst.len]);
    var at: usize = 0;
    while (at * dst_pitch < dst.len) : (at += 1) @memcpy(
        dst[at * dst_pitch ..][0..row_bytes],
        src[at * src_pitch ..][0..row_bytes],
    );
}
