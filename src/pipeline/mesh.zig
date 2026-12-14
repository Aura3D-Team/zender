//! `pub fn MeshPipeline(comptime Backend: type) type`: task + mesh + fragment shaders. Modern tier only.
//!
//! - First line: `Capabilities.require(.mesh_shaders)`.
//! - Then the runtime check: not every modern GPU has mesh shaders. Return `error.MeshShadersUnsupported`, so the app can
//!   take its vertex path.
//! - Same description as the graphics pipeline, without anything about vertices or topology.
//!
//! Each example that uses this should also have a version with normal indirect draws, or state clearly that it needs mesh
//! shaders.
//!
//! In Aura3D (C++ 0.13)
//! - Nothing in Aura3D. New ground.
//!
//! Links
//! - Mesh shading on Vulkan: https://www.khronos.org/blog/mesh-shading-for-vulkan
//! - Extension: https://docs.vulkan.org/refpages/latest/refpages/source/VK_EXT_mesh_shader.html
