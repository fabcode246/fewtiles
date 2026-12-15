// FewTiles — grid kernel. Everything is whole cells; the cell is square and comes from the
// window size. Nothing here reasons in pixels except the one conversion at the end.
const std = @import("std");
const ast = @import("ast.zig");

const Occupancy = struct {
    cols: u8,
    rows: u8,
    bits: [64 * 64]bool = std.mem.zeroes([64 * 64]bool),

    fn free(self: *const Occupancy, c: u8, r: u8, w: u8, h: u8) bool {
        if (@as(u16, c) + w > self.cols or @as(u16, r) + h > self.rows) return false;
        var y: u8 = 0;
        while (y < h) : (y += 1) {
            var x: u8 = 0;
            while (x < w) : (x += 1) {
                if (self.bits[@as(usize, r + y) * self.cols + (c + x)]) return false;
            }
        }
        return true;
    }

    fn mark(self: *Occupancy, c: u8, r: u8, w: u8, h: u8) void {
        var y: u8 = 0;
        while (y < h) : (y += 1) {
            var x: u8 = 0;
            while (x < w) : (x += 1) self.bits[@as(usize, r + y) * self.cols + (c + x)] = true;
        }
    }

    /// First fit, row-major, document order. No backfilling, no sorting.
    fn place(self: *Occupancy, w: u8, h: u8) ?struct { c: u8, r: u8 } {
        var r: u8 = 0;
        while (@as(u16, r) + h <= self.rows) : (r += 1) {
            var c: u8 = 0;
            while (@as(u16, c) + w <= self.cols) : (c += 1) {
                if (self.free(c, r, w, h)) {
                    self.mark(c, r, w, h);
                    return .{ .c = c, .r = r };
                }
            }
        }
        return null;
    }
};

pub const Result = struct {
    cell_px: i32 = ast.BASE_CELL,
    /// pixel origin of the whole grid inside the window, anchored on the dead centre
    origin_x: i32 = 0,
    origin_y: i32 = 0,
    overflow: bool = false,
};

pub fn pack(doc: *ast.Doc, surface: ast.Surface) Result {
    var out: Result = .{};
    const g = doc.grid;
    if (!g.valid()) return out;

    const cell = surface.cell(g);
    out.cell_px = cell;

    // the block is exactly cols x rows cells, centred: even counts put the centre on a seam
    const block_w = @as(i32, g.cols) * cell - ast.GAP;
    const block_h = @as(i32, g.rows) * cell - ast.GAP;
    out.origin_x = @divTrunc(surface.width - block_w, 2);
    out.origin_y = @divTrunc(surface.height - block_h, 2);

    // ---- panels ----------------------------------------------------------
    var page: Occupancy = .{ .cols = g.cols, .rows = g.rows };
    for (doc.panels) |*p| {
        if (p.dropped) continue;
        const spot = page.place(p.span.w, p.span.h) orelse {
            p.dropped = true;
            out.overflow = true;
            continue;
        };
        p.cx = spot.c;
        p.cy = spot.r;
        p.cw = p.span.w;
        p.ch = p.span.h;

        // ---- components inside the panel ---------------------------------
        var inner: Occupancy = .{ .cols = p.span.w, .rows = p.span.h };
        for (p.children) |*n| {
            if (n.dropped) continue;
            if (inner.place(n.span.w, n.span.h)) |spot2| {
                n.cx = spot2.c;
                n.cy = spot2.r;
                n.cw = n.span.w;
                n.ch = n.span.h;
            } else {
                n.dropped = true;
            }
        }
    }
    return out;
}
