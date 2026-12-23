//! The rhythm between CPU and GPU: which frame is being prepared, what it has recorded and uploaded, and what can be
//! freed once the GPU is done with it.

const std = @import("std");
const handles = @import("handle.zig");
const Ring = @import("upload.zig").Ring;

const Handle = handles.Handle;

/// The CPU prepares one frame while the GPU draws the one before. More would only add latency.
pub const in_flight = 2;

/// The frames of one `Gpu`.
pub fn Frames(comptime Backend: type) type {
    return struct {
        const Self = @This();
        const Resources = handles.Resources(Backend);

        /// Of the frame being prepared. Starts at `in_flight`, so there is always an older one to wait for.
        number: u64,
        /// Per slot: what `Backend.wait` takes for its latest submission, and where its uploads ended.
        tickets: [in_flight]u64,
        ring_ends: [in_flight]u64,
        /// Whether the GPU is done with what the slot of `number` held before.
        is_open: bool,
        /// Whether a frame was begun and not ended.
        is_recording: bool,
        /// Submitted together, in order.
        encoders: std.ArrayList(Backend.Encoder),
        /// `encoders[0]` has the uploads, which run before everything else.
        has_uploads: bool,
        ring: Ring,
        ring_buffer: Handle(.buffer),
        /// Destroyed by the app, oldest first. Freed when no frame in flight can use them.
        graves: std.Deque(Grave),
        allocator: std.mem.Allocator,

        const Grave = struct { frame: u64, kind: handles.Kind, index: u20 };

        pub fn init(allocator: std.mem.Allocator, ring_buffer: Handle(.buffer), ring_size: u64) Self {
            return .{
                .number = in_flight,
                .tickets = @splat(0),
                .ring_ends = @splat(0),
                .is_open = false,
                .is_recording = false,
                .encoders = .empty,
                .has_uploads = false,
                .ring = .{ .capacity = ring_size },
                .ring_buffer = ring_buffer,
                .graves = .empty,
                .allocator = allocator,
            };
        }

        /// The GPU must be idle. `Resources.deinit` frees what is in the graves.
        pub fn deinit(self: *Self) void {
            for (self.encoders.items) |*encoder| encoder.deinit();
            self.encoders.deinit(self.allocator);
            self.graves.deinit(self.allocator);
            self.* = undefined;
        }

        /// Waits until there is room for another frame, and frees what the GPU no longer uses.
        pub fn open(self: *Self, backend: *Backend, resources: *Resources) !void {
            if (self.is_open) return;
            const slot = self.currentSlot();
            try backend.wait(self.tickets[slot]);
            try backend.beginSlot(slot);
            self.ring.tail = self.ring_ends[slot];
            while (self.graves.front()) |grave| {
                if (grave.frame + in_flight > self.number) break;
                resources.release(backend, grave.kind, grave.index);
                _ = self.graves.popFront();
            }
            self.is_open = true;
        }

        /// Makes `handle` stale now and frees its object later.
        pub fn bury(
            self: *Self,
            resources: *Resources,
            handle: anytype,
        ) (handles.Error || std.mem.Allocator.Error)!void {
            const kind = @TypeOf(handle).kind;
            try self.graves.ensureUnusedCapacity(self.allocator, 1);
            const index = try @field(resources, @tagName(kind)).retire(handle);
            self.graves.pushBackAssumeCapacity(.{ .frame = self.number, .kind = kind, .index = index });
        }

        /// The encoder whose work runs before the frame's. The frame must be open.
        pub fn uploads(self: *Self, backend: *Backend) !*Backend.Encoder {
            if (!self.has_uploads) {
                try self.encoders.ensureUnusedCapacity(self.allocator, 1);
                self.encoders.insertAssumeCapacity(0, try backend.beginEncoder(.{ .timed = false }));
                self.has_uploads = true;
            }
            return &self.encoders.items[0];
        }

        /// Another encoder for this frame. It runs after those that exist.
        pub fn begin(self: *Self, backend: *Backend, is_timed: bool) !Backend.Encoder {
            try self.encoders.ensureUnusedCapacity(self.allocator, 1);
            const encoder = try backend.beginEncoder(.{ .timed = is_timed });
            self.encoders.appendAssumeCapacity(encoder);
            return encoder;
        }

        /// Sends all that was recorded, and stays in the same frame.
        pub fn submit(self: *Self, backend: *Backend, resources: *Resources) !void {
            const ring_buffer = try resources.get(self.ring_buffer);
            while (self.ring.takeUnsent()) |range| backend.flush(ring_buffer, range.offset, range.size);

            defer {
                self.encoders.clearRetainingCapacity();
                self.has_uploads = false;
            }
            const slot = self.currentSlot();
            self.tickets[slot] = try backend.submit(self.encoders.items);
            self.ring_ends[slot] = self.ring.head;
        }

        /// Moves on to the next frame.
        pub fn advance(self: *Self) void {
            self.number += 1;
            self.is_open = false;
            self.is_recording = false;
        }

        /// Which of the `in_flight` sets of resources the frame being prepared uses.
        pub fn currentSlot(self: *const Self) usize {
            return @intCast(self.number % in_flight);
        }
    };
}
