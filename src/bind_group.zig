//! How shaders receive resources. Group by how often things change: group 0 per frame, 1 per material, 2 per object.
//! Create groups once and keep them: making them for every draw is slow.
//!
//! Binding numbers are positions: entry 0 is `@binding(0)`.

const Handle = @import("handle.zig").Handle;
const TextureFormat = @import("format.zig").TextureFormat;
const Shape = @import("desc.zig").Texture.Shape;

/// What a group holds, without saying which. Share one between all pipelines that can.
pub const Layout = struct {
    entries: []const Entry,
    label: []const u8 = "",

    /// What one binding is, as its shader declares it.
    pub const Entry = union(enum) {
        uniform: BufferOptions,
        /// Read only.
        storage: BufferOptions,
        /// Not in vertex shaders.
        writable_storage: BufferOptions,
        texture: struct { sample: Sample = .float, shape: Shape = .flat, multisampled: bool = false },
        /// Written, not read. Float formats and `r32_uint`: ask `gpu.supportsFormat`. Not in vertex shaders.
        storage_texture: struct { format: TextureFormat, shape: Shape = .flat },
        sampler: enum { filtering, nearest, comparison },
        /// Only where `gpu.supports(.ray_queries)`.
        acceleration,
    };

    /// For uniform and storage buffers alike.
    pub const BufferOptions = struct {
        /// `setBindGroup` gives the offset: for data from `gpu.upload`, which moves every frame.
        dynamic: bool = false,
    };

    /// `unfilterable` is for 32-bit float formats.
    pub const Sample = enum { float, unfilterable, depth, uint };
};

/// The resources of one group, in the order of its layout.
pub const Group = struct {
    layout: Handle(.bind_group_layout),
    entries: []const Entry,
    label: []const u8 = "",

    /// What one binding gets. Its kind must match the layout's.
    pub const Entry = union(enum) {
        buffer: struct {
            buffer: Handle(.buffer),
            /// A multiple of 256.
            offset: u64 = 0,
            /// 0 for the rest of the buffer. A dynamic entry must say.
            size: u64 = 0,
        },
        texture: Handle(.texture),
        /// One mip level.
        storage_texture: struct { texture: Handle(.texture), mip: u32 = 0 },
        sampler: Handle(.sampler),
        acceleration: Handle(.acceleration),
    };
};

/// The most groups a pipeline can use.
pub const max_groups = 4;
/// The most dynamic buffers in one group.
pub const max_dynamic = 4;
