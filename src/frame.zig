//! `pub fn Frames(comptime Backend: type) type`: the rhythm between CPU and GPU.
//!
//! Design
//! - Two frames in flight: the CPU records frame N while the GPU draws N - 1. Three add latency for little gain.
//! - `begin()`: waits until the GPU finished frame N - 2, resets that frame's command memory and upload region, then runs
//!   the pending deletions.
//! - `end()`: submits and presents.
//! - `deferDestroy(resource)`: stores the resource with the current frame number. This is the only safe way to free
//!   something the GPU may still read.
//!
//! Modern backends compare timeline values. On WebGPU the library keeps resources alive itself, so deferred deletion does
//! nothing there. Same API, less work.
//!
//! Watch out
//! - Count frames with a `u64` that never wraps.
//! - `deinit` must first wait for the GPU, then run all pending deletions, in that order.
//!
//! In Aura3D (C++ 0.13)
//! - `renderer.frames_in_flight` (default 2, Vulkan only) sets how far the CPU runs ahead; Vulkan waits on its timeline
//!   value, and WebGPU leaves pacing to the library. Deferred deletion did not exist before 1.0 because nothing could
//!   be destroyed; 1.0 adds it on the timeline, as described above.
//!
//! Tools
//! - std: `std.Deque` of `{ frame, resource }` for deferred destruction. The oldest is always at the front.
//!
//! Links
//! - Frames in flight: https://docs.vulkan.org/tutorial/latest/03_Drawing_a_triangle/03_Drawing/03_Frames_in_flight.html
//! - Timeline semaphores: https://docs.vulkan.org/refpages/latest/refpages/source/VK_KHR_timeline_semaphore.html
