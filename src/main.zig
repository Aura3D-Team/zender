//! Scratch executable (`zig build run`): try the API here while it grows. Headless, no window.
//!
//! Good contents, in order
//! 1. Create `zender.Gpu(zender.backend.Null)` and record one fake frame. This needs no GPU.
//! 2. Switch the backend with a build option and run one real compute dispatch.
//! 3. Print the capabilities of the backend and of the adapter next to each other.
//!
//! Tools
//! - std: `std.process.Init` gives `main` an allocator, an arena and an `io`.
