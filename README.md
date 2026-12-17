# zender

The layer between an app and a GPU API: what `IRenderer` was in the C++ Aura3D, without the engine parts. An app is written once against `zender.Gpu(Backend)` and runs on Vulkan and on WebGPU, both through zvkpu. The backend is a comptime parameter, so calls go straight to it. `gpu.native()` returns the backend itself.

Shaders are WGSL, for every backend. The build translates them to SPIR-V for Vulkan.

```zig
const Gpu = zender.Gpu(Backend);
var gpu: Gpu = try .init(allocator, io, .{});
defer gpu.deinit();

const pipeline = try gpu.createGraphicsPipeline(.{
    .shader = shaders.triangle, // src/shaders/triangle.wgsl, see `addShaders` in build.zig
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

## Build

Needs Zig 0.17.1 and zvkpu next to this repository. Shaders for Vulkan need [naga](https://github.com/gfx-rs/wgpu/tree/trunk/naga): the first build compiles it with `cargo`, or pass your own with `-Dnaga=<path>` (naga-cli 31.0.1).

| Command | |
|---|---|
| `zig build run` | draws a triangle in the terminal, on every backend of the build |
| `zig build test` | tests that need no GPU |
| `zig build test-gpu` | the same compute job on every backend |
| `-Dvulkan=false` | leaves out the Vulkan backend |

With [zui](../zui) next to this repository too, the module `zui_zender` draws its interfaces: `@import("zui_zender").Painter(Gpu)`. Take zui from zender's dependency, with the same `target` and `optimize`.

- [docs/LAYOUT.md](docs/LAYOUT.md): code organization, the backends, and shaders
- [PROJECT_STANDARDS.md](PROJECT_STANDARDS.md): naming, layout and the other conventions
