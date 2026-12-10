# zender

The layer between an app and a GPU API. The backend is a comptime parameter, `zender.Gpu(Backend)`, so calls go straight to it and cost nothing extra. Two tiers: **modern** (zvkpu on Vulkan: GPU pointers, one texture heap, one root pointer per draw) and **portable** (wgpu-native: buffers and bind groups). `gpu.native()` returns the backend itself, so nothing it can do is hidden.

> Status: skeleton. Every file exists and explains what to write in it. There is no code yet, so `zig build` fails until `build.zig` is written.

- [docs/LAYOUT.md](docs/LAYOUT.md): code organization, the two tiers, and the order of work
- [PROJECT_STANDARDS.md](PROJECT_STANDARDS.md): naming, layout and the other conventions
