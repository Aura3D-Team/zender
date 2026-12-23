//! What a frame's work is recorded with: it opens passes, copies and labels.

const std = @import("std");

const Capabilities = @import("../Capabilities.zig");
const desc = @import("../desc.zig");
const handles = @import("../handle.zig");
const ComputePass = @import("compute_pass.zig").ComputePass;
const RenderPass = @import("render_pass.zig").RenderPass;

const Handle = handles.Handle;

/// Records work, from one thread at a time. Draws and dispatches exist only on the passes it opens, one at a time. Each
/// pass and copy sees what those before it wrote: there are no barriers to place.
pub fn Encoder(comptime Backend: type) type {
    return struct {
        const Self = @This();

        /// The backend's own: for what zender does not wrap.
        native: Backend.Encoder,
        resources: *const handles.Resources(Backend),

        /// `defer pass.end();`
        pub fn renderPass(self: *Self, pass: desc.RenderPass) !RenderPass(Backend) {
            return .{ .native = try self.native.beginRenderPass(self.resources, &pass), .resources = self.resources };
        }

        /// `defer pass.end();`. A label names it in captures and in `gpu.timings`: use string literals.
        pub fn computePass(self: *Self, label: [:0]const u8) ComputePass(Backend) {
            return .{ .native = self.native.beginComputePass(label), .resources = self.resources };
        }

        /// Offsets and size are multiples of 4.
        pub fn copyBuffer(
            self: *Self,
            src: Handle(.buffer),
            src_offset: u64,
            dst: Handle(.buffer),
            dst_offset: u64,
            size: u64,
        ) handles.Error!void {
            self.native.copyBuffer(
                try self.resources.get(src),
                src_offset,
                try self.resources.get(dst),
                dst_offset,
                size,
            );
        }

        /// `offset` is a multiple of `Capabilities.alignment`, and so is each row: see `TextureFormat.rows`.
        pub fn copyBufferToTexture(
            self: *Self,
            src: Handle(.buffer),
            offset: u64,
            dst: Handle(.texture),
            region: desc.Region,
        ) handles.Error!void {
            self.native.copyBufferToTexture(try self.resources.get(src), offset, try self.resources.get(dst), region);
        }

        /// Like `copyBufferToTexture`, the other way.
        pub fn copyTextureToBuffer(
            self: *Self,
            src: Handle(.texture),
            region: desc.Region,
            dst: Handle(.buffer),
            offset: u64,
        ) handles.Error!void {
            self.native.copyTextureToBuffer(try self.resources.get(src), region, try self.resources.get(dst), offset);
        }

        /// Makes every mip level from level 0, as after drawing into it. The texture needs `sampled` and `target`.
        pub fn generateMips(self: *Self, texture: Handle(.texture)) !void {
            const resource = try self.resources.get(texture);
            std.debug.assert(resource.info.sampled and resource.info.target);
            try self.native.generateMips(resource);
        }

        /// Builds a scene from `count` `ray_query.Instance`s at `offset`.
        pub fn buildScene(
            self: *Self,
            scene: Handle(.acceleration),
            instances: Handle(.buffer),
            offset: u64,
            count: u32,
        ) handles.Error!void {
            comptime Capabilities.require(Backend, .ray_queries);
            self.native.buildScene(try self.resources.get(scene), try self.resources.get(instances), offset, count);
        }

        /// Groups what follows, for tools such as RenderDoc. Close it with `popLabel`.
        pub fn pushLabel(self: *Self, label: [:0]const u8) void {
            self.native.pushLabel(label);
        }

        /// Closes what `pushLabel` opened last.
        pub fn popLabel(self: *Self) void {
            self.native.popLabel();
        }
    };
}
