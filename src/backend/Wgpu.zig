//! Backend for WebGPU through wgpu-native. The portable tier: Metal on macOS, D3D12 or Vulkan elsewhere.
//!
//! Holds: `WGPUInstance`, `WGPUAdapter`, `WGPUDevice`, `WGPUQueue`, and the surface.
//!
//! Build it in this order
//! 1. Instance, then adapter and device. Both requests answer through a callback. Pump `wgpuInstanceProcessEvents`
//!    until it fires.
//! 2. Set the uncaptured error and device lost callbacks at device creation, and send them to `std.log`. WebGPU reports
//!    mistakes there and not through return values.
//! 3. Buffers and `wgpuQueueWriteBuffer`, then shader modules from WGSL, then pipelines.
//! 4. Surface configuration and presentation.
//!
//! What differs from the modern tier
//! - No GPU pointers and no global texture heap. Data arrives through bind groups. See `portable/bind_group.zig`.
//! - No barriers. WebGPU works them out from how each pass uses its resources.
//! - Reading memory back is asynchronous: map, poll, then read.
//!
//! Watch out
//! - Request limits explicitly. The defaults are the smallest guaranteed values, not what the GPU can do.
//! - Names and structs change between wgpu-native versions. Pin one release, and read its changelog before updating.
//! - Strings are `WGPUStringView` (pointer + length), so Zig slices fit without a terminator.
//! - Native-only extras (`Immediates`, binding arrays, ray queries) are in `wgpu.h`, not in `webgpu.h`. Keep them behind
//!   capabilities, or this backend stops being portable.
//!
//! In Aura3D (C++ 0.13)
//! - `engine/src/Renderer/WebGPU/WebGpuBackend.cpp`, `WebGpuDraw.cpp`, `WebGpuResources.cpp` and `WgpuAura/`, on
//!   wgpu-native v29 (`cmake/WgpuNative.cmake`, prebuilt, pinned by SHA-256). In the browser the same code runs on
//!   Emscripten's `emdawnwebgpu` port.
//! - Two bugs fixed in 0.13 to repeat on purpose: a failed create returns an error object, not null, so every create
//!   needs error scopes, both OutOfMemory and Validation (`WgpuDevice::accepted`); and the device-lost callback may run
//!   on another thread, so the flag it sets must be atomic.
//! - wgpu-only extensions used: `wgpuSetLogCallback`, `WGPUInstanceExtras` (the Wayland or X11 display),
//!   `wgpuDevicePoll`. Keep them in one place if you may switch to Dawn later.
//! - Measured: on X11 this backend matched Vulkan (about 2100 fps at 8000 quads); on Wayland it ran 618 fps against
//!   Vulkan's 1854. The gap is in presenting, not drawing. Log the present mode wgpu picks.
//!
//! Tools
//! - wgpu-native (MIT or Apache-2.0): official static libraries for each target.
//! - translate-c for `wgpu.h`. See build.zig.
//!
//! Links
//! - C API documentation: https://webgpu-native.github.io/webgpu-headers/
//! - webgpu.h: https://github.com/webgpu-native/webgpu-headers
//! - wgpu-native examples in C: https://github.com/gfx-rs/wgpu-native/tree/trunk/examples
//! - WebGPU specification: https://www.w3.org/TR/webgpu/
