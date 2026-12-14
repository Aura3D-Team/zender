//! `pub fn TextureHeap(comptime Backend: type) type`: all textures in one table, addressed by a `u32`.
//!
//! Design
//! - `add(texture) -> TextureIndex`, `remove(index)`. `TextureIndex` is `enum(u32) { missing = 0, _ }`: type-safe in Zig, a
//!   plain integer in the shader.
//! - Materials store these integers in normal buffers. One draw can use a thousand textures with no binding.
//! - Samplers get a second, small table.
//!
//! The backend decides how the table is built: VK_EXT_descriptor_heap or descriptor indexing. This file never knows.
//!
//! Watch out
//! - Reuse an index only after the GPU finished the frames that used it.
//! - When an index varies inside one draw, the shader must mark it: `NonUniformResourceIndex(i)`. Without the mark it works
//!   on some GPUs and flickers on others.
//!
//! In Aura3D (C++ 0.13)
//! - Aura3D's bindless table (`VkBindlessTable`, Vulkan only) is this, on descriptor indexing. A texture's handle value
//!   is its slot, which saves a mapping table.
//!
//! Tools
//! - std: `std.Deque` for indices waiting for the GPU to finish.
//!
//! Links
//! - Descriptor heaps: https://docs.vulkan.org/guide/latest/descriptor_heap.html
//! - Descriptor indexing: https://docs.vulkan.org/guide/latest/extensions/VK_EXT_descriptor_indexing.html
