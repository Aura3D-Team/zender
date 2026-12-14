//! GPU test: the same compute job on every enabled backend.
//!
//! Steps
//! 1. `inline for` over the compiled backends.
//! 2. Fill a buffer with `i * 2` from a compute shader, read it back, compare.
//! 3. The modern backend receives the buffer as a root pointer, the portable one as a bind group. Keep both versions next
//!    to each other: this file doubles as the shortest explanation of the two tiers.
//!
//! Skip with `error.SkipZigTest` when no adapter is found. Runs in `zig build test-gpu`.
//!
//! In Aura3D (C++ 0.13)
//! - `tests/test_gpu_backends.cpp` runs the same checks on Vulkan (validation on, with 4 worker threads and with 1) and
//!   WebGPU, and fails if either API reported an error.
//!
//! Tools
//! - Lavapipe, the Mesa CPU driver, runs both backends on machines without a GPU.
