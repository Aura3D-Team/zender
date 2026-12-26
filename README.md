# zender

One interface to draw and compute with, whatever GPU layer is below. Write an app once against `zender.Gpu(Backend)`; the backend is a comptime parameter, so calls go straight to it and nothing is dispatched at runtime. Shaders are WGSL everywhere: for Vulkan the build translates them.

zender depends on no other package. A backend is any type with the functions of [contract.zig](src/contract.zig): take one that exists, or write your own in your app.

- **Everything a renderer needs:** buffers, textures, bind groups, graphics and compute pipelines, passes, indirect draws, mips, uploads per frame, readback, GPU timing, windows.
- **No barriers, no layouts, no lifetimes to track.** Destroying an object is safe at any time: the GPU finishes with it first.
- **More where the GPU has more:** mesh shaders, ray queries, a table of all textures, GPU-written draw counts. Using one on a backend without it is a compile error that names the feature.
- **Shader reload** while the app runs, in debug builds.
- **Not hidden:** `gpu.native()` is the backend itself.

It knows no meshes, materials, cameras or interfaces: those are [aura3d](https://github.com/Aura3D-Team/aura3d)'s.

| Backend | From | Draws with |
|---|---|---|
| `aura3d.backend.Vulkan` | [aura3d](https://github.com/Aura3D-Team/aura3d), over [zvkpu](https://github.com/Aura3D-Team/zvkpu) | Vulkan 1.3. Has mesh shaders, ray queries, the texture table and indirect counts |
| `aura3d.backend.Wgpu` | the same | WebGPU: Vulkan, D3D12, Metal or OpenGL, and in the browser |
| `zender.backend.Null` | here | nothing: it remembers what it was asked, for tests |

## Example

```zig
const Gpu = zender.Gpu(@import("aura3d").backend.Vulkan);
var gpu: Gpu = try .init(allocator, io, .{});
defer gpu.deinit();

const pipeline = try gpu.createGraphicsPipeline(.{
    .shader = shaders.triangle, // from src/shaders/triangle.wgsl, see below
    .raster = .{ .colors = &.{.{ .format = .rgba8_unorm }} },
});
const target = try gpu.createTexture(.{ .format = .rgba8_unorm, .width = 640, .height = 480, .target = true });

var frame = try gpu.beginFrame();
var pass = try frame.renderPass(.{ .colors = &.{.{ .texture = target }} });
try pass.setPipeline(pipeline);
pass.draw(.{ .vertices = 3 });
pass.end();
try gpu.endFrame();
```

## Use it

```sh
zig fetch --save git+https://github.com/Aura3D-Team/zender
```

```zig
// build.zig
const zender = b.dependency("zender", .{ .target = target, .optimize = optimize }).module("zender");
exe.root_module.addImport("zender", zender);
// One zender.Shader per file: shaders.triangle.
exe.root_module.addImport("shaders", @import("zender").addShaders(b, zender, .{
    .files = &.{"src/shaders/triangle.wgsl"},
}));
```

A line `// #include "common.wgsl"` in a shader is replaced by that file.

## Build

Needs Zig 0.17.1. Shaders for Vulkan need [naga](https://github.com/gfx-rs/wgpu/tree/trunk/naga) 31.0.1: the first build compiles it with `cargo`, or pass your own.

| Command | |
|---|---|
| `zig build test` | the tests. Those that draw are where the backends are: `zig build test-gpu` in aura3d |
| `zig build test-leaks` | the tests again, with each allocation failing in turn: nothing may leak or crash |
| `zig build docs` | API documentation, in `zig-out/docs` |
| `zig build lint` | check the code against the standard. `-- --fix` formats it |
| `-Dtarget=x86_64-windows-gnu`, `aarch64-macos`, `aarch64-linux-android`, `wasm32-wasi` | cross-compiles, tests included |
| `-Dnaga=<path>` | a naga-cli of your own |
| `-Dspirv=false` | leaves out the shaders for Vulkan, and with them naga |

## More

- [docs/LAYOUT.md](docs/LAYOUT.md): how the code is organized, how to write a backend, shaders, design rules
- [CHANGELOG.md](CHANGELOG.md)
- [PROJECT_STANDARDS.md](https://github.com/Aura3D-Team/zlinter/blob/main/PROJECT_STANDARDS.md): conventions of the code, in zlinter

Licensed under [Apache-2.0](LICENSE).
