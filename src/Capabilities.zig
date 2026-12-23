//! What a backend can do beyond what all of them do, known at compile time. Whether this user's GPU has an optional
//! feature is a runtime question: `gpu.supports`.

const Capabilities = @This();

const std = @import("std");

/// Shaders reach every texture and sampler through one table, by index: see `modern.texture_table`.
texture_table: bool = false,
/// The GPU also decides how many indirect draws there are.
indirect_count: bool = false,
/// Optional on the GPU: ask `gpu.supports`.
mesh_shaders: bool = false,
/// Optional on the GPU: ask `gpu.supports`.
ray_queries: bool = false,

/// The name of one.
pub const Feature = std.meta.FieldEnum(Capabilities);

/// How much a backend can do, in one word.
pub const Tier = enum {
    /// Has at least the texture table.
    modern,
    /// What WebGPU has, on every system.
    portable,
};

/// What data in a buffer, and each row of texels, must be aligned to. The same everywhere, so data laid out for one
/// backend fits all.
pub const alignment = 256;

/// `modern` or `portable`, for messages and for choosing between two renderers.
pub fn tier(self: Capabilities) Tier {
    return if (self.texture_table) .modern else .portable;
}

/// Stops the build when `Backend` lacks `feature`.
pub fn require(comptime Backend: type, comptime feature: Feature) void {
    if (!@field(Backend.capabilities, @tagName(feature))) @compileError(std.fmt.comptimePrint(
        "{s} has no {t}. Put the call behind `if (Gpu.capabilities.{t})`, or use another backend",
        .{ @typeName(Backend), feature, feature },
    ));
}
