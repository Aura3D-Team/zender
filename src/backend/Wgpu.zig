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
//! Tools
//! - wgpu-native (MIT or Apache-2.0): official static libraries for each target.
//! - translate-c for `wgpu.h`. See build.zig.
//!
//! Links
//! - C API documentation: https://webgpu-native.github.io/webgpu-headers/
//! - webgpu.h: https://github.com/webgpu-native/webgpu-headers
//! - wgpu-native examples in C: https://github.com/gfx-rs/wgpu-native/tree/trunk/examples
//! - WebGPU specification: https://www.w3.org/TR/webgpu/
