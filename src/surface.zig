//! Connects a window to the GPU: the native window handle, and the images to present.
//!
//! Contents
//! - `NativeWindow`: a tagged union with plain pointers and ids: `wayland` (display, surface), `xlib`, `xcb`, `win32`
//!   (hinstance, hwnd), `android` (window), `metal_layer`.
//! - `Surface(Backend)`: `init(gpu, window, extent)`, `resize(extent)`, `acquire() -> ?Texture`, `present()`.
//!
//! Design
//! - zender opens no window. The app framework has GLFW or SDL, reads the handles, and fills in the union.
//! - `acquire` returns null when there is nothing to draw into: minimized, or being resized. The caller skips the frame.
//! - Present modes: `fifo` by default, `low_latency` when available. Name the intent and let the backend pick the mode.
//!
//! Watch out
//! - On Wayland, the size comes from the app, never from the surface.
//! - On Android the window disappears when the app goes to the background. Destroy the surface then and keep the device.
//!
//! Tools
//! - zglfw (MIT, Zig 0.17) or the SDL package by castholm. Both are for the app framework and the examples: zender takes only
//!   the native handles they return. https://github.com/zig-gamedev/zglfw https://github.com/castholm/SDL
//!
//! Links
//! - WebGPU surfaces in C: https://webgpu-native.github.io/webgpu-headers/Surfaces.html
//! - Vulkan surfaces: https://docs.vulkan.org/spec/latest/chapters/VK_KHR_surface/wsi.html
//! - GLFW native handles: https://www.glfw.org/docs/latest/group__native.html
