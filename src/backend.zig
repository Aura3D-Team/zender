//! The backends this build has: WebGPU always, and Vulkan unless `-Dvulkan=false`. To add one, write a file that
//! satisfies contract.zig and list it here: no other file knows them.

const build_options = @import("build_options");

/// Vulkan: the modern tier.
pub const Vulkan = if (build_options.vulkan) @import("backend/Vulkan.zig") else Missing("vulkan");
/// WebGPU: the portable tier.
pub const Wgpu = @import("backend/Wgpu.zig");
/// No GPU at all, for tests.
pub const Null = @import("backend/Null.zig");

/// The GPU backends of this build, best first. An app that runs on any of them tries each until one starts:
///
/// ```zig
/// inline for (zender.backend.available) |Backend| {
///     if (App(Backend).init(allocator, io)) |app| return app.run() else |err| log.warn("{t}", .{err});
/// }
/// ```
pub const available = (if (build_options.vulkan) .{Vulkan} else .{}) ++ .{Wgpu};

fn Missing(comptime name: []const u8) type {
    return struct {
        pub const capabilities = @compileError("this build of zender lacks the backend: pass -D" ++ name ++ "=true");
    };
}
