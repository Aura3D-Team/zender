//! The pass that draws: see `Encoder.renderPass`.

const std = @import("std");
const bind_group = @import("../bind_group.zig");
const Capabilities = @import("../Capabilities.zig");
const handles = @import("../handle.zig");
const indirect = @import("indirect.zig");

const Handle = handles.Handle;

pub const IndexFormat = enum { uint16, uint32 };

/// In pixels, from the top left corner.
pub const Viewport = struct { x: f32 = 0, y: f32 = 0, width: f32, height: f32, min_depth: f32 = 0, max_depth: f32 = 1 };
/// Pixels outside are not drawn. From the top left corner, and inside the attachments.
pub const Scissor = struct { x: u32 = 0, y: u32 = 0, width: u32, height: u32 };

/// Draws whose arguments are in a buffer.
pub const IndirectDraws = struct {
    /// Has `indirect.DrawKind.Args`, one after the other, from `offset`.
    arguments: Handle(.buffer),
    offset: u64 = 0,
    /// How many, at most when the GPU counts.
    draws: u32 = 1,
};

/// Draws into a set of attachments. Y points up in clip space, and depth goes from 0 to 1, on every backend. Viewport
/// and scissor start out covering the attachments.
pub fn RenderPass(comptime Backend: type) type {
    return struct {
        const Self = @This();

        native: Backend.RenderPass,
        resources: *const handles.Resources(Backend),
        /// What is set now. The backend is not asked for it again, so draws need no sorting by the app to be cheap.
        pipeline: Handle(.graphics_pipeline) = .none,
        /// `.none` also for a group with offsets.
        groups: [bind_group.max_groups]Handle(.bind_group) = @splat(.none),
        indices: Indices = .{ .buffer = .none, .offset = 0, .format = .uint16 },

        const Indices = struct { buffer: Handle(.buffer), offset: u64, format: IndexFormat };

        /// Ends the pass. Only then may the encoder open another one.
        pub fn end(self: *Self) void {
            self.native.end();
            self.* = undefined;
        }

        /// For the draws that follow. It must match the pass: formats, depth and samples.
        pub fn setPipeline(self: *Self, pipeline: Handle(.graphics_pipeline)) handles.Error!void {
            // `.none` is no pipeline: the error says so.
            if (pipeline == self.pipeline and pipeline != Handle(.graphics_pipeline).none) return;
            self.native.setPipeline(try self.resources.get(pipeline));
            self.pipeline = pipeline;
        }

        /// Stays set when the pipeline changes. `offsets` has one entry per dynamic buffer of the group.
        pub fn setBindGroup(
            self: *Self,
            index: u32,
            group: Handle(.bind_group),
            offsets: []const u32,
        ) handles.Error!void {
            if (offsets.len == 0 and group == self.groups[index] and group != Handle(.bind_group).none) return;
            self.native.setBindGroup(index, try self.resources.get(group), offsets);
            self.groups[index] = if (offsets.len == 0) group else .none;
        }

        /// For `drawIndexed`, from `offset` bytes on.
        pub fn setIndexBuffer(
            self: *Self,
            buffer: Handle(.buffer),
            offset: u64,
            format: IndexFormat,
        ) handles.Error!void {
            const indices: Indices = .{ .buffer = buffer, .offset = offset, .format = format };
            if (std.meta.eql(indices, self.indices) and buffer != Handle(.buffer).none) return;
            self.native.setIndexBuffer(try self.resources.get(buffer), offset, format);
            self.indices = indices;
        }

        /// Where clip space lands, instead of on all of the attachments.
        pub fn setViewport(self: *Self, viewport: Viewport) void {
            self.native.setViewport(viewport);
        }

        /// For the draws that follow.
        pub fn setScissor(self: *Self, scissor: Scissor) void {
            self.native.setScissor(scissor);
        }

        /// Without an index buffer: the vertex shader counts from `first_vertex`.
        pub fn draw(self: *Self, args: indirect.DrawArgs) void {
            self.native.draw(args);
        }

        /// With the index buffer that is set.
        pub fn drawIndexed(self: *Self, args: indirect.DrawIndexedArgs) void {
            self.native.drawIndexed(args);
        }

        /// Workgroups of the task shader, or of the mesh shader when there is none.
        pub fn drawMeshTasks(self: *Self, groups: indirect.DispatchArgs) void {
            comptime Capabilities.require(Backend, .mesh_shaders);
            self.native.drawMeshTasks(groups);
        }

        /// The arguments come from a buffer, which the GPU may have written in this frame.
        pub fn drawIndirect(self: *Self, comptime kind: indirect.DrawKind, what: IndirectDraws) handles.Error!void {
            if (kind == .mesh_tasks) comptime Capabilities.require(Backend, .mesh_shaders);
            self.native.drawIndirect(kind, try self.resources.get(what.arguments), what.offset, what.draws);
        }

        /// The GPU reads how many to draw from the `u32` at `count_offset` in `count`.
        pub fn drawIndirectCount(
            self: *Self,
            comptime kind: indirect.DrawKind,
            what: IndirectDraws,
            count: Handle(.buffer),
            count_offset: u64,
        ) handles.Error!void {
            comptime Capabilities.require(Backend, .indirect_count);
            if (kind == .mesh_tasks) comptime Capabilities.require(Backend, .mesh_shaders);
            const arguments = try self.resources.get(what.arguments);
            self.native.drawIndirectCount(
                kind,
                arguments,
                what.offset,
                what.draws,
                try self.resources.get(count),
                count_offset,
            );
        }
    };
}
