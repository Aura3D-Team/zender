//! What a type must have to be a backend. Checked at compile time, with readable errors.
//!
//! Zig has no interface keyword. Without this file, a backend with a missing function fails deep inside zender, with
//! an error about generated code. With it, the error names the missing function.
//!
//! How to write it
//! - `pub fn check(comptime Backend: type) void`, called at the top of `Gpu`.
//! - Required of everyone: `capabilities`, `init`, `deinit`, the resource types, `createBuffer`, `submit`, and so on.
//! - Required per capability: a backend with `mesh_shaders = true` must have `createMeshPipeline`.
//! - Loop over a list of names, test each with `@hasDecl`, and stop with `@compileError` on a missing one.
//!
//! Watch out
//! - Since Zig 0.17 `@hasDecl` only sees public declarations. A backend function without `pub` counts as missing.
//! - Check names first. Checking full signatures with `@typeInfo` gives better errors and is more work. Add it when a
//!   second backend exists.
//!
//! Why it matters: this list is the documentation for anyone who writes a new backend (Metal, D3D12, a console).
//!
//! Tools
//! - std: `std.meta.hasFn` checks that a declaration exists and is a function. `std.fmt.comptimePrint` builds the message.
//!
//! Links
//! - `@hasDecl`: https://ziglang.org/documentation/0.17.0/#hasDecl
//! - `@typeInfo`: https://ziglang.org/documentation/0.17.0/#typeInfo
