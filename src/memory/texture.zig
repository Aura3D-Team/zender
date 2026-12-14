//! `pub fn Texture(comptime Backend: type) type`: an image the GPU can sample, write or render to.
//!
//! Contents
//! - The backend's texture, plus format, extent, mip count and usage.
//! - Modern tier: `heap_index`, the `u32` a shader uses to find it. Assigned at creation and released on destroy.
//! - Portable tier: a texture view, to be placed in a bind group.
//!
//! Design
//! - Samplers are separate objects on both tiers. A game needs about ten of them in total: cache them by description.
//! - Mipmaps: generate them in a compute shader, or ship them in the file (KTX2). Neither API makes them for you.
//!
//! Watch out
//! - WebGPU copies from a buffer need `bytesPerRow` to be a multiple of 256. Vulkan only wants texel alignment. Put the
//!   padding in `memory/upload.zig`, so nobody else has to think about it.
//!
//! In Aura3D (C++ 0.13)
//! - `createTexture`, `createDynamicTexture`, `updateTextureRegion`, `readPixels` in `GpuResources.cpp`;
//!   `VkTextureStore` and `WgpuTextureStore` behind them. Render targets are textures too, so a target can be sampled
//!   by a later pass.
//!
//! Tools
//! - std: `std.AutoHashMapUnmanaged(SamplerDesc, Sampler)` as the sampler cache. Float fields cannot be hashed: store them as
//!   integers.
//!
//! Links
//! - WebGPU textures: https://www.w3.org/TR/webgpu/#textures
//! - Copy alignment: https://www.w3.org/TR/webgpu/#gputexelcopybufferlayout
//! - KTX2 container: https://registry.khronos.org/KTX/specs/2.0/ktxspec.v2.html
