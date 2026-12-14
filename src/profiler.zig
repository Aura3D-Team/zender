//! `pub fn Profiler(comptime Backend: type) type`: how long each named pass takes on the GPU.
//!
//! Design
//! - `scope(encoder, "shadows")` with a matching `end()`. Results arrive a few frames later as a plain list: name, depth,
//!   nanoseconds.
//! - With `timestamps = false`, all functions are empty at compile time. Callers need no `if`.
//! - Zvkpu: forwards to `zvkpu.Profiler`. Wgpu: the standard `timestamp-query` feature, per pass.
//!
//! Watch out
//! - Browsers and some native drivers round WebGPU timestamps on purpose, for security. Read them as averages.
//! - Show a moving average or a percentile. Single-frame numbers jump around.
//!
//! In Aura3D (C++ 0.13)
//! - `GpuTimingStats` (`Core/Profiling/GpuTiming.h`) and `FrameProfiler` (CPU phases: wait, acquire, record, submit,
//!   present), both behind `AURA_PROFILE_FRAME` so they cost nothing otherwise.
//!
//! Tools
//! - ztracy (MIT, Zig 0.17) for CPU zones, in the app framework. https://github.com/zig-gamedev/ztracy
//!
//! Links
//! - WebGPU timestamp queries: https://www.w3.org/TR/webgpu/#timestamp-query
//! - Vulkan queries: https://docs.vulkan.org/spec/latest/chapters/queries.html
