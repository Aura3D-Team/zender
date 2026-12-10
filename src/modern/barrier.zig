//! Coarse barriers: "these stages must finish before those stages start". Modern tier only.
//!
//! Design
//! - `Stage`: a packed struct of bools: `compute`, `vertex`, `fragment`, `color_output`, `depth_output`, `transfer`,
//!   `indirect`, `acceleration_build`.
//! - `encoder.barrier(.{ .compute = true }, .{ .indirect = true, .vertex = true })`. No list of resources.
//! - A flag for the special case "the GPU wrote the texture heap".
//! - Textures stay in one general layout, so a barrier never mentions them. zvkpu handles GPUs where that is not true.
//!
//! Where the portable tier stands: WebGPU has no barriers. Code shared by both tiers puts barriers behind
//! `if (Gpu.capabilities.explicit_barriers)`, which is decided at compile time.
//!
//! Later: the frame graph in the Aura3D framework can place these calls. Keep this API simple enough for a machine to call.
//!
//! Links
//! - Vulkan synchronization guide: https://docs.vulkan.org/guide/latest/synchronization.html
//! - Unified image layouts: https://www.khronos.org/blog/so-long-image-layouts-simplifying-vulkan-synchronisation
