# zender code organization

How code inside zender is organized. Names follow [PROJECT_STANDARDS.md](../PROJECT_STANDARDS.md): `PascalCase.zig` is a type, `snake_case.zig` is a namespace.

## Where zender sits

```
examples -> Aura3D framework -> zender -> zvkpu (Vulkan)
                                       -> zvkpu.wgpu (WebGPU: Metal, D3D12, Vulkan)
```

zender knows nothing about the framework, zui or zound. Cameras, materials, meshes, lights and glTF belong to the framework. The one exception sits beside it, not in it: the `zui_zender` module in `zui/`, which draws a zui interface. Only the apps that import it need zui.

## One interface, several backends

| C++ Aura3D | zender | Role |
|---|---|---|
| `IRenderer` | `Gpu(Backend)` in `gpu.zig` | what the app calls |
| `IGpuBackend` | `contract.zig` | what a backend implements, checked at compile time |
| `RendererFactory` | `backend.available` | the backends of this build, best first |

Buffers, textures, samplers, bind groups, pipelines, passes, copies, mips, uploads, readback, timings and the window work the same on every backend: Y points up, depth goes from 0 to 1, and counter-clockwise triangles face the viewer.

What only some backends have is in `Capabilities`. Calling it on a backend without it is a compile error that names the feature.

| | `backend.Vulkan` (modern tier) | `backend.Wgpu` (portable tier) |
|---|---|---|
| Targets | Linux, Windows, Android | Linux, Windows, macOS |
| Texture table: every texture in one bind group | yes | no |
| Indirect count | yes | no |
| Mesh shaders, ray queries | if the GPU has them: `gpu.supports` | no |

An app fixes the backend at compile time, or tries each of `backend.available` until one starts. `init` returns `error.NoAdapter` where a backend cannot run.

```zig
inline for (zender.backend.available) |Backend| {
    if (App(Backend).init(allocator, io)) |app| return app.run() else |err| log.warn("{t}", .{err});
}
```

A new backend is one file in `backend/` that passes `contract.zig`, and its line in `backend.zig`. Nothing else changes.

## Shaders

WGSL is the only shader language. `addShaders` in `build.zig` turns files into a module with one `zender.Shader` each. It expands `// #include "common.wgsl"`, and for Vulkan has naga translate the result to SPIR-V. An app uses it from its own `build.zig`:

```zig
const zender = b.dependency("zender", .{ .target = target, .optimize = optimize }).module("zender");
exe.root_module.addImport("shaders", @import("zender").addShaders(b, zender, &.{"src/shaders/lit.wgsl"}));
```

- Entry points are `vs_main` and `fs_main`, `main` for compute and `ms_main` for mesh shaders, unless the pipeline names others.
- Data reaches shaders through bind groups. WGSL has no GPU pointers.
- Per-draw data: `gpu.upload(value)` gives an offset for a bind group entry with `.dynamic = true`.
- `override` constants are not available: naga needs their values when it translates.
- The texture table, mesh shaders and ray queries are extensions of naga (`enable wgpu_binding_array;`, `enable wgpu_mesh_shader;`, `enable wgpu_ray_query;`), not standard WGSL.

## Tree

```
build.zig               # modules, backend options, addShaders
tools/
  wgsl.zig              # build tool: includes, then naga
src/
  root.zig              # public face: re-exports
  main.zig              # scratch exe: one triangle on every backend

  gpu.zig               # Gpu(Backend): the main type
  Capabilities.zig      # comptime features, require()
  contract.zig          # comptime check: does this type qualify as a backend?
  desc.zig              # plain descriptions: buffer, texture, pipeline, pass
  bind_group.zig        # what shaders can read and write
  format.zig            # texture formats and their facts
  handle.zig            # Handle(tag) and the pools behind them
  shader.zig            # Shader: WGSL and its SPIR-V
  surface.zig           # native window handles
  frame.zig             # frames in flight, deferred destruction
  upload.zig            # per-frame ring for constants and staging data

  backend.zig           # the backends of this build
  backend/
    Vulkan.zig          # over zvkpu
    Wgpu.zig            # over zvkpu.wgpu
    Null.zig            # records commands, needs no GPU: for tests

  command.zig           # re-exports command/
  command/
    encoder.zig
    render_pass.zig
    compute_pass.zig
    indirect.zig        # argument structs the GPU writes

  modern.zig            # re-exports modern/
  modern/
    texture_table.zig   # TextureIndex, SamplerIndex
    ray_query.zig       # acceleration structures

  shaders/

zui/                    # module zui_zender, apart from the zender module
  painter.zig           # Painter(Gpu): draws zui's draw.List in a pass
  painter.wgsl          # rounded, bordered rects, one instance each

tests/
  null_frame.zig        # no GPU
  headless_compute.zig  # needs a GPU: the same job on every backend
```

## Layering inside zender

Imports only point downward.

```
gpu
 ├─ frame -> upload
 ├─ contract
 ├─ command (encoder -> render_pass, compute_pass -> indirect)
 └─ modern (texture_table, ray_query)

Capabilities, desc, bind_group, format, handle, shader and surface are plain data that all of them use.
backend/*  import that data, and the plain structs of command/, modern/ and frame
```

A backend never imports `gpu.zig`. `gpu.zig` never imports a backend: it receives one.

## Design rules specific to zender

1. **Comptime dispatch.** No vtables between `Gpu` and its backend.
2. **Two kinds of "supported".** `Capabilities` says what a backend implements, at compile time. `gpu.supports` says whether this user's GPU has it.
3. **Nothing is hidden.** `gpu.native()` returns the backend.
4. **Thin.** A backend only translates. Code that would help any Vulkan or WebGPU user goes to zvkpu. When it knows what a mesh or a material is, it goes to the framework.
5. **No windows.** `surface.zig` receives native handles.
6. **No barriers in the interface.** WebGPU places its own. `backend/Vulkan.zig` places coarse ones from what each pass and copy reads and writes.
7. **Both backends in every build.** `-Dvulkan=false` leaves Vulkan out, for systems without it, and then no naga is needed.
8. **Explicit allocators and scoped logs**, as in zvkpu: `std.log.scoped(.zender_frame)`.

## Libraries and tools

Checked in December 2026. "Zig" is the version the package itself declares. zender is built with the first three; test any other before you depend on it.

| Library | License | Zig | Use it for |
|---|---|---|---|
| zvkpu | Apache-2.0 | 0.17.1 | both backends |
| [wgpu-native](https://github.com/gfx-rs/wgpu-native) v29 | MIT or Apache-2.0 | C API | WebGPU, through zvkpu |
| [naga-cli](https://github.com/gfx-rs/wgpu/tree/trunk/naga) 31.0.1 | MIT or Apache-2.0 | build tool | WGSL to SPIR-V |

For the framework and the examples, not for zender: [zglfw](https://github.com/zig-gamedev/zglfw) or [SDL](https://github.com/castholm/SDL) (windows), [zmath](https://github.com/zig-gamedev/zmath) (math), [zmesh](https://github.com/zig-gamedev/zmesh) (meshlets, glTF), [zigimg](https://github.com/zigimg/zigimg) (images), [ztracy](https://github.com/zig-gamedev/ztracy) (profiling). All are MIT or similar and declare 0.17.0.

To read, not to depend on: [NoGraphicsAPI](https://github.com/sebbbi/NoGraphicsAPI) and its [Zig port](https://github.com/traeak/zig-nographicsapi), for a Vulkan layer built on GPU pointers; [zgpu](https://github.com/zig-gamedev/zgpu) for the portable one.

Not recommended: `wgpu_native_zig` still declares Zig 0.14.

## Where the C++ code goes

Paths are relative to `engine/include/aura/` in the C++ Aura3D repository, as of 0.13. Delete this section when the migration ends.

| C++ (0.13) | Zig |
|---|---|
| `Renderer/Gpu/GpuRenderer.h`: frame loop, state machine, buffers, textures, passes | `gpu.zig`, `frame.zig`, `command/` |
| `Renderer/Gpu/GpuBackend.h` (`IGpuBackend`, about 40 virtuals) | `contract.zig`, checked at compile time |
| `Renderer/Gpu/FrameArena.h` | `upload.zig`, `gpu.alloc` |
| `Renderer/IRenderer.h`: `drawMesh`, `setLights`, `createMaterial`, `drawQuads`, batching | the Aura3D framework |
| `Renderer/RendererFactory.h`, `RendererChoice` (Vulkan, then WebGPU, then software) | `backend.available` |
| `RendererCaps` (`Renderer/RendererTypes.h`), `gpu::GpuLimits`, `PipelineLimits` | `Capabilities.zig`, checked at compile time |
| `Core/Handle.h`, `Renderer/RenderHandles.h` | `handle.zig` |
| `Renderer/Pipeline.h`, `PipelineState.h` (WGSL sources) | `desc.zig` |
| `cmake/Shaders.cmake` (WGSL -> SPIR-V with naga), `#include` | `addShaders` in `build.zig`, `tools/wgsl.zig` |
| `Renderer/Compute.h` | `command/compute_pass.zig`, `command/indirect.zig` |
| `Renderer/Texture.h` | `format.zig`, `desc.zig` |
| `Core/Profiling/GpuTiming.h` | `gpu.timings()` |
| `Renderer/Vulkan/` | zvkpu, and `backend/Vulkan.zig` |
| `Renderer/WebGPU/` (wgpu-native, `emdawnwebgpu` on the web) | zvkpu's `wgpu.zig`, and `backend/Wgpu.zig` |
| `Renderer/Metal/`, `Renderer/OpenGL/` | dropped; wgpu covers macOS |
| `Renderer/Software/` | dropped; `backend/Null.zig` takes over its role in tests |
| `tests/test_gpu_renderer.cpp` (`ScriptedBackend`), `tests/StubRenderer.h` | `backend/Null.zig`, `tests/null_frame.zig` |

The biggest change: `IRenderer` mixed two jobs, talking to the GPU and knowing what a mesh or a light is. zender keeps only the first one.

## Lessons from Aura3D 0.13

1. **Make frame states types.** Three bugs in 0.13 were calls made in the wrong state: creating a material before initializing, resizing a render target mid-frame, rebuilding the window mid-frame. An `Encoder` that exists only during a frame makes these compile errors (`gpu.zig`, `command/encoder.zig`).
2. **A failed WebGPU create returns an object.** Every create runs in error scopes for both OutOfMemory and Validation, and fails with `error.OutOfMemory` or `error.Rejected` (zvkpu's `wgpu/Device.zig`: `create`, `scoped`). wgpu-native keeps one scope stack per device, so scoped calls take turns through zvkpu's `Serial`, with atomics only.
3. **Callbacks may run on another thread.** The WebGPU device-lost flag raced until it became atomic. Everything a callback writes is atomic: the lost flag, the error-scope answers and each buffer's `Mapping` (zvkpu's `wgpu/Device.zig`).
4. **Write into the arena, then draw from it.** `allocateQuads` + `drawQuads` recorded 8000 quads in 0.019 ms against 0.175 ms for the copy-and-expand path (`upload.zig`, `gpu.alloc`).
5. **Make failure scriptable in `Null`.** Most bugs were in failure paths. `Null.faults` counts the creates, submissions and acquires that succeed before one fails with `OutOfMemory`, `DeviceLost` (for good) or `SurfaceLost` (`backend/Null.zig`).
6. **Readback is asynchronous on the web.** `gpu.startReadBuffer` and `startReadTexture` record a copy in a frame, and `finishRead` hands it over once the GPU is done, never waiting. `readBuffer` and `readTexture` wait, for tools and tests (`gpu.zig`, `tryMap` in each backend).
7. **Resources need generations and deferred destruction.** C++ added them only at 1.0 (`handle.zig`, `frame.zig`).
