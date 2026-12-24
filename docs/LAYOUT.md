# zender code organization

How code inside zender is organized. Names follow [PROJECT_STANDARDS.md](https://github.com/Aura3D-Team/zlinter/blob/main/PROJECT_STANDARDS.md): `PascalCase.zig` is a type, `snake_case.zig` is a namespace.

## Where zender sits

```
app -> aura3d -> zender
          └─> its backends -> zvkpu (Vulkan, WebGPU)
```

zender depends on no package, zvkpu included: a backend knows both sides, and lives outside.

It knows nothing about the framework, zui or zound either. Cameras, materials, meshes, lights and glTF belong to the framework. Interfaces are drawn over it like everything else: aura3d's `examples/common/Painter.zig` does so for zui.

## One interface, any backend

| | Role |
|---|---|
| `Gpu(Backend)` in `gpu.zig` | what the app calls |
| `contract.zig` | what a backend implements, checked at compile time |
| `backend.Null` | the one that comes with zender, for tests |

Buffers, textures, samplers, bind groups, pipelines, passes, copies, mips, uploads, readback, timings and the window work the same on every backend: Y points up, depth goes from 0 to 1, and counter-clockwise triangles face the viewer.

What only some backends have is in `Capabilities`. Calling it on a backend without it is a compile error that names the feature.

Each backend is of a tier: `modern` has at least the texture table, and `portable` is what WebGPU has. The two over zvkpu, one of each, are in aura3d's `src/backend/`.

An app fixes the backend at compile time, or tries several until one starts. `init` returns `error.NoAdapter` where a backend cannot run.

## Writing a backend

Any type that passes `contract.zig` is one, in any package:

```zig
const MyBackend = @import("MyBackend.zig");
const Gpu = zender.Gpu(MyBackend);
```

1. Start from a copy of `backend/Null.zig`, the shortest one. Its imports become `zender.desc`, `zender.surface`, `zender.bind_group`, `zender.command`, `zender.handle` and so on: all a backend needs is public.
2. The build names what is missing until the contract is met. The top of `contract.zig` says what each part has to do.
3. Shaders arrive as WGSL and as SPIR-V, in `zender.Shader`. A layer that takes neither has to translate one of them.
4. Copy aura3d's `tests/gpu.zig`, and let it draw with yours: it checks what comes out.

## Shaders

WGSL is the only shader language. `addShaders` in `build.zig` turns files into a module with one `zender.Shader` each. It expands `// #include "common.wgsl"`, looked for next to the file and then in the `include` folders, and for Vulkan has naga translate the result to SPIR-V. An app uses it from its own `build.zig`:

```zig
const zender = b.dependency("zender", .{ .target = target, .optimize = optimize }).module("zender");
exe.root_module.addImport("shaders", @import("zender").addShaders(b, zender, .{ .files = &.{"src/shaders/lit.wgsl"} }));
```

- Entry points are `vs_main` and `fs_main`, `main` for compute and `ms_main` for mesh shaders, unless the pipeline names others.
- Data reaches shaders through bind groups. WGSL has no GPU pointers.
- Per-draw data: `gpu.upload(value)` gives an offset for a bind group entry with `.dynamic = true`.
- In debug builds a `Shader` knows its source, and `gpu.reloadShader` makes its pipelines again behind the same handles.
- `override` constants are not available: naga needs their values when it translates.
- The texture table, mesh shaders and ray queries are extensions of naga (`enable wgpu_binding_array;`, `enable wgpu_mesh_shader;`, `enable wgpu_ray_query;`), not standard WGSL.

## Tree

```
build.zig               # modules, backend options, addShaders
tools/
  wgsl.zig              # build tool: includes, then naga
src/
  root.zig              # public face: re-exports

  gpu.zig               # Gpu(Backend): the main type
  Reloader.zig          # remembers how pipelines were made, for Gpu.reloadShader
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

  backend.zig           # re-exports backend/
  backend/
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

tests/
  null_frame.zig        # a whole frame, without a GPU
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

A backend never imports `gpu.zig`. `gpu.zig` never imports a backend: it receives one. Nothing here imports another package.

## Design rules specific to zender

1. **Comptime dispatch.** No vtables between `Gpu` and its backend.
2. **Two kinds of "supported".** `Capabilities` says what a backend implements, at compile time. `gpu.supports` says whether this user's GPU has it.
3. **Nothing is hidden.** `gpu.native()` returns the backend.
4. **Thin.** A backend only translates. Code that would help any user of the layer below goes there. When it knows what a mesh or a material is, it goes to the framework.
5. **No windows.** `surface.zig` receives native handles.
6. **No barriers in the interface.** WebGPU places its own. A Vulkan backend places them from what each pass and copy reads and writes.
7. **No dependencies.** What needs a library belongs in a backend, outside.
8. **Explicit allocators and scoped logs:** `std.log.scoped(.zender_frame)`.

## Tools

| Tool | License | Kind | Use it for |
|---|---|---|---|
| [naga-cli](https://github.com/gfx-rs/wgpu/tree/trunk/naga) 31.0.1 | MIT or Apache-2.0 | build tool | WGSL to SPIR-V |

To read, not to depend on: [NoGraphicsAPI](https://github.com/sebbbi/NoGraphicsAPI) and its [Zig port](https://github.com/traeak/zig-nographicsapi), for a Vulkan layer built on GPU pointers; [zgpu](https://github.com/zig-gamedev/zgpu) for the portable one.

## Lessons

Mistakes that are easy to make again, and where the code guards against each.

1. **Make frame states types.** Calls made in the wrong state, such as resizing a target in the middle of a frame, are a common kind of bug. An `Encoder` that exists only during a frame makes them compile errors (`gpu.zig`, `command/encoder.zig`).
2. **A failed WebGPU create returns an object.** Every create runs in error scopes for both OutOfMemory and Validation, and fails with `error.OutOfMemory` or `error.Rejected` (zvkpu's `wgpu/Device.zig`: `create`, `scoped`). wgpu-native keeps one scope stack per device, so scoped calls take turns through zvkpu's `Serial`, with atomics only.
3. **Callbacks may run on another thread.** Everything a callback writes is atomic: the lost flag, the error-scope answers and each buffer's `Mapping` (zvkpu's `wgpu/Device.zig`).
4. **Write into the arena, then draw from it.** Filling the memory the GPU reads is about nine times faster than filling an array and expanding it later (`upload.zig`, `gpu.alloc`).
5. **Make failure scriptable in `Null`.** Bugs gather in failure paths. `Null.faults` counts the creates, submissions and acquires that succeed before one fails with `OutOfMemory`, `DeviceLost` (for good) or `SurfaceLost` (`backend/Null.zig`).
6. **Readback is asynchronous on the web.** `gpu.startReadBuffer` and `startReadTexture` record a copy in a frame, and `finishRead` hands it over once the GPU is done, never waiting. `readBuffer` and `readTexture` wait, for tools and tests (`gpu.zig`, `tryMap` in each backend).
7. **Resources need generations and deferred destruction.** Without them, a handle that is used late reaches somebody else's object (`handle.zig`, `frame.zig`).
