const std = @import("std");
pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const geometry = b.createModule(.{ .root_source_file = b.path("vendor/scoundrill-geometry/src/root.zig"), .target = target, .optimize = optimize });
    const core = b.createModule(.{ .root_source_file = b.path("src/core.zig"), .target = target, .optimize = optimize, .imports = &.{.{ .name = "geometry", .module = geometry }} });
    const app = b.addExecutable(.{ .name = "stick-man", .root_module = b.createModule(.{ .root_source_file = b.path("src/main.zig"), .target = target, .optimize = optimize, .link_libc = true, .imports = &.{.{ .name = "core", .module = core }} }) });
    if (target.result.os.tag == .windows) {
        const gtk_prefix = b.option([]const u8, "gtk-prefix", "GTK3 installation prefix for Windows") orelse @panic("Windows builds require -Dgtk-prefix=<GTK3 prefix>");
        for ([_][]const u8{ "gtk-3", "gdk-3", "gdk_pixbuf-2.0", "cairo", "pango-1.0", "pangocairo-1.0", "atk-1.0", "gio-2.0", "gobject-2.0", "glib-2.0", "intl" }) | name| {
            app.root_module.addObjectFile(.{ .cwd_relative = b.pathJoin(&.{ gtk_prefix, "lib", b.fmt("lib{s}.dll.a", .{name}) }) });
        }
    } else app.root_module.linkSystemLibrary("gtk+-3.0", .{});
    b.installArtifact(app);
    const run = b.addRunArtifact(app);
    if (b.args) |args| run.addArgs(args);
    b.step("run", "Launch Stick Man").dependOn(&run.step);
    const tests = b.addTest(.{ .root_module = core });
    b.step("test", "Check document, history, geometry and GLB contracts").dependOn(&b.addRunArtifact(tests).step);
}
