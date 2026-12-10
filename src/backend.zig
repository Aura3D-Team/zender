//! Re-exports `backend/`. A backend that was not enabled in build.zig must not be imported at all.
//!
//! How: read the build options module, and when a backend is off, export a struct whose use gives
//! `@compileError("zender was built without the wgpu backend (-Dwgpu=true)")`.
