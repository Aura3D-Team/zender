/// One WGSL source, as `addShaders` in build.zig makes it: the text for WebGPU, and for Vulkan the SPIR-V translated
/// from it at build time. It may hold several entry points. A `Shader` does not own its code.
///
/// Structs shared with Zig are `extern struct`s, laid out by WGSL's rules: a `vec3f` starts at a multiple of 16.
/// `override` constants keep the value in the source.
pub const Shader = struct {
    wgsl: []const u8,
    /// Empty in builds without Vulkan.
    spirv: []align(4) const u8 = &.{},
};
