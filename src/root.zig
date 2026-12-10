//! The public face of zender. Consumers write `const zender = @import("zender");` and see only what is listed here.
//!
//! What belongs here
//! - `Gpu`, from `gpu.zig`: the main entry point. `const Gpu = zender.Gpu(zender.backend.Zvkpu);`
//! - `backend`, `Capabilities`, and the plain data types from `desc.zig` and `format.zig`.
//! - The namespaces `modern` and `portable`, so a reader sees which tier a piece of code belongs to.
//! - A `test` block with `std.testing.refAllDecls(@This());`.
//!
//! What does not belong here: logic, and any type from `vk` or `webgpu.h`. Those are reached through `gpu.native()`.
//!
//! Links
//! - Map of the project: docs/LAYOUT.md
//! - Zig language reference: https://ziglang.org/documentation/0.17.0/
