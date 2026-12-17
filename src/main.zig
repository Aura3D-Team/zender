//! Scratch executable (`zig build run`): draws one triangle, without a window, on every backend of this build. The code
//! is the same for all of them.

const std = @import("std");
const zender = @import("zender");
const shaders = @import("shaders");

const width = 64;
const height = 24;

pub fn main(init: std.process.Init) !void {
    inline for (zender.backend.available) |Backend| try triangle(Backend, init.gpa, init.io);
}

fn triangle(comptime Backend: type, gpa: std.mem.Allocator, io: std.Io) !void {
    const Gpu = zender.Gpu(Backend);
    var gpu: Gpu = try .init(gpa, io, .{});
    defer gpu.deinit();
    std.log.info("{s}: {t} tier, mesh shaders {}, ray queries {}", .{
        @typeName(Backend),
        Gpu.capabilities.tier(),
        gpu.supports(.mesh_shaders),
        gpu.supports(.ray_queries),
    });

    const pipeline = try gpu.createGraphicsPipeline(.{
        .shader = shaders.triangle,
        .raster = .{ .colors = &.{.{ .format = .rgba8_unorm }} },
        .label = "triangle",
    });
    const target = try gpu.createTexture(.{ .format = .rgba8_unorm, .width = width, .height = height, .target = true });

    var frame = try gpu.beginFrame();
    var pass = try frame.renderPass(.{ .colors = &.{.{ .texture = target }}, .label = "triangle" });
    try pass.setPipeline(pipeline);
    pass.draw(.{ .vertices = 3 });
    pass.end();
    try gpu.endFrame();

    var pixels: [height][width][4]u8 = undefined;
    try gpu.readTexture(target, .{}, std.mem.asBytes(&pixels));
    for (pixels) |row| {
        var line: [width]u8 = undefined;
        for (&line, row) |*character, pixel| character.* = if (pixel[0] > 127) '#' else '.';
        std.log.info("{s}", .{line});
    }
}
