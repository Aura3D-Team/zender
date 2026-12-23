//! A ring over one buffer the CPU writes: each frame takes the space after the one before it, and gets it back once the
//! GPU is done. Only the offsets are here. `frame.zig` owns the buffer.

const std = @import("std");

/// Positions only grow. The offset in the buffer is the position modulo `capacity`.
pub const Ring = struct {
    /// A multiple of every alignment asked for.
    capacity: u64,
    /// Where the next allocation starts.
    head: u64 = 0,
    /// Everything before it is free again.
    tail: u64 = 0,
    /// Everything before it was sent to the GPU.
    sent: u64 = 0,

    /// Bytes of the buffer.
    pub const Range = struct { offset: u64, size: u64 };

    /// The offset of `size` bytes, or null when the ring is full. Never wraps around inside one allocation.
    pub fn alloc(self: *Ring, size: u64, alignment: u64) ?u64 {
        std.debug.assert(self.capacity % alignment == 0);
        var start = std.mem.alignForward(u64, self.head, alignment);
        if (start % self.capacity + size > self.capacity) start += self.capacity - start % self.capacity;
        if (start + size > self.tail + self.capacity) return null;
        self.head = std.mem.alignForward(u64, start + size, 4); // what WebGPU copies in
        return start % self.capacity;
    }

    /// The next piece written since the last call, until there is none: two when the ring wrapped around.
    pub fn takeUnsent(self: *Ring) ?Range {
        if (self.sent == self.head) return null;
        const offset = self.sent % self.capacity;
        const size = @min(self.head - self.sent, self.capacity - offset);
        self.sent += size;
        return .{ .offset = offset, .size = size };
    }
};
