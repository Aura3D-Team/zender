//! Shaders as the build hands them to the app.

/// One WGSL source, as `addShaders` in build.zig makes it: the text for WebGPU, and for Vulkan the SPIR-V translated
/// from it at build time. It may hold several entry points. A `Shader` does not own its code.
///
/// Structs shared with Zig are `extern struct`s, laid out by WGSL's rules: a `vec3f` starts at a multiple of 16.
/// `override` constants keep the value in the source.
pub const Shader = struct {
    wgsl: []const u8,
    /// Empty in builds without Vulkan.
    spirv: []align(4) const u8 = &.{},
    /// Only in debug builds for the machine that builds.
    source: ?*const Source = null,

    /// What it was made from and with, to make it again while the app runs: see `Gpu.reloadShader`. Paths are absolute,
    /// or relative to where the build ran.
    pub const Source = struct { file: []const u8, tools: Tools };

    /// What translates it, as the build does. Paths, like in `Source`.
    pub const Tools = struct {
        /// `tools/wgsl.zig`, compiled. The comment at its top says how to call it.
        wgsl: []const u8,
        include: []const []const u8,
        /// Null in builds without Vulkan.
        naga: ?[]const u8,
    };
};
