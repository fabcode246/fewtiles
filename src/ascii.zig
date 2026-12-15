// FewTiles — ASCII view of the cell grid. Cells are the unit; this prints them literally.
const std = @import("std");
const ast = @import("ast.zig");

const CW: usize = 6;
const RH: usize = 2;

fn put(canvas: []u8, stride: usize, x: usize, y: usize, s: []const u8) void {
    const row = y * stride;
    if (row + x + s.len > canvas.len) return;
    @memcpy(canvas[row + x .. row + x + s.len], s);
}

fn box(canvas: []u8, stride: usize, x: usize, y: usize, w: usize, h: usize) void {
    if (w < 2 or h < 2) return;
    var i: usize = 0;
    while (i < w) : (i += 1) {
        put(canvas, stride, x + i, y, "-");
        put(canvas, stride, x + i, y + h - 1, "-");
    }
    i = 1;
    while (i + 1 < h) : (i += 1) {
        put(canvas, stride, x, y + i, "|");
        put(canvas, stride, x + w - 1, y + i, "|");
    }
    put(canvas, stride, x, y, "+");
    put(canvas, stride, x + w - 1, y, "+");
    put(canvas, stride, x, y + h - 1, "+");
    put(canvas, stride, x + w - 1, y + h - 1, "+");
}

pub fn dump(a: std.mem.Allocator, doc: *ast.Doc, out: *std.ArrayList(u8)) !void {
    const g = doc.grid;
    if (!g.valid()) {
        try out.appendSlice(a, "  (illegal grid, nothing to draw)\n");
        return;
    }
    const stride = @as(usize, g.cols) * (CW + 1);
    const height = @as(usize, g.rows) * (RH + 1);
    const canvas = try a.alloc(u8, stride * height);
    @memset(canvas, ' ');

    for (doc.panels) |p| {
        if (p.dropped) continue;
        const x = @as(usize, p.cx) * (CW + 1);
        const y = @as(usize, p.cy) * (RH + 1);
        const w = @as(usize, p.cw) * CW + (p.cw - 1);
        const h = @as(usize, p.ch) * RH + (p.ch - 1);
        box(canvas, stride, x, y, w, h);
        put(canvas, stride, x + 1, y + 1, "panel");

        for (p.children) |c| {
            if (c.dropped) continue;
            const cx = @as(usize, c.cx) * (CW + 1);
            const cy = @as(usize, c.cy) * (RH + 1);
            const cw = @as(usize, c.cw) * CW + (c.cw - 1);
            const ch = @as(usize, c.ch) * RH + (c.ch - 1);
            const lab = c.kind.name();
            const room = if (cw > 2) cw - 2 else 0;
            if (room == 0) continue;
            const shown = lab[0..@min(lab.len, room)];
            put(canvas, stride, x + cx + 1, y + cy + 1, shown);
            if (ch >= 3) box(canvas, stride, x + cx, y + cy, cw, ch);
        }
    }

    var y: usize = 0;
    while (y < height) : (y += 1) {
        try out.appendSlice(a, canvas[y * stride .. y * stride + stride]);
        try out.append(a, '\n');
    }
}
