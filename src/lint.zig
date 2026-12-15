// FewTiles — enforcement. The standard is these branches, not a paragraph.
const std = @import("std");
const ast = @import("ast.zig");

fn dg(a: std.mem.Allocator, list: *std.ArrayList(ast.Diag), line: u32, rule: ast.Rule, hard: bool, comptime fmt: []const u8, args: anytype) !void {
    try list.append(a, .{ .line = line, .rule = rule, .msg = try std.fmt.allocPrint(a, fmt, args), .hard = hard });
}

pub fn lint(a: std.mem.Allocator, doc: *ast.Doc) ![]ast.Diag {
    var diags: std.ArrayList(ast.Diag) = .empty;
    try diags.appendSlice(a, doc.diags);

    // ---- the grid itself: even on both axes, at least 2x2 ----------------
    if (!doc.grid.valid()) {
        try dg(a, &diags, 0, .bad_grid, true, "grid {d}x{d} is illegal: rows and columns are both even, minimum {d}x{d}", .{
            doc.grid.cols, doc.grid.rows, ast.MIN_GRID, ast.MIN_GRID,
        });
        doc.rejected = true;
        return diags.toOwnedSlice(a);
    }

    // ---- panels ----------------------------------------------------------
    for (doc.panels) |*p| {
        if (p.span.w == 0 or p.span.h == 0) {
            try dg(a, &diags, p.line, .span_out_of_grid, true, "panel has no span", .{});
            p.dropped = true;
            continue;
        }
        if (p.span.w > doc.grid.cols or p.span.h > doc.grid.rows) {
            try dg(a, &diags, p.line, .span_out_of_grid, true, "panel {d}x{d} does not fit a {d}x{d} grid", .{
                p.span.w, p.span.h, doc.grid.cols, doc.grid.rows,
            });
            p.dropped = true;
            continue;
        }
        if (p.children.len == 0) {
            try dg(a, &diags, p.line, .panel_empty, false, "empty panel dropped", .{});
            p.dropped = true;
            continue;
        }
        for (p.children) |*c| {
            // options: a name the primitive does not have is dropped; a value it does not
            // accept is reported
            for (c.props) |pr| {
                var known = false;
                var ok = false;
                for (ast.optionsFor(c.kind)) |spec| {
                    if (std.mem.eql(u8, spec.name, pr.key)) {
                        known = true;
                        if (spec.values.len == 0) {
                            ok = true;
                        } else {
                            for (spec.values) |v| {
                                if (std.mem.eql(u8, v, pr.val)) ok = true;
                            }
                        }
                    }
                }
                if (!known) {
                    try dg(a, &diags, c.line, .bad_option, false, "{s} has no option '{s}'", .{ c.name(), pr.key });
                } else if (!ok) {
                    try dg(a, &diags, c.line, .bad_option, true, "{s} '{s}'='{s}' is not an accepted value", .{ c.name(), pr.key, pr.val });
                }
            }

            // a list element only exists inside a list
            if (c.kind == .item) {
                try dg(a, &diags, c.line, .orphan_item, true, "item outside a list", .{});
                c.dropped = true;
                continue;
            }
            if (c.kind == .list or c.kind == .radio) {
                for (c.children) |*it| {
                    if (it.kind != .item) {
                        try dg(a, &diags, it.line, .list_child, false, "{s} inside a list is ignored", .{it.name()});
                        it.dropped = true;
                    }
                    if (it.span.w == 0) it.span.w = c.span.w;
                }
            }

            if (c.span.w == 0) c.span.w = p.span.w;
            if (c.span.h == 0) c.span.h = 1;
            if (c.span.w > p.span.w or c.span.h > p.span.h) {
                try dg(a, &diags, c.line, .child_out_of_panel, false, "{s} {d}x{d} clamped to panel {d}x{d}", .{
                    c.name(), c.span.w, c.span.h, p.span.w, p.span.h,
                });
                c.span.w = @min(c.span.w, p.span.w);
                c.span.h = @min(c.span.h, p.span.h);
            }
        }
    }

    doc.rejected = false;
    for (diags.items) |d| {
        if (d.hard) doc.rejected = true;
    }
    return diags.toOwnedSlice(a);
}
