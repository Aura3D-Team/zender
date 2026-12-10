//! `pub fn Buffer(comptime Backend: type) type`: GPU memory. Works on both tiers.
//!
//! Shared by both tiers
//! - `size`, `label`, and `write(offset, bytes)`, which goes through the upload ring when the memory is not mapped.
//!
//! Modern tier only
//! - `pointer(comptime T: type) Ptr(T)`: the GPU address, typed. See `modern/pointer.zig`.
//! - `mapped() []T`: a direct CPU view of upload memory.
//!
//! Portable tier
//! - The buffer is used through a bind group entry: buffer + offset + size. Offsets must respect
//!   `minStorageBufferOffsetAlignment`, usually 256.
//!
//! Watch out
//! - Share data with shaders through `extern struct`. A normal Zig struct has no fixed field order.
//! - WGSL and scalar SPIR-V disagree about `vec3`: WGSL aligns it to 16 bytes. Use `[4]f32`, or pack by hand, and both
//!   tiers read the same bytes.
//!
//! Tools
//! - std: `std.mem.sliceAsBytes` for uploads, `@offsetOf` in comptime tests of shared structs.
//!
//! Links
//! - WGSL alignment and size: https://www.w3.org/TR/WGSL/#alignment-and-size
//! - WebGPU buffers: https://www.w3.org/TR/webgpu/#buffers
//! - `extern struct`: https://ziglang.org/documentation/0.17.0/#extern-struct
