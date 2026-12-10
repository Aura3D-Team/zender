//! A backend that does nothing except check and remember. Lets tests run without a GPU.
//!
//! Design
//! - Declare every capability as true, so all of zender's code compiles and runs against it.
//! - Buffers are plain memory from the allocator, so uploads can be read back and compared.
//! - Commands are appended to a list as a tagged union. A test then asserts "one barrier, then one draw".
//! - Catch misuse: using a destroyed handle, drawing outside a pass, submitting twice. Return an error for each.
//!
//! Write this one first. It forces the backend contract to be clear before Vulkan details get in the way, and later it
//! lets the Aura3D framework test its renderer in CI.
//!
//! Tools
//! - std: `std.ArrayList(Command)` for the recording, `std.testing.expectEqualDeep` to compare it.
//!
//! Links
//! - Tagged unions: https://ziglang.org/documentation/0.17.0/#Tagged-union
//! - The same idea in wgpu: https://docs.rs/wgpu/latest/wgpu/struct.Backends.html
