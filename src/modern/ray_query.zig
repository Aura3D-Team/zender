//! Acceleration structures, for ray queries in any shader. Ask `gpu.supports(.ray_queries)` first. In the shader:
//!
//! ```wgsl
//! enable wgpu_ray_query;
//! @group(0) @binding(0) var scene: acceleration_structure;
//! ```
//!
//! Ray tracing pipelines are in zvkpu: take them from `gpu.native()`.

const std = @import("std");
const Handle = @import("../handle.zig").Handle;

/// The triangles of one mesh, built once by `gpu.createMeshAcceleration`.
pub const Mesh = struct {
    /// Three `f32` per vertex, every `stride` bytes from `position_offset`.
    positions: Handle(.buffer),
    position_offset: u64 = 0,
    stride: u32 = @sizeOf([3]f32),
    vertex_count: u32,
    /// Three `u32` per triangle.
    indices: Handle(.buffer),
    index_offset: u64 = 0,
    triangle_count: u32,
};

/// What a structure is made for. `scene` is the most instances it will hold.
pub const Source = union(enum) { mesh: Mesh, scene: u32 };

/// One mesh in a scene. The GPU reads this layout.
pub const Instance = extern struct {
    /// Three rows of a 3x4 matrix, from the mesh to the world.
    transform: [3][4]f32,
    /// The shader reads `index` back on a hit. A ray only sees instances that share a bit with its mask.
    index_and_mask: packed struct(u32) { index: u24 = 0, mask: u8 = 0xff } = .{},
    flags: u32 = 0,
    /// From `gpu.accelerationAddress`.
    mesh: u64,
};

comptime {
    std.debug.assert(@sizeOf(Instance) == 64);
}
