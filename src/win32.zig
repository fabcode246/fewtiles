// FewTiles — native renderer. Win32 + GDI, cross-compiled from WSL, no runtime.
// The window is resizable on purpose: resizing is the only scaling there is.
const std = @import("std");
const ast = @import("ast.zig");
const parse = @import("parse.zig");
const lint = @import("lint.zig");
const layout = @import("layout.zig");

const doc_src = @embedFile("examples/listtest.fewt");

const HWND = *anyopaque;
const HINSTANCE = *anyopaque;
const HDC = *anyopaque;
const HGDIOBJ = *anyopaque;
const COLORREF = u32;

const RECT = extern struct { left: i32, top: i32, right: i32, bottom: i32 };
const SIZET = extern struct { cx: i32, cy: i32 };
const POINT = extern struct { x: i32, y: i32 };

const WNDCLASSEXW = extern struct {
    cbSize: u32,
    style: u32,
    lpfnWndProc: ?*const anyopaque,
    cbClsExtra: i32,
    cbWndExtra: i32,
    hInstance: HINSTANCE,
    hIcon: ?*anyopaque,
    hCursor: ?*anyopaque,
    hbrBackground: ?*anyopaque,
    lpszMenuName: ?*const u16,
    lpszClassName: [*:0]const u16,
    hIconSm: ?*anyopaque,
};

const PAINTSTRUCT = extern struct {
    hdc: HDC,
    fErase: i32,
    rcPaint: RECT,
    fRestore: i32,
    fIncUpdate: i32,
    rgbReserved: [32]u8,
};

const MSG = extern struct {
    hwnd: HWND,
    message: u32,
    _pad: u32,
    wParam: usize,
    lParam: isize,
    time: u32,
    pt: POINT,
    lPrivate: u32,
};

extern "gdiplus" fn GdiplusStartup(token: *usize, input: *const GpStartup, output: ?*anyopaque) u32;
extern "gdiplus" fn GdipCreateBitmapFromFile(name: [*:0]const u16, bmp: *?*GpBmp) u32;
extern "gdiplus" fn GdipCreateFromHDC(dc: HDC, g: *?*GpGfx) u32;
extern "gdiplus" fn GdipDrawImageRectI(g: *GpGfx, bmp: *GpBmp, x: i32, y: i32, w: i32, h: i32) u32;
extern "gdiplus" fn GdipGetImageWidth(bmp: *GpBmp, w: *u32) u32;
extern "gdiplus" fn GdipGetImageHeight(bmp: *GpBmp, h: *u32) u32;
extern "gdiplus" fn GdipDeleteGraphics(g: *GpGfx) u32;
extern "gdiplus" fn GdipDisposeImage(bmp: *GpBmp) u32;
extern "gdiplus" fn GdipSetClipRectI(g: *GpGfx, x: i32, y: i32, w: i32, h: i32, combine: i32) u32;

const GpStartup = extern struct { ver: u32 = 1, cb: ?*anyopaque = null, bg: i32 = 0, codecs: i32 = 0 };
const GpBmp = opaque {};
const GpGfx = opaque {};

extern "kernel32" fn GetModuleHandleW(name: ?[*:0]const u16) HINSTANCE;
extern "kernel32" fn GetModuleFileNameW(inst: ?*anyopaque, buf: [*]u16, n: u32) u32;
extern "kernel32" fn MultiByteToWideChar(cp: u32, flags: u32, s: [*]const u8, n: i32, out: [*]u16, cap: i32) i32;
extern "user32" fn RegisterClassExW(wc: *const WNDCLASSEXW) u16;
extern "user32" fn CreateWindowExW(ex: u32, cls: [*:0]const u16, name: [*:0]const u16, style: u32, x: i32, y: i32, w: i32, h: i32, parent: ?*anyopaque, menu: ?*anyopaque, inst: HINSTANCE, param: ?*anyopaque) HWND;
extern "user32" fn DefWindowProcW(h: HWND, m: u32, wp: usize, lp: isize) isize;
extern "user32" fn ShowWindow(h: HWND, cmd: i32) i32;
extern "user32" fn UpdateWindow(h: HWND) i32;
extern "user32" fn GetMessageW(m: *MSG, h: ?HWND, lo: u32, hi: u32) i32;
extern "user32" fn TranslateMessage(m: *const MSG) i32;
extern "user32" fn DispatchMessageW(m: *const MSG) isize;
extern "user32" fn PostQuitMessage(code: i32) void;
extern "user32" fn DestroyWindow(h: HWND) i32;
extern "user32" fn InvalidateRect(h: HWND, r: ?*const RECT, erase: i32) i32;
extern "user32" fn GetClientRect(h: HWND, r: *RECT) i32;
extern "user32" fn LoadCursorW(inst: ?*anyopaque, name: ?*anyopaque) ?*anyopaque;
extern "user32" fn BeginPaint(h: HWND, ps: *PAINTSTRUCT) HDC;
extern "user32" fn EndPaint(h: HWND, ps: *const PAINTSTRUCT) i32;
extern "user32" fn SetProcessDpiAwarenessContext(ctx: ?*anyopaque) i32;
extern "user32" fn SetBkMode(dc: HDC, mode: i32) i32;
extern "user32" fn GetSystemMetrics(i: i32) i32;
extern "user32" fn SetFocus(h: HWND) HWND;
extern "user32" fn SetCapture(h: HWND) HWND;
extern "user32" fn ReleaseCapture() i32;
extern "user32" fn SetWindowTextW(h: HWND, s: [*:0]const u16) i32;
extern "user32" fn SendMessageW(h: HWND, m: u32, wp: usize, lp: isize) isize;
extern "kernel32" fn GetEnvironmentVariableW(name: [*:0]const u16, buf: [*]u16, n: u32) u32;
extern "kernel32" fn GetCommandLineW() [*:0]const u16;
extern "shell32" fn CommandLineToArgvW(cmd: [*:0]const u16, argc: *i32) [*]const [*:0]const u16;
extern "kernel32" fn CreateFileW(name: [*:0]const u16, access: u32, share: u32, sec: ?*anyopaque, disp: u32, flags: u32, tmpl: ?*anyopaque) ?*anyopaque;
extern "kernel32" fn ReadFile(h: *anyopaque, buf: [*]u8, n: u32, got: *u32, ov: ?*anyopaque) i32;
extern "kernel32" fn WriteFile(h: *anyopaque, buf: [*]const u8, n: u32, put: *u32, ov: ?*anyopaque) i32;
extern "kernel32" fn GetFileSize(h: *anyopaque, hi: ?*u32) u32;
extern "kernel32" fn CloseHandle(h: *anyopaque) i32;

/// set when started as a tool: argv[1] = document path, argv[2] = result path
var result_path_w: ?[*:0]const u16 = null;

fn validHandle(h: ?*anyopaque) ?*anyopaque {
    const v = h orelse return null;
    if (@intFromPtr(v) == std.math.maxInt(usize)) return null;
    return v;
}

fn readDocFile(a: std.mem.Allocator, path: [*:0]const u16) ![]u8 {
    const h = validHandle(CreateFileW(path, 0x80000000, 1, null, 3, 0x80, null)) orelse return error.Open;
    defer _ = CloseHandle(h);
    const sz = GetFileSize(h, null);
    if (sz == 0 or sz > (1 << 20)) return error.Size;
    const buf = try a.alloc(u8, sz);
    var got: u32 = 0;
    if (ReadFile(h, buf.ptr, sz, &got, null) == 0) return error.Read;
    return buf[0..got];
}

/// One line: what the click returned, or "closed" when the window went away.
/// The host tool waits on this file.
fn writeResult(s: []const u8) void {
    const p = result_path_w orelse return;
    const h = validHandle(CreateFileW(p, 0x40000000, 0, null, 2, 0x80, null)) orelse return;
    defer _ = CloseHandle(h);
    var put: u32 = 0;
    _ = WriteFile(h, s.ptr, @intCast(s.len), &put, null);
}
extern "gdi32" fn CreateSolidBrush(c: COLORREF) HGDIOBJ;
extern "gdi32" fn CreatePen(style: i32, w: i32, c: COLORREF) HGDIOBJ;
extern "gdi32" fn CreateFontW(h: i32, w: i32, esc: i32, orient: i32, weight: i32, italic: u32, under: u32, strike: u32, charset: u32, outprec: u32, clipprec: u32, quality: u32, pitch: u32, face: [*:0]const u16) HGDIOBJ;
extern "gdi32" fn SelectObject(dc: HDC, o: HGDIOBJ) HGDIOBJ;
extern "gdi32" fn DeleteObject(o: HGDIOBJ) i32;
extern "gdi32" fn RoundRect(dc: HDC, l: i32, t: i32, r: i32, b: i32, w: i32, h: i32) i32;
extern "gdi32" fn Rectangle(dc: HDC, l: i32, t: i32, r: i32, b: i32) i32;
extern "gdi32" fn Ellipse(dc: HDC, l: i32, t: i32, r: i32, b: i32) i32;
extern "gdi32" fn Arc(dc: HDC, l: i32, t: i32, r: i32, b: i32, xs: i32, ys: i32, xe: i32, ye: i32) i32;
extern "gdi32" fn MoveToEx(dc: HDC, x: i32, y: i32, p: ?*POINT) i32;
extern "gdi32" fn LineTo(dc: HDC, x: i32, y: i32) i32;
extern "gdi32" fn SetTextColor(dc: HDC, c: COLORREF) COLORREF;
extern "gdi32" fn TextOutW(dc: HDC, x: i32, y: i32, s: [*]const u16, n: i32) i32;
extern "user32" fn DrawTextW(dc: HDC, s: [*]const u16, n: i32, r: *RECT, fmt: u32) i32;
extern "gdi32" fn GetTextExtentPoint32W(dc: HDC, s: [*]const u16, n: i32, sz: *SIZET) i32;
extern "gdi32" fn FillRect(dc: HDC, r: *const RECT, b: HGDIOBJ) i32;

// ---------------------------------------------------------------- palette (nord-ish dark)
const C_bg: COLORREF = 0x002b2b2e; // #2e2b2b -> BGR
const C_surface: COLORREF = 0x003b3430; // #30343b
const C_alt: COLORREF = 0x004a4343; // #43434a
const C_text: COLORREF = 0x00f0ece4; // #ececf0
const C_muted: COLORREF = 0x00b0a8a0; // #a0a8b0
const C_accent: COLORREF = 0x00d8a088; // #88a0d8
const C_green: COLORREF = 0x00a2c0a3; // #a3c0a2
const C_danger: COLORREF = 0x007a76bf; // #bf767a
const C_border: COLORREF = 0x00504a4a; // #4a4a50
const C_track: COLORREF = 0x002f2f36; // #36362f, darker than a tile so a track reads

const F_CAP = 0;
const F_BODY = 1;
const F_TITLE = 2;
const F_BIG = 3;

var utf16: [512]u16 = undefined;

fn w(s: []const u8) []const u16 {
    const n = MultiByteToWideChar(65001, 0, s.ptr, @intCast(s.len), &utf16, 500);
    const len: usize = @intCast(@max(n, 0));
    return utf16[0..len];
}

fn wz(s: []const u8, buf: anytype) [*:0]const u16 {
    const cap: i32 = @intCast(buf.len - 1);
    const n = MultiByteToWideChar(65001, 0, s.ptr, @intCast(s.len), @ptrCast(buf), cap);
    buf[@intCast(@max(n, 0))] = 0;
    return @ptrCast(buf);
}

const G = struct {
    dc: HDC,
    fonts: [4]HGDIOBJ,

    fn font(self: G, i: usize) void {
        _ = SelectObject(self.dc, self.fonts[i]);
    }
    fn col(self: G, c: COLORREF) void {
        _ = SetTextColor(self.dc, c);
    }
    fn tw(self: G, s: []const u8) i32 {
        var sz: SIZET = .{ .cx = 0, .cy = 0 };
        const u = w(s);
        _ = GetTextExtentPoint32W(self.dc, u.ptr, @intCast(u.len), &sz);
        return sz.cx;
    }
    fn tx(self: G, s: []const u8, x: i32, y: i32) void {
        if (s.len == 0) return;
        const u = w(s);
        _ = TextOutW(self.dc, x, y, u.ptr, @intCast(u.len));
    }
    fn txr(self: G, s: []const u8, right: i32, y: i32) void {
        self.tx(s, right - self.tw(s), y);
    }
    fn txc(self: G, s: []const u8, x: i32, wd: i32, y: i32) void {
        self.tx(s, x + @divTrunc(wd - self.tw(s), 2), y);
    }
    /// Text inside a box: clipped to it, vertically centred, ellipsised, never spilling.
    fn tbox(self: G, s: []const u8, x: i32, y: i32, wd: i32, hh: i32, al: u32) void {
        if (s.len == 0 or wd < 4 or hh < 4) return;
        var r: RECT = .{ .left = x, .top = y, .right = x + wd, .bottom = y + hh };
        const u = w(s);
        _ = DrawTextW(self.dc, u.ptr, @intCast(u.len), &r, al | 0x0004 | 0x0020 | 0x8000 | 0x0800);
    }
    /// Same, wrapped: used when the box is tall enough for more than one line.
    fn tboxWrap(self: G, s: []const u8, x: i32, y: i32, wd: i32, hh: i32, al: u32) void {
        if (s.len == 0 or wd < 4 or hh < 4) return;
        var r: RECT = .{ .left = x, .top = y, .right = x + wd, .bottom = y + hh };
        const u = w(s);
        _ = DrawTextW(self.dc, u.ptr, @intCast(u.len), &r, al | 0x0010 | 0x0800);
    }
    fn box(self: G, x: i32, y: i32, wd: i32, hh: i32, fill: COLORREF, border: ?COLORREF, rad: i32) void {
        const br = CreateSolidBrush(fill);
        const pen = if (border) |c| CreatePen(0, 1, c) else CreatePen(5, 0, fill);
        const ob = SelectObject(self.dc, br);
        const op = SelectObject(self.dc, pen);
        _ = RoundRect(self.dc, x, y, x + wd, y + hh, rad * 2, rad * 2);
        _ = SelectObject(self.dc, ob);
        _ = SelectObject(self.dc, op);
        _ = DeleteObject(br);
        _ = DeleteObject(pen);
    }
    fn line(self: G, x1: i32, y1: i32, x2: i32, y2: i32, c: COLORREF, t: i32) void {
        const pen = CreatePen(0, t, c);
        const op = SelectObject(self.dc, pen);
        _ = MoveToEx(self.dc, x1, y1, null);
        _ = LineTo(self.dc, x2, y2);
        _ = SelectObject(self.dc, op);
        _ = DeleteObject(pen);
    }
};

var exe_dir: ?[260]u16 = null;
var cached: ?*GpBmp = null;

/// Images resolve against the folder the exe lives in, so the document just says a name.
fn loadImage(src: []const u8) ?*GpBmp {
    if (cached) |b| return b;
    var buf: [260]u16 = undefined;
    var name: [260]u16 = undefined;
    const n = MultiByteToWideChar(65001, 0, src.ptr, @intCast(src.len), &name, 255);
    name[@intCast(@max(n, 0))] = 0;
    if (exe_dir == null) {
        const len = GetModuleFileNameW(null, &buf, 260);
        var i: usize = len;
        while (i > 0) : (i -= 1) {
            if (buf[i - 1] == '\\') break;
        }
        buf[i] = 0;
        exe_dir = buf;
    }
    var full: [520]u16 = undefined;
    const dir = exe_dir.?;
    var k: usize = 0;
    while (k < 260 and dir[k] != 0) : (k += 1) full[k] = dir[k];
    var j: usize = 0;
    while (j < 255 and name[j] != 0) : (j += 1) {
        full[k + j] = name[j];
    }
    full[k + j] = 0;
    var bmp: ?*GpBmp = null;
    if (GdipCreateBitmapFromFile(@ptrCast(&full), &bmp) == 0 and bmp != null) {
        cached = bmp;
        return bmp;
    }
    return null;
}

/// Hit regions registered while painting, so what you click is what you see.
const Hit = struct { x: i32, y: i32, wd: i32, hh: i32, node: *ast.Node };
var hits: [48]Hit = undefined;
var n_hits: usize = 0;
var focused_node: ?*ast.Node = null;
var pressed_node: ?*ast.Node = null;
var drag_node: ?*ast.Node = null;

/// Slider geometry: the same padding and track box the paint uses.
fn setSliderFromX(n: *ast.Node, mx: i32, wd: i32) void {
    const lo = fprop(n, "min", 0);
    const hi = fprop(n, "max", 100);
    const step = fprop(n, "step", 1);
    const pad: i32 = @max(8, @divTrunc(wd, 10));
    const bw = @max(wd - 2 * pad, 8);
    const frac = @min(@max(@as(f64, @floatFromInt(mx - pad)) / @as(f64, @floatFromInt(bw)), 0), 1);
    var v = lo + frac * (hi - lo);
    if (step > 0) v = lo + @round((v - lo) / step) * step;
    n.num = @min(@max(v, lo), hi);
    n.num_ready = true;
}

fn fireAction(hwnd: HWND, n: *ast.Node) void {
    const act = n.prop("action") orelse n.text;
    if (result_path_w != null) {
        var buf: [600]u8 = undefined;
        const t = std.fmt.bufPrint(&buf, "action:{s}", .{act}) catch "action:";
        writeResult(t);
        _ = DestroyWindow(hwnd);
        return;
    }
    var buf: [120]u8 = undefined;
    const t = std.fmt.bufPrint(&buf, "FewTiles — {s}", .{act}) catch return;
    var wb: [140]u16 = undefined;
    _ = SetWindowTextW(hwnd, wz(t, &wb));
}

fn addHit(x: i32, y: i32, wd: i32, hh: i32, node: *ast.Node) void {
    if (n_hits >= hits.len) return;
    hits[n_hits] = .{ .x = x, .y = y, .wd = wd, .hh = hh, .node = node };
    n_hits += 1;
}

fn hitAt(x: i32, y: i32) ?*Hit {
    for (hits[0..n_hits]) |*h| {
        if (x >= h.x and x < h.x + h.wd and y >= h.y and y < h.y + h.hh) return h;
    }
    return null;
}

fn fprop(n: *ast.Node, k: []const u8, d: f64) f64 {
    const v = n.prop(k) orelse return d;
    return std.fmt.parseFloat(f64, v) catch d;
}

fn drawNode(g: G, n: *ast.Node, x: i32, y: i32, wd: i32, hh: i32) void {
    // every tile is a rounded, bordered box; controls paint their own box, data tiles
    // get this shell, annotations (label, divider) stay bare
    const shell = switch (n.kind) {
        .divider => false,
        else => true,
    };
    if (shell) {
        g.box(x, y, wd, hh, C_alt, C_border, 8);
    }
    // padding is a fraction of the box, so it scales with the cell
    const pad: i32 = if (shell) @max(8, @divTrunc(hh, 10)) else @max(4, @divTrunc(wd, 24));
    const bx = x + pad;
    const by = y + pad;
    const bw = @max(wd - 2 * pad, 8);
    const bh = @max(hh - 2 * pad, 8);
    const mid = by + @divTrunc(bh, 2);

    switch (n.kind) {
        .label => {
            // one thing: show text. Options are just where it sits and whether it wraps.
            // centred is the default; corner (top-left) is the opt-in.
            const size = n.prop("size") orelse "body";
            var f: usize = if (std.mem.eql(u8, size, "display"))
                F_BIG
            else if (std.mem.eql(u8, size, "heading"))
                F_TITLE
            else if (std.mem.eql(u8, size, "caption"))
                F_CAP
            else
                F_BODY;
            const lh = [4]i32{ 16, 20, 22, 34 };
            while (f > F_CAP and hh < lh[f] + 8) f -= 1;
            const room = hh - 8;
            g.font(f);
            g.col(if (n.prop("tone")) |t| (if (std.mem.eql(u8, t, "muted")) C_muted else C_text) else C_text);

            const centred = !std.mem.eql(u8, n.prop("align") orelse "center", "corner");
            const wraps = !std.mem.eql(u8, n.prop("wrap") orelse "true", "false");
            const u = w(n.text);
            if (u.len == 0) return;

            // measure first: a wrapped text decides its own height, then we place it
            var calc: RECT = .{ .left = 0, .top = 0, .right = wd - 2 * pad, .bottom = 0 };
            const fm: u32 = (if (centred) @as(u32, 0x0001) else @as(u32, 0x0000)) | 0x0010 | 0x0800 | 0x0400; // WRAP+NOPREFIX+CALCRECT
            _ = DrawTextW(g.dc, u.ptr, @intCast(u.len), &calc, fm);
            const mh = calc.bottom;
            const fits = mh <= room;

            if (fits) {
                const top = if (centred) y + pad + @divTrunc(room - mh, 2) else y + pad;
                var r: RECT = .{ .left = x + pad, .top = top, .right = x + wd - pad, .bottom = top + mh };
                _ = DrawTextW(g.dc, u.ptr, @intCast(u.len), &r, (if (centred) @as(u32, 0x0001) else @as(u32, 0x0000)) | 0x0010 | 0x0800);
            } else if (wraps) {
                // clip inside the box, last visible line ellipsised
                var r: RECT = .{ .left = x + pad, .top = y + pad, .right = x + wd - pad, .bottom = y + pad + room };
                _ = DrawTextW(g.dc, u.ptr, @intCast(u.len), &r, (if (centred) @as(u32, 0x0001) else @as(u32, 0x0000)) | 0x0010 | 0x8000 | 0x0800);
            } else {
                // single line, ellipsised, vertically centred in the box
                g.tbox(n.text, x + pad, y + pad, wd - 2 * pad, room, if (centred) 0x0001 else 0);
            }
        },
        .input, .textarea => {
            const focused = focused_node == n;
            g.box(bx, by + 2, bw, bh - 4, C_alt, if (focused) C_accent else C_border, 6);
            g.font(F_BODY);
            const typed = n.buf[0..n.buf_len];
            const shown = if (typed.len > 0) typed else (n.prop("value") orelse n.prop("placeholder") orelse "");
            g.col(if (typed.len > 0 or n.prop("value") != null) C_text else C_muted);
            if (std.mem.eql(u8, n.prop("type") orelse "text", "password") and (typed.len > 0 or n.prop("value") != null)) {
                var mask: [64]u8 = undefined;
                const mlen = @min(shown.len, 64);
                @memset(mask[0..mlen], '*');
                g.tbox(mask[0..mlen], bx + 10, by + 2, bw - 20, bh - 4, 0);
            } else {
                g.tbox(shown, bx + 10, by + 2, bw - 20, bh - 4, 0);
            }
            if (focused) {
                // caret just after what has been typed in this session
                const cw2 = if (typed.len > 0) g.tw(typed) else 0;
                const cx = bx + 10 + cw2 + 1;
                g.line(cx, mid - 9, cx, mid + 9, C_accent, 1);
            }
            addHit(x, y, wd, hh, n);
        },
        .button => {
            const bpad: i32 = @max(3, @divTrunc(hh, 16));
            const bx2 = x + bpad;
            const by2 = y + bpad;
            const bw2 = wd - 2 * bpad;
            const bh2 = hh - 2 * bpad;
            const variant = n.prop("variant") orelse "secondary";
            const primary = std.mem.eql(u8, variant, "primary");
            const danger = std.mem.eql(u8, variant, "danger");
            const ghost = std.mem.eql(u8, variant, "ghost");
            const fill: COLORREF = if (primary) C_accent else if (danger) C_danger else if (ghost) C_surface else C_alt;
            const disabled = std.mem.eql(u8, n.prop("disabled") orelse "false", "true");
            const down = pressed_node == n and !disabled;
            const f2: COLORREF = if (disabled) C_alt else if (down) C_border else fill;
            g.box(bx2 + (if (down and !primary) @as(i32, 1) else 0), by2 + (if (down and !primary) @as(i32, 1) else 0), bw2, bh2, f2, if (primary or danger or ghost or disabled) null else C_border, 7);
            g.font(F_TITLE);
            g.col(if (disabled) C_muted else if (primary or danger) C_surface else C_text);
            g.tbox(n.text, bx2 + 6, by2, bw2 - 12, bh2, 0x0001);
            if (!disabled) addHit(x, y, wd, hh, n);
        },
        .slider => {
            const lo = fprop(n, "min", 0);
            const hi = fprop(n, "max", 100);
            if (!n.num_ready) {
                n.num = fprop(n, "value", lo);
                n.num_ready = true;
            }
            const v = n.num;
            const frac: f64 = if (hi > lo) @min(@max((v - lo) / (hi - lo), 0), 1) else 0;
            const ty = mid;
            g.line(bx, ty, bx + bw, ty, C_track, 4);
            const txp = bx + @as(i32, @intFromFloat(frac * @as(f64, @floatFromInt(bw))));
            g.line(bx, ty, txp, ty, C_accent, 4);
            const br = CreateSolidBrush(C_text);
            const pen = CreatePen(5, 0, C_text);
            const ob = SelectObject(g.dc, br);
            const op = SelectObject(g.dc, pen);
            _ = Ellipse(g.dc, txp - 6, ty - 6, txp + 6, ty + 6);
            _ = SelectObject(g.dc, ob);
            _ = SelectObject(g.dc, op);
            _ = DeleteObject(br);
            _ = DeleteObject(pen);
            addHit(x, y, wd, hh, n);
        },
        .toggle => {
            // one thing: a switch. No text — a label is its own component.
            if (!n.num_ready) {
                n.num = if (std.mem.eql(u8, n.prop("value") orelse "false", "true")) 1 else 0;
                n.num_ready = true;
            }
            const on = n.num > 0.5;
            // the pill scales with the tile but keeps a sane aspect
            const tw = @min(@max(@divTrunc(bw, 2), 34), 64);
            const th = @min(@max(@divTrunc(bh, 2), 18), 34);
            const px = bx + @divTrunc(bw - tw, 2);
            const py = mid - @divTrunc(th, 2);
            g.box(px, py, tw, th, if (on) C_accent else C_track, if (on) null else C_border, @divTrunc(th, 2));
            const kr = @divTrunc(th, 2) - 3;
            const kx = px + (if (on) tw - @divTrunc(th, 2) else @divTrunc(th, 2));
            const br = CreateSolidBrush(if (on) C_surface else C_muted);
            const pen = CreatePen(5, 0, if (on) C_surface else C_muted);
            const ob = SelectObject(g.dc, br);
            const op = SelectObject(g.dc, pen);
            _ = Ellipse(g.dc, kx - kr, mid - kr, kx + kr, mid + kr);
            _ = SelectObject(g.dc, ob);
            _ = SelectObject(g.dc, op);
            _ = DeleteObject(br);
            _ = DeleteObject(pen);
            addHit(x, y, wd, hh, n);
        },
        .checkbox => {
            // one thing: a check box. No text.
            if (!n.num_ready) {
                n.num = if (std.mem.eql(u8, n.prop("checked") orelse "false", "true")) 1 else 0;
                n.num_ready = true;
            }
            const on = n.num > 0.5;
            const s: i32 = @min(@max(@min(bw, bh), 18), 40);
            const px = bx + @divTrunc(bw - s, 2);
            const py = mid - @divTrunc(s, 2);
            g.box(px, py, s, s, if (on) C_accent else C_track, if (on) null else C_border, 4);
            if (on) {
                // tick: two strokes inside the box
                g.line(px + @divTrunc(s, 4), py + @divTrunc(s, 2), px + @divTrunc(s, 2) - 1, py + @divTrunc(s * 3, 4), C_surface, @max(2, @divTrunc(s, 8)));
                g.line(px + @divTrunc(s, 2) - 1, py + @divTrunc(s * 3, 4), px + @divTrunc(s * 3, 4), py + @divTrunc(s, 4), C_surface, @max(2, @divTrunc(s, 8)));
            }
            addHit(x, y, wd, hh, n);
        },
        .radio => {
            // one thing: pick one of a group (options are item children)
            if (!n.num_ready) {
                n.num = 0;
                if (n.prop("value")) |want| {
                    for (n.children, 0..) |it, i| {
                        if (std.mem.eql(u8, it.text, want)) n.num = @floatFromInt(i);
                    }
                }
                n.num_ready = true;
            }
            const rows: i32 = @intCast(@max(n.children.len, 1));
            const rh: i32 = @divTrunc(bh, rows);
            const s: i32 = @min(@max(@divTrunc(rh, 2), 14), 22);
            for (n.children, 0..) |it, i| {
                if (it.dropped or it.kind != .item) continue;
                const ry = by + @as(i32, @intCast(i)) * rh + @divTrunc(rh, 2);
                const on = n.num == @as(f64, @floatFromInt(i));
                g.box(bx, ry - @divTrunc(s, 2), s, s, C_track, if (on) C_accent else C_border, @divTrunc(s, 2));
                if (on) {
                    const cx = bx + @divTrunc(s, 2);
                    const r2 = @max(2, @divTrunc(s, 4));
                    const br = CreateSolidBrush(C_accent);
                    const ob = SelectObject(g.dc, br);
                    _ = Ellipse(g.dc, cx - r2, ry - r2, cx + r2, ry + r2);
                    _ = SelectObject(g.dc, ob);
                    _ = DeleteObject(br);
                }
                g.font(F_BODY);
                g.col(C_text);
                g.tbox(it.text, bx + s + 8, ry - @divTrunc(rh, 2), bw - s - 12, rh, 0);
            }
            addHit(x, y, wd, hh, n);
        },
        .select => {
            // shows one option; a click steps to the next one
            const nopt: i32 = @intCast(n.children.len);
            if (!n.num_ready) {
                n.num = 0;
                if (n.prop("value")) |want| {
                    for (n.children, 0..) |it, i| {
                        if (std.mem.eql(u8, it.text, want)) n.num = @floatFromInt(i);
                    }
                }
                n.num_ready = true;
            }
            const cur: []const u8 = if (nopt > 0 and n.num >= 0 and n.num < @as(f64, @floatFromInt(nopt)))
                n.children[@intFromFloat(n.num)].text
            else
                (n.prop("value") orelse n.prop("placeholder") orelse n.text);
            g.box(bx, by + 2, bw, bh - 4, C_alt, C_border, 6);
            g.font(F_BODY);
            g.col(if (cur.len > 0 and nopt > 0) C_text else C_muted);
            g.tbox(cur, bx + 10, by + 2, bw - 32, bh - 4, 0);
            g.col(C_muted);
            g.tbox("\u{25be}", bx + bw - 22, by + 2, 16, bh - 4, 0x0001);
            if (nopt > 0) addHit(x, y, wd, hh, n);
        },
        .progress => {
            // one thing: a bar. Track + fill, nothing else.
            const lo = 0.0;
            const hi = fprop(n, "max", 1);
            const v = fprop(n, "value", 0);
            const frac: f64 = if (hi > lo) @min(@max((v - lo) / (hi - lo), 0), 1) else 0;
            const h: i32 = @max(6, @min(@divTrunc(bh, 3), 18));
            g.box(bx, mid - @divTrunc(h, 2), bw, h, C_track, null, @divTrunc(h, 2));
            const fw = @as(i32, @intFromFloat(frac * @as(f64, @floatFromInt(bw))));
            if (fw > h) g.box(bx, mid - @divTrunc(h, 2), fw, h, C_accent, null, @divTrunc(h, 2));
        },
        .circle => {
            // one thing: progress as a ring. No text.
            const lo = 0.0;
            const hi = fprop(n, "max", 100);
            const v = fprop(n, "value", 0);
            const frac: f64 = if (hi > lo) @min(@max((v - lo) / (hi - lo), 0), 1) else 0;
            const r = @divTrunc(@min(bw, bh) - 6, 2);
            const cx = bx + @divTrunc(bw, 2);
            const cy = mid;
            const t = @max(3, @divTrunc(r, 7));
            var pen = CreatePen(0, t, C_alt);
            var op = SelectObject(g.dc, pen);
            _ = Arc(g.dc, cx - r, cy - r, cx + r, cy + r, cx + r, cy, cx - r, cy);
            _ = SelectObject(g.dc, op);
            _ = DeleteObject(pen);
            if (frac > 0.001) {
                const turns = 2.0 * std.math.pi * frac;
                const sx: i32 = cx + @as(i32, @intFromFloat(@as(f64, @floatFromInt(r)) * @cos(-std.math.pi / 2.0 + turns)));
                const sy: i32 = cy + @as(i32, @intFromFloat(@as(f64, @floatFromInt(r)) * @sin(-std.math.pi / 2.0 + turns)));
                pen = CreatePen(0, t, C_accent);
                op = SelectObject(g.dc, pen);
                _ = Arc(g.dc, cx - r, cy - r, cx + r, cy + r, sx, sy, cx, cy - r);
                _ = SelectObject(g.dc, op);
                _ = DeleteObject(pen);
            }
        },
        .infobar => {
            // one thing: a bar reporting a value against its max. No text.
            const lo = fprop(n, "min", 0);
            const hi = fprop(n, "max", 100);
            const v = fprop(n, "value", 0);
            const frac: f64 = if (hi > lo) @min(@max((v - lo) / (hi - lo), 0), 1) else 0;
            const h: i32 = @max(5, @min(@divTrunc(bh, 4), 14));
            g.box(bx, mid - @divTrunc(h, 2), bw, h, C_track, null, @divTrunc(h, 2));
            const fw = @as(i32, @intFromFloat(frac * @as(f64, @floatFromInt(bw))));
            if (fw > h) g.box(bx, mid - @divTrunc(h, 2), fw, h, C_green, null, @divTrunc(h, 2));
        },
        .image => {
            // one thing: show the picture. If the file is missing, say so in the box.
            var drawn = false;
            if (n.prop("src")) |src| {
                if (loadImage(src)) |bmp| {
                    var iw: u32 = 0;
                    var ih: u32 = 0;
                    _ = GdipGetImageWidth(bmp, &iw);
                    _ = GdipGetImageHeight(bmp, &ih);
                    if (iw > 0 and ih > 0) {
                        const fx = @as(f64, @floatFromInt(bw)) / @as(f64, @floatFromInt(iw));
                        const fy = @as(f64, @floatFromInt(bh)) / @as(f64, @floatFromInt(ih));
                        const contain = std.mem.eql(u8, n.prop("fit") orelse "cover", "contain");
                        const f = if (contain) @min(fx, fy) else @max(fx, fy);
                        const dw: i32 = @intFromFloat(@as(f64, @floatFromInt(iw)) * f);
                        const dh: i32 = @intFromFloat(@as(f64, @floatFromInt(ih)) * f);
                        const dx = bx + @divTrunc(bw - dw, 2);
                        const dy = by + @divTrunc(bh - dh, 2);
                        var gfx: ?*GpGfx = null;
                        if (GdipCreateFromHDC(g.dc, &gfx) == 0) {
                            if (gfx) |gg| {
                                const clip: RECT = .{ .left = bx, .top = by, .right = bx + bw, .bottom = by + bh };
                                _ = GdipSetClipRectI(gg, clip.left, clip.top, clip.right - clip.left, clip.bottom - clip.top, 1);
                                _ = GdipDrawImageRectI(gg, bmp, dx, dy, dw, dh);
                                _ = GdipDeleteGraphics(gg);
                            }
                        }
                        drawn = true;
                    }
                }
            }
            if (!drawn) {
                g.font(F_CAP);
                g.col(C_muted);
                g.tbox(n.prop("alt") orelse n.prop("src") orelse "image", bx, by, bw, bh, 0x0001);
            }
        },
        .divider => {
            const vert = std.mem.eql(u8, n.prop("orient") orelse "h", "v");
            if (vert) {
                g.line(x + @divTrunc(wd, 2), by, x + @divTrunc(wd, 2), by + bh, C_border, 1);
            } else {
                g.line(bx, mid, bx + bw, mid, C_border, 1);
            }
        },
        .list => {
            // one thing: a column of list items. Prefix comes from the list type.
            const kind = n.prop("type") orelse "plain";
            const nrow: i32 = @max(@as(i32, @intCast(n.children.len)), 1);
            const row_h: i32 = @min(@max(@divTrunc(bh, nrow), 18), 34);
            for (n.children, 0..) |*it, i| {
                if (it.dropped or it.kind != .item) continue;
                const ry = by + @as(i32, @intCast(i)) * row_h;
                if (ry + row_h > by + bh + 2) break;
                const cu: i32 = @divTrunc(row_h, 2);
                if (std.mem.eql(u8, kind, "numbered")) {
                    var numb: [16]u8 = undefined;
                    const num = std.fmt.bufPrint(&numb, "{d}.", .{i + 1}) catch "";
                    g.font(F_CAP);
                    g.col(C_muted);
                    g.tbox(num, bx, ry, 22, row_h, 0);
                } else if (std.mem.eql(u8, kind, "checkbox")) {
                    if (!it.num_ready) {
                        it.num = if (std.mem.eql(u8, it.prop("checked") orelse "false", "true")) 1 else 0;
                        it.num_ready = true;
                    }
                    const s: i32 = @min(@max(row_h - 8, 14), 22);
                    g.box(bx, ry + cu - @divTrunc(s, 2), s, s, if (it.num > 0.5) C_accent else C_track, if (it.num > 0.5) null else C_border, 4);
                } else {
                    const r: i32 = @max(2, @divTrunc(row_h, 8));
                    const br = CreateSolidBrush(C_muted);
                    const ob = SelectObject(g.dc, br);
                    _ = Ellipse(g.dc, bx, ry + cu - r, bx + 2 * r, ry + cu + r);
                    _ = SelectObject(g.dc, ob);
                    _ = DeleteObject(br);
                }
                g.font(F_BODY);
                g.col(C_text);
                const tx0: i32 = bx + @as(i32, if (std.mem.eql(u8, kind, "plain")) 16 else 26);
                if (it.prop("meta")) |m| {
                    g.col(C_muted);
                    g.tbox(m, bx + bw - 70, ry, 70, row_h, 0x0002);
                }
                g.col(C_text);
                g.tbox(it.text, tx0, ry, bx + bw - tx0 - @as(i32, if (it.prop("meta") != null) 76 else 0), row_h, 0);
            }
            if (std.mem.eql(u8, kind, "checkbox")) addHit(x, y, wd, hh, n);
        },
        .item => {},
    }
}

const App = struct {
    doc: ast.Doc = .{},
    res: layout.Result = .{},
};
var app: App = .{};
var fonts: [4]HGDIOBJ = undefined;

fn draw(hwnd: HWND, dc: HDC) void {
    var g = G{ .dc = dc, .fonts = fonts };
    _ = SetBkMode(dc, 1);
    n_hits = 0;

    var cr: RECT = undefined;
    _ = GetClientRect(hwnd, &cr);
    const surf: ast.Surface = .{ .width = cr.right - cr.left, .height = cr.bottom - cr.top };

    // resize is the only scaling: recompute the cell from the window every paint
    app.res = layout.pack(&app.doc, surf);

    const bg = CreateSolidBrush(C_bg);
    _ = FillRect(dc, &cr, bg);
    _ = DeleteObject(bg);

    const cell = app.res.cell_px;
    const half = @divTrunc(ast.GAP, 2);

    for (app.doc.panels) |p| {
        if (p.dropped) continue;
        const px = app.res.origin_x + @as(i32, p.cx) * cell + half;
        const py = app.res.origin_y + @as(i32, p.cy) * cell + half;
        const pw = @as(i32, p.cw) * cell - ast.GAP;
        const ph = @as(i32, p.ch) * cell - ast.GAP;

        g.box(px, py, pw, ph, C_surface, C_border, 10);

        // one grid, one pitch: a component sits on the same cells as the panel that
        // holds it. No per-panel cell is recomputed.
        for (p.children) |*c| {
            if (c.dropped) continue;
            drawNode(g, c, px + @as(i32, c.cx) * cell, py + @as(i32, c.cy) * cell, @as(i32, c.cw) * cell - ast.GAP, @as(i32, c.ch) * cell - ast.GAP);
        }
    }
}

const WM_DESTROY: u32 = 0x0002;
const WM_CLOSE: u32 = 0x0010;
const WM_SIZE: u32 = 0x0005;
const WM_PAINT: u32 = 0x000F;
const WM_ERASEBKGND: u32 = 0x0014;
const WM_KEYDOWN: u32 = 0x0100;
const WM_CHAR: u32 = 0x0102;
const WM_LBUTTONDOWN: u32 = 0x0201;
const WM_LBUTTONUP: u32 = 0x0202;
const WM_MOUSEMOVE: u32 = 0x0200;

fn wndproc(hwnd: HWND, msg: u32, wp: usize, lp: isize) callconv(.c) isize {
    switch (msg) {
        WM_PAINT => {
            var ps: PAINTSTRUCT = undefined;
            const dc = BeginPaint(hwnd, &ps);
            draw(hwnd, dc);
            _ = EndPaint(hwnd, &ps);
            return 0;
        },
        WM_SIZE => {
            _ = InvalidateRect(hwnd, null, 0);
            return 0;
        },
        WM_ERASEBKGND => return 1,
        WM_LBUTTONDOWN => {
            const x: i32 = @intCast(lp & 0xFFFF);
            const y: i32 = @intCast((lp >> 16) & 0xFFFF);
            if (hitAt(x, y)) |h| {
                if (h.node.kind == .input or h.node.kind == .textarea) {
                    focused_node = h.node;
                    _ = SetFocus(hwnd);
                } else if (h.node.kind == .button) {
                    pressed_node = h.node;
                    focused_node = null;
                } else if (h.node.kind == .list) {
                    const nrow: i32 = @intCast(@max(h.node.children.len, 1));
                    const rh: i32 = @min(@max(@divTrunc(h.hh, nrow), 18), 34);
                    const row = @min(@max(@divTrunc(y - h.y, rh), 0), nrow - 1);
                    const idx: usize = @intCast(row);
                    if (idx < h.node.children.len) {
                        const it = &h.node.children[idx];
                        if (it.kind == .item) {
                            it.num = if (it.num > 0.5) 0 else 1;
                            it.num_ready = true;
                        }
                    }
                    focused_node = null;
                } else if (h.node.kind == .select) {
                    const nopt: i32 = @intCast(h.node.children.len);
                    if (nopt > 0) {
                        const cur: i32 = @intFromFloat(h.node.num);
                        h.node.num = @floatFromInt(@mod(cur + 1, nopt));
                    }
                    h.node.num_ready = true;
                    focused_node = null;
                } else if (h.node.kind == .radio) {
                    const rows: i32 = @intCast(@max(h.node.children.len, 1));
                    const rh: i32 = @divTrunc(h.hh, rows);
                    const row: i32 = @divTrunc(y - h.y, rh);
                    h.node.num = @floatFromInt(@min(@max(row, 0), rows - 1));
                    h.node.num_ready = true;
                    focused_node = null;
                } else if (h.node.kind == .checkbox) {
                    h.node.num = if (h.node.num > 0.5) 0 else 1;
                    h.node.num_ready = true;
                    focused_node = null;
                } else if (h.node.kind == .toggle) {
                    h.node.num = if (h.node.num > 0.5) 0 else 1;
                    h.node.num_ready = true;
                    focused_node = null;
                } else if (h.node.kind == .slider) {
                    drag_node = h.node;
                    setSliderFromX(h.node, x - h.x, h.wd);
                    _ = SetCapture(hwnd);
                    focused_node = null;
                } else {
                    focused_node = null;
                }
            } else {
                focused_node = null;
            }
            _ = InvalidateRect(hwnd, null, 0);
            return 0;
        },
        WM_MOUSEMOVE => {
            if (drag_node) |n| {
                const x: i32 = @intCast(lp & 0xFFFF);
                for (hits[0..n_hits]) |h| {
                    if (h.node == n) {
                        setSliderFromX(n, x - h.x, h.wd);
                        break;
                    }
                }
                _ = InvalidateRect(hwnd, null, 0);
            }
            return 0;
        },
        WM_LBUTTONUP => {
            if (drag_node) |_| {
                drag_node = null;
                _ = ReleaseCapture();
                _ = InvalidateRect(hwnd, null, 0);
                return 0;
            }
            if (pressed_node) |n| {
                pressed_node = null;
                const x: i32 = @intCast(lp & 0xFFFF);
                const y: i32 = @intCast((lp >> 16) & 0xFFFF);
                if (hitAt(x, y)) |h| {
                    if (h.node == n) fireAction(hwnd, n);
                }
                _ = InvalidateRect(hwnd, null, 0);
            }
            return 0;
        },
        WM_CHAR => {
            const ch: u32 = @intCast(wp & 0xFFFF);
            if (focused_node) |n| {
                if (ch == 8) {
                    if (n.buf_len > 0) n.buf_len -= 1;
                } else if (ch >= 32 and ch < 127) {
                    if (n.buf_len < n.buf.len - 1) {
                        n.buf[n.buf_len] = @intCast(ch);
                        n.buf_len += 1;
                    }
                }
                _ = InvalidateRect(hwnd, null, 0);
            }
            return 0;
        },
        WM_KEYDOWN => {
            if (wp == 0x1B) {
                if (focused_node != null) {
                    focused_node = null;
                    _ = InvalidateRect(hwnd, null, 0);
                } else {
                    writeResult("closed");
                    _ = DestroyWindow(hwnd);
                }
                return 0;
            }
        },
        WM_CLOSE => {
            writeResult("closed");
            _ = DestroyWindow(hwnd);
            return 0;
        },
        WM_DESTROY => {
            PostQuitMessage(0);
            return 0;
        },
        else => {},
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

pub fn main() !void {
    _ = SetProcessDpiAwarenessContext(@ptrFromInt(@as(usize, @bitCast(@as(isize, -4)))));
    var gptok: usize = 0;
    var gpsi: GpStartup = .{};
    _ = GdiplusStartup(&gptok, &gpsi, null);
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();

    var src: []const u8 = doc_src;
    var argc: i32 = 0;
    const argv = CommandLineToArgvW(GetCommandLineW(), &argc);
    if (argc >= 2 and argv[1][0] != 0) {
        src = readDocFile(a, argv[1]) catch src;
    }
    if (argc >= 3 and argv[2][0] != 0) {
        result_path_w = argv[2];
    }
    var doc = try parse.parse(a, src);
    doc.diags = try lint.lint(a, &doc);
    app.doc = doc;

    var fb: [64]u16 = undefined;
    const face = wz("Segoe UI", &fb);
    fonts[F_CAP] = CreateFontW(-12, 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 5, 0, face);
    fonts[F_BODY] = CreateFontW(-14, 0, 0, 0, 400, 0, 0, 0, 1, 0, 0, 5, 0, face);
    fonts[F_TITLE] = CreateFontW(-16, 0, 0, 0, 600, 0, 0, 0, 1, 0, 0, 5, 0, face);
    fonts[F_BIG] = CreateFontW(-26, 0, 0, 0, 700, 0, 0, 0, 1, 0, 0, 5, 0, face);

    var cb: [64]u16 = undefined;
    const cls = wz("FewTiles", &cb);
    var tb: [64]u16 = undefined;
    const title = wz("FewTiles", &tb);

    const inst = GetModuleHandleW(null);
    var wc = std.mem.zeroes(WNDCLASSEXW);
    wc.cbSize = @sizeOf(WNDCLASSEXW);
    wc.lpfnWndProc = @ptrCast(&wndproc);
    wc.hInstance = inst;
    wc.hCursor = LoadCursorW(null, @ptrFromInt(32512));
    wc.lpszClassName = cls;
    _ = RegisterClassExW(&wc);

    // default window: the natural size of the declared grid at 64px per cell
    const ww: i32 = @as(i32, doc.grid.cols) * ast.BASE_CELL;
    const wh: i32 = @as(i32, doc.grid.rows) * ast.BASE_CELL;

    const hwnd = CreateWindowExW(
        0,
        cls,
        title,
        0x00CF0000 | 0x10000000, // WS_OVERLAPPEDWINDOW | WS_VISIBLE: resizable on purpose
        @divTrunc(GetSystemMetrics(0) - ww, 2),
        @divTrunc(GetSystemMetrics(1) - wh, 2),
        ww,
        wh,
        null,
        null,
        inst,
        null,
    );
    if (@intFromPtr(hwnd) == 0) return;
    _ = ShowWindow(hwnd, 5);
    _ = UpdateWindow(hwnd);

    // FEWTILES_TYPETEST=1 clicks the first input and types "hi" through the real
    // message path, so the field can be verified without a human at the keyboard.
    var envb: [8]u16 = undefined;
    var nb: [32]u16 = undefined;
    if (GetEnvironmentVariableW(wz("FEWTILES_TYPETEST", &nb), &envb, envb.len) > 0 and envb[0] == '1') {
        for (hits[0..n_hits]) |h| {
            if (h.node.kind != .input and h.node.kind != .textarea) continue;
            const cx: i32 = h.x + @divTrunc(h.wd, 2);
            const cy: i32 = h.y + @divTrunc(h.hh, 2);
            const lp: isize = @intCast((cy << 16) | (cx & 0xFFFF));
            _ = SendMessageW(hwnd, WM_LBUTTONDOWN, 1, lp);
            for ("hi") |ch| _ = SendMessageW(hwnd, WM_CHAR, ch, 0);
            break;
        }
    }

    // FEWTILES_AUTOCLICK=1 presses the first button through the real message path
    if (GetEnvironmentVariableW(wz("FEWTILES_AUTOCLICK", &nb), &envb, envb.len) > 0 and envb[0] == '1') {
        for (hits[0..n_hits]) |h| {
            if (h.node.kind != .button) continue;
            const cx: i32 = h.x + @divTrunc(h.wd, 2);
            const cy: i32 = h.y + @divTrunc(h.hh, 2);
            const lp: isize = @intCast((cy << 16) | (cx & 0xFFFF));
            _ = SendMessageW(hwnd, WM_LBUTTONDOWN, 1, lp);
            _ = SendMessageW(hwnd, WM_LBUTTONUP, 0, lp);
            break;
        }
    }

    var msg: MSG = undefined;
    while (GetMessageW(&msg, null, 0, 0) > 0) {
        _ = TranslateMessage(&msg);
        _ = DispatchMessageW(&msg);
    }
}
