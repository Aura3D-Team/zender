//! Plain descriptions of things to create: small structs with defaults and no behavior.
//!
//! Contents
//! - `BufferDesc`: size, memory kind (`gpu`, `upload`, `readback`), debug name.
//! - `TextureDesc`: extent, format, mip count, sample count, usage, debug name.
//! - `SamplerDesc`: filters, address modes, compare function, anisotropy.
//! - `GraphicsPipelineDesc`: shaders, color formats, depth format, depth test, cull mode, blend, topology.
//! - `RenderPassDesc`: attachments with load and store operations and clear values.
//!
//! Design
//! - Give every field a default that works, so a call site names only what matters:
//!   `.{ .size = 4096, .memory = .upload }`.
//! - No backend types here, and no pointers to backend objects. Attachments refer to textures by handle.
//! - Use enums instead of bools when a third option is possible.
//! - Every description has a `label`. It reaches RenderDoc through the backend and makes captures readable.
//!
//! Links
//! - Struct defaults: https://ziglang.org/documentation/0.17.0/#Default-Field-Values
//! - WebGPU descriptors, a good reference for names: https://www.w3.org/TR/webgpu/#resource-binding
