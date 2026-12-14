# zender code organization

This doc sets the direction for how code inside zender is organized. It is a map, not an implementation. Names follow [PROJECT_STANDARDS.md](../PROJECT_STANDARDS.md): `PascalCase.zig` is a type, `snake_case.zig` is a namespace.

Every file in the tree below already exists. It holds only comments: what belongs in it, the current way to do it, common mistakes, useful libraries and official links. Read a file's notes, then write the code under them.

## Where zender sits

```
examples -> Aura3D framework -> zender -> zvkpu        (Vulkan, modern tier)
                                       -> wgpu-native  (Metal, D3D12, Vulkan; portable tier)
```

zender knows nothing about the framework, zui or zound. Cameras, materials, meshes, lights and glTF belong to the framework.

## The two tiers

| | Modern | Portable |
|---|---|---|
| Backend | `backend.Zvkpu` | `backend.Wgpu` |
| Targets | Linux, Windows, Android | Linux, Windows, macOS |
| Buffers reach shaders as | GPU pointers | bind group entries |
| Textures | one heap, `u32` index | bind group entries |
| Per-draw data | one root pointer | bind groups |
| Barriers | explicit and coarse | done by WebGPU |
| Indirect count, mesh shaders, ray queries | yes (the last two depend on the GPU) | no |

The tiers share the frame loop, encoders, passes, pipelines, textures and uploads. They differ in how a shader gets its data. zender does not hide that difference, because hiding it would mean using neither tier well.

A wrong call is a compile error: `createMeshPipeline` on `Gpu(Wgpu)` names the missing feature and stops the build.

## Choosing the backend

```
zender.Gpu(zender.backend.Zvkpu)     // fixed at compile time: the normal case
```

An app that wants to choose at startup compiles both and switches once, at the top, with `inline else`. Each branch runs the whole app with its own type. This replaces the old `RendererFactory` and its virtual calls.

A new GPU layer is one new file in `backend/` that passes `contract.zig`. Nothing else changes.

## Tree

```
build.zig               # comments: module, backend options, lazy dependencies
src/
  root.zig              # public face: re-exports
  main.zig              # scratch exe, headless

  gpu.zig               # Gpu(Backend): the main type
  Capabilities.zig      # comptime tier and feature bools, require()
  contract.zig          # comptime check: does this type qualify as a backend?
  format.zig            # texture formats and their facts
  desc.zig              # plain descriptions: buffer, texture, pipeline, pass
  handle.zig            # Handle(Tag), Pool(T, Tag)

  backend.zig           # re-exports backend/
  backend/
    Zvkpu.zig           # Vulkan. The only file that imports zvkpu
    Wgpu.zig            # WebGPU. The only file that imports webgpu.h
    Null.zig            # records commands, needs no GPU: for tests

  memory.zig            # re-exports memory/
  memory/
    buffer.zig          # Buffer(Backend)
    texture.zig         # Texture(Backend)
    upload.zig          # per-frame ring for constants and staging data

  command.zig           # re-exports command/
  command/
    encoder.zig         # Encoder(Backend): one frame's work
    render_pass.zig
    compute_pass.zig
    indirect.zig        # argument structs the GPU writes

  pipeline.zig          # re-exports pipeline/
  pipeline/
    shader.zig          # SPIR-V and WGSL from one Slang file
    graphics.zig
    compute.zig
    mesh.zig            # modern only

  modern.zig            # re-exports modern/
  modern/
    pointer.zig         # Ptr(T): a typed GPU address
    texture_heap.zig    # TextureIndex
    barrier.zig         # stage to stage
    ray_query.zig       # acceleration structures

  portable.zig          # re-exports portable/
  portable/
    bind_group.zig

  surface.zig           # native window handle -> images to present
  frame.zig             # frames in flight, deferred destruction
  profiler.zig          # GPU time per pass

tests/
  null_frame.zig        # no GPU
  headless_compute.zig  # needs a GPU: the same job on both tiers
```

Most names are `snake_case` because these files contain functions that return types (`pub fn Buffer(comptime Backend: type) type`), like `array_list.zig` in the standard library. The files with top-level fields are `Capabilities.zig` and the three backends.

## Layering inside zender

Imports only point downward.

```
gpu
 ├─ frame ── surface ── profiler
 ├─ command (encoder -> render_pass, compute_pass -> indirect)
 ├─ pipeline (graphics, compute, mesh -> shader)
 ├─ modern (texture_heap, barrier, ray_query -> pointer)      portable (bind_group)
 ├─ memory (upload -> buffer, texture)
 └─ contract -> Capabilities, desc, format, handle

backend/*  import only Capabilities, desc, format and handle
```

A backend never imports `gpu.zig`. `gpu.zig` never imports a backend: it receives one.

## Design rules specific to zender

1. **Comptime dispatch.** No vtables between `Gpu` and its backend.
2. **Two kinds of "supported".** `Capabilities` says what a backend implements, at compile time. Whether this user's GPU has the feature is asked at runtime.
3. **Nothing is hidden.** `gpu.native()` returns the backend. Keep it honest: no private state that breaks when the caller uses it.
4. **Thin.** When code would help any Vulkan user, it goes to zvkpu. When it knows what a mesh or a material is, it goes to the framework.
5. **No windows.** `surface.zig` receives native handles.
6. **Coarse barriers, written by the caller.** zender does not track resources. A frame graph in the framework may place the barriers later.
7. **Lazy backends.** A build without `-Dwgpu=true` never downloads wgpu-native.
8. **Explicit allocators and scoped logs**, as in zvkpu: `std.log.scoped(.zender_frame)`.

## Setup: what to write first

`build.zig` holds only comments. There is no `build.zig.zon` yet, because its fingerprint must be generated:

```sh
zig init --minimal     # writes build.zig.zon, keeps the existing build.zig
```

Then write `build.zig` from its notes, with `build.zig` in zvkpu as the model.

## Suggested order

1. `Capabilities`, `desc`, `format`, `handle`: plain data, with unit tests.
2. `contract`, `backend/Null`, `gpu`: a fake frame passes `tests/null_frame.zig`.
3. `backend/Zvkpu` with `memory/buffer`, `modern/pointer`, `pipeline/compute`: `tests/headless_compute.zig` passes. Needs zvkpu's M0 to work.
4. `frame`, `surface`, `pipeline/graphics`, `command/render_pass`: the first triangle, as an example in Aura3D.
5. `memory/texture`, `modern/texture_heap`, `memory/upload`: textured meshes.
6. `backend/Wgpu` and `portable/bind_group`: the same triangle on the portable tier. Do this before the modern API settles, because a second backend shows which parts of the contract are wrong.
7. `command/indirect`, `modern/barrier`, then `pipeline/mesh` and `modern/ray_query`.

## Libraries and tools

Checked in December 2026. "Zig" is the version the package itself declares. None of them was built here, so test one before you depend on it.

| Library | License | Zig | Use it for |
|---|---|---|---|
| zvkpu | Apache-2.0 | 0.17.1 | the modern backend |
| [wgpu-native](https://github.com/gfx-rs/wgpu-native) v29 | MIT or Apache-2.0 | C API | the portable backend |
| [translate-c](https://codeberg.org/ziglang/translate-c), branch `zig-0.17.x` | MIT | 0.17.0 | `webgpu.h` to Zig. `@cImport` is gone in 0.17 |
| [zslang](https://github.com/zig-gamedev/zslang) | see repository | 0.17.0 | Slang compiler with bindings; work in progress. `slangc` as a build step also works |

For the framework and the examples, not for zender: [zglfw](https://github.com/zig-gamedev/zglfw) or [SDL](https://github.com/castholm/SDL) (windows), [zmath](https://github.com/zig-gamedev/zmath) (math), [zmesh](https://github.com/zig-gamedev/zmesh) (meshlets, glTF), [zigimg](https://github.com/zigimg/zigimg) (images), [ztracy](https://github.com/zig-gamedev/ztracy) (profiling). All are MIT or similar and declare 0.17.0.

To read, not to depend on: [NoGraphicsAPI](https://github.com/sebbbi/NoGraphicsAPI) and its [Zig port](https://github.com/traeak/zig-nographicsapi), the closest designs to the modern tier; [zgpu](https://github.com/zig-gamedev/zgpu) for the portable one.

Not recommended: `wgpu_native_zig` still declares Zig 0.14.

## Where the C++ code goes

Paths are relative to `engine/include/aura/` in the C++ Aura3D repository, as of 0.13. Each file in `src/` has an "In Aura3D (C++ 0.13)" note with the details and the bugs found there. Delete this section when the migration ends.

| C++ (0.13) | Zig |
|---|---|
| `Renderer/Gpu/GpuRenderer.h`: frame loop, state machine, buffers, textures, passes | `gpu.zig`, `frame.zig`, `command/`, `memory/` |
| `Renderer/Gpu/GpuBackend.h` (`IGpuBackend`, about 40 virtuals) | `contract.zig`, checked at compile time |
| `Renderer/Gpu/FrameArena.h` | `memory/upload.zig` |
| `Renderer/Gpu/GpuTypes.h` (`GpuLimits`, `EnginePipelines`, `apiErrors()`) | `Capabilities.zig`, `pipeline/`, `profiler.zig` |
| `Renderer/IRenderer.h`: `drawMesh`, `setLights`, `createMaterial`, `drawQuads`, batching | the Aura3D framework |
| `Renderer/RendererFactory.h`, `RendererChoice` (Vulkan, then WebGPU, then software) | one `switch` in the app |
| `RendererCaps` (`Renderer/RendererTypes.h`), `gpu::GpuLimits` | `Capabilities.zig` |
| `Core/Handle.h`, `Renderer/RenderHandles.h` | `handle.zig` |
| `Renderer/Pipeline.h`, `PipelineState.h` (WGSL sources) | `desc.zig`, `pipeline/graphics.zig` |
| `cmake/Shaders.cmake` (WGSL -> SPIR-V with naga) | `pipeline/shader.zig`: one source, two targets |
| `Renderer/Compute.h` | `pipeline/compute.zig`, `command/indirect.zig` |
| `Renderer/Texture.h` | `format.zig`, `memory/texture.zig` |
| `Core/Profiling/GpuTiming.h`, `FrameProfiler.h` | `profiler.zig` |
| `Renderer/Vulkan/` | zvkpu, and `backend/Zvkpu.zig` |
| `Renderer/WebGPU/` (wgpu-native, `emdawnwebgpu` on the web) | `backend/Wgpu.zig`, `portable/` |
| `Renderer/Software/` | dropped; `backend/Null.zig` takes over its role in tests |
| `tests/test_gpu_renderer.cpp` (`ScriptedBackend`), `tests/StubRenderer.h` | `backend/Null.zig`, `tests/null_frame.zig` |

The biggest change: `IRenderer` mixed two jobs, talking to the GPU and knowing what a mesh or a light is. zender keeps only the first one.

## Lessons from Aura3D 0.13

1. **Make frame states types.** Three bugs in 0.13 were calls made in the wrong state: creating a material before initializing, resizing a render target mid-frame, rebuilding the window mid-frame. An `Encoder` that exists only during a frame makes these compile errors (`gpu.zig`, `command/encoder.zig`).
2. **A failed WebGPU create returns an object.** Wrap every create in error scopes for both OutOfMemory and Validation (`backend/Wgpu.zig`).
3. **Callbacks may run on another thread.** The WebGPU device-lost flag raced until it became atomic (`backend/Wgpu.zig`).
4. **Write into the arena, then draw from it.** `allocateQuads` + `drawQuads` recorded 8000 quads in 0.019 ms against 0.175 ms for the copy-and-expand path (`memory/upload.zig`).
5. **Make failure scriptable in `Null`.** Most bugs were in failure paths (`backend/Null.zig`).
6. **Readback is asynchronous on the web.** Design `readBuffer` that way from the start (`memory/buffer.zig`).
7. **Resources need generations and deferred destruction.** C++ added them only at 1.0 (`handle.zig`, `frame.zig`).
