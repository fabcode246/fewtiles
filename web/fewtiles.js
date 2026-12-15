// FewTiles — FTML kernel, web build.
// Same rules as the native renderer: declared even grid, square cells from the
// surface, whole composition centred, first-fit row-major packing, nothing else.

export const GAP = 4;
export const BASE_CELL = 64;
export const MIN_GRID = 2;

export const KINDS = ['label', 'input', 'textarea', 'button', 'slider', 'toggle', 'checkbox', 'radio',
  'select', 'progress', 'infobar', 'image', 'divider', 'list', 'item'];

const OPTS = {
  label: ['size', 'align', 'wrap', 'tone'],
  input: ['value', 'placeholder', 'type'],
  textarea: ['value', 'placeholder'],
  button: ['variant', 'disabled', 'action'],
  slider: ['min', 'max', 'step', 'value'],
  toggle: ['value'],
  checkbox: ['checked'],
  radio: ['value'],
  select: ['value', 'placeholder'],
  progress: ['value', 'max', 'min'],
  infobar: ['value', 'max', 'min'],
  image: ['src', 'alt', 'fit'],
  divider: ['orient'],
  list: ['type'],
  item: ['checked', 'meta'],
};

function tokenize(line) {
  // quotes may start anywhere in a token: src:"duck.jpg", placeholder:"Type here"
  const out = [];
  let i = 0;
  while (i < line.length) {
    while (i < line.length && /\s/.test(line[i])) i++;
    if (i >= line.length) break;
    let tok = '';
    let q = false;
    while (i < line.length && (q || !/\s/.test(line[i]))) {
      const c = line[i];
      if (c === '"') { q = !q; i++; continue; }
      if (c === '\\' && q && i + 1 < line.length) { tok += line[i + 1]; i += 2; continue; }
      tok += c; i++;
    }
    out.push(tok);
  }
  return out;
}

function parseSize(tok) {
  const m = /^(\d+)x(\d+)$/.exec(tok || '');
  if (!m) return null;
  return { w: +m[1], h: +m[2] };
}

export function parseDoc(text) {
  const doc = { cols: 0, rows: 0, theme: 'nord', panels: [], errors: [], valid: false };
  const lines = text.split(/\r?\n/);
  let panel = null;
  let host = null; // list / radio / select that takes item children
  for (let ln = 0; ln < lines.length; ln++) {
    const raw = lines[ln].replace(/#.*$/, '').trimEnd();
    if (!raw.trim()) continue;
    const indent = raw.length - raw.trimStart().length;
    const toks = tokenize(raw.trim());
    if (!toks.length) continue;
    const head = toks[0];

    if (head === 'grid' && indent === 0) {
      const s = parseSize(toks[1]);
      if (!s) { doc.errors.push(`line ${ln + 1}: grid needs <cols>x<rows>`); continue; }
      doc.cols = s.w;
      doc.rows = s.h;
      for (const t of toks.slice(2)) {
        if (t.startsWith('theme:')) doc.theme = t.slice(6);
      }
      continue;
    }

    if (head === 'panel' && indent === 0) {
      const s = parseSize(toks[1]) || { w: doc.cols, h: doc.rows };
      panel = { span: s, children: [], dropped: false };
      doc.panels.push(panel);
      host = null;
      continue;
    }

    if (!panel) { doc.errors.push(`line ${ln + 1}: ${head} outside a panel`); continue; }

    if (head === 'item') {
      if (!host) { doc.errors.push(`line ${ln + 1}: item outside a list`); continue; }
      const opts = {};
      for (const t of toks.slice(1)) {
        const k = t.indexOf(':');
        if (k > 0 && OPTS.item.includes(t.slice(0, k))) opts[t.slice(0, k)] = t.slice(k + 1);
      }
      const textPart = toks.slice(1).find((t, i) => !(OPTS.item.includes(t.split(':')[0]) && t.includes(':')));
      host.children.push({ kind: 'item', text: textPart || '', opts, children: [] });
      continue;
    }

    if (!KINDS.includes(head)) { doc.errors.push(`line ${ln + 1}: no such component '${head}'`); continue; }

    const node = { kind: head, text: '', span: { w: 1, h: 1 }, opts: {}, children: [] };
    let i = 1;
    if (toks[i] && parseSize(toks[i])) { node.span = parseSize(toks[i]); i++; }
    for (; i < toks.length; i++) {
      const t = toks[i];
      const k = t.indexOf(':');
      if (k > 0 && OPTS[head] && OPTS[head].includes(t.slice(0, k))) {
        node.opts[t.slice(0, k)] = t.slice(k + 1);
      } else if (!node.text) {
        node.text = t;
      }
    }
    panel.children.push(node);
    host = (head === 'list' || head === 'radio' || head === 'select') ? node : null;
  }

  doc.valid = doc.cols >= MIN_GRID && doc.rows >= MIN_GRID && doc.cols % 2 === 0 && doc.rows % 2 === 0;
  if (!doc.valid) doc.errors.push(`grid ${doc.cols}x${doc.rows} is illegal: rows and columns must be even, minimum ${MIN_GRID}x${MIN_GRID}`);
  return doc;
}

// ---- layout: first fit, row-major, document order -------------------------

export function cellFor(cols, rows, W, H) {
  if (!cols || !rows) return BASE_CELL;
  const byW = Math.floor((W + GAP) / cols);
  const byH = Math.floor((H + GAP) / rows);
  return Math.max(8, Math.min(byW, byH));
}

class Occupancy {
  constructor(cols, rows) { this.cols = cols; this.rows = rows; this.a = new Uint8Array(cols * rows); }
  free(c, r, w, h) {
    if (c + w > this.cols || r + h > this.rows) return false;
    for (let y = r; y < r + h; y++) for (let x = c; x < c + w; x++) if (this.a[y * this.cols + x]) return false;
    return true;
  }
  mark(c, r, w, h) {
    for (let y = r; y < r + h; y++) for (let x = c; x < c + w; x++) this.a[y * this.cols + x] = 1;
  }
  place(w, h) {
    for (let r = 0; r + h <= this.rows; r++) for (let c = 0; c + w <= this.cols; c++) {
      if (this.free(c, r, w, h)) { this.mark(c, r, w, h); return { c, r }; }
    }
    return null;
  }
}

export function layout(doc, W, H) {
  const cell = cellFor(doc.cols, doc.rows, W, H);
  const blockW = doc.cols * cell - GAP;
  const blockH = doc.rows * cell - GAP;
  const ox = Math.trunc((W - blockW) / 2);
  const oy = Math.trunc((H - blockH) / 2);
  const page = new Occupancy(doc.cols, doc.rows);
  const panels = [];
  for (const p of doc.panels) {
    const w = Math.min(p.span.w, doc.cols), h = Math.min(p.span.h, doc.rows);
    const spot = page.place(w, h);
    if (!spot) { p.dropped = true; continue; }
    const inside = new Occupancy(w, h);
    const kids = [];
    for (const k of p.children) {
      const kw = Math.max(1, Math.min(k.span.w, w)), kh = Math.max(1, Math.min(k.span.h, h));
      const ks = inside.place(kw, kh);
      if (!ks) continue;
      kids.push({ node: k, c: ks.c, r: ks.r, w: kw, h: kh });
    }
    panels.push({ c: spot.c, r: spot.r, w, h, kids });
  }
  return { cell, ox, oy, panels };
}
