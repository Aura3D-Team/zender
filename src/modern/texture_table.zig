//! Every sampled texture and every sampler in one bind group, found by index. Bind it once, store indices in buffers
//! next to the materials, and a draw can use any texture without a bind group of its own.
//!
//! `gpu.textureTable()` gives its layout and group. In the shader, at the group number of your choice:
//!
//! ```wgsl
//! enable wgpu_binding_array;
//! @group(1) @binding(0) var textures: binding_array<texture_2d<f32>>;
//! @group(1) @binding(2) var samplers: binding_array<sampler>;
//! ```
//!
//! One shader can see the table as one type of texture only: bind cubes and volumes by themselves.

const Handle = @import("../handle.zig").Handle;

/// From `gpu.textureIndex`. Free for reuse once the texture is destroyed and the GPU is done.
pub const TextureIndex = enum(u32) {
    /// A magenta texel, so a forgotten index shows on screen.
    missing = 0,
    _,
};

/// From `gpu.samplerIndex`.
pub const SamplerIndex = enum(u32) { _ };

/// The layout is for pipelines, the group for passes.
pub const TextureTable = struct { layout: Handle(.bind_group_layout), group: Handle(.bind_group) };
