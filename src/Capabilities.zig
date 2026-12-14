//! What a backend can do, as comptime data. Each backend declares one value of this struct.
//!
//! Fields
//! - `tier`: `.modern` or `.portable`.
//! - One bool per feature: `gpu_pointers`, `texture_heap`, `explicit_barriers`, `indirect_count`, `mesh_shaders`,
//!   `ray_queries`, `async_compute`, `timestamps`.
//! - Shader formats it accepts: `spirv`, `wgsl`.
//!
//! `require(comptime feature, comptime backend_name)`: gives `@compileError` when the feature is missing. Write a good
//! message, for example "backend Wgpu has no mesh_shaders; use a portable path or the Zvkpu backend".
//!
//! Two questions, two answers
//! 1. Does this backend implement the feature? Known at compile time. This file.
//! 2. Does this user's GPU have it? Known only at runtime. Mesh shaders are optional even on the modern tier, so
//!    zvkpu's own `Capabilities` must be asked after `init`.
//! Comptime says "the code path exists", runtime says "take it". Never merge the two into one bool.
//!
//! Starting values (December 2026)
//! - Zvkpu: modern tier, everything true. Mesh shaders and ray queries also need the runtime check.
//! - Wgpu: portable tier. wgpu-native has optional `Immediates`, binding arrays and `RayQuery`, all as native-only
//!   features. Its C header still has mesh shaders commented out, so `mesh_shaders` is false.
//!
//! In Aura3D (C++ 0.13)
//! - `RendererCaps` (`engine/include/aura/Renderer/RendererTypes.h`) says what a renderer does at all; `gpu::GpuLimits`
//!   (`engine/include/aura/Renderer/Gpu/GpuTypes.h`) carries numbers: uniform alignment, texture size, bindless slots,
//!   material slots, `bufferSize` (Vulkan's `maxBufferSize`). `createBuffer` refuses a size above `bufferSize` before
//!   asking the device. Keep limits as runtime data next to the comptime bools.
//!
//! Tools
//! - std: `std.meta.FieldEnum(Capabilities)` builds the enum of features from the struct's fields, so `require(.mesh_shaders)`
//!   cannot name something that does not exist.
//!
//! Links
//! - `@compileError`: https://ziglang.org/documentation/0.17.0/#compileError
//! - wgpu-native features: https://github.com/gfx-rs/wgpu-native/blob/trunk/ffi/wgpu.h
//! - WebGPU optional features: https://www.w3.org/TR/webgpu/#feature-index
