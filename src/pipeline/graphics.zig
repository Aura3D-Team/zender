//! `pub fn GraphicsPipeline(comptime Backend: type) type`: vertex + fragment shaders and fixed state.
//!
//! Design
//! - Created from `desc.GraphicsPipelineDesc`. Small, immutable, kept in a pool.
//! - Vertex data: prefer vertex pulling on both tiers. The shader reads vertices from a buffer by index, the pipeline has
//!   no vertex layout, and both tiers share the idea.
//! - Defaults: reversed Z, depth test on, back-face culling, no blending.
//!
//! Differences to hide
//! - Clip space: Vulkan has Y down, WebGPU has Y up. Both use Z from 0 to 1. Make zender's convention Y up, and let the
//!   Vulkan side flip its viewport.
//! - Vulkan can change cull mode and depth state while recording. WebGPU bakes them in. Keep them in the description,
//!   because that works for both.
//!
//! Watch out
//! - Create pipelines at load time. On WebGPU use the asynchronous creation functions, so the first frame does not freeze.
//!
//! Links
//! - WebGPU render pipelines: https://www.w3.org/TR/webgpu/#render-pipeline
//! - WebGPU coordinate systems: https://www.w3.org/TR/webgpu/#coordinate-systems
//! - Vulkan pipelines: https://docs.vulkan.org/spec/latest/chapters/pipelines.html
