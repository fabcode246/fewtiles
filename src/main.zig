// FewTiles — check every example: parse, enforce, pack, print what was placed.
const std = @import("std");
const ast = @import("ast.zig");
const parse = @import("parse.zig");
const lint = @import("lint.zig");
const layout = @import("layout.zig");

const ex = struct {
    const counter = @embedFile("examples/counter.fewt");
    const tasks = @embedFile("examples/tasks.fewt");
    const monitor = @embedFile("examples/monitor.fewt");
    const settings = @embedFile("examples/settings.fewt");
    const kitchen = @embedFile("examples/kitchen.fewt");
    const tiny = @embedFile("examples/tiny.fewt");
    const bad = @embedFile("examples/bad_grid.fewt");
};

const Case = struct { name: []const u8, src: []const u8 };

pub fn main() !void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    const cases = [_]Case{
        .{ .name = "counter", .src = ex.counter },
        .{ .name = "tasks", .src = ex.tasks },
        .{ .name = "monitor", .src = ex.monitor },
        .{ .name = "settings", .src = ex.settings },
        .{ .name = "kitchen", .src = ex.kitchen },
        .{ .name = "tiny", .src = ex.tiny },
        .{ .name = "bad_grid", .src = ex.bad },
    };

    var failures: usize = 0;
    for (cases) |c| {
        var doc = try parse.parse(a, c.src);
        doc.diags = try lint.lint(a, &doc);
        const surf: ast.Surface = .{ .width = @as(i32, doc.grid.cols) * ast.BASE_CELL, .height = @as(i32, doc.grid.rows) * ast.BASE_CELL };
        const res = layout.pack(&doc, surf);

        var hard: usize = 0;
        for (doc.diags) |d| if (d.hard) {
            hard += 1;
        };
        const expect_bad = std.mem.eql(u8, c.name, "bad_grid");
        const ok = if (expect_bad) doc.rejected else (!doc.rejected and hard == 0 and !res.overflow);
        if (!ok) failures += 1;

        var out: std.ArrayList(u8) = .empty;
        var b: [240]u8 = undefined;
        try out.appendSlice(a, try std.fmt.bufPrint(&b, "{s:<10} {s:<5} grid {d}x{d}  cell {d}px  panels {d}  diags {d}{s}\n", .{
            c.name, if (ok) "ok" else "FAIL", doc.grid.cols, doc.grid.rows, res.cell_px, doc.panels.len, doc.diags.len,
            if (doc.rejected) "  REJECTED" else "",
        }));
        for (doc.diags) |d| {
            try out.appendSlice(a, try std.fmt.bufPrint(&b, "           {s:<18} {s}\n", .{ @tagName(d.rule), d.msg }));
        }
        std.debug.print("{s}", .{out.items});
    }

    std.debug.print("\n{d} cases, {d} failures\n", .{ cases.len, failures });
}
