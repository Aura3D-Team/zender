//! A whole frame without a GPU.

const std = @import("std");
const zender = @import("zender");

const testing = std.testing;
const Gpu = zender.Gpu(zender.backend.Null);
/// `Null` runs none.
const no_shader: zender.Shader = .{ .wgsl = "" };

test "a frame records what was asked, in order" {
    var gpu: Gpu = try .init(testing.allocator, testing.io, .{});
    defer gpu.deinit();
    const squares = try gpu.createBuffer(.{ .size = 64, .label = "squares" });
    const target = try gpu.createTexture(
        .{ .format = .rgba8_unorm, .width = 4, .height = 4, .target = true, .label = "target" },
    );
    const layout = try gpu.createBindGroupLayout(.{ .entries = &.{.{ .writable_storage = .{} }} });
    const group = try gpu.createBindGroup(.{
        .layout = layout,
        .entries = &.{.{ .buffer = .{ .buffer = squares } }},
        .label = "squares",
    });
    const compute = try gpu.createComputePipeline(.{
        .shader = no_shader,
        .workgroup_size = .{ 8, 1, 1 },
        .bind_group_layouts = &.{layout},
        .label = "square",
    });
    const graphics = try gpu.createGraphicsPipeline(.{ .shader = no_shader, .label = "triangle" });

    var frame = try gpu.beginFrame();
    {
        var pass = frame.computePass("fill");
        defer pass.end();
        try pass.setPipeline(compute);
        try pass.setBindGroup(0, group, &.{});
        pass.dispatchItems(.{ 17, 1, 1 });
    }
    {
        var pass = try frame.renderPass(.{ .colors = &.{.{ .texture = target }}, .label = "draw" });
        defer pass.end();
        try pass.setPipeline(graphics);
        pass.draw(.{ .vertices = 3 });
    }
    try gpu.endFrame();

    const commands = gpu.native().commands.items;
    const expected = [_]zender.backend.Null.Command{
        .{ .begin_compute_pass = "fill" },
        .{ .set_pipeline = "square" },
        .{ .set_bind_group = .{ .group = "squares" } },
        .{ .dispatch = .{ .x = 3 } },
        .end_pass,
        .{ .begin_render_pass = "draw" },
        .{ .set_pipeline = "triangle" },
        .{ .draw = .{ .vertices = 3 } },
        .end_pass,
    };
    // The uploads of the frame come first.
    try testing.expectEqualDeep(&expected, commands[commands.len - expected.len ..]);
}

test "buffers keep what is written to them" {
    var gpu: Gpu = try .init(testing.allocator, testing.io, .{});
    defer gpu.deinit();
    const buffer = try gpu.createBuffer(.{ .contents = "abcdefgh" });
    try gpu.writeBuffer(buffer, 4, "1234");
    var read: [8]u8 = undefined;
    try gpu.readBuffer(buffer, 0, &read);
    try testing.expectEqualStrings("abcd1234", &read);
}

test "a destroyed handle is an error" {
    var gpu: Gpu = try .init(testing.allocator, testing.io, .{});
    defer gpu.deinit();
    const buffer = try gpu.createBuffer(.{ .size = 16 });
    try gpu.destroy(buffer);
    try testing.expectError(error.StaleHandle, gpu.destroy(buffer));
    try testing.expectError(error.StaleHandle, gpu.writeBuffer(buffer, 0, "1234"));
}

test "a draw without a pipeline fails the frame" {
    var gpu: Gpu = try .init(testing.allocator, testing.io, .{});
    defer gpu.deinit();
    var frame = try gpu.beginFrame();
    var pass = frame.computePass("");
    pass.dispatch(.{ .x = 1 });
    pass.end();
    try testing.expectError(error.PipelineMissing, gpu.endFrame());
}
