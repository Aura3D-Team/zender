//! Arguments of draws and dispatches that the GPU writes itself. Vulkan, Metal and D3D12 share these layouts.

const std = @import("std");

/// What `pass.drawIndirect` draws.
pub const DrawKind = enum {
    vertices,
    /// With the bound index buffer.
    indexed,
    /// Needs `mesh_shaders`.
    mesh_tasks,

    /// What the buffer holds for each draw of this kind.
    pub fn Args(comptime kind: DrawKind) type {
        return switch (kind) {
            .vertices => DrawArgs,
            .indexed => DrawIndexedArgs,
            .mesh_tasks => DispatchArgs,
        };
    }
};

/// A draw without an index buffer.
pub const DrawArgs = extern struct {
    vertices: u32,
    instances: u32 = 1,
    first_vertex: u32 = 0,
    first_instance: u32 = 0,
};

/// A draw with the bound index buffer. `base_vertex` is added to each index.
pub const DrawIndexedArgs = extern struct {
    indices: u32,
    instances: u32 = 1,
    first_index: u32 = 0,
    base_vertex: i32 = 0,
    first_instance: u32 = 0,
};

/// Workgroups of a dispatch, or of task or mesh shaders.
pub const DispatchArgs = extern struct { x: u32, y: u32 = 1, z: u32 = 1 };

comptime {
    std.debug.assert(@sizeOf(DrawArgs) == 16 and @sizeOf(DrawIndexedArgs) == 20 and @sizeOf(DispatchArgs) == 12);
}
