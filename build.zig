//! Build script for zender. Comments only for now: `zig build` fails until you write `pub fn build`.
//!
//! Model to follow: `build.zig` in the zvkpu repository. It already has the module, the scratch executable and the
//! test step.
//!
//! Steps
//! 1. Run `zig init --minimal` here. It writes `build.zig.zon` with a fresh fingerprint and keeps this file.
//! 2. `b.addModule("zender", ...)` with `src/root.zig`.
//! 3. Backend options: `-Dzvkpu` and `-Dwgpu`, both bools.
//! 4. For each enabled backend, fetch it with `b.lazyDependency(...)` and add its module as an import. Pass the
//!    choices to the code with `b.addOptions()`, so `backend.zig` knows which ones exist.
//! 5. Steps: `run`, `test` (no GPU, `Null` backend), `test-gpu` (files in `tests/` that need one).
//!
//! Dependencies to declare in build.zig.zon
//! - zvkpu: a `.path` while both are on your disk, then `.url` + `.hash` + `.lazy = true`.
//! - wgpu-native: the official release zips, one per target, all `.lazy = true`. Only the one being built downloads.
//!
//! Watch out
//! - `lazyDependency` returns null on the first run. Return early: Zig downloads the package and runs `build` again.
//! - `@cImport` no longer exists in Zig 0.17. Translate `webgpu.h` here, in the build script. `b.addTranslateC` still
//!   works and is deprecated in favor of the translate-c package.
//! - wgpu-native is written in Rust. It needs libc and an unwinder: set `link_libc` and `link_libcpp`.
//!
//! Tools
//! - translate-c, branch `zig-0.17.x`. Its `main` branch already needs Zig 0.18.
//!   `zig fetch --save=translate_c git+https://codeberg.org/ziglang/translate-c#zig-0.17.x`
//! - Not recommended: wgpu_native_zig. It still targets Zig 0.14. Translating `wgpu.h` directly is simpler.
//!
//! Links
//! - Build system: https://ziglang.org/learn/build-system/
//! - Zig 0.17 changes: https://ziglang.org/download/0.17.0/release-notes.html
//! - translate-c package: https://codeberg.org/ziglang/translate-c
//! - wgpu-native releases: https://github.com/gfx-rs/wgpu-native/releases
