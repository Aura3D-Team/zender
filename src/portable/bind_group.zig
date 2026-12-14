//! `pub fn BindGroup(comptime Backend: type) type`: how shaders receive resources on the portable tier.
//!
//! Recommended pattern: group by how often things change
//! - Group 0: per frame (camera, lights, time).
//! - Group 1: per material (textures, sampler, parameters).
//! - Group 2: per object. Use one big storage buffer for all objects and index it with the instance index. Then this group
//!   never changes between draws.
//!
//! Design
//! - Create layouts explicitly, and share them between pipelines. Layouts that WebGPU derives ("auto") cannot be shared.
//! - Cache bind groups by their content. Creating them every draw is the classic WebGPU performance mistake.
//!
//! Optional, native only: `Immediates` (small push constants) and texture binding arrays. They bring wgpu-native closer to
//! the modern tier, and they do not exist in browsers. Use them only behind a capability.
//!
//! In Aura3D (C++ 0.13)
//! - `engine/src/Renderer/WebGPU/WgpuAura/WgpuBindings/`. 0.13 found two cheap wins worth keeping: reuse the last
//!   material's bind group when consecutive draws share it, and store a 2D batch's transform once per frame while it
//!   does not change, instead of once per draw.
//!
//! Tools
//! - std: `std.hash.Wyhash` + `std.AutoHashMapUnmanaged(u64, BindGroup)` as the cache.
//!
//! Links
//! - WebGPU resource binding: https://www.w3.org/TR/webgpu/#resource-binding
//! - Best practices: https://toji.dev/webgpu-best-practices/bind-groups.html
//! - wgpu-native extras: https://github.com/gfx-rs/wgpu-native/blob/trunk/ffi/wgpu.h
