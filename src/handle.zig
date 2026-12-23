//! Typed ids for GPU objects, and the pools that store the objects behind them.

const std = @import("std");

/// What a handle can name.
pub const Kind = enum {
    buffer,
    texture,
    sampler,
    graphics_pipeline,
    compute_pipeline,
    acceleration,
    bind_group_layout,
    bind_group,
};

pub const Error = error{
    /// The handle's object was destroyed, or there never was one.
    StaleHandle,
};

/// The id of one object. A texture's and a buffer's are different types. Once the object is destroyed its handle never
/// matches another one.
pub fn Handle(comptime object_kind: Kind) type {
    return packed struct(u32) {
        index: u20,
        generation: u12,

        pub const kind = object_kind;
        /// Matches nothing.
        pub const none: @This() = .{ .index = 0, .generation = 0 };
    };
}

/// Objects of type `T`, found by handle.
pub fn Pool(comptime T: type, comptime kind: Kind) type {
    return struct {
        const Self = @This();

        slots: std.ArrayList(Slot),
        /// Slots to reuse. Has room for all of them, so freeing never allocates.
        free: std.ArrayList(u20),

        const Slot = struct {
            /// Of the handle that matches. 0 matches none, and retires the slot for good.
            generation: u12,
            value: ?T,
        };

        /// Allocates nothing until the first object.
        pub const empty: Self = .{ .slots = .empty, .free = .empty };

        /// Frees the pool, not the objects.
        pub fn deinit(self: *Self, allocator: std.mem.Allocator) void {
            self.slots.deinit(allocator);
            self.free.deinit(allocator);
            self.* = undefined;
        }

        /// Makes sure the next `add` cannot fail.
        pub fn reserve(self: *Self, allocator: std.mem.Allocator) std.mem.Allocator.Error!void {
            if (self.free.items.len > 0) return;
            if (self.slots.items.len > std.math.maxInt(u20)) return error.OutOfMemory;
            try self.slots.ensureUnusedCapacity(allocator, 1);
            try self.free.ensureTotalCapacity(allocator, self.slots.capacity);
        }

        /// Call `reserve` first.
        pub fn add(self: *Self, value: T) Handle(kind) {
            const index: u20 = self.free.pop() orelse new: {
                self.slots.appendAssumeCapacity(.{ .generation = 1, .value = null });
                break :new @intCast(self.slots.items.len - 1);
            };
            const slot = &self.slots.items[index];
            slot.value = value;
            return .{ .index = index, .generation = slot.generation };
        }

        /// Valid until the next `add`.
        pub fn get(self: *const Self, handle: Handle(kind)) Error!*T {
            if (handle.generation == 0 or handle.index >= self.slots.items.len) return error.StaleHandle;
            const slot = &self.slots.items[handle.index];
            if (slot.generation != handle.generation) return error.StaleHandle;
            return &slot.value.?;
        }

        /// Makes the handle stale and keeps the object: the GPU may still use it. `take` it later.
        pub fn retire(self: *Self, handle: Handle(kind)) Error!u20 {
            _ = try self.get(handle);
            self.slots.items[handle.index].generation +%= 1;
            return handle.index;
        }

        /// The retired object at `index`, whose slot is then free.
        pub fn take(self: *Self, index: u20) T {
            const slot = &self.slots.items[index];
            defer slot.value = null;
            if (slot.generation != 0) self.free.appendAssumeCapacity(index);
            return slot.value.?;
        }
    };
}

/// One pool per kind of object `Backend` has.
pub fn Resources(comptime Backend: type) type {
    return struct {
        const Self = @This();

        buffer: PoolOf(.buffer) = .empty,
        texture: PoolOf(.texture) = .empty,
        sampler: PoolOf(.sampler) = .empty,
        graphics_pipeline: PoolOf(.graphics_pipeline) = .empty,
        compute_pipeline: PoolOf(.compute_pipeline) = .empty,
        acceleration: PoolOf(.acceleration) = .empty,
        bind_group_layout: PoolOf(.bind_group_layout) = .empty,
        bind_group: PoolOf(.bind_group) = .empty,

        /// The backend's type for `kind`, void when it has none.
        pub fn Object(comptime kind: Kind) type {
            const name = switch (kind) {
                .buffer => "Buffer",
                .texture => "Texture",
                .sampler => "Sampler",
                .graphics_pipeline => "GraphicsPipeline",
                .compute_pipeline => "ComputePipeline",
                .acceleration => "Acceleration",
                .bind_group_layout => "BindGroupLayout",
                .bind_group => "BindGroup",
            };
            return if (@hasDecl(Backend, name)) @field(Backend, name) else void;
        }

        fn PoolOf(comptime kind: Kind) type {
            return Pool(Object(kind), kind);
        }

        /// The object of a handle of any kind.
        pub fn get(self: *const Self, handle: anytype) Error!*Object(@TypeOf(handle).kind) {
            return @field(self, @tagName(@TypeOf(handle).kind)).get(handle);
        }

        /// Destroys a retired object.
        pub fn release(self: *Self, backend: *Backend, kind: Kind, index: u20) void {
            switch (kind) {
                inline else => |known| if (Object(known) != void) {
                    var object = @field(self, @tagName(known)).take(index);
                    object.deinit(backend);
                },
            }
        }

        /// Destroys every object. The GPU must be done with them.
        pub fn deinit(self: *Self, allocator: std.mem.Allocator, backend: *Backend) void {
            inline for (comptime std.enums.values(Kind)) |kind| {
                const pool = &@field(self, @tagName(kind));
                if (Object(kind) != void) for (pool.slots.items) |*slot| {
                    if (slot.value) |*object| object.deinit(backend);
                };
                pool.deinit(allocator);
            }
            self.* = undefined;
        }
    };
}

test "a pool gives each object its own handle" {
    var pool: Pool(u32, .buffer) = .empty;
    defer pool.deinit(std.testing.allocator);

    try pool.reserve(std.testing.allocator);
    const first = pool.add(10);
    try pool.reserve(std.testing.allocator);
    const second = pool.add(20);

    try std.testing.expect(first.index != second.index);
    try std.testing.expectEqual(10, (try pool.get(first)).*);
    try std.testing.expectEqual(20, (try pool.get(second)).*);
}

test "a handle goes stale when retired and stays stale after its slot is reused" {
    var pool: Pool(u32, .buffer) = .empty;
    defer pool.deinit(std.testing.allocator);

    try pool.reserve(std.testing.allocator);
    const old = pool.add(1);
    const index = try pool.retire(old);
    // Retired but not taken: the GPU may still use the object, so it is kept, and the handle is already stale.
    try std.testing.expectError(error.StaleHandle, pool.get(old));
    try std.testing.expectError(error.StaleHandle, pool.retire(old));
    try std.testing.expectEqual(1, pool.take(index));

    try pool.reserve(std.testing.allocator);
    const new = pool.add(2);
    try std.testing.expectEqual(old.index, new.index);
    try std.testing.expect(old.generation != new.generation);
    try std.testing.expectError(error.StaleHandle, pool.get(old));
    try std.testing.expectEqual(2, (try pool.get(new)).*);
}

test "none and out-of-range handles are stale" {
    var pool: Pool(u32, .texture) = .empty;
    defer pool.deinit(std.testing.allocator);

    try std.testing.expectError(error.StaleHandle, pool.get(.none));
    try std.testing.expectError(error.StaleHandle, pool.get(.{ .index = 5, .generation = 1 }));
    try pool.reserve(std.testing.allocator);
    _ = pool.add(7);
    try std.testing.expectError(error.StaleHandle, pool.get(.none));
}

test "a slot whose generation runs out is never reused" {
    var pool: Pool(u32, .sampler) = .empty;
    defer pool.deinit(std.testing.allocator);

    // Reuse one slot until its generation wraps to 0, the value that matches no handle.
    try pool.reserve(std.testing.allocator);
    var handle = pool.add(0);
    const index = handle.index;
    var reuses: usize = 0;
    while (true) {
        _ = pool.take(try pool.retire(handle));
        try pool.reserve(std.testing.allocator);
        handle = pool.add(0);
        if (handle.index != index) break;
        reuses += 1;
    }
    // Generations 1 to 4095 each matched one handle.
    try std.testing.expectEqual(std.math.maxInt(u12) - 1, reuses);
    try std.testing.expectEqual(0, pool.slots.items[index].generation);
}

test "handles of different kinds are different types" {
    try std.testing.expect(Handle(.buffer) != Handle(.texture));
    try std.testing.expectEqual(4, @sizeOf(Handle(.bind_group)));
}
