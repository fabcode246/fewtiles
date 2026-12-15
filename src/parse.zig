// FewTiles — FTML parser. Recovering: a bad line is dropped, its siblings survive.
//
//   grid <cols>x<rows> [theme:<name>]
//   panel <w>x<h>
//     <component> [<w>x<h>] ["<text>"] [key:value ...]
const std = @import("std");
const ast = @import("ast.zig");

const Tok = struct { text: []const u8, quoted: bool };

fn tokenize(a: std.mem.Allocator, line: []const u8) ![]Tok {
    var out: std.ArrayList(Tok) = .empty;
    var i: usize = 0;
    while (i < line.len) {
        while (i < line.len and (line[i] == ' ' or line[i] == '\t')) i += 1;
        if (i >= line.len) break;
        if (line[i] == '#') break;
        if (line[i] == '"') {
            i += 1;
            var buf: std.ArrayList(u8) = .empty;
            while (i < line.len and line[i] != '"') {
                if (line[i] == '\\' and i + 1 < line.len) {
                    try buf.append(a, if (line[i + 1] == 'n') '\n' else line[i + 1]);
                    i += 2;
                } else {
                    try buf.append(a, line[i]);
                    i += 1;
                }
            }
            if (i < line.len) i += 1;
            try out.append(a, .{ .text = try buf.toOwnedSlice(a), .quoted = true });
        } else {
            // a bare token may carry a quoted segment: value:"6.2 GB"
            var buf: std.ArrayList(u8) = .empty;
            while (i < line.len and line[i] != ' ' and line[i] != '\t') {
                if (line[i] == '"') {
                    i += 1;
                    while (i < line.len and line[i] != '"') {
                        try buf.append(a, line[i]);
                        i += 1;
                    }
                    if (i < line.len) i += 1;
                } else {
                    try buf.append(a, line[i]);
                    i += 1;
                }
            }
            try out.append(a, .{ .text = try buf.toOwnedSlice(a), .quoted = false });
        }
    }
    return out.toOwnedSlice(a);
}

fn indentOf(line: []const u8) u8 {
    var n: u8 = 0;
    for (line) |c| {
        if (c == ' ') {
            n += 1;
        } else if (c == '\t') {
            n += 2;
        } else break;
    }
    return n;
}

fn parseSpan(t: []const u8) ?ast.Span {
    const x = std.mem.indexOfScalar(u8, t, 'x') orelse return null;
    const w = std.fmt.parseInt(u8, t[0..x], 10) catch return null;
    const h = std.fmt.parseInt(u8, t[x + 1 ..], 10) catch return null;
    if (w == 0 or h == 0) return null;
    return .{ .w = w, .h = h };
}

fn splitKV(t: []const u8) ?ast.Prop {
    const i = std.mem.indexOfScalar(u8, t, ':') orelse return null;
    if (i == 0 or i + 1 >= t.len) return null;
    var v = t[i + 1 ..];
    if (v.len >= 2 and v[0] == '"' and v[v.len - 1] == '"') v = v[1 .. v.len - 1];
    return .{ .key = t[0..i], .val = v };
}

const NodeB = struct { n: ast.Node, kids: std.ArrayList(NodeB) };

pub fn parse(a: std.mem.Allocator, src: []const u8) !ast.Doc {
    var diags: std.ArrayList(ast.Diag) = .empty;
    var panels: std.ArrayList(ast.Panel) = .empty;
    var grid: ast.Grid = .{};
    var theme: []const u8 = "";

    var open = false;
    var p_span: ast.Span = .{};
    var p_line: u32 = 0;
    var nodes: std.ArrayList(NodeB) = .empty;
    var last_node: ?usize = null;

    var ln: u32 = 0;
    var it = std.mem.splitScalar(u8, src, '\n');
    while (it.next()) |raw| {
        ln += 1;
        const line = std.mem.trimEnd(u8, raw, "\r");
        const toks = try tokenize(a, line);
        if (toks.len == 0) continue;
        const depth = indentOf(line) / 2;

        if (std.mem.eql(u8, toks[0].text, "grid")) {
            if (toks.len < 2 or parseSpan(toks[1].text) == null) {
                try diags.append(a, .{ .line = ln, .rule = .bad_grid, .msg = "grid needs <cols>x<rows>", .hard = true });
                continue;
            }
            const s = parseSpan(toks[1].text).?;
            grid = .{ .cols = s.w, .rows = s.h };
            var i: usize = 2;
            while (i < toks.len) : (i += 1) {
                if (splitKV(toks[i].text)) |kv| {
                    if (std.mem.eql(u8, kv.key, "theme")) theme = kv.val;
                }
            }
            continue;
        }

        if (std.mem.eql(u8, toks[0].text, "panel") and depth == 0) {
            if (open) try flushPanel(a, &panels, p_span, p_line, &nodes);
            open = true;
            p_span = .{};
            p_line = ln;
            nodes = .empty;
            last_node = null;
            if (toks.len > 1 and parseSpan(toks[1].text) != null) p_span = parseSpan(toks[1].text).?;
            continue;
        }

        // ---- component -----------------------------------------------------
        const kind = ast.kindFromName(toks[0].text) orelse {
            try diags.append(a, .{ .line = ln, .rule = .unknown_component, .msg = try std.fmt.allocPrint(a, "no such component '{s}'", .{toks[0].text}), .hard = true });
            continue;
        };
        var nb: NodeB = .{ .n = .{ .kind = kind, .line = ln }, .kids = .empty };
        var text: []const u8 = "";
        var props: std.ArrayList(ast.Prop) = .empty;
        var i: usize = 1;
        while (i < toks.len) : (i += 1) {
            const t = toks[i].text;
            if (!toks[i].quoted and splitKV(t) != null) {
                const kv = splitKV(t).?;
                try props.append(a, kv);
            } else if (!toks[i].quoted and nb.n.span.w == 0 and parseSpan(t) != null) {
                nb.n.span = parseSpan(t).?;
            } else if (toks[i].quoted and text.len == 0) {
                text = t;
            }
        }
        nb.n.text = text;
        nb.n.props = try props.toOwnedSlice(a);

        if (depth == 0) {
            // a bare component is a panel of its own span holding itself
            if (open) try flushPanel(a, &panels, p_span, p_line, &nodes);
            open = true;
            p_span = if (nb.n.span.w == 0) .{ .w = 1, .h = 1 } else nb.n.span;
            if (nb.n.span.w == 0) nb.n.span = .{ .w = 1, .h = 1 };
            p_line = ln;
            nodes = .empty;
            try nodes.append(a, nb);
            last_node = 0;
            continue;
        }

        if (!open) {
            try diags.append(a, .{ .line = ln, .rule = .syntax, .msg = "indented component with no panel", .hard = true });
            continue;
        }
        if (depth >= 2 and last_node != null) {
            // child of the previous component (list elements live here)
            try nodes.items[last_node.?].kids.append(a, nb);
            continue;
        }
        try nodes.append(a, nb);
        last_node = nodes.items.len - 1;
    }

    if (open) try flushPanel(a, &panels, p_span, p_line, &nodes);

    return ast.Doc{
        .grid = grid,
        .theme = theme,
        .panels = try panels.toOwnedSlice(a),
        .diags = try diags.toOwnedSlice(a),
    };
}

fn flatten(a: std.mem.Allocator, list: []NodeB) ![]ast.Node {
    const out = try a.alloc(ast.Node, list.len);
    for (list, 0..) |b, i| {
        var n = b.n;
        if (b.kids.items.len > 0) n.children = try flatten(a, b.kids.items);
        out[i] = n;
    }
    return out;
}

fn flushPanel(a: std.mem.Allocator, panels: *std.ArrayList(ast.Panel), span: ast.Span, line: u32, nodes: *std.ArrayList(NodeB)) !void {
    try panels.append(a, .{
        .span = span,
        .children = try flatten(a, nodes.items),
        .line = line,
    });
}
