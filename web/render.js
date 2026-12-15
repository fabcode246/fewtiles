// FewTiles — DOM renderer. Dumb painter: geometry in, elements out.
import { layout, GAP } from './fewtiles.js';

export const PAL = {
  bg: '#2e2b2b', surface: '#30343b', alt: '#43434a', text: '#ececf0', muted: '#a0a8b0',
  accent: '#88a0d8', green: '#a3c0a2', danger: '#bf767a', border: '#4a4a50', track: '#362f2f',
};

let uid = 0;

let cssDone = false;
function css() {
  if (cssDone) return;
  cssDone = true;
  const s = document.createElement('style');
  s.textContent = `
    html,body{margin:0;height:100%;background:${PAL.bg};font-family:ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif;color:${PAL.text};overflow:hidden}
    .ft-stage{position:absolute;inset:0}
    .ft-panel{position:absolute;box-sizing:border-box}
    .ft-tile{position:absolute;box-sizing:border-box;display:flex;align-items:center;justify-content:center;overflow:hidden}
    .ft-label{width:100%;height:100%;display:flex;align-items:center;justify-content:center;text-align:center;padding:0 8%;box-sizing:border-box;overflow:hidden}
    .ft-btn{font:inherit;border:0;cursor:pointer;display:flex;align-items:center;justify-content:center;width:100%;height:100%;box-sizing:border-box;font-weight:600;transition:transform .05s, filter .1s}
    .ft-btn:active:not(:disabled){transform:translateY(1px);filter:brightness(.92)}
    .ft-input{width:100%;height:100%;box-sizing:border-box;font:inherit;color:${PAL.text};background:${PAL.alt};border:1px solid ${PAL.border};outline:none}
    .ft-input:focus{border-color:${PAL.accent}}
    .ft-input::placeholder{color:${PAL.muted}}
    .ft-sel{width:100%;height:100%;box-sizing:border-box;font:inherit;color:${PAL.text};background:${PAL.alt};border:1px solid ${PAL.border};outline:none;appearance:none;-webkit-appearance:none;padding:0 12px}
    .ft-range{width:100%;accent-color:${PAL.accent};background:transparent;cursor:pointer}
    input[type=checkbox],input[type=radio]{accent-color:${PAL.accent};cursor:pointer}
    .ft-chk{width:100%;height:100%;display:flex;align-items:center;justify-content:center}
    .ft-radio{width:100%;height:100%;display:flex;flex-direction:column;justify-content:center;gap:2px;overflow:hidden}
    .ft-radio label{display:flex;align-items:center;gap:8px;flex:1;min-height:0;cursor:pointer;font-size:inherit}
    .ft-track{width:100%;border-radius:999px;overflow:hidden;background:${PAL.track}}
    .ft-fill{height:100%;border-radius:999px}
    .ft-list{width:100%;height:100%;display:flex;flex-direction:column;justify-content:center;overflow:hidden}
    .ft-row{display:flex;align-items:center;gap:8px;flex:1;min-height:0;overflow:hidden}
    .ft-row .meta{margin-left:auto;color:${PAL.muted};white-space:nowrap}
    .ft-img{width:100%;height:100%;display:block}
    .ft-missing{width:100%;height:100%;display:flex;align-items:center;justify-content:center;color:${PAL.muted};background:${PAL.alt};border:1px solid ${PAL.border};box-sizing:border-box}
  `;
  document.head.appendChild(s);
}

function el(tag, cls, style) {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (style) Object.assign(e.style, style);
  return e;
}

function num(v, d) { const n = parseFloat(v); return Number.isFinite(n) ? n : d; }
function bool(v, d) { return v === undefined ? d : (v === 'true' || v === '1' || v === true); }

function drawNode(box, n, w, h, fs, r, emit, cell) {
  const set = (e, s) => { Object.assign(e.style, s); return e; };
  switch (n.kind) {
    case 'label': {
      const size = n.opts.size || 'body';
      const px = size === 'caption' ? fs.cap : size === 'heading' ? fs.title * 1.25 : size === 'display' ? fs.big * 1.5 : fs.body;
      const d = set(el('div', 'ft-label'), {
        fontSize: px + 'px',
        color: n.opts.tone === 'muted' ? PAL.muted : PAL.text,
        justifyContent: n.opts.align === 'corner' ? 'flex-start' : 'center',
        alignItems: n.opts.align === 'corner' ? 'flex-start' : 'center',
        textAlign: n.opts.align === 'corner' ? 'left' : 'center',
        whiteSpace: n.opts.wrap === 'false' ? 'nowrap' : 'normal',
        textOverflow: 'ellipsis',
        fontWeight: size === 'heading' || size === 'display' ? 600 : 400,
        padding: n.opts.align === 'corner' ? '6% 8%' : '0 8%',
        lineHeight: 1.15,
      });
      d.textContent = n.text;
      box.appendChild(d);
      break;
    }
    case 'button': {
      const v = n.opts.variant || 'secondary';
      const bg = v === 'primary' ? PAL.accent : v === 'danger' ? PAL.danger : v === 'ghost' ? 'transparent' : PAL.alt;
      const col = v === 'primary' || v === 'danger' ? PAL.bg : PAL.text;
      const dis = bool(n.opts.disabled, false);
      const b = set(el('button', 'ft-btn'), {
        background: bg, color: dis ? PAL.muted : col, borderRadius: r + 'px',
        border: v === 'secondary' ? `1px solid ${PAL.border}` : '0',
        fontSize: fs.title, padding: '0 12px',
        opacity: dis ? 0.6 : 1, cursor: dis ? 'default' : 'pointer',
      });
      b.textContent = n.text;
      b.disabled = dis;
      if (!dis) b.addEventListener('click', () => emit(n.opts.action || n.text));
      box.appendChild(b);
      break;
    }
    case 'input':
    case 'textarea': {
      const i = set(el(n.kind === 'textarea' ? 'textarea' : 'input', 'ft-input'), {
        borderRadius: r + 'px', fontSize: fs.body, padding: `0 ${Math.max(8, Math.round(w * 0.06))}px`,
        borderWidth: '1px',
      });
      if (n.kind === 'input') i.type = n.opts.type || 'text';
      i.placeholder = n.opts.placeholder || '';
      i.value = n.opts.value || '';
      box.appendChild(i);
      break;
    }
    case 'select': {
      const s = set(el('select', 'ft-sel'), { borderRadius: r + 'px', fontSize: fs.body });
      for (const it of n.children) {
        const o = document.createElement('option');
        o.value = it.text; o.textContent = it.text;
        if (n.opts.value === it.text) o.selected = true;
        s.appendChild(o);
      }
      if (!n.children.length && n.opts.value) {
        const o = document.createElement('option');
        o.textContent = n.opts.value; s.appendChild(o);
      }
      box.appendChild(s);
      break;
    }
    case 'slider': {
      const i = set(el('input', 'ft-range'), {});
      i.type = 'range';
      i.min = num(n.opts.min, 0); i.max = num(n.opts.max, 100); i.step = num(n.opts.step, 1);
      i.value = num(n.opts.value, i.min);
      box.appendChild(i);
      break;
    }
    case 'toggle': {
      const id = 'tg' + (++uid);
      const on = bool(n.opts.value, false);
      const wrap = el('div', 'ft-chk');
      const lab = set(el('label', ''), { position: 'relative', display: 'inline-block', width: Math.min(Math.round(w * 0.55), 64) + 'px', height: Math.min(Math.round(h * 0.5), 34) + 'px', cursor: 'pointer' });
      const inp = set(el('input', ''), { opacity: '0', width: '0', height: '0' });
      inp.type = 'checkbox'; inp.id = id; inp.checked = on;
      const track = set(el('span', ''), { position: 'absolute', inset: '0', borderRadius: '999px', background: on ? PAL.accent : PAL.track, border: on ? '0' : `1px solid ${PAL.border}`, transition: 'background .15s', boxSizing: 'border-box' });
      const knob = set(el('span', ''), { position: 'absolute', top: '3px', left: on ? 'calc(100% - 3px)' : '3px', transform: on ? 'translateX(-100%)' : 'none', height: 'calc(100% - 6px)', aspectRatio: '1', borderRadius: '999px', background: on ? PAL.bg : PAL.muted, transition: 'left .15s, transform .15s' });
      inp.addEventListener('change', () => {
        const v = inp.checked;
        track.style.background = v ? PAL.accent : PAL.track;
        track.style.border = v ? '0' : `1px solid ${PAL.border}`;
        knob.style.left = v ? 'calc(100% - 3px)' : '3px';
        knob.style.transform = v ? 'translateX(-100%)' : 'none';
        knob.style.background = v ? PAL.bg : PAL.muted;
      });
      lab.append(inp, track, knob);
      wrap.appendChild(lab);
      box.appendChild(wrap);
      break;
    }
    case 'checkbox': {
      const s = Math.round(Math.min(Math.max(Math.min(w, h) * 0.5, 18), 34));
      const i = set(el('input', ''), { width: s + 'px', height: s + 'px', margin: '0' });
      i.type = 'checkbox';
      i.checked = bool(n.opts.checked, false);
      box.appendChild(i);
      break;
    }
    case 'radio': {
      const name = 'rd' + (++uid);
      const wrap = set(el('div', 'ft-radio'), { fontSize: fs.body, padding: '0 4%' });
      for (const it of n.children) {
        const lab = document.createElement('label');
        const i = document.createElement('input');
        i.type = 'radio'; i.name = name; i.value = it.text;
        i.checked = n.opts.value ? n.opts.value === it.text : false;
        const sp = document.createElement('span');
        sp.textContent = it.text;
        lab.append(i, sp);
        wrap.appendChild(lab);
      }
      box.appendChild(wrap);
      break;
    }
    case 'progress':
    case 'infobar': {
      const lo = num(n.opts.min, 0), hi = num(n.opts.max, 1), v = num(n.opts.value, 0);
      const frac = hi > lo ? Math.min(Math.max((v - lo) / (hi - lo), 0), 1) : 0;
      const bh = Math.min(Math.max(Math.round(h / 3), 6), 18);
      const track = set(el('div', 'ft-track'), { height: bh + 'px', width: Math.round(w * 0.9) + 'px' });
      const fill = set(el('div', 'ft-fill'), { width: (frac * 100) + '%', background: n.kind === 'infobar' ? PAL.green : PAL.accent });
      track.appendChild(fill);
      box.appendChild(track);
      break;
    }
    case 'divider': {
      if (n.opts.orient === 'v') box.appendChild(set(el('div', ''), { width: '2px', height: '100%', background: PAL.border, opacity: '0.8' }));
      else box.appendChild(set(el('div', ''), { width: '100%', height: '2px', background: PAL.border, opacity: '0.8' }));
      break;
    }
    case 'image': {
      const img = el('img', 'ft-img');
      img.style.borderRadius = r + 'px';
      img.style.objectFit = n.opts.fit === 'contain' ? 'contain' : 'cover';
      if (n.opts.alt) img.alt = n.opts.alt;
      img.src = n.opts.src || '';
      img.onerror = () => {
        img.remove();
        const miss = el('div', 'ft-missing');
        miss.style.borderRadius = r + 'px';
        miss.style.fontSize = fs.cap + 'px';
        miss.textContent = n.opts.alt || 'image';
        box.appendChild(miss);
      };
      if (n.opts.src) {
        const carrier = el('div', 'ft-chk');
        carrier.appendChild(img);
        img.style.width = '100%'; img.style.height = '100%';
        box.appendChild(carrier);
      } else {
        img.onerror();
      }
      break;
    }
    case 'list': {
      const kind = n.opts.type || 'plain';
      const wrap = set(el('div', 'ft-list'), { fontSize: fs.body, padding: '0 4%' });
      n.children.forEach((it, i) => {
        if (it.kind !== 'item') return;
        const row = el('div', 'ft-row');
        if (kind === 'numbered') {
          const s = el('span', ''); s.style.color = PAL.muted; s.style.minWidth = '1.6em'; s.textContent = (i + 1) + '.';
          row.appendChild(s);
        } else if (kind === 'checkbox') {
          const c = document.createElement('input'); c.type = 'checkbox'; c.checked = bool(it.opts.checked, false);
          row.appendChild(c);
        } else {
          const d = el('span', '');
          d.style.cssText = `width:6px;height:6px;border-radius:999px;background:${PAL.muted};flex:none`;
          row.appendChild(d);
        }
        const t = el('span', ''); t.textContent = it.text; t.style.whiteSpace = 'nowrap'; t.style.overflow = 'hidden'; t.style.textOverflow = 'ellipsis';
        row.appendChild(t);
        if (it.opts.meta) { const m = el('span', 'meta'); m.textContent = it.opts.meta; m.style.fontSize = fs.cap + 'px'; row.appendChild(m); }
        wrap.appendChild(row);
      });
      box.appendChild(wrap);
      break;
    }
    default:
      break;
  }
}

export function render(root, doc, W, H, emit) {
  css();
  root.innerHTML = '';
  if (!doc.valid) {
    const e = el('div', '', { position: 'absolute', inset: '0', display: 'flex', alignItems: 'center', justifyContent: 'center', color: PAL.muted, fontSize: '14px' });
    e.textContent = doc.errors.join(' · ');
    root.appendChild(e);
    return;
  }
  const g = layout(doc, W, H);
  const cell = g.cell;
  const r = Math.max(4, Math.round(cell * 0.10));
  const fs = {
    cap: Math.max(11, Math.round(cell * 0.15)),
    body: Math.max(12, Math.round(cell * 0.18)),
    title: Math.max(13, Math.round(cell * 0.22)),
    big: Math.max(16, Math.round(cell * 0.30)),
  };
  const stage = el('div', 'ft-stage');
  root.appendChild(stage);
  for (const p of g.panels) {
    const pe = el('div', 'ft-panel');
    Object.assign(pe.style, {
      left: (g.ox + p.c * cell) + 'px', top: (g.oy + p.r * cell) + 'px',
      width: (p.w * cell - GAP) + 'px', height: (p.h * cell - GAP) + 'px',
      background: PAL.surface, borderRadius: r + 'px',
    });
    stage.appendChild(pe);
    for (const k of p.kids) {
      const box = el('div', 'ft-tile');
      const w = k.w * cell - GAP, h = k.h * cell - GAP;
      Object.assign(box.style, { left: (k.c * cell) + 'px', top: (k.r * cell) + 'px', width: w + 'px', height: h + 'px' });
      drawNode(box, k.node, w, h, fs, r, emit, cell);
      pe.appendChild(box);
    }
  }
}
