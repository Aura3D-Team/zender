//! One interface to draw and compute with, whatever runs it: `Gpu(Backend)`.

const std = @import("std");
const format = @import("format.zig");
const handle = @import("handle.zig");

/// Of this package, as its `build.zig.zon` says.
pub const version = @import("build_options").zender_version;

pub const Gpu = @import("gpu.zig").Gpu;
pub const backend = @import("backend.zig");
pub const Capabilities = @import("Capabilities.zig");

pub const desc = @import("desc.zig");
pub const surface = @import("surface.zig");
pub const command = @import("command.zig");
pub const bind_group = @import("bind_group.zig");
pub const Shader = @import("shader.zig").Shader;
pub const TextureFormat = format.TextureFormat;
pub const Handle = handle.Handle;

pub const modern = @import("modern.zig");

test {
    std.testing.refAllDecls(@This());
    // Private files are not reached through the declarations above.
    _ = handle;
    std.testing.refAllDecls(Gpu(backend.Null));
    // Not their `Gpu`: it has what they lack, as compile errors.
    inline for (backend.available) |Backend| {
        inline for (
            .{ Backend, Backend.Encoder, Backend.RenderPass, Backend.ComputePass },
        ) |T| std.testing.refAllDecls(T);
    }
}
