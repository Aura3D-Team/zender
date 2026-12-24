//! The backend that comes with zender. Those that draw are packages of their own, or files of the app: any type that
//! satisfies contract.zig is one. See docs/LAYOUT.md.

/// No GPU at all: remembers what it was asked, for tests.
pub const Null = @import("backend/Null.zig");
