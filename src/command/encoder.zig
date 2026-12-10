//! `pub fn Encoder(comptime Backend: type) type`: records the work of one frame.
//!
//! Functions
//! - `renderPass(desc)` and `computePass(label)`: return a pass object. Call `end()` on it with `defer`.
//! - `copyBuffer`, `copyBufferToTexture`, `copyTextureToBuffer`.
//! - `barrier(before, after)`: modern tier only. See `modern/barrier.zig`.
//! - `pushLabel` / `popLabel`: names groups for RenderDoc.
//! - `native()`: the backend's command buffer.
//!
//! Design
//! - Drawing functions exist only on pass objects. Drawing outside a pass is then impossible to write, not a runtime
//!   error.
//! - An encoder belongs to one thread. Parallel recording uses one encoder per thread, submitted together in order.
//!
//! Tools
//! - RenderDoc: the labels from `pushLabel` become its event tree.
//!
//! Links
//! - WebGPU command encoding: https://www.w3.org/TR/webgpu/#command-encoding
//! - Vulkan command buffers: https://docs.vulkan.org/spec/latest/chapters/cmdbuffers.html
