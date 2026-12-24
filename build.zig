//! Steps: `zig build` (compiles the tests), `test`, `test-leaks`, `docs`, `lint`.
//! Module for others: `zender`. For their `build.zig`: `addShaders`.

const std = @import("std");

/// The compiler that makes SPIR-V from WGSL: https://github.com/gfx-rs/wgpu/tree/trunk/naga
const naga_version = "31.0.1";

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const with_spirv = b.option(bool, "spirv", "Translate shaders to SPIR-V too, which Vulkan needs (default: true)") orelse true;
    const naga = b.option([]const u8, "naga", "Path of naga-cli " ++ naga_version ++ ", instead of a build by cargo");

    const zender = b.addModule("zender", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const options = b.addOptions();
    // Named after the package: Zig refuses two packages whose options are the same file.
    options.addOption([]const u8, "zender_version", @import("build.zig.zon").version);
    zender.addOptions("build_options", options);
    addShaderTools(b, if (!with_spirv) .none else if (naga) |path| .{ .given = path } else .cargo);

    const test_roots = [_]*std.Build.Module{ zender, b.createModule(.{
        .root_source_file = b.path("tests/null_frame.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "zender", .module = zender }},
    }) };
    const test_step = b.step("test", "Run the tests");
    for (test_roots) |root| {
        const tests = b.addTest(.{ .root_module = root });
        test_step.dependOn(&b.addRunArtifact(tests).step);
        b.getInstallStep().dependOn(&tests.step);
    }

    const docs = b.addInstallDirectory(.{
        .source_dir = b.addLibrary(.{ .name = "zender", .root_module = zender }).getEmittedDocs(),
        .install_dir = .prefix,
        .install_subdir = "docs",
    });
    b.step("docs", "Write the API documentation to zig-out/docs").dependOn(&docs.step);
    // For developers of this package. Its users do not need zlinter.
    if (b.isRoot()) if (b.lazyDependency("zlinter", .{ .optimize = .ReleaseSafe })) |zlinter| {
        const lint = b.addRunArtifact(zlinter.artifact("zlinter"));
        lint.addPassthruArgs();
        b.step("lint", "Check the code against PROJECT_STANDARDS.md (-- --fix formats it)").dependOn(&lint.step);

        const leaks_step = b.step("test-leaks", "Run the tests with each allocation failing in turn");
        for (test_roots) |root| leaks_step.dependOn(&b.addRunArtifact(b.addTest(.{
            .root_module = root,
            .test_runner = .{ .path = zlinter.namedLazyPath("leak_runner"), .mode = .simple },
        })).step);
    };
}

pub const Shaders = struct {
    /// WGSL files, from the root of the package that calls. The name of each has to be unique.
    files: []const []const u8,
    /// Folders where `// #include "name"` looks after the one of the file that says it.
    include: []const std.Build.LazyPath = &.{},
};

/// One Zig module out of WGSL files, with a `zender.Shader` for each, named like it: `lit.wgsl` becomes `shaders.lit`.
/// WebGPU takes the text. For Vulkan it is translated to SPIR-V here, so there is one shader to write for all.
///
/// ```zig
/// const zender = b.dependency("zender", .{ .target = target, .optimize = optimize }).module("zender");
/// const shaders = @import("zender").addShaders(b, zender, .{ .files = &.{"src/shaders/lit.wgsl"} });
/// exe.root_module.addImport("shaders", shaders);
/// ```
///
/// A line `// #include "common.wgsl"` is replaced by that file.
pub fn addShaders(b: *std.Build, zender: *std.Build.Module, shaders: Shaders) *std.Build.Module {
    const arena = b.graph.arena;
    const tool = zender.owner.named_lazy_paths.get("wgsl").?;
    // Not there with `-Dspirv=false`.
    const naga = zender.owner.named_lazy_paths.get("naga");
    // For `Gpu.reloadShader`. Not for release builds: these are paths of this machine.
    const can_reload = (zender.optimize orelse .debug) == .debug and zender.resolved_target.?.query.isNative();

    const generated = b.addWriteFiles();
    const paths = b.addOptions();
    var code: std.ArrayList(u8) = .empty;
    code.appendSlice(arena, "const Shader = @import(\"zender\").Shader;\n") catch @panic("OOM");
    for (shaders.files) |file| {
        const name = std.fs.path.stem(file);
        const text = b.fmt("{s}.wgsl", .{name});
        const binary = b.fmt("{s}.spv", .{name});

        const translate = std.Build.Step.Run.create(b, b.fmt("shader {s}", .{file}));
        translate.addFileArg(tool);
        translate.addFileArg(b.path(file));
        _ = generated.addCopyFile(translate.addOutputFileArg(text), text);
        _ = translate.addDepFileOutputArg("shader.d");
        for (shaders.include) |folder| {
            translate.addArg("--include");
            translate.addDirectoryArg(folder);
        }
        if (naga) |path| {
            translate.addArg("--naga");
            translate.addFileArg(path);
            _ = generated.addCopyFile(translate.addOutputFileArg(binary), binary);
            code.print(arena, "const {s}_spirv align(4) = @embedFile(\"{s}\").*;\n", .{ name, binary }) catch @panic("OOM");
        }
        if (can_reload) paths.addOptionPathUntracked(name, b.path(file));
        code.print(arena, "pub const {s}: Shader = .{{ .wgsl = @embedFile(\"{s}\"), .spirv = {s}, .source = {s} }};\n", .{
            name,
            text,
            if (naga != null) b.fmt("&{s}_spirv", .{name}) else "&.{}",
            if (can_reload) b.fmt("&.{{ .file = @import(\"paths\").{s}, .tools = tools }}", .{name}) else "null",
        }) catch @panic("OOM");
    }

    const module = b.createModule(.{ .imports = &.{.{ .name = "zender", .module = zender }} });
    if (can_reload) {
        paths.addOptionPathUntracked("@tool", tool);
        if (naga) |path| paths.addOptionPathUntracked("@naga", path);
        code.appendSlice(arena, "const tools: Shader.Tools = .{ .wgsl = @import(\"paths\").@\"@tool\", .include = &.{") catch @panic("OOM");
        for (shaders.include, 0..) |folder, i| {
            const name = b.fmt("@include{d}", .{i});
            paths.addOptionPathUntracked(name, folder);
            code.print(arena, "@import(\"paths\").@\"{s}\",", .{name}) catch @panic("OOM");
        }
        code.print(arena, "}}, .naga = {s} }};\n", .{if (naga != null) "@import(\"paths\").@\"@naga\"" else "null"}) catch @panic("OOM");
        module.addImport("paths", paths.createModule());
    }
    module.root_source_file = generated.add("shaders.zig", code.items);
    return module;
}

/// What `addShaders` runs, also from other packages.
fn addShaderTools(b: *std.Build, naga: union(enum) { none, given: []const u8, cargo }) void {
    const tool = b.addExecutable(.{
        .name = "wgsl",
        .root_module = b.createModule(.{ .root_source_file = b.path("tools/wgsl.zig"), .target = b.graph.host }),
    });
    b.addNamedLazyPath("wgsl", tool.getEmittedBin());
    switch (naga) {
        .none => return,
        .given => |path| return b.addNamedLazyPath("naga", .{ .cwd_relative = path }),
        .cargo => {},
    }

    // Runs once and stays in the cache. Only a shader for Vulkan asks for it.
    const install = std.Build.Step.Run.create(b, "build naga with cargo (once)");
    install.addFileArg(b.findProgramLazy(.{ .names = &.{"cargo"} }));
    install.addArgs(&.{ "install", "naga-cli", "--version", naga_version, "--locked", "--quiet", "--root" });
    const root = install.addOutputDirectoryArg("naga");
    // It runs on this machine, whatever a cross compilation has set.
    for ([_][]const u8{ "CC", "CXX", "CFLAGS", "CXXFLAGS", "RUSTFLAGS", "CARGO_BUILD_TARGET" }) |name|
        install.removeEnvironmentVariable(name);
    b.addNamedLazyPath("naga", root.path(b, if (b.graph.host.result.os.tag == .windows) "bin/naga.exe" else "bin/naga"));
}
