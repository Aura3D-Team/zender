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
//! Tools
//! - std: `std.testing.allocator`, `std.testing.expectEqualDeep`, `std.testing.expectError`.
