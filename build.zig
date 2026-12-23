//! Steps: `zig build` (library checks and the demo), `run`, `test`, `test-leaks`, `test-gpu`, `docs`, `lint`.
//! Module for others: `zender`. For their `build.zig`: `addShaders`.

const std = @import("std");

/// The compiler that makes SPIR-V from WGSL: https://github.com/gfx-rs/wgpu/tree/trunk/naga
const naga_version = "31.0.1";

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const with_vulkan = b.option(bool, "vulkan", "Build the Vulkan backend (default: true)") orelse true;
    const naga = b.option([]const u8, "naga", "Path of naga-cli " ++ naga_version ++ ", instead of a build by cargo");
    const ndk = b.option(
        []const u8,
        "android_ndk",
        "The Android NDK, needed for Android targets (default: $ANDROID_NDK_HOME)",
    ) orelse b.graph.environ_map.get("ANDROID_NDK_HOME");

    const zender = b.addModule("zender", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "zvkpu", .module = zvkpu: {
            const dependency = if (ndk) |path|
                b.dependency("zvkpu", .{ .target = target, .optimize = optimize, .android_ndk = path })
            else
                b.dependency("zvkpu", .{ .target = target, .optimize = optimize });
            break :zvkpu dependency.module("zvkpu");
        } }},
    });
    const options = b.addOptions();
    // Named after the package: Zig refuses two packages whose options are the same file.
    options.addOption([]const u8, "zender_version", @import("build.zig.zon").version);
    options.addOption(bool, "vulkan", with_vulkan);
    zender.addOptions("build_options", options);
    addShaderTools(b, if (!with_vulkan) .none else if (naga) |path| .{ .given = path } else .cargo);

    const programs: Programs = .{ .b = b, .zender = zender, .libc = try @import("zvkpu").androidLibc(b, target, ndk) };
    const demo = programs.finish(b.addExecutable(.{
        .name = "zender",
        .root_module = programs.module("src/main.zig", &.{"src/shaders/triangle.wgsl"}),
    }));
    b.installArtifact(demo);
    b.step("run", "Draw a triangle in the terminal, on every backend").dependOn(&b.addRunArtifact(demo).step);

    const test_step = b.step("test", "Run the tests that need no GPU");
    const test_roots = [_]*std.Build.Module{ zender, programs.module("tests/null_frame.zig", &.{}) };
    for (test_roots) |root| programs.addTests(test_step, root, null);
    const gpu_step = b.step("test-gpu", "Draw and compute on every backend, and check what comes out");
    programs.addTests(gpu_step, programs.module("tests/gpu.zig", &.{ "tests/shaders/doubles.wgsl", "tests/shaders/rects.wgsl", "tests/shaders/table.wgsl", "tests/shaders/mesh.wgsl", "tests/shaders/rays.wgsl" }), null);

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
        for (test_roots) |root| programs.addTests(leaks_step, root, .{ .path = zlinter.namedLazyPath("leak_runner"), .mode = .simple });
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
    // Only there when the Vulkan backend is.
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

/// Everything here that is run, set up alike.
const Programs = struct {
    b: *std.Build,
    zender: *std.Build.Module,
    libc: ?std.Build.LazyPath,

    fn module(self: Programs, path: []const u8, shaders: []const []const u8) *std.Build.Module {
        return self.b.createModule(.{
            .root_source_file = self.b.path(path),
            .target = self.zender.resolved_target,
            .optimize = self.zender.optimize,
            .imports = &.{
                .{ .name = "zender", .module = self.zender },
                .{ .name = "shaders", .module = addShaders(self.b, self.zender, .{ .files = shaders }) },
            },
        });
    }

    fn finish(self: Programs, compile: *std.Build.Step.Compile) *std.Build.Step.Compile {
        compile.setLibCFile(self.libc);
        // Bionic links only dynamically. Elsewhere Zig chooses.
        if (self.libc != null) compile.linkage = .dynamic;
        return compile;
    }

    /// Null is Zig's own runner.
    fn addTests(self: Programs, step: *std.Build.Step, root: *std.Build.Module, runner: ?std.Build.Step.Compile.TestRunner) void {
        const tests = self.finish(self.b.addTest(.{ .root_module = root, .test_runner = runner }));
        step.dependOn(&self.b.addRunArtifact(tests).step);
    }
};
