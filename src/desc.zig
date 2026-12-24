//! Plain descriptions of things to create. No behavior, no backend types: objects are named by handle.

const std = @import("std");
const Handle = @import("handle.zig").Handle;
const Shader = @import("shader.zig").Shader;
const TextureFormat = @import("format.zig").TextureFormat;
const Window = @import("surface.zig").Window;

/// The most color attachments of one pass.
pub const max_colors = 8;

/// What every backend takes to start.
pub const Device = struct {
    app_name: [:0]const u8 = "zender",
    /// Null to run without a window.
    window: ?Window = null,
    /// Prefer the GPU that saves power over the fast one.
    low_power: bool = false,
    /// Measure every labeled pass: see `gpu.timings`.
    timings: bool = false,
};

/// Who writes the memory and who reads it.
pub const Memory = enum {
    /// Fast for the GPU. `gpu.writeBuffer` copies into it.
    gpu,
    /// The CPU writes, the GPU reads. Never read it on the CPU.
    upload,
    /// The GPU writes, the CPU reads.
    readback,
};

/// For `gpu.createBuffer`. Its use is not declared: any but a `readback` one can be bound, copied and drawn from.
pub const Buffer = struct {
    /// In bytes. 0 for the size of `contents`.
    size: u64 = 0,
    /// Copied to the start of the buffer. The rest is undefined.
    contents: []const u8 = "",
    memory: Memory = .gpu,
    label: []const u8 = "",
};

/// For `gpu.createTexture`.
pub const Texture = struct {
    format: TextureFormat,
    width: u32,
    height: u32 = 1,
    /// The depth of a volume, or the number of layers: 6 for a cube.
    depth: u32 = 1,
    shape: Shape = .flat,
    /// `mipCount` gives the full chain.
    mip_levels: u32 = 1,
    samples: u32 = 1,
    /// Shaders can sample it.
    sampled: bool = true,
    /// Shaders can write it.
    storage: bool = false,
    /// Passes can draw into it.
    target: bool = false,
    /// Level 0, tightly packed, every layer. Undefined when empty.
    contents: []const u8 = "",
    label: []const u8 = "",

    pub const Shape = enum { flat, array, cube, volume };

    /// The size of mip level `mip`.
    pub fn mipSize(self: *const Texture, mip: u32) [3]u32 {
        return .{
            @max(1, self.width >> @intCast(mip)),
            @max(1, self.height >> @intCast(mip)),
            if (self.shape == .volume) @max(1, self.depth >> @intCast(mip)) else self.depth,
        };
    }

    /// The number of mip levels down to 1x1.
    pub fn mipCount(width: u32, height: u32) u32 {
        return @as(u32, std.math.log2_int(u32, @max(width, height))) + 1;
    }
};

/// Part of one mip level.
pub const Region = struct {
    mip: u32 = 0,
    x: u32 = 0,
    y: u32 = 0,
    /// The first slice of a volume, or the first layer.
    z: u32 = 0,
    /// Null for the whole level.
    size: ?[3]u32 = null,
};

pub const Compare = enum { never, less, equal, less_or_equal, greater, not_equal, greater_or_equal, always };

/// For `gpu.sampler`: how a shader reads between texels and past the edges.
pub const Sampler = struct {
    filter: Filter = .linear,
    mipmap: Filter = .linear,
    address: Address = .repeat,
    /// Sharper textures at flat angles. 1 turns it off. Needs linear filters.
    anisotropy: u8 = 1,
    /// For shadow maps: compares with a depth instead of returning the texel.
    compare: ?Compare = null,

    pub const Filter = enum { nearest, linear };
    pub const Address = enum { repeat, mirrored_repeat, clamp_to_edge };
};

/// result = source * source factor (op) destination * destination factor
pub const Blend = struct {
    color: Equation,
    alpha: Equation,

    /// How the source and the destination make one result.
    pub const Equation = struct { source: Factor, destination: Factor, op: Op = .add };
    pub const Op = enum { add, subtract, reverse_subtract, min, max };
    /// `src` is what the shader gives, `dst` what the target holds.
    pub const Factor = enum {
        zero,
        one,
        src_color,
        one_minus_src_color,
        dst_color,
        one_minus_dst_color,
        src_alpha,
        one_minus_src_alpha,
        dst_alpha,
        one_minus_dst_alpha,
    };

    const over: Equation = .{ .source = .one, .destination = .one_minus_src_alpha };
    const add: Equation = .{ .source = .one, .destination = .one };
    /// For colors that were not multiplied by their alpha.
    pub const alpha_blend: Blend = .{ .color = .{
        .source = .src_alpha,
        .destination = .one_minus_src_alpha,
    }, .alpha = over };
    /// For colors already multiplied by their alpha. Filters and composes better than `alpha_blend`.
    pub const premultiplied: Blend = .{ .color = over, .alpha = over };
    /// Adds light: fire, glow.
    pub const additive: Blend = .{ .color = add, .alpha = add };
};

/// One color attachment, as a pipeline writes it.
pub const ColorTarget = struct {
    format: TextureFormat,
    /// Null overwrites.
    blend: ?Blend = null,
};

/// How a pipeline tests and writes depth.
pub const Depth = struct {
    format: TextureFormat = .depth32_float,
    write: bool = true,
    /// For reversed Z, which is far more precise at a distance: nearer is greater, and passes clear to 0.
    compare: Compare = .greater,
    /// Pushes depth away from the camera, for shadow maps.
    bias: f32 = 0,
    slope_bias: f32 = 0,
};

/// What happens to triangles after their vertices exist. It must match the pass the pipeline draws in.
pub const Raster = struct {
    colors: []const ColorTarget = &.{},
    /// Null turns the depth test off.
    depth: ?Depth = null,
    samples: u32 = 1,
    /// Counter-clockwise triangles face the camera.
    cull: enum { none, front, back } = .back,
    /// With `samples`, turns the alpha of the first color into coverage. For leaves and fences.
    alpha_to_coverage: bool = false,
};

/// There is no vertex layout: the vertex shader reads its vertices from a storage buffer, by index.
pub const GraphicsPipeline = struct {
    /// Holds both stages.
    shader: Shader,
    vertex_entry: [:0]const u8 = "vs_main",
    /// Null for a depth-only pass.
    fragment_entry: ?[:0]const u8 = "fs_main",
    topology: Topology = .triangle_list,
    raster: Raster = .{},
    /// Group 0 first, at most `bind_group.max_groups`.
    bind_group_layouts: []const Handle(.bind_group_layout) = &.{},
    label: []const u8 = "",

    /// Strips are for `draw`: the tiers differ in how an index buffer restarts them.
    pub const Topology = enum { point_list, line_list, line_strip, triangle_list, triangle_strip };
};

/// Modern tier only.
pub const MeshPipeline = struct {
    /// Holds all stages. WGSL calls them `@task` and `@mesh`, after `enable wgpu_mesh_shader;`.
    shader: Shader,
    /// Null when nothing is culled in clusters.
    task_entry: ?[:0]const u8 = null,
    mesh_entry: [:0]const u8 = "ms_main",
    /// Null for a depth-only pass.
    fragment_entry: ?[:0]const u8 = "fs_main",
    raster: Raster = .{},
    bind_group_layouts: []const Handle(.bind_group_layout) = &.{},
    label: []const u8 = "",
};

/// For `gpu.createComputePipeline`.
pub const ComputePipeline = struct {
    shader: Shader,
    entry: [:0]const u8 = "main",
    /// The shader's own, for `dispatchItems`.
    workgroup_size: [3]u32 = .{ 1, 1, 1 },
    /// Group 0 first, at most `bind_group.max_groups`.
    bind_group_layouts: []const Handle(.bind_group_layout) = &.{},
    label: []const u8 = "",
};

/// What an attachment holds when the pass starts.
pub fn Load(comptime Value: type) type {
    return union(enum) {
        clear: Value,
        /// Every pixel is drawn over: the old contents may be lost.
        discard,
        keep,
    };
}

/// One texture a pass draws colors into, made with `target`.
pub const ColorAttachment = struct {
    texture: Handle(.texture),
    mip: u32 = 0,
    layer: u32 = 0,
    load: Load([4]f32) = .{ .clear = .{ 0, 0, 0, 1 } },
    /// False for what nothing reads after the pass: mobile GPUs then never write it to memory.
    store: bool = true,
    /// Receives the average of a multisampled attachment at the end of the pass.
    resolve: ?Handle(.texture) = null,
};

/// The texture that holds a pass's depth.
pub const DepthAttachment = struct {
    texture: Handle(.texture),
    mip: u32 = 0,
    layer: u32 = 0,
    load: Load(f32) = .{ .clear = 0 },
    store: bool = false,
};

/// For `encoder.renderPass`. All attachments have the same size and samples.
pub const RenderPass = struct {
    colors: []const ColorAttachment = &.{},
    depth: ?DepthAttachment = null,
    /// Names it in captures and in `gpu.timings`. Must live until then: use string literals.
    label: [:0]const u8 = "",
};

/// How long one labeled pass took on the GPU. Those inside it follow, with a higher `depth`.
pub const Timing = struct {
    name: []const u8,
    depth: u32,
    /// Since the start of the frame's first pass.
    start_ns: u64,
    duration_ns: u64,
};
