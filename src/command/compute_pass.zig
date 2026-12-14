//! `pub fn ComputePass(comptime Backend: type) type`: runs compute shaders.
//!
//! Functions: `setPipeline`, `dispatch(root, groups)` on the modern tier, `setBindGroup` + `dispatch(groups)` on the
//! portable one, `dispatchIndirect`, `end`.
//!
//! Watch out
//! - Modern: two dispatches run at the same time unless there is a barrier between them. When the second reads what
//!   the first wrote, call `barrier` in between.
//! - Portable: WebGPU inserts that barrier itself between dispatches.
//! - Count workgroups, not threads. Offer a helper that takes the item count and rounds up.
//!
//! In Aura3D (C++ 0.13)
//! - `IRenderer::dispatch(kernel, buffers, groups, constants)`: allowed between passes only, with at most
//!   `kComputeConstantBytes` of constants.
//!
//! Tools
//! - std: `std.math.divCeil` for the helper that rounds up.
//!
//! Links
//! - WebGPU compute passes: https://www.w3.org/TR/webgpu/#compute-passes
//! - Vulkan dispatch: https://docs.vulkan.org/spec/latest/chapters/dispatch.html
