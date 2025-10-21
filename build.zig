const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const dynamic = b.option(bool, "dynamic", "Build dynamic library") orelse false;
    const strip = b.option(bool, "strip", "Omit debug information");
    const pic = b.option(bool, "pie", "Produce Position Independent Code");

    const sxml_upstream = b.dependency("sxml_upstream", .{});

    const sxml = b.addLibrary(.{
        .name = "sxml",
        .root_module = b.createModule(.{
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .pic = pic,
            .strip = strip,
        }),
        .linkage = if (dynamic) .dynamic else .static,
    });
    sxml.root_module.addCSourceFile(.{ .file = sxml_upstream.path("sxml.c") });
    sxml.installHeader(sxml_upstream.path("sxml.h"), "sxml.h");

    b.installArtifact(sxml);

    // ----

    const xml_mod = b.addModule("sxml", .{
        .root_source_file = b.path("./sxml.zig"),
        .target = target,
        .optimize = optimize,
    });
    xml_mod.linkLibrary(sxml);

    const mod_tests = b.addTest(.{
        .root_module = xml_mod,
    });

    const run_mod_tests = b.addRunArtifact(mod_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_mod_tests.step);
}
