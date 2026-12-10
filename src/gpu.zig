//! `pub fn Gpu(comptime Backend: type) type`: the type every app uses. All of zender hangs from it.
//!
//! The idea: the backend is a comptime parameter, not a vtable. `Gpu(Zvkpu)` and `Gpu(Wgpu)` are two different types,
//! each call goes straight to the backend, and it can be inlined. There is nothing to pay at runtime.
//!
//! What the returned struct offers
//! - `init(allocator, options)` and `deinit()`.
//! - `capabilities`: a comptime constant copied from the backend. See `Capabilities.zig`.
//! - Resources: `createBuffer`, `createTexture`, `createSampler`, and the matching `destroy...`.
//! - Pipelines: `createGraphicsPipeline`, `createComputePipeline`, and `createMeshPipeline` on the modern tier.
//! - Frames: `beginFrame()` -> encoder, `endFrame()`. See `frame.zig`.
//! - `native()`: returns `*Backend`. A technique that needs something zender does not wrap takes it from here, and
//!   zender never pretends that the something does not exist.
//!
//! How to write it
//! - First line inside: `comptime contract.check(Backend);`, so a bad backend fails with a readable message.
//! - Methods of a missing tier: call `Capabilities.require(...)` first. A wrong call becomes a compile error that
//!   names the feature and the backend.
//! - Zig analyses functions only when they are used. So a `Gpu(Wgpu)` with a `createMeshPipeline` method compiles, as
//!   long as nobody calls it.
//!
//! Choosing a backend at runtime
//! - Keep one `switch` at the top of the app, over an enum of the compiled backends. With `inline else` each branch
//!   starts the whole app with its own `Gpu(...)` type. Everything below stays static.
//!
//! Tools
//! - NoGraphicsAPI (MIT, C++) and its Zig 0.17 port are the closest designs to the modern tier. Compare names and signatures
//!   before fixing yours. https://github.com/sebbbi/NoGraphicsAPI https://github.com/traeak/zig-nographicsapi
//! - zgpu (MIT, Zig 0.17): handles and resource pools over WebGPU. Good reading for the portable tier.
//!   https://github.com/zig-gamedev/zgpu
//!
//! Links
//! - Generics in Zig: https://ziglang.org/documentation/0.17.0/#Generic-Data-Structures
//! - Inline switch prongs: https://ziglang.org/documentation/0.17.0/#Inline-Switch-Prongs
//! - The modern API this follows: https://www.sebastianaaltonen.com/blog/no-graphics-api
