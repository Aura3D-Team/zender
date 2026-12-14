//! One enum of texture formats, with the facts that code needs about each.
//!
//! Contents
//! - `TextureFormat`: only formats that both tiers have. Start small: `rgba8_unorm`, `rgba8_srgb`, `bgra8_srgb`,
//!   `rgba16_float`, `rg11b10_float`, `r8_unorm`, `depth32_float`, `bc7_srgb`, `bc5_unorm`, `astc_4x4_srgb`.
//! - `blockSize(format)`, `bytesPerBlock(format)`, `isDepth(format)`, `isSrgb(format)`.
//! - The conversion to `vk.Format` or `WGPUTextureFormat` does not live here. Each backend owns its own table.
//!
//! Watch out
//! - Compressed formats work in 4x4 blocks: row size is `(width + 3) / 4 * bytesPerBlock`.
//! - BC formats are for desktop, ASTC for mobile. Ask the adapter before choosing.
//! - Write the conversions as exhaustive switches, without `else`. A new format then fails to compile until every
//!   backend handles it.
//!
//! In Aura3D (C++ 0.13)
//! - `TextureFormat` in `engine/include/aura/Renderer/Texture.h`: RGBA8 (sRGB or not), depth, and `Coverage8` (one
//!   byte, for glyph masks, which cannot be a render target: `createRenderTarget` rejects it).
//!
//! Tools
//! - std: `std.enums.values(TextureFormat)` lets one test loop over all formats and check every backend table.
//!
//! Links
//! - WebGPU formats: https://www.w3.org/TR/webgpu/#texture-formats
//! - Vulkan formats: https://docs.vulkan.org/spec/latest/chapters/formats.html
//! - Khronos Data Format: https://registry.khronos.org/DataFormat/specs/1.4/dataformat.1.4.html
