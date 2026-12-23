//! Build tool behind `addShaders`:
//!
//!     wgsl in.wgsl out.wgsl out.d [--include folder]... [--naga naga out.spv]
//!
//! Puts includes in place, then has naga translate the result to SPIR-V. WGSL has no include, so a line
//! `// #include "common.wgsl"` is replaced by that file, looked for next to the one that names it, then in each folder. A
//! second mention adds nothing. To every other tool it is a comment.

const std = @import("std");

const directive = "// #include \"";

pub fn main(init: std.process.Init) !void {
    const arena = init.arena.allocator();
    const args = try init.minimal.args.toSlice(arena);
    var folders: std.ArrayList([]const u8) = .empty;
    var naga_arguments: ?struct { program: []const u8, out: []const u8 } = null;
    var i: usize = 4;
    while (i < args.len) {
        if (std.mem.eql(u8, args[i], "--include")) {
            try folders.append(arena, args[i + 1]);
            i += 2;
        } else {
            std.debug.assert(std.mem.eql(u8, args[i], "--naga"));
            naga_arguments = .{ .program = args[i + 1], .out = args[i + 2] };
            i += 3;
        }
    }
    var includer: Includer = .{ .arena = arena, .io = init.io, .folders = folders.items };
    try includer.expand(args[1]);

    const cwd: std.Io.Dir = .cwd();
    try cwd.writeFile(init.io, .{ .sub_path = args[2], .data = includer.text.items });
    // Editing an included file rebuilds the shaders that use it.
    var dependencies: std.ArrayList(u8) = .empty;
    try dependencies.print(arena, "{s}:", .{args[2]});
    for (includer.seen.keys()) |path| {
        try dependencies.append(arena, ' ');
        for (path) |byte| try dependencies.appendSlice(arena, if (byte == ' ') "\\ " else &.{byte});
    }
    try cwd.writeFile(init.io, .{ .sub_path = args[3], .data = dependencies.items });
    const translation = naga_arguments orelse return;

    // Mesh shaders need 1.4. From there on validation refuses how naga lays out arrays in functions, so the rest gets
    // 1.3.
    const has_mesh_shader = std.mem.find(u8, includer.text.items, "enable wgpu_mesh_shader") != null;
    var naga = try std.process.spawn(init.io, .{
        .argv = &.{
            translation.program,       args[2],           translation.out,
            // naga would flip Y, which the viewport does already.
            "--keep-coordinate-space", "--spirv-version", if (has_mesh_shader) "1.4" else "1.3",
            "--capabilities",          "all",
        },
    });
    const term = try naga.wait(init.io);
    if (term != .exited or term.exited != 0) std.process.exit(1);

    const code = try cwd.readFileAllocOptions(init.io, translation.out, arena, .unlimited, .of(u32), null);
    try cwd.writeFile(init.io, .{
        .sub_path = translation.out,
        .data = std.mem.sliceAsBytes(try patch(arena, @ptrCast(code))),
    });
}

/// Works around two mistakes of naga 31: arrays of textures without the capability they need, and layouts on the types
/// of workgroup variables, which validation refuses from SPIR-V 1.4 on.
fn patch(arena: std.mem.Allocator, code: []const u32) ![]const u32 {
    const header = 5;
    var types: Types = .{ .all = try arena.alloc(Types.Type, code[3]) };
    @memset(types.all, .{});
    var has_texture_array = false;
    var instructions: Instructions = .{ .rest = code[header..] };
    while (instructions.next()) |words| switch (opOf(words)) {
        .array => types.all[words[1]] = .{ .members = words[2..3] },
        .runtime_array => types.all[words[1]] = .{ .members = words[2..3], .is_runtime_array = true },
        .@"struct" => types.all[words[1]] = .{ .members = words[2..] },
        .pointer => switch (words[2]) {
            0 => has_texture_array = has_texture_array or types.all[words[3]].is_runtime_array, // UniformConstant
            4 => types.markWorkgroup(words[3]), // Workgroup
            else => {},
        },
        else => {},
    };

    var patched: std.ArrayList(u32) = .empty;
    try patched.appendSlice(arena, code[0..header]);
    if (has_texture_array) try patched.appendSlice(arena, &.{ 0x2_0011, 5302 }); // OpCapability RuntimeDescriptorArray
    var needs_extension = has_texture_array;
    instructions = .{ .rest = code[header..] };
    while (instructions.next()) |words| {
        const op = opOf(words);
        if (needs_extension and op != .capability) {
            needs_extension = false;
            const name: [28]u8 align(4) = "SPV_EXT_descriptor_indexing\x00".*;
            try patched.append(arena, 0x8_000a); // OpExtension
            try patched.appendSlice(arena, @ptrCast(&name));
        }
        const is_layout = switch (op) {
            .decorate => words[2] == 6, // ArrayStride
            .member_decorate => words[3] == 35 or words[3] == 5 or words[3] == 7, // Offset, ColMajor, MatrixStride
            else => false,
        };
        if (!(is_layout and types.all[words[1]].in_workgroup)) try patched.appendSlice(arena, words);
    }
    return patched.items;
}

const Op = enum(u16) {
    capability = 17,
    array = 28,
    runtime_array = 29,
    @"struct" = 30,
    pointer = 32,
    decorate = 71,
    member_decorate = 72,
    _,
};

fn opOf(words: []const u32) Op {
    return @fromBackingInt(@as(u16, @truncate(words[0])));
}

const Instructions = struct {
    rest: []const u32,

    fn next(self: *Instructions) ?[]const u32 {
        if (self.rest.len == 0) return null;
        const length = self.rest[0] >> 16;
        defer self.rest = self.rest[length..];
        return self.rest[0..length];
    }
};

/// By result id.
const Types = struct {
    all: []Type,

    const Type = struct { members: []const u32 = &.{}, is_runtime_array: bool = false, in_workgroup: bool = false };

    fn markWorkgroup(self: Types, id: u32) void {
        self.all[id].in_workgroup = true;
        for (self.all[id].members) |member| self.markWorkgroup(member);
    }
};

const Includer = struct {
    arena: std.mem.Allocator,
    io: std.Io,
    folders: []const []const u8,
    text: std.ArrayList(u8) = .empty,
    seen: std.array_hash_map.String(void) = .empty,

    fn expand(self: *Includer, path: []const u8) !void {
        if ((try self.seen.getOrPut(self.arena, path)).found_existing) return;
        const source = std.Io.Dir.cwd().readFileAlloc(self.io, path, self.arena, .unlimited) catch |err| {
            std.log.err("{s}: {t}", .{ path, err });
            std.process.exit(1);
        };
        var lines = std.mem.splitScalar(u8, std.mem.trimEnd(u8, source, "\r\n"), '\n');
        while (lines.next()) |line| {
            const name = if (std.mem.cutPrefix(u8, line, directive)) |rest| std.mem.sliceTo(rest, '"') else {
                try self.text.print(self.arena, "{s}\n", .{line});
                continue;
            };
            try self.expand(try self.find(path, name));
        }
    }

    /// Where the file `name` is that `path` includes. When it is nowhere, next to `path`, where reading it fails.
    fn find(self: *Includer, path: []const u8, name: []const u8) ![]const u8 {
        const near = try std.fs.path.resolve(self.arena, &.{ std.fs.path.dirname(path) orelse ".", name });
        if (self.exists(near)) return near;
        for (self.folders) |folder| {
            const there = try std.fs.path.resolve(self.arena, &.{ folder, name });
            if (self.exists(there)) return there;
        }
        return near;
    }

    fn exists(self: *Includer, path: []const u8) bool {
        std.Io.Dir.cwd().access(self.io, path, .{}) catch return false;
        return true;
    }
};
