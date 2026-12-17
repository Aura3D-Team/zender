//! Draws a zui interface in a zender pass: `@import("zui_zender").Painter(Gpu)`. Only for apps that import this
//! module; zender itself knows nothing of zui.

const std = @import("std");
const zender = @import("zender");
const zui = @import("zui");
const shaders = @import("shaders");

const Handle = zender.Handle;
const Instance = zui.draw.List.Instance;

/// One pipeline and one instanced draw for the whole list.
///
/// ```zig
/// var painter: Painter(Gpu) = try .init(&gpu, gpu.surfaceFormat());
/// defer painter.deinit(&gpu);
///
/// var pass = try frame.renderPass(.{ .colors = &.{.{ .texture = image, .load = .keep }} });
/// try painter.draw(&gpu, &pass, try ui.paint(), .{ width, height });
/// pass.end();
/// ```
pub fn Painter(comptime Gpu: type) type {
    return struct {
        const Self = @This();

        pipeline: Handle(.graphics_pipeline),
        layout: Handle(.bind_group_layout),
        /// Holds `Header`, then the instances.
        buffer: ?Handle(.buffer) = null,
        group: ?Handle(.bind_group) = null,
        /// Instances that fit in `buffer`.
        capacity: usize = 0,
        /// What `buffer` holds now.
        version: u64 = 0,
        size: [2]f32 = .{ 0, 0 },
        count: u32 = 0,

        /// What the shader reads before the instances: 16 bytes, where WGSL starts the array.
        const Header = extern struct { size: [2]f32, unused: [2]f32 = .{ 0, 0 } };

        /// For targets of `format`. An `_srgb` one: the colors are linear.
        pub fn init(gpu: *Gpu, format: zender.TextureFormat) !Self {
            const layout = try gpu.createBindGroupLayout(.{ .entries = &.{.{ .storage = .{} }}, .label = "zui" });
            errdefer gpu.destroy(layout) catch {};
            return .{ .layout = layout, .pipeline = try gpu.createGraphicsPipeline(.{
                .shader = shaders.painter,
                .topology = .triangle_strip,
                .raster = .{ .colors = &.{.{ .format = format, .blend = .premultiplied }}, .cull = .none },
                .bind_group_layouts = &.{layout},
                .label = "zui",
            }) };
        }

        pub fn deinit(self: *Self, gpu: *Gpu) void {
            if (self.group) |group| gpu.destroy(group) catch {};
            if (self.buffer) |buffer| gpu.destroy(buffer) catch {};
            gpu.destroy(self.pipeline) catch {};
            gpu.destroy(self.layout) catch {};
            self.* = undefined;
        }

        /// Into an open pass on a target of the format given to `init`, `size` pixels large, over what is there. Sends
        /// the list to the GPU only when it changed, so one `Painter` draws one list.
        pub fn draw(self: *Self, gpu: *Gpu, pass: *Gpu.RenderPass, list: *const zui.draw.List, size: [2]u32) !void {
            const instances = list.instances.items;
            const pixels: [2]f32 = .{ @floatFromInt(size[0]), @floatFromInt(size[1]) };
            if (list.version != self.version or !std.meta.eql(pixels, self.size)) {
                if (instances.len > self.capacity) try self.grow(gpu, instances.len);
                if (instances.len > 0) {
                    try gpu.writeBuffer(self.buffer.?, 0, std.mem.asBytes(&Header{ .size = pixels }));
                    try gpu.writeBuffer(self.buffer.?, @sizeOf(Header), std.mem.sliceAsBytes(instances));
                }
                self.version = list.version;
                self.size = pixels;
                self.count = @intCast(instances.len);
            }
            if (self.count == 0) return;
            try pass.setPipeline(self.pipeline);
            try pass.setBindGroup(0, self.group.?, &.{});
            pass.draw(.{ .vertices = 4, .instances = self.count });
        }

        fn grow(self: *Self, gpu: *Gpu, count: usize) !void {
            const capacity = std.math.ceilPowerOfTwoAssert(usize, @max(count, 64));
            const size = @sizeOf(Header) + capacity * @sizeOf(Instance);
            const buffer = try gpu.createBuffer(.{ .size = size, .label = "zui" });
            errdefer gpu.destroy(buffer) catch {};
            const group = try gpu.createBindGroup(.{
                .layout = self.layout,
                .entries = &.{.{ .buffer = .{ .buffer = buffer } }},
                .label = "zui",
            });
            if (self.group) |old| try gpu.destroy(old);
            if (self.buffer) |old| try gpu.destroy(old);
            self.buffer = buffer;
            self.group = group;
            self.capacity = capacity;
        }
    };
}
