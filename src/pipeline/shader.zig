//! Shader code in the forms the backends accept, chosen at compile time.
//!
//! Design
//! - `Source`: a struct with optional fields `spirv: ?[]align(4) const u8` and `wgsl: ?[]const u8`, plus entry point and
//!   stage.
//! - A backend picks the form it wants. If it is missing, give a compile error when the source is comptime-known, and a
//!   named runtime error otherwise.
//!
//! Where the code comes from
//! - Write shaders in Slang. `slangc` produces SPIR-V for Vulkan and also WGSL, so one file can serve both tiers.
//! - Techniques with GPU pointers or the texture heap cannot become WGSL. Those examples are modern only, and they say so.
//! - Compile as a build step and load the results with `@embedFile`. Nobody then needs a shader compiler at runtime.
//!
//! Watch out
//! - Debug builds may reload shaders from disk. Keep that in the app framework: zender takes bytes.
//! - zender does not check that a shader's root struct matches the Zig struct. Declare the struct once per technique, next
//!   to its shader, and check its size at comptime.
//!
//! In Aura3D (C++ 0.13)
//! - Aura3D: one WGSL source per shader (`engine/shaders/`), naga to SPIR-V at build time, embedded as headers. Apps
//!   compile their own WGSL the same way with `aura_add_shaders()`.
//!
//! Tools
//! - `slangc` as a build step. zslang (Zig 0.17, work in progress) packages it with bindings for hot reload.
//!   https://github.com/zig-gamedev/zslang
//!
//! Links
//! - Slang targets: https://docs.shader-slang.org/en/latest/external/slang/docs/user-guide/09-targets.html
//! - Slang and WGSL: https://docs.shader-slang.org/en/latest/external/slang/docs/user-guide/a2-03-wgsl-target-specific.html
//! - WGSL: https://www.w3.org/TR/WGSL/
