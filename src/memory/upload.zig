//! `pub fn Upload(comptime Backend: type) type`: moves CPU data to the GPU without stalls.
//!
//! Design
//! - One large mapped buffer, used as a ring. Each frame takes the space after the previous one.
//! - `alloc(size, alignment)` returns a CPU slice and a GPU location. The caller writes directly into the slice, so
//!   there is no extra copy.
//! - A frame's region becomes free when the GPU passes that frame's timeline value.
//! - Use it for two jobs: per-frame constants that the shader reads in place, and staging data copied to GPU memory.
//!
//! When it is full: a one-time upload larger than the ring gets its own temporary buffer. Per-frame data that does not
//! fit is a wrong ring size. Log it and return an error.
//!
//! Watch out
//! - Never read from the slice. This memory is slow to read from the CPU.
//! - On the portable tier, start with `wgpuQueueWriteBuffer`. It is already a managed staging ring.
//!
//! Tools
//! - std: `std.mem.alignForward` for the ring offset. Write the ring itself: it is about 60 lines.
//! - Offsets and wrap-around are easy to get wrong. `std.testing.fuzz` with random sizes finds mistakes fast.
//!
//! Links
//! - WebGPU queue writes: https://www.w3.org/TR/webgpu/#dom-gpuqueue-writebuffer
//! - Memory usage patterns: https://gpuopen-librariesandsdks.github.io/VulkanMemoryAllocator/html/usage_patterns.html
