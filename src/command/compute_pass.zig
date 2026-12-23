//! The pass that runs compute shaders: see `Encoder.computePass`.

const handles = @import("../handle.zig");
const indirect = @import("indirect.zig");

const Handle = handles.Handle;

/// Runs compute shaders. Each dispatch sees what those before it wrote.
pub fn ComputePass(comptime Backend: type) type {
    return struct {
        const Self = @This();

        native: Backend.ComputePass,
        resources: *const handles.Resources(Backend),
        /// Of the pipeline that is set.
        workgroup_size: [3]u32 = .{ 1, 1, 1 },

        /// Ends the pass. Only then may the encoder open another one.
        pub fn end(self: *Self) void {
            self.native.end();
            self.* = undefined;
        }

        /// For the dispatches that follow.
        pub fn setPipeline(self: *Self, pipeline: Handle(.compute_pipeline)) handles.Error!void {
            const object = try self.resources.get(pipeline);
            self.workgroup_size = object.workgroup_size;
            self.native.setPipeline(object);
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

        /// Runs that many workgroups, each as large as the shader says.
        pub fn dispatch(self: *Self, groups: indirect.DispatchArgs) void {
            self.native.dispatch(groups);
        }

        /// As many workgroups as cover `items` threads.
        pub fn dispatchItems(self: *Self, items: [3]u32) void {
            var groups: [3]u32 = undefined;
            for (
                &groups,
                items,
                self.workgroup_size,
            ) |*count, item_count, size| count.* = (item_count + size - 1) / size;
            self.native.dispatch(.{ .x = groups[0], .y = groups[1], .z = groups[2] });
        }

        /// Reads `indirect.DispatchArgs` at `offset`.
        pub fn dispatchIndirect(self: *Self, arguments: Handle(.buffer), offset: u64) handles.Error!void {
            self.native.dispatchIndirect(try self.resources.get(arguments), offset);
        }
    };
}
