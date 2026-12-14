//! `pub fn Ptr(comptime T: type) type`: a typed GPU address. The basis of the modern tier.
//!
//! Design
//! - An `extern struct` with one `u64`, so it can be a field of any struct that shaders read.
//! - Functions: `offset(n)`, `field("name")` with `@offsetOf`, `cast(U)`, `isNull()`.
//! - It has no `load` or `store`. The CPU cannot follow a GPU address, and the type should make that obvious.
//!
//! Root pointer pattern
//! 1. The technique defines `const Root = extern struct { camera: Ptr(Camera), instances: Ptr(Instance), ... };`
//! 2. Each frame: take space from `memory/upload.zig`, fill in a `Root`, and get its `Ptr(Root)`.
//! 3. `pass.draw(root, ...)`. The shader has the same struct with real pointers.
//!
//! Watch out
//! - `T` must be an `extern struct`, an array or a number. Check it with `@typeInfo` and give a clear compile error.
//! - Nothing checks these addresses at runtime. Freeing a buffer still in use loses the device. Free through `frame.zig`.
//!
//! In Aura3D (C++ 0.13)
//! - Nothing in Aura3D: per-draw data reaches shaders through descriptor sets with dynamic offsets. This file is the
//!   biggest design change of the rewrite.
//!
//! Tools
//! - std: `std.meta.FieldEnum(T)` gives `field(.position)` autocomplete and a compile error on typos.
//!
//! Links
//! - Buffer device address: https://docs.vulkan.org/guide/latest/buffer_device_address.html
//! - Pointers in Slang: https://docs.shader-slang.org/en/latest/external/slang/docs/user-guide/03-convenience-features.html
//! - The design this copies: https://www.sebastianaaltonen.com/blog/no-graphics-api
