const Capabilities = @import("../Capabilities.zig");
const handles = @import("../handle.zig");
const indirect = @import("indirect.zig");

const Handle = handles.Handle;

pub const IndexFormat = enum { uint16, uint32 };

/// In pixels, from the top left corner.
pub const Viewport = struct { x: f32 = 0, y: f32 = 0, width: f32, height: f32, min_depth: f32 = 0, max_depth: f32 = 1 };
pub const Scissor = struct { x: u32 = 0, y: u32 = 0, width: u32, height: u32 };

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

        pub fn end(self: *Self) void {
            self.native.end();
            self.* = undefined;
        }

        pub fn setPipeline(self: *Self, pipeline: Handle(.graphics_pipeline)) handles.Error!void {
            self.native.setPipeline(try self.resources.get(pipeline));
        }

        /// Stays set when the pipeline changes. `offsets` has one entry per dynamic buffer of the group.
        pub fn setBindGroup(
            self: *Self,
            index: u32,
            group: Handle(.bind_group),
            offsets: []const u32,
        ) handles.Error!void {
            self.native.setBindGroup(index, try self.resources.get(group), offsets);
        }

        pub fn setIndexBuffer(
            self: *Self,
            buffer: Handle(.buffer),
            offset: u64,
            format: IndexFormat,
        ) handles.Error!void {
            self.native.setIndexBuffer(try self.resources.get(buffer), offset, format);
        }

        pub fn setViewport(self: *Self, viewport: Viewport) void {
            self.native.setViewport(viewport);
        }

        pub fn setScissor(self: *Self, scissor: Scissor) void {
            self.native.setScissor(scissor);
        }

        pub fn draw(self: *Self, args: indirect.DrawArgs) void {
            self.native.draw(args);
        }

        pub fn drawIndexed(self: *Self, args: indirect.DrawIndexedArgs) void {
            self.native.drawIndexed(args);
        }

        /// Workgroups of the task shader, or of the mesh shader when there is none.
        pub fn drawMeshTasks(self: *Self, groups: indirect.DispatchArgs) void {
            comptime Capabilities.require(Backend, .mesh_shaders);
            self.native.drawMeshTasks(groups);
        }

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
