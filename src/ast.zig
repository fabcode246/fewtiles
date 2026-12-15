// FewTiles — the model. Two authorable things: a component and a panel that holds
// components. A panel is a container with a span; it has no opinion about what is inside it.
const std = @import("std");

pub const BASE_CELL: i32 = 64;
pub const MIN_GRID: u8 = 2;
/// visual seam between two neighbours. Components are inset GAP/2 per side of their cell
/// rect and the cell grows by GAP so the composition still sums to the window edge.
pub const GAP: i32 = 4;

/// The prebaked primitives. `item` is the only one that cannot stand alone: it exists
/// inside a `list`.
pub const Kind = enum {
    label,
    input,
    textarea,
    button,
    slider,
    toggle,
    checkbox,
    radio,
    select,
    progress,
    circle,
    infobar,
    image,
    divider,
    list,
    item,
};

pub fn kindFromName(s: []const u8) ?Kind {
    return std.meta.stringToEnum(Kind, s);
}

/// Options a primitive accepts, and the values they accept. An option not listed here is
/// dropped; a value not listed is rejected.
pub const OptSpec = struct { name: []const u8, values: []const []const u8 = &.{} };

pub const Span = struct {
    w: u8 = 1,
    h: u8 = 1,
};

pub const Prop = struct { key: []const u8, val: []const u8 };

pub const Node = struct {
    kind: Kind,
    span: Span = .{ .w = 0, .h = 0 },
    text: []const u8 = "",
    props: []Prop = &.{},
    children: []Node = &.{},
    line: u32 = 0,
    dropped: bool = false,
    /// cell rectangle inside the surface, filled by layout
    cx: u8 = 0,
    cy: u8 = 0,
    cw: u8 = 0,
    ch: u8 = 0,
    /// typed text, owned by the host after the first edit
    buf: [64]u8 = std.mem.zeroes([64]u8),
    buf_len: u8 = 0,
    /// live numeric value for slider-like controls; seeded from the document once
    num: f64 = 0,
    num_ready: bool = false,

    pub fn prop(self: Node, key: []const u8) ?[]const u8 {
        for (self.props) |p| if (std.mem.eql(u8, p.key, key)) return p.val;
        return null;
    }
    pub fn name(self: Node) []const u8 {
        return @tagName(self.kind);
    }
};

/// Per-kind option vocabulary. `values` empty means a free string or number.
pub fn optionsFor(k: Kind) []const OptSpec {
    return switch (k) {
        .label => &.{
            .{ .name = "size", .values = &.{ "caption", "body", "heading", "display" } },
            .{ .name = "align", .values = &.{ "center", "corner" } },
            .{ .name = "wrap", .values = &.{ "true", "false" } },
            .{ .name = "tone", .values = &.{ "muted", "normal" } },
        },
        .input => &.{
            .{ .name = "type", .values = &.{ "text", "password", "number", "email" } },
            .{ .name = "placeholder" },
            .{ .name = "value" },
        },
        .textarea => &.{ .{ .name = "placeholder" }, .{ .name = "value" }, .{ .name = "rows" } },
        .button => &.{
            .{ .name = "variant", .values = &.{ "primary", "secondary", "ghost", "danger" } },
            .{ .name = "action" },
            .{ .name = "disabled", .values = &.{ "true", "false" } },
        },
        .slider => &.{
            .{ .name = "orient", .values = &.{ "h", "v" } },
            .{ .name = "min" },
            .{ .name = "max" },
            .{ .name = "step" },
            .{ .name = "value" },
            .{ .name = "unit" },
        },
        .toggle => &.{.{ .name = "value", .values = &.{ "true", "false" } }},
        .checkbox => &.{.{ .name = "checked", .values = &.{ "true", "false" } }},
        .radio => &.{.{ .name = "value" }},
        .select => &.{.{ .name = "value" }, .{ .name = "placeholder" }},
        .progress => &.{.{ .name = "value" }, .{ .name = "max" }},
        .circle => &.{.{ .name = "value" }, .{ .name = "max" }, .{ .name = "label" }},
        .infobar => &.{.{ .name = "value" }, .{ .name = "max" }, .{ .name = "unit" }},
        .image => &.{.{ .name = "src" }, .{ .name = "alt" }, .{ .name = "fit", .values = &.{ "cover", "contain" } }},
        .divider => &.{.{ .name = "orient", .values = &.{ "h", "v" } }},
        .list => &.{.{ .name = "type", .values = &.{ "plain", "numbered", "checkbox" } }},
        .item => &.{.{ .name = "checked", .values = &.{ "true", "false" } }, .{ .name = "meta" }},
    };
}

pub const Panel = struct {
    span: Span = .{ .w = 0, .h = 0 },
    children: []Node = &.{},
    line: u32 = 0,
    dropped: bool = false,
    cx: u8 = 0,
    cy: u8 = 0,
    cw: u8 = 0,
    ch: u8 = 0,
};

pub const Rule = enum { syntax, bad_grid, span_out_of_grid, panel_empty, panel_budget, child_out_of_panel, unknown_component, bad_option, orphan_item, list_child };

pub const Diag = struct { line: u32, rule: Rule, msg: []const u8, hard: bool = false };

/// The grid the model declares: columns x rows, both even, at least 2x2.
pub const Grid = struct {
    cols: u8 = 0,
    rows: u8 = 0,

    pub fn valid(self: Grid) bool {
        return self.cols >= MIN_GRID and self.rows >= MIN_GRID and
            self.cols % 2 == 0 and self.rows % 2 == 0 and self.cols <= 64 and self.rows <= 64;
    }
};

pub const Doc = struct {
    grid: Grid = .{},
    theme: []const u8 = "",
    panels: []Panel = &.{},
    diags: []Diag = &.{},
    rejected: bool = false,
};

/// Window size in pixels, from which the cell is derived. This is the only scaling there is.
pub const Surface = struct {
    width: i32 = 0,
    height: i32 = 0,

    /// One square size for both axes so cells stay square. The composition scales with
    /// the window; it never reflows and nothing merges.
    pub fn cell(self: Surface, g: Grid) i32 {
        if (g.cols == 0 or g.rows == 0) return BASE_CELL;
        // + GAP on both axes: after each component loses GAP to its seams the inks still
        // sum to the window, which is what "grow them to adjust for the gap" means.
        const by_w = @divTrunc(self.width + GAP, @as(i32, g.cols));
        const by_h = @divTrunc(self.height + GAP, @as(i32, g.rows));
        return @max(@min(by_w, by_h), GAP + 1);
    }
};
