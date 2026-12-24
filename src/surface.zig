//! The window, as plain handles. zender opens none: the app has GLFW, SDL or its own code for that.

const builtin = @import("builtin");

const TextureFormat = @import("format.zig").TextureFormat;

/// What a window may show, in order of preference. Every system offers one of them.
pub const formats = [_]TextureFormat{ .bgra8_srgb, .rgba8_srgb, .bgra8_unorm, .rgba8_unorm };

/// What the system calls the window. Android takes its window away in the background: `gpu.closeWindow` then,
/// `gpu.openWindow` later.
pub const NativeWindow = union(enum) {
    wayland: struct { display: *anyopaque, surface: *anyopaque },
    xlib: struct { display: *anyopaque, window: c_ulong },
    xcb: struct { connection: *anyopaque, window: u32 },
    win32: struct { hinstance: *anyopaque, hwnd: *anyopaque },
    /// An `ANativeWindow`.
    android: *anyopaque,
    /// A `CAMetalLayer`.
    metal_layer: *anyopaque,
    /// The CSS selector of a page's canvas, such as `#canvas`. Only on the web.
    canvas: if (builtin.os.tag == .emscripten) []const u8 else noreturn,
};

/// What presenting is for. The backend takes the closest mode the system has.
pub const PresentMode = enum {
    /// Every frame is shown, at the display's pace. Always there.
    vsync,
    /// At the display's pace, with the newest frame. Skips older ones.
    low_latency,
    /// At once, even if it tears. For benchmarks. Without that mode, as many as `low_latency` allows.
    uncapped,
};

/// The window to draw into, and how to show frames in it.
pub const Window = struct {
    native: NativeWindow,
    /// In pixels. 0 while minimized.
    width: u32,
    height: u32,
    present_mode: PresentMode = .vsync,
    /// Blends with what is behind the window. Colors must be multiplied by their alpha.
    transparent: bool = false,
};
