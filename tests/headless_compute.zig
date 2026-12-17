//! The same compute job on every GPU backend of the build, from the same code and the same shader.

const std = @import("std");
const zender = @import("zender");
const shaders = @import("shaders");

const testing = std.testing;
const count = 1000;

test "a compute shader doubles numbers" {
    inline for (zender.backend.available) |Backend| try doubles(zender.Gpu(Backend));
}

fn doubles(comptime Gpu: type) !void {
    var gpu = Gpu.init(testing.allocator, testing.io, .{}) catch |err| switch (err) {
        error.NoAdapter => return error.SkipZigTest,
        else => return err,
    };
    defer gpu.deinit();

    const numbers = try gpu.createBuffer(.{ .size = count * @sizeOf(u32), .label = "numbers" });
    const layout = try gpu.createBindGroupLayout(.{ .entries = &.{.{ .writable_storage = .{} }} });
    const group = try gpu.createBindGroup(.{ .layout = layout, .entries = &.{.{ .buffer = .{ .buffer = numbers } }} });
    const pipeline = try gpu.createComputePipeline(.{
        .shader = shaders.doubles,
        .workgroup_size = .{ 64, 1, 1 },
        .bind_group_layouts = &.{layout},
    });

    var frame = try gpu.beginFrame();
    var pass = frame.computePass("doubles");
    try pass.setPipeline(pipeline);
    try pass.setBindGroup(0, group, &.{});
    pass.dispatchItems(.{ count, 1, 1 });
    pass.end();
    try gpu.endFrame();

    var result: [count]u32 = undefined;
    try gpu.readBuffer(numbers, 0, std.mem.sliceAsBytes(&result));
    for (result, 0..) |number, i| try testing.expectEqual(i * 2, number);
}
