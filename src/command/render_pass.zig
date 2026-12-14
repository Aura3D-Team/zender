//! `pub fn RenderPass(comptime Backend: type) type`: draws into a set of attachments.
//!
//! Both tiers
//! - `setPipeline`, `setViewport`, `setScissor`, `draw`, `drawIndexed`, `drawIndirect`, `end`.
//!
//! How a draw gets its data
//! - Modern: `draw(root, ...)`. The root is a GPU pointer to a struct the app defined. The shader follows it to
//!   vertices, materials and transforms. Nothing is bound.
//! - Portable: `setBindGroup(index, group)`, then `draw(...)`.
//!
//! Modern only: `drawMeshTasks` and the `...IndirectCount` versions.
//!
//! Watch out
//! - Pick load and store operations on purpose: `clear` or `dont_care` instead of `load`, and `discard` for depth that
//!   nobody reads later. On mobile and Apple GPUs this decides performance.
//! - Sort draws by pipeline. Everything else is cheap on the modern tier.
//!
//! In Aura3D (C++ 0.13)
//! - `beginRenderPass(target)` / `endRenderPass()` in `GpuRenderer.cpp`. An acquired window image that no pass drew
//!   into is still cleared before presenting, because it is shown whatever it holds.
//! - Draw order inside one draw call is defined (instances in order), so `drawMeshes` merges consecutive items with the
//!   same mesh and material into one instanced draw.
//!
//! Links
//! - WebGPU render passes: https://www.w3.org/TR/webgpu/#render-passes
//! - Vulkan dynamic rendering: https://docs.vulkan.org/refpages/latest/refpages/source/VK_KHR_dynamic_rendering.html
