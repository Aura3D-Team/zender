const std = @import("std");

/// The compiler that makes SPIR-V from WGSL: https://github.com/gfx-rs/wgpu/tree/trunk/naga
const naga_version = "31.0.1";

/// One Zig module out of WGSL files, with a `zender.Shader` for each, named like it: `lit.wgsl` becomes `shaders.lit`.
/// WebGPU takes the text. For Vulkan it is translated to SPIR-V here, so there is one shader to write for all.
///
/// ```zig
/// const zender = b.dependency("zender", .{ .target = target, .optimize = optimize }).module("zender");
/// exe.root_module.addImport("shaders", @import("zender").addShaders(b, zender, &.{"src/shaders/lit.wgsl"}));
/// ```
///
/// A line `// #include "common.wgsl"` is replaced by that file, looked for next to the one that names it.
pub fn addShaders(b: *std.Build, zender: *std.Build.Module, files: []const []const u8) *std.Build.Module {
    const tools = &zender.owner.named_lazy_paths;
    // Only there when the Vulkan backend is.
    const naga = tools.get("naga");
    const generated = b.addWriteFiles();
    var code: std.ArrayList(u8) = .empty;
    code.print(b.graph.arena, "const Shader = @import(\"zender\").Shader;\n", .{}) catch @panic("OOM");
    for (files) |file| {
        const name = std.fs.path.stem(file);
        const translate = std.Build.Step.Run.create(b, b.fmt("shader {s}", .{file}));
        translate.addFileArg(tools.get("wgsl").?);
        translate.addFileArg(b.path(file));
        _ = generated.addCopyFile(translate.addOutputFileArg(b.fmt("{s}.wgsl", .{name})), b.fmt("{s}.wgsl", .{name}));
        _ = translate.addDepFileOutputArg("shader.d");
        if (naga) |path| {
            translate.addFileArg(path);
            _ = generated.addCopyFile(translate.addOutputFileArg(b.fmt("{s}.spv", .{name})), b.fmt("{s}.spv", .{name}));
            code.print(b.graph.arena, "const {s}_spirv align(4) = @embedFile(\"{s}.spv\").*;\n", .{
                name,
                name,
            }) catch @panic("OOM");
        }
        code.print(b.graph.arena, "pub const {s}: Shader = .{{ .wgsl = @embedFile(\"{s}.wgsl\"), .spirv = {s} }};\n", .{
            name, name, if (naga != null) b.fmt("&{s}_spirv", .{name}) else "&.{}",
        }) catch @panic("OOM");
    }
    return b.createModule(.{
        .root_source_file = generated.add("shaders.zig", code.items),
        .imports = &.{.{ .name = "zender", .module = zender }},
    });
}

/// What `addShaders` runs, also from other packages.
fn addShaderTools(b: *std.Build, with_vulkan: bool) void {
    const tool = b.addExecutable(.{
        .name = "wgsl",
        .root_module = b.createModule(.{ .root_source_file = b.path("tools/wgsl.zig"), .target = b.graph.host }),
    });
    b.addNamedLazyPath("wgsl", tool.getEmittedBin());

    const given = b.option([]const u8, "naga", "Path of naga-cli " ++ naga_version ++ ", instead of a build by cargo");
    if (!with_vulkan) return;
    if (given) |path| {
        b.addNamedLazyPath("naga", .{ .cwd_relative = path });
        return;
    }
    // Runs once and stays in the cache. Only a shader for Vulkan asks for it.
    const install = std.Build.Step.Run.create(b, "build naga with cargo (once)");
    install.addFileArg(b.findProgramLazy(.{ .names = &.{"cargo"} }));
    install.addArgs(&.{ "install", "naga-cli", "--version", naga_version, "--locked", "--quiet", "--root" });
    const root = install.addOutputDirectoryArg("naga");
    // It runs on this machine, whatever a cross compilation has set.
    for (
        [_][]const u8{ "CC", "CXX", "CFLAGS", "CXXFLAGS", "RUSTFLAGS", "CARGO_BUILD_TARGET" },
    ) |name| install.removeEnvironmentVariable(name);
    b.addNamedLazyPath("naga", root.path(
        b,
        if (b.graph.host.result.os.tag == .windows) "bin/naga.exe" else "bin/naga",
    ));
}

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const with_vulkan = b.option(bool, "vulkan", "Build the Vulkan backend (default: true)") orelse true;

    const options = b.addOptions();
    options.addOption(bool, "vulkan", with_vulkan);

    // The library module consumers import as `@import("zender")`.
    const mod = b.addModule("zender", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    mod.addOptions("build_options", options);
    const zvkpu = b.dependency("zvkpu", .{ .target = target, .optimize = optimize });
    mod.addImport("zvkpu", zvkpu.module("zvkpu"));
    addShaderTools(b, with_vulkan);

    // Draws a zui interface. A module of its own, so that only the apps that import it need zui.
    if (b.lazyDependency("zui", .{ .target = target, .optimize = optimize })) |zui| {
        _ = b.addModule("zui_zender", .{
            .root_source_file = b.path("zui/painter.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zender", .module = mod },
                .{ .name = "zui", .module = zui.module("zui") },
                .{ .name = "shaders", .module = addShaders(b, mod, &.{"zui/painter.wgsl"}) },
            },
        });
    }

    // Scratch executable for trying the library while it grows.
    const exe = b.addExecutable(.{
        .name = "zender",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "zender", .module = mod },
                .{ .name = "shaders", .module = addShaders(b, mod, &.{"src/shaders/triangle.wgsl"}) },
            },
        }),
    });
    b.installArtifact(exe);
    const run_cmd = b.addRunArtifact(exe);
    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();
    b.step("run", "Run the scratch executable").dependOn(&run_cmd.step);

    const test_step = b.step("test", "Run the tests that need no GPU");
    test_step.dependOn(&b.addRunArtifact(b.addTest(.{ .root_module = mod })).step);
    test_step.dependOn(addTestFile(b, mod, "tests/null_frame.zig", &.{}));
    b.step("test-gpu", "Run the tests that need a GPU").dependOn(
        addTestFile(b, mod, "tests/headless_compute.zig", &.{"tests/shaders/doubles.wgsl"}),
    );
}

fn addTestFile(
    b: *std.Build,
    zender: *std.Build.Module,
    path: []const u8,
    shaders: []const []const u8,
) *std.Build.Step {
    const tests = b.addTest(.{ .root_module = b.createModule(.{
        .root_source_file = b.path(path),
        .target = zender.resolved_target,
        .optimize = zender.optimize,
        .imports = &.{
            .{ .name = "zender", .module = zender },
            .{ .name = "shaders", .module = addShaders(b, zender, shaders) },
        },
    }) });
    return &b.addRunArtifact(tests).step;
}
