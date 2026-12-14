//! Argument structs for draws and dispatches whose numbers come from GPU memory.
//!
//! Contents, each an `extern struct` with a comptime size check
//! - `DrawArgs` (16 bytes): vertex count, instance count, first vertex, first instance.
//! - `DrawIndexedArgs` (20 bytes): index count, instance count, first index, base vertex (signed), first instance.
//! - `DispatchArgs` (12 bytes) and `DrawMeshTasksArgs` (12 bytes): x, y, z.
//!
//! Why they matter: GPU-driven rendering. A compute shader culls all objects, writes these structs, and writes how many
//! there are. The CPU records a single call for the whole scene.
//!
//! Vulkan, Metal and D3D12 share these layouts, so one compute shader can feed every backend.
//!
//! Watch out
//! - "Count" versions, where the GPU also decides the number of draws, are not in standard WebGPU. Put them behind
//!   `indirect_count`. The portable fallback draws the maximum and sets the instance count of culled draws to zero.
//! - A non-zero `first_instance` needs the `indirect-first-instance` feature in WebGPU.
//!
//! In Aura3D (C++ 0.13)
//! - `DrawIndexedIndirect` and `drawMeshInstancedIndirect` in `GpuDraw.cpp`. The front end checks the offset is a
//!   multiple of 4 and the arguments fit in the buffer before the backend sees them.
//! - A non-zero `firstInstance` in GPU-written arguments needs the `drawIndirectFirstInstance` feature on Vulkan; 0.13
//!   found it had never been enabled. Either require it or have shaders add the base instance themselves.
//!
//! Tools
//! - std: `comptime { std.debug.assert(@sizeOf(DrawIndexedArgs) == 20); }`.
//!
//! Links
//! - Vulkan indirect structs: https://docs.vulkan.org/refpages/latest/refpages/source/VkDrawIndexedIndirectCommand.html
//! - WebGPU indirect draws: https://www.w3.org/TR/webgpu/#dom-gpurendercommandsmixin-drawindexedindirect
//! - GPU-driven rendering, the classic talk: https://advances.realtimerendering.com/s2015/aaltonenhaar_siggraph2015_combined_final_footer_220dpi.pdf
