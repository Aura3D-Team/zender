//! `pub fn Scene(comptime Backend: type) type`: acceleration structures for ray queries in any shader.
//!
//! Contents
//! - `MeshAccel`: built once per mesh from a vertex pointer and an index pointer.
//! - `SceneAccel`: built every frame from a list of instances (transform + mesh + custom index).
//! - `address()`: what the root struct carries, so shaders can trace.
//!
//! Design
//! - Only ray queries for now. Full ray tracing pipelines stay reachable with `gpu.native()`, because zvkpu has them.
//! - `Capabilities.require(.ray_queries)` first, then the runtime check.
//! - Builds run on the GPU inside an encoder. The barrier after a build is the caller's, like every other barrier.
//!
//! Good first use: hard shadows. One ray per pixel in the fragment shader, and no shadow maps.
//!
//! In Aura3D (C++ 0.13)
//! - Nothing in Aura3D. New ground.
//!
//! Links
//! - Ray queries: https://docs.vulkan.org/guide/latest/extensions/ray_tracing.html
//! - Specification: https://docs.vulkan.org/spec/latest/chapters/accelstructures.html
//! - Khronos sample: https://github.com/KhronosGroup/Vulkan-Samples/tree/main/samples/extensions/ray_queries
