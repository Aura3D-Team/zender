//! What a type must have to be a backend: the list to follow when writing a new one. A missing part stops the build
//! with its name, instead of an error deep inside zender.
//!
//! - `init` fills the backend in place, so it may point to itself. It never moves afterwards.
//! - `submit` returns a ticket that grows, never 0. `wait` takes one and returns once the GPU finished that submission.
//! - `beginSlot(slot)` comes after that wait: the memory of the encoders made since the slot's last turn is free.
//! - `flush` sends what the CPU wrote to an `upload` buffer, before the next submission runs.
//! - `map` waits for the GPU; `tryMap` never does, and returns null until the submission with the ticket is done.
//! - `initTexture` is recorded once per new texture, before any other use, and once per acquired window image.
//! - Each pass, dispatch and copy sees what those before it wrote, also in earlier encoders and submissions.
//! - `timings` is a field, a `std.ArrayList(desc.Timing)`: the passes of an earlier frame, brought up to date by
//!   `beginSlot`. Empty unless `desc.Device.timings` asked for them.
//! - Uploads, frames, handles and deferred destruction are zender's. A backend only translates.
//! - Errors every backend names alike: `OutOfMemory`, `DeviceLost`, `SurfaceLost`, and from `init` `NoAdapter`, when
//!   this machine cannot run the backend.

const std = @import("std");
const Capabilities = @import("Capabilities.zig");

/// Runs at the top of `Gpu`.
pub fn check(comptime Backend: type) void {
    const capabilities: Capabilities = if (@hasDecl(Backend, "capabilities"))
        Backend.capabilities
    else
        @compileError(@typeName(Backend) ++ " is no backend: it has no `pub const capabilities`");

    need(Backend, &.{
        "Options",               "init",            "deinit",        "supports",      "supportsFormat",
        "createBuffer",          "createTexture",   "createSampler", "createCompute", "createGraphics",
        "createBindGroupLayout", "createBindGroup", "beginSlot",     "beginEncoder",  "submit",
        "wait",                  "flush",           "map",           "tryMap",        "unmap",
        "openWindow",            "closeWindow",     "resize",        "surfaceFormat", "acquire",
        "present",
    });
    if (!@hasField(Backend, "timings")) @compileError(@typeName(Backend) ++ " is missing the field `timings`: see contract.zig");
    for (
        .{ "Buffer", "Texture", "Sampler", "GraphicsPipeline", "ComputePipeline", "BindGroupLayout", "BindGroup" },
    ) |name|
        needIn(Backend, name, &.{"deinit"});
    needIn(Backend, "Encoder", &.{
        "deinit",              "beginRenderPass", "beginComputePass", "copyBuffer", "copyBufferToTexture",
        "copyTextureToBuffer", "generateMips",    "initTexture",      "pushLabel",  "popLabel",
    });
    const passes = .{ "end", "setPipeline", "setBindGroup" };
    needIn(
        Backend,
        "RenderPass",
        &(passes ++ .{ "setIndexBuffer", "setViewport", "setScissor", "draw", "drawIndexed", "drawIndirect" }),
    );
    needIn(Backend, "ComputePass", &(passes ++ .{ "dispatch", "dispatchIndirect" }));

    if (capabilities.texture_table) need(Backend, &.{ "textureTableLayout", "textureTable" });
    if (capabilities.indirect_count) needIn(Backend, "RenderPass", &.{"drawIndirectCount"});
    if (capabilities.mesh_shaders) {
        need(Backend, &.{"createMesh"});
        needIn(Backend, "RenderPass", &.{"drawMeshTasks"});
    }
    if (capabilities.ray_queries) {
        need(Backend, &.{"createAcceleration"});
        needIn(Backend, "Acceleration", &.{"deinit"});
        needIn(Backend, "Encoder", &.{ "buildMesh", "buildScene" });
    }
}

fn needIn(comptime Backend: type, comptime name: []const u8, comptime names: []const []const u8) void {
    need(Backend, &.{name});
    need(@field(Backend, name), names);
}

fn need(comptime T: type, comptime names: []const []const u8) void {
    for (names) |name| if (!@hasDecl(T, name))
        @compileError(@typeName(T) ++ " is missing `pub " ++ name ++ "`: see contract.zig");
}
