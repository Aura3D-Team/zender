//! No GPU: remembers what was recorded, so tests can look at it. Has every capability.
//!
//! Buffers are real memory and copies between them happen, at submission and in order. Shaders do not run, and textures
//! have no texels. Mistakes the types cannot catch make `gpu.endFrame` fail, and `faults` make the GPU fail on
//! purpose.
//!
//! lint: allow(undocumented_pub) contract.zig says what each part of a backend does, and gpu.zig what users see of it

const Null = @This();

const std = @import("std");
const Capabilities = @import("../Capabilities.zig");
const desc = @import("../desc.zig");
const handles = @import("../handle.zig");
const surface = @import("../surface.zig");
const indirect = @import("../command/indirect.zig");
const render_pass = @import("../command/render_pass.zig");
const ray_query = @import("../modern/ray_query.zig");
const bind_group = @import("../bind_group.zig");
const TextureFormat = @import("../format.zig").TextureFormat;

const Resources = handles.Resources(Null);

pub const capabilities: Capabilities = .{
    .texture_table = true,
    .indirect_count = true,
    .mesh_shaders = true,
    .ray_queries = true,
};

allocator: std.mem.Allocator,
options: Options,
/// Everything submitted so far, with objects named by their label. Clear it whenever it helps.
commands: std.ArrayList(Command),
submissions: u64,
/// Of the next texture or sampler.
next_index: u32,
window: ?surface.Window,
timings: std.ArrayList(desc.Timing),
/// Failures to come, for testing the code that handles them. Change them at any time: `gpu.native().faults`.
faults: Faults,
/// For good, as on a real GPU.
is_lost: bool,

pub const Options = struct {
    /// What `gpu.supports` answers: turn features off to test the code for weaker GPUs.
    supports: Capabilities = capabilities,
};

/// Each counts the calls that still succeed before one fails. Null: none fails.
pub const Faults = struct {
    /// `create...` calls, before one returns `error.OutOfMemory`.
    creates: ?u32 = null,
    /// Submissions, before the device is lost: from then on submitting, waiting and mapping return `error.DeviceLost`.
    submits: ?u32 = null,
    /// `acquire` calls, before one returns `error.SurfaceLost`.
    acquires: ?u32 = null,

    /// Counts this call. True when it is the one that fails.
    fn trip(left: *?u32) bool {
        const count = left.* orelse return false;
        left.* = if (count == 0) null else count - 1;
        return count == 0;
    }
};

/// Labels are not copied: use string literals.
pub const Command = union(enum) {
    copy_buffer: struct { src: []const u8, src_offset: u64 = 0, dst: []const u8, dst_offset: u64 = 0, size: u64 },
    copy_buffer_to_texture: struct { src: []const u8, offset: u64 = 0, dst: []const u8, region: desc.Region = .{} },
    copy_texture_to_buffer: struct { src: []const u8, region: desc.Region = .{}, dst: []const u8, offset: u64 = 0 },
    generate_mips: []const u8,
    build_mesh,
    build_scene: u32,
    push_label: []const u8,
    pop_label,
    begin_compute_pass: []const u8,
    begin_render_pass: []const u8,
    end_pass,
    set_pipeline: []const u8,
    set_bind_group: struct { index: u32 = 0, group: []const u8 },
    set_index_buffer: struct { buffer: []const u8, offset: u64 = 0, format: render_pass.IndexFormat },
    set_viewport: render_pass.Viewport,
    set_scissor: render_pass.Scissor,
    dispatch: indirect.DispatchArgs,
    dispatch_indirect: struct { arguments: []const u8, offset: u64 = 0 },
    draw: indirect.DrawArgs,
    draw_indexed: indirect.DrawIndexedArgs,
    draw_mesh_tasks: indirect.DispatchArgs,
    draw_indirect: struct { kind: indirect.DrawKind, arguments: []const u8, offset: u64 = 0, draws: u32 = 1 },
    draw_indirect_count: struct { kind: indirect.DrawKind, arguments: []const u8, count: []const u8, max_draws: u32 },
};

/// What `gpu.endFrame` returns after a mistake.
pub const Misuse = error{
    /// A pass was begun while another one was open, or the frame ended before its pass.
    PassLeftOpen,
    /// A draw or dispatch before `setPipeline`.
    PipelineMissing,
    /// `drawIndexed` before `setIndexBuffer`.
    IndexBufferMissing,
    /// An attachment without `target`.
    NotATarget,
    /// A copy past the end of a buffer.
    OutOfBounds,
};

const Failure = Misuse || std.mem.Allocator.Error;

pub fn init(self: *Null, allocator: std.mem.Allocator, _: std.Io, device: desc.Device, options: Options) error{}!void {
    self.* = .{
        .allocator = allocator,
        .options = options,
        .commands = .empty,
        .submissions = 0,
        .next_index = 0,
        .window = device.window,
        .timings = .empty,
        .faults = .{},
        .is_lost = false,
    };
}

pub fn deinit(self: *Null) void {
    self.timings.deinit(self.allocator);
    self.commands.deinit(self.allocator);
    self.* = undefined;
}

pub fn supports(self: *const Null, comptime feature: Capabilities.Feature) bool {
    return @field(self.options.supports, @tagName(feature));
}

pub fn supportsFormat(_: *const Null, _: TextureFormat, _: TextureFormat.Use) bool {
    return true;
}

pub const Buffer = struct {
    bytes: []align(16) u8,
    size: u64,
    memory: desc.Memory,
    mapped: ?[]u8,
    label: []const u8,

    pub fn deinit(self: *Buffer, backend: *Null) void {
        backend.allocator.free(self.bytes);
    }
};

pub const Texture = struct {
    info: desc.Texture,
    index: u32,

    pub fn deinit(_: *Texture, _: *Null) void {}

    pub fn sampledIndex(self: *const Texture) u32 {
        return self.index;
    }
};

pub const Sampler = struct {
    index: u32,

    pub fn deinit(_: *Sampler, _: *Null) void {}
};

pub const GraphicsPipeline = struct {
    label: []const u8,

    pub fn deinit(_: *GraphicsPipeline, _: *Null) void {}
};

pub const ComputePipeline = struct {
    label: []const u8,
    workgroup_size: [3]u32,

    pub fn deinit(_: *ComputePipeline, _: *Null) void {}
};

pub const BindGroupLayout = struct {
    label: []const u8,

    pub fn deinit(_: *BindGroupLayout, _: *Null) void {}
};

pub const BindGroup = struct {
    label: []const u8,

    pub fn deinit(_: *BindGroup, _: *Null) void {}
};

pub const Acceleration = struct {
    scratch_size: u64 = 256,
    index: u32,

    pub fn deinit(_: *Acceleration, _: *Null) void {}

    pub fn address(self: *const Acceleration) u64 {
        return self.index;
    }
};

pub fn createBuffer(self: *Null, what: desc.Buffer) !Buffer {
    try self.allowCreate();
    const bytes = try self.allocator.alignedAlloc(u8, .@"16", @intCast(what.size));
    @memset(bytes, 0);
    return .{
        .bytes = bytes,
        .size = what.size,
        .memory = what.memory,
        .mapped = if (what.memory == .gpu) null else bytes,
        .label = what.label,
    };
}

pub fn createTexture(self: *Null, what: desc.Texture) error{OutOfMemory}!Texture {
    try self.allowCreate();
    return .{ .info = what, .index = self.takeIndex() };
}

pub fn createSampler(self: *Null, _: desc.Sampler) error{OutOfMemory}!Sampler {
    try self.allowCreate();
    return .{ .index = self.takeIndex() };
}

pub fn createGraphics(
    self: *Null,
    _: *const Resources,
    what: desc.GraphicsPipeline,
) error{OutOfMemory}!GraphicsPipeline {
    try self.allowCreate();
    return .{ .label = what.label };
}

pub fn createMesh(self: *Null, _: *const Resources, what: desc.MeshPipeline) error{OutOfMemory}!GraphicsPipeline {
    try self.allowCreate();
    return .{ .label = what.label };
}

pub fn createCompute(self: *Null, _: *const Resources, what: desc.ComputePipeline) error{OutOfMemory}!ComputePipeline {
    try self.allowCreate();
    return .{ .label = what.label, .workgroup_size = what.workgroup_size };
}

pub fn createAcceleration(self: *Null, _: ray_query.Source) error{OutOfMemory}!Acceleration {
    try self.allowCreate();
    return .{ .index = self.takeIndex() };
}

pub fn createBindGroupLayout(self: *Null, what: bind_group.Layout) error{OutOfMemory}!BindGroupLayout {
    try self.allowCreate();
    return .{ .label = what.label };
}

pub fn textureTableLayout(_: *Null) error{}!BindGroupLayout {
    return .{ .label = "texture table" };
}

pub fn textureTable(_: *Null) error{}!BindGroup {
    return .{ .label = "texture table" };
}

/// Fails when an entry is stale.
pub fn createBindGroup(
    self: *Null,
    resources: *const Resources,
    what: bind_group.Group,
) (handles.Error || error{OutOfMemory})!BindGroup {
    try self.allowCreate();
    _ = try resources.get(what.layout);
    for (what.entries) |entry| switch (entry) {
        .buffer => |range| _ = try resources.get(range.buffer),
        .storage_texture => |level| _ = try resources.get(level.texture),
        inline else => |handle| _ = try resources.get(handle),
    };
    return .{ .label = what.label };
}

fn allowCreate(self: *Null) error{OutOfMemory}!void {
    if (Faults.trip(&self.faults.creates)) return error.OutOfMemory;
}

fn takeIndex(self: *Null) u32 {
    defer self.next_index += 1;
    return self.next_index;
}

pub fn flush(_: *Null, _: *Buffer, _: u64, _: u64) void {}

pub fn map(self: *Null, buffer: *Buffer) error{DeviceLost}![]const u8 {
    if (self.is_lost) return error.DeviceLost;
    return buffer.bytes;
}

/// The work is done when it is submitted.
pub fn tryMap(self: *Null, buffer: *Buffer, _: u64) error{DeviceLost}!?[]const u8 {
    return try self.map(buffer);
}

pub fn unmap(_: *Null, _: *Buffer) void {}

pub fn beginSlot(_: *Null, _: usize) error{}!void {}

pub fn beginEncoder(self: *Null, _: struct { timed: bool }) !Encoder {
    const recording = try self.allocator.create(Recording);
    recording.* = .{ .allocator = self.allocator };
    return .{ .recording = recording };
}

pub fn submit(self: *Null, encoders: []const Encoder) (Failure || error{DeviceLost})!u64 {
    defer for (encoders) |encoder| encoder.recording.destroy();
    if (Faults.trip(&self.faults.submits)) self.is_lost = true;
    if (self.is_lost) return error.DeviceLost;
    for (encoders) |encoder| {
        const recording = encoder.recording;
        if (recording.is_in_pass) recording.fail(error.PassLeftOpen);
        if (recording.failure) |failure| return failure;
        try self.commands.appendSlice(self.allocator, recording.commands.items);
        for (recording.copies.items) |copy| @memmove(copy.dst, copy.src);
    }
    self.submissions += 1;
    return self.submissions;
}

pub fn wait(self: *const Null, ticket: u64) error{DeviceLost}!void {
    if (self.is_lost) return error.DeviceLost;
    std.debug.assert(ticket <= self.submissions);
}

pub fn openWindow(self: *Null, window: surface.Window) error{}!void {
    self.window = window;
}

pub fn closeWindow(self: *Null) void {
    self.window = null;
}

pub fn resize(self: *Null, width: u32, height: u32) void {
    if (self.window) |*window| {
        window.width = width;
        window.height = height;
    }
}

pub fn surfaceFormat(_: *const Null) TextureFormat {
    return .bgra8_srgb;
}

pub fn acquire(self: *Null) error{SurfaceLost}!?Texture {
    if (Faults.trip(&self.faults.acquires)) return error.SurfaceLost;
    const window = self.window orelse return null;
    if (window.width == 0 or window.height == 0) return null;
    return .{ .index = 0, .info = .{
        .format = self.surfaceFormat(),
        .width = window.width,
        .height = window.height,
        .target = true,
        .label = "window",
    } };
}

pub fn present(_: *Null) error{}!void {}

/// What one encoder recorded. The encoder and its passes share it.
const Recording = struct {
    allocator: std.mem.Allocator,
    commands: std.ArrayList(Command) = .empty,
    copies: std.ArrayList(Copy) = .empty,
    /// The first one.
    failure: ?Failure = null,
    is_in_pass: bool = false,
    has_pipeline: bool = false,
    has_index_buffer: bool = false,

    const Copy = struct { dst: []u8, src: []const u8 };

    fn add(self: *Recording, command: Command) void {
        self.commands.append(self.allocator, command) catch |err| self.fail(err);
    }

    fn draw(self: *Recording, command: Command) void {
        if (!self.has_pipeline) self.fail(error.PipelineMissing);
        self.add(command);
    }

    fn beginPass(self: *Recording, command: Command) void {
        if (self.is_in_pass) self.fail(error.PassLeftOpen);
        self.is_in_pass = true;
        self.has_pipeline = false;
        self.has_index_buffer = false;
        self.add(command);
    }

    fn endPass(self: *Recording) void {
        self.is_in_pass = false;
        self.add(.end_pass);
    }

    fn fail(self: *Recording, err: Failure) void {
        if (self.failure == null) self.failure = err;
    }

    fn destroy(self: *Recording) void {
        self.commands.deinit(self.allocator);
        self.copies.deinit(self.allocator);
        self.allocator.destroy(self);
    }
};

pub const Encoder = struct {
    recording: *Recording,

    pub fn deinit(self: *Encoder) void {
        self.recording.destroy();
    }

    pub fn beginRenderPass(
        self: *Encoder,
        resources: *const Resources,
        pass: *const desc.RenderPass,
    ) handles.Error!RenderPass {
        for (pass.colors) |color| {
            try self.checkTarget(resources, color.texture);
            if (color.resolve) |resolve| try self.checkTarget(resources, resolve);
        }
        if (pass.depth) |depth| try self.checkTarget(resources, depth.texture);
        self.recording.beginPass(.{ .begin_render_pass = pass.label });
        return .{ .recording = self.recording };
    }

    fn checkTarget(self: *Encoder, resources: *const Resources, texture: handles.Handle(.texture)) handles.Error!void {
        if (!(try resources.get(texture)).info.target) self.recording.fail(error.NotATarget);
    }

    pub fn beginComputePass(self: *Encoder, label: []const u8) ComputePass {
        self.recording.beginPass(.{ .begin_compute_pass = label });
        return .{ .recording = self.recording };
    }

    pub fn copyBuffer(
        self: *Encoder,
        src: *const Buffer,
        src_offset: u64,
        dst: *const Buffer,
        dst_offset: u64,
        size: u64,
    ) void {
        self.recording.add(.{ .copy_buffer = .{
            .src = src.label,
            .src_offset = src_offset,
            .dst = dst.label,
            .dst_offset = dst_offset,
            .size = size,
        } });
        if (src_offset + size > src.size or dst_offset + size > dst.size) return self.recording.fail(error.OutOfBounds);
        self.recording.copies.append(self.recording.allocator, .{
            .dst = dst.bytes[@intCast(dst_offset)..][0..@intCast(size)],
            .src = src.bytes[@intCast(src_offset)..][0..@intCast(size)],
        }) catch |err| self.recording.fail(err);
    }

    pub fn copyBufferToTexture(
        self: *Encoder,
        src: *const Buffer,
        offset: u64,
        dst: *const Texture,
        region: desc.Region,
    ) void {
        self.recording.add(.{
            .copy_buffer_to_texture = .{ .src = src.label, .offset = offset, .dst = dst.info.label, .region = region },
        });
    }

    pub fn copyTextureToBuffer(
        self: *Encoder,
        src: *const Texture,
        region: desc.Region,
        dst: *const Buffer,
        offset: u64,
    ) void {
        self.recording.add(.{
            .copy_texture_to_buffer = .{ .src = src.info.label, .region = region, .dst = dst.label, .offset = offset },
        });
    }

    pub fn initTexture(_: *Encoder, _: *const Texture) void {}

    pub fn generateMips(self: *Encoder, texture: *const Texture) error{}!void {
        self.recording.add(.{ .generate_mips = texture.info.label });
    }

    pub fn buildMesh(
        self: *Encoder,
        resources: *const Resources,
        _: *const Acceleration,
        mesh: ray_query.Mesh,
        _: *const Buffer,
    ) handles.Error!void {
        _ = try resources.get(mesh.positions);
        _ = try resources.get(mesh.indices);
        self.recording.add(.build_mesh);
    }

    pub fn buildScene(self: *Encoder, _: *const Acceleration, _: *const Buffer, _: u64, count: u32) void {
        self.recording.add(.{ .build_scene = count });
    }

    pub fn pushLabel(self: *Encoder, label: []const u8) void {
        self.recording.add(.{ .push_label = label });
    }

    pub fn popLabel(self: *Encoder) void {
        self.recording.add(.pop_label);
    }
};

pub const ComputePass = struct {
    recording: *Recording,

    pub fn end(self: *ComputePass) void {
        self.recording.endPass();
    }

    pub fn setPipeline(self: *ComputePass, pipeline: *const ComputePipeline) void {
        self.recording.has_pipeline = true;
        self.recording.add(.{ .set_pipeline = pipeline.label });
    }

    pub fn setBindGroup(self: *ComputePass, index: u32, group: *const BindGroup, _: []const u32) void {
        self.recording.add(.{ .set_bind_group = .{ .index = index, .group = group.label } });
    }

    pub fn dispatch(self: *ComputePass, groups: indirect.DispatchArgs) void {
        self.recording.draw(.{ .dispatch = groups });
    }

    pub fn dispatchIndirect(self: *ComputePass, arguments: *const Buffer, offset: u64) void {
        self.recording.draw(.{ .dispatch_indirect = .{ .arguments = arguments.label, .offset = offset } });
    }
};

pub const RenderPass = struct {
    recording: *Recording,

    pub fn end(self: *RenderPass) void {
        self.recording.endPass();
    }

    pub fn setPipeline(self: *RenderPass, pipeline: *const GraphicsPipeline) void {
        self.recording.has_pipeline = true;
        self.recording.add(.{ .set_pipeline = pipeline.label });
    }

    pub fn setBindGroup(self: *RenderPass, index: u32, group: *const BindGroup, _: []const u32) void {
        self.recording.add(.{ .set_bind_group = .{ .index = index, .group = group.label } });
    }

    pub fn setIndexBuffer(self: *RenderPass, buffer: *const Buffer, offset: u64, format: render_pass.IndexFormat) void {
        self.recording.has_index_buffer = true;
        self.recording.add(.{ .set_index_buffer = .{ .buffer = buffer.label, .offset = offset, .format = format } });
    }

    pub fn setViewport(self: *RenderPass, viewport: render_pass.Viewport) void {
        self.recording.add(.{ .set_viewport = viewport });
    }

    pub fn setScissor(self: *RenderPass, scissor: render_pass.Scissor) void {
        self.recording.add(.{ .set_scissor = scissor });
    }

    pub fn draw(self: *RenderPass, args: indirect.DrawArgs) void {
        self.recording.draw(.{ .draw = args });
    }

    pub fn drawIndexed(self: *RenderPass, args: indirect.DrawIndexedArgs) void {
        self.checkIndexBuffer();
        self.recording.draw(.{ .draw_indexed = args });
    }

    pub fn drawMeshTasks(self: *RenderPass, groups: indirect.DispatchArgs) void {
        self.recording.draw(.{ .draw_mesh_tasks = groups });
    }

    pub fn drawIndirect(
        self: *RenderPass,
        comptime kind: indirect.DrawKind,
        arguments: *const Buffer,
        offset: u64,
        draws: u32,
    ) void {
        if (kind == .indexed) self.checkIndexBuffer();
        self.recording.draw(.{
            .draw_indirect = .{ .kind = kind, .arguments = arguments.label, .offset = offset, .draws = draws },
        });
    }

    pub fn drawIndirectCount(
        self: *RenderPass,
        comptime kind: indirect.DrawKind,
        arguments: *const Buffer,
        _: u64,
        max_draws: u32,
        count: *const Buffer,
        _: u64,
    ) void {
        if (kind == .indexed) self.checkIndexBuffer();
        self.recording.draw(.{ .draw_indirect_count = .{
            .kind = kind,
            .arguments = arguments.label,
            .count = count.label,
            .max_draws = max_draws,
        } });
    }

    fn checkIndexBuffer(self: *RenderPass) void {
        if (!self.recording.has_index_buffer) self.recording.fail(error.IndexBufferMissing);
    }
};
