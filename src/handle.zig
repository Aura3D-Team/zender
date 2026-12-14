//! Small typed ids for GPU objects, and the pool that stores the objects behind them.
//!
//! `Handle(Tag)`
//! - A packed struct with `index` and `generation`, 32 bits in total. The `Tag` makes a texture handle and a buffer
//!   handle different types, so mixing them up is a compile error.
//! - `.none` is a valid value, for optional fields.
//!
//! `Pool(T, Tag)`
//! - A list of slots and a list of free ones. `add` returns a handle, `get` returns `?*T`, `remove` raises the slot's
//!   generation.
//! - An old handle then stops matching instead of pointing at whatever took its place.
//!
//! When to use a handle: for things with many copies and a long life (textures, meshes, pipelines). Not for a per-draw
//! address. On the modern tier that is a plain GPU pointer.
//!
//! Watch out
//! - Removing from the pool does not mean the GPU is done. Destroy the real object when the timeline passes the frame
//!   that used it last. See `frame.zig`.
//! - A pointer returned by `get` dies when the pool grows. Use it at once and do not store it.
//!
//! In Aura3D (C++ 0.13)
//! - `engine/include/aura/Core/Handle.h`: `Handle<Tag>`, a typed `u32`. Before 1.0 it was a bare 1-based index, with no
//!   way to destroy a resource. 1.0 adds generations and `destroy*()`, which is exactly this design: copy it, do not
//!   repeat the detour.
//! - The backends use the index directly as the bindless slot and the material slot. Keep the index part of a handle
//!   usable that way; it saves a lookup table.
//!
//! Tools
//! - std: `std.ArrayList` for the slots. `std.MultiArrayList` when you only ever loop over one field.
//!
//! Links
//! - Why handles: https://floooh.github.io/2018/06/17/handles-vs-pointers.html
//! - `packed struct`: https://ziglang.org/documentation/0.17.0/#packed-struct
