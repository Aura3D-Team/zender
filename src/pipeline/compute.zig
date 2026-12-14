//! `pub fn ComputePipeline(comptime Backend: type) type`: one compute shader, ready to dispatch.
//!
//! Design
//! - Created from a shader source and a list of constants. Vulkan calls these specialization constants, WebGPU calls them
//!   pipeline-overridable constants. One shader can then have several workgroup sizes.
//! - Store the workgroup size, so `dispatchItems(count)` can round up correctly.
//!
//! This is the first pipeline to make work on every backend. It needs no window, no formats and no render pass.
//!
//! In Aura3D (C++ 0.13)
//! - `createCompute(ComputeDesc)` in `GpuResources.cpp`: WGSL, a buffer count, and constants in a small uniform block.
//!   The constants block is allocated from the frame arena per dispatch.
//!
//! Links
//! - WebGPU compute pipelines: https://www.w3.org/TR/webgpu/#compute-pipeline
//! - Overridable constants: https://www.w3.org/TR/WGSL/#override-decls
//! - Vulkan specialization constants: https://docs.vulkan.org/spec/latest/chapters/pipelines.html
