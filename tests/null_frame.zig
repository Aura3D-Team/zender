//! Test without a GPU: a whole frame against the `Null` backend.
//!
//! Steps
//! 1. Create `Gpu(Null)`, a buffer, a texture and a pipeline.
//! 2. Record one compute pass, one barrier and one render pass.
//! 3. Compare the recorded command list with the expected one.
//! 4. Use a destroyed handle and expect the error.
//!
//! Runs in `zig build test`, on every machine.
//!
//! In Aura3D (C++ 0.13)
//! - `tests/test_gpu_renderer.cpp`: a scripted backend under a real `GpuRenderer`, no GPU. It covers resize between
//!   frames only, window changes never throwing, materials lining up with backend slots, and features the indirect path
//!   needs.
//!
//! Tools
//! - std: `std.testing.allocator`, `std.testing.expectEqualDeep`, `std.testing.expectError`.
