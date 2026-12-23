//! Remembers how pipelines were made, so that they can be made again from an edited shader. Only those whose shader has
//! a `source`, which release builds have none of.

const Reloader = @This();

const std = @import("std");
const desc = @import("desc.zig");
const Handle = @import("handle.zig").Handle;

/// Holds the slices of the descriptions, until the end.
arena: std.heap.ArenaAllocator,
records: std.ArrayList(Record) = .empty,

/// One pipeline and its description.
pub const Record = union(enum) {
    graphics: struct { handle: Handle(.graphics_pipeline), what: desc.GraphicsPipeline },
    mesh: struct { handle: Handle(.graphics_pipeline), what: desc.MeshPipeline },
    compute: struct { handle: Handle(.compute_pipeline), what: desc.ComputePipeline },
};

pub fn init(allocator: std.mem.Allocator) Reloader {
    return .{ .arena = .init(allocator) };
}

pub fn deinit(self: *Reloader) void {
    self.arena.deinit();
}

/// The names in `what` are not copied: in debug builds they have to be literals.
pub fn remember(self: *Reloader, comptime kind: std.meta.Tag(Record), handle: anytype, what: anytype) std.mem.Allocator.Error!void {
    if (what.shader.source == null) return;
    const arena = self.arena.allocator();
    var kept = what;
    kept.bind_group_layouts = try arena.dupe(Handle(.bind_group_layout), what.bind_group_layouts);
    if (kind != .compute) kept.raster.colors = try arena.dupe(desc.ColorTarget, what.raster.colors);
    try self.records.append(arena, @unionInit(Record, @tagName(kind), .{ .handle = handle, .what = kept }));
}
