'use strict'
// The map from above. Metres: x east, y north of 74.8450592, 12.87586, as in tools/make_city.py. base: what the map data says. cor: your corrections, the only thing that is saved.
const $ = i => document.getElementById(i), LO = 74.8450592, LA = 12.87586, MX = 108530, MY = 110620, SEA = 19.9
const ll = p => [+(LO + p[0] / MX).toFixed(8), +(LA + p[1] / MY).toFixed(8)], xy = c => [(c[0] - LO) * MX, (c[1] - LA) * MY]
const cv = $('c'), g = cv.getContext('2d'), base = { streets: new Map, main: [], houses: [], trees: [], lamps: [], zebra: [], signals: [], clash: [] }
let cor = [], undo = [], redo = [], saved = '[]', view = { x: 0, y: 0, s: .8 }, tool = 'choose', sel = null, draw = null, drag = null, mouse = [0, 0], shade = null, H = null, pics = [], pairing = null, dirty = true
const show = { satellite: true, 'esri live': false, openstreetmap: true, contours: true, ground: true, pictures: true, houses: true, streets: true, trees: true, lamps: true }
const TOOLS = { overlap: ['Overlaps', 'O', 'What stands in the way of a street or its kerb. Decide for the whole street with 1, 2, 3, or click one red house. Arrow keys: next, back.'], width: ['Widths', 'W', 'Click the left and the right edge of the road. Space: right, next place. X: cannot see it. Arrow keys: skip, back. Right mouse button moves the map.'], choose: ['Choose, move', 'V', 'Click a thing. Drag its corners to move them, double-click a line for a new corner, Del takes it away.'], street: ['Street', 'S', 'Click along the middle of the street. It snaps to other streets. Enter ends it.'], building: ['House', 'H', 'Click the corners of the house. Enter closes it.'], tree: ['Tree', 'T', 'Click where the trunk stands.'], lamp: ['Street lamp', 'L', 'Click where the lamp stands.'], signal: ['Traffic signal', 'G', 'Click where the signal stands.'], crossing: ['Zebra crossing', 'Z', 'Click both ends, from kerb to kerb.'], height: ['Height', 'E', 'Click a place whose height above the sea you know.'] }
const CLASS = ['primary', 'secondary', 'tertiary', 'unclassified', 'residential', 'living_street', 'service'], WIDE = { primary: 13, secondary: 11, tertiary: 8.5, unclassified: 6.5, residential: 5.6, living_street: 5, service: 4.6 }
const sc = p => [(p[0] - view.x) * view.s + cv.width / 2, cv.height / 2 - (p[1] - view.y) * view.s], wo = q => [(q[0] - cv.width / 2) / view.s + view.x, view.y - (q[1] - cv.height / 2) / view.s]
const dist = (a, b) => Math.hypot(a[0] - b[0], a[1] - b[1]), pairs = a => { const o = []; for (let i = 0; i < a.length; i += 2) o.push([a[i], a[i + 1]]); return o }
const say = (t, bad) => { $('msg').textContent = t; $('msg').className = bad ? 'warn' : '' }
function onSeg(p, a, b) { const l = dist(a, b) ** 2, t = l ? Math.max(0, Math.min(1, ((p[0] - a[0]) * (b[0] - a[0]) + (p[1] - a[1]) * (b[1] - a[1])) / l)) : 0, q = [a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])]; return [dist(p, q), q] }
function inside(p, q) { let r = false; for (let i = 0, j = q.length - 1; i < q.length; j = i++) if ((q[i][1] > p[1]) != (q[j][1] > p[1]) && p[0] < (q[j][0] - q[i][0]) * (p[1] - q[i][1]) / (q[j][1] - q[i][1]) + q[i][0]) r = !r; return r }

// ---- corrections: { id, kind, action, osm?, pts?, ...values, source, seen_on, basis }
const key = p => p[0].toFixed(2) + ',' + p[1].toFixed(2), newId = () => 'c-' + Date.now().toString(36) + Math.floor(Math.random() * 1296).toString(36)
function source() { const k = $('skind').value, n = $('sname').value.trim(); if (!k || (k == 'free picture' && !n)) { say('First say on the right where you know it from.', true); $('skind').focus(); return null } return { source: n ? k + ': ' + n : k, seen_on: $('sdate').value || null, basis: $('sbasis').value } }
function change(f, s = source()) { if (!s) return false; const before = JSON.stringify(cor); f(s); if (JSON.stringify(cor) == before) return false; undo.push(before); redo = []; fresh(); return true }
function step(a, b) { if (!a.length) return; b.push(JSON.stringify(cor)); cor = JSON.parse(a.pop()); sel = null; fresh() }
let S = new Map, G = { building: [], tree: [], lamp: [] }, houseAt = new Map
function fresh() { // streets as they are with your corrections
  S = new Map; for (const [i, s] of base.streets) S.set(i, s)
  for (const k in G) G[k] = cor.filter(c => c.kind == k && c.action == 'remove').map(c => c.pts[0])
  for (const c of cor) if (c.kind == 'street') { if (c.action == 'remove') S.delete(c.osm); else { const o = S.get(c.osm) || {}; S.set(c.osm, { ...o, id: c.osm, k: c.class ?? o.k, n: c.name ?? o.n ?? '', w: c.width_m ?? o.w, one: c.oneway ?? o.one, p: c.pts ?? o.p, cor: c }) } }
  const read = new Map; for (const c of cor) if (c.kind == 'width' && c.action == 'add' && S.has(c.osm) && real(c)) read.has(c.osm) ? read.get(c.osm).push(c) : read.set(c.osm, [c])
  for (const [i, r] of read) { const o = S.get(i), k = r.map(c => { const a = proj(o.p, c.pts[0]), b = proj(o.p, c.pts[1]); return { s: (a.s + b.s) / 2, l: a.t, r: -b.t } }).sort((a, b) => a.s - b.s); S.set(i, { ...o, read: k, w: k.reduce((n, q) => n + q.l + q.r, 0) / k.length }) }
  const n = JSON.stringify(cor) != saved; $('count').textContent = `${cor.length} corrections${n ? ', not saved' : ''}`; $('save').classList.toggle('on', n); $('undo').disabled = !undo.length; $('redo').disabled = !redo.length; props(); dirty = true
}
function streetCor(id, s, v) { let c = cor.find(c => c.kind == 'street' && c.osm == id && c.action != 'remove'); if (!c) { c = { id: newId(), kind: 'street', action: 'change', osm: id }; cor.push(c) } Object.assign(c, v, s) }
function remove(o) {
  if (o.kind == 'street') o = { ...o, cor: S.get(o.id)?.cor }
  change(s => {
    if (o.cor && (o.kind != 'street' || o.cor.action == 'add')) { cor = cor.filter(c => c.id != o.cor.id); return }
    if (o.kind == 'street') { cor = cor.filter(c => !((c.kind == 'street' || c.kind == 'width') && c.osm == o.id)); cor.push({ id: newId(), kind: 'street', action: 'remove', osm: o.id, ...s }) }
    else cor.push({ id: newId(), kind: o.kind, action: 'remove', pts: [o.kind == 'building' ? core(o.p) : o.p[0]], ...s })
  }) && (sel = null, props())
}
function core(p) { // a place that surely lies in the house
  const m = p.reduce((a, q) => [a[0] + q[0] / p.length, a[1] + q[1] / p.length], [0, 0]); if (inside(m, p)) return m
  for (let i = 0; i < p.length; i++) { const a = p[i], b = p[(i + 2) % p.length], q = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2]; if (inside(q, p)) return q } return p[0]
}
const lost = (k, p) => G[k].some(q => k == 'building' ? inside(q, p) : dist(q, p) < 1.5)

// ---- choosing
function pick(p) {
  const r = 9 / view.s
  for (const c of cor) if (c.pts && c.action != 'remove' && ['tree', 'lamp', 'signal', 'height'].includes(c.kind) && dist(c.pts[0], p) < Math.max(r, 1)) return { kind: c.kind, p: c.pts, cor: c }
  for (const c of cor) if (c.kind == 'crossing' && onSeg(p, ...c.pts)[0] < Math.max(r / 2, 1.5)) return { kind: 'crossing', p: c.pts, cor: c }
  if (show.lamps) for (const l of base.lamps) if (dist(l, p) < Math.max(r * .7, .8) && !lost('lamp', l)) return { kind: 'lamp', p: [l] }
  if (show.trees && view.s > 1.2) for (const t of base.trees) if (dist(t.p, p) < Math.max(r * .6, 1) && !lost('tree', t.p)) return { kind: 'tree', p: [t.p], h: t.s * 11 }
  if (show.streets) { let b = [1e9]; for (const s of S.values()) for (let i = 1; i < s.p.length; i++) { const d = onSeg(p, s.p[i - 1], s.p[i])[0]; if (d < b[0] && d < Math.max(s.w / 2, r / 2)) b = [d, s] } if (b[1]) return { kind: 'street', id: b[1].id } }
  for (const c of cor) if (c.kind == 'building' && c.action == 'add' && inside(p, c.pts)) return { kind: 'building', p: c.pts, h: c.height_m, cor: c }
  if (show.houses) for (const h of near(p, 1)) if (inside(p, h.p) && !lost('building', h.p)) { const c = cor.find(c => c.kind == 'building' && c.action == 'change' && inside(c.pts[0], h.p)); return { kind: 'building', p: h.p, h: c ? c.height_m : h.h, higher: c } }
  return null
}
const CELL = 64; function near(p, n) { const o = [], a = Math.floor(p[0] / CELL), b = Math.floor(p[1] / CELL); for (let i = -n; i <= n; i++) for (let j = -n; j <= n; j++) for (const h of houseAt.get((a + i) + ',' + (b + j)) || []) o.push(h); return o }
const corners = o => o.kind == 'street' ? S.get(o.id)?.p || [] : o.p
function snap(p, not) { // onto the corner of a street, or onto its line
  const r = 10 / view.s; let b = [r, p]; for (const s of S.values()) if (s.id != not) for (const q of s.p) { const d = dist(p, q); if (d < b[0]) b = [d, q] } if (b[1] != p) return [...b[1]]
  for (const s of S.values()) if (s.id != not) for (let i = 1; i < s.p.length; i++) { const [d, q] = onSeg(p, s.p[i - 1], s.p[i]); if (d < b[0]) b = [d, q] } return [...b[1]]
}

// ---- mouse and keys
const at = e => { const r = cv.getBoundingClientRect(), k = devicePixelRatio; return [(e.clientX - r.left) * k, (e.clientY - r.top) * k] }
cv.oncontextmenu = e => e.preventDefault()
cv.onpointerdown = e => {
  cv.setPointerCapture(e.pointerId); const q = at(e), p = wo(q)
  if (e.button) { drag = { pan: q, x: view.x, y: view.y }; return }
  if (pairing) { pair(p); return }
  if (tool == 'width') { const side = edge(p); if (side) drag = { edge: side }; return }
  if (tool == 'overlap') { O.house = O.list[O.i]?.all.find(c => c.p && inside(p, pairs(c.p)) && !houseGone(c)) || null; if (!O.house) drag = { pan: q, x: view.x, y: view.y }; props(); dirty = true; return }
  if (tool == 'choose') {
    if (sel) { const c = corners(sel), i = c.findIndex(k => dist(sc(k), q) < 10); if (i >= 0) { drag = { corner: i, from: [...c[i]], to: [...c[i]] }; return } }
    sel = pick(p); drag = { pan: q, x: view.x, y: view.y }; props(); dirty = true; return
  }
  if (tool == 'street' || tool == 'building') { (draw ??= []).push(tool == 'street' ? snap(p) : p); dirty = true; return }
  if (tool == 'crossing') { (draw ??= []).push(p); if (draw.length == 2) finish(); dirty = true; return }
  put(tool, [p])
}
cv.onpointermove = e => {
  const q = at(e); mouse = q; const p = wo(q); dirty = true
  if (drag?.pan) { view.x = drag.x - (q[0] - drag.pan[0]) / view.s; view.y = drag.y + (q[1] - drag.pan[1]) / view.s }
  else if (drag?.edge) edge(p, drag.edge)
  else if (drag) drag.to = sel.kind == 'street' ? snap(p, sel.id) : p
  $('pos').textContent = `${(LA + p[1] / MY).toFixed(6)} N  ${(LO + p[0] / MX).toFixed(6)} E   x ${p[0].toFixed(1)}  z ${(-p[1]).toFixed(1)}   ${H ? (high(p) + SEA).toFixed(1) + ' m above the sea' : ''}`
}
cv.onpointerup = () => { if (drag && 'corner' in drag && dist(drag.from, drag.to) > .05) moveCorner(drag.corner, drag.from, drag.to); drag = null; dirty = true }
cv.onwheel = e => { e.preventDefault(); const q = at(e), p = wo(q); view.s = Math.max(.12, Math.min(40, view.s * Math.exp(-e.deltaY * .0014))); const n = wo(q); view.x += p[0] - n[0]; view.y += p[1] - n[1]; dirty = true }
cv.ondblclick = e => {
  if (tool != 'choose') return finish(); if (!sel || sel.kind == 'tree') return; const p = wo(at(e)), c = corners(sel), n = sel.kind == 'building' ? c.length : c.length - 1; let b = [9 / view.s]
  for (let i = 0; i < n; i++) { const [d, q] = onSeg(p, c[i], c[(i + 1) % c.length]); if (d < b[0]) b = [d, i + 1, q] } if (b[2]) reshape([...c.slice(0, b[1]), b[2], ...c.slice(b[1])])
}
function moveCorner(i, from, to) {
  if (sel.kind == 'street') { change(s => { for (const t of [...S.values()]) if (t.p.some(q => key(q) == key(from))) streetCor(t.id, s, { pts: t.p.map(q => key(q) == key(from) ? to : q) }) }); return } // the streets that meet there move along
  if (sel.cor || sel.kind == 'building') reshape(sel.p.map((q, k) => k == i ? to : q)); else change(s => { cor.push({ id: newId(), kind: sel.kind, action: 'remove', pts: [from], ...s }, { id: newId(), kind: sel.kind, action: 'add', pts: [to], ...(sel.kind == 'tree' ? { species: 'broad', height_m: +sel.h.toFixed(1) } : {}), ...s }); sel = { kind: sel.kind, p: [to], cor: cor.at(-1) } })
}
function reshape(p) {
  change(s => {
    if (sel.kind == 'street') streetCor(sel.id, s, { pts: p })
    else if (sel.cor) { const c = cor.find(c => c.id == sel.cor.id); Object.assign(c, { pts: p }, s); sel = { ...sel, p, cor: c } }
    else { cor.push({ id: newId(), kind: 'building', action: 'remove', pts: [core(sel.p)], ...s }, { id: newId(), kind: 'building', action: 'add', pts: p, height_m: sel.h, ...s }); sel = { kind: 'building', p, h: sel.h, cor: cor.at(-1) } }
  })
}
const NEW = { tree: { species: 'broad', height_m: 9 }, lamp: { arm_deg: 0, double: false }, signal: { faces_deg: 0 }, crossing: { width_m: 3 }, building: { height_m: 6.5 }, height: { height_m: 20 } }
function put(kind, pts) { change(s => { const v = { ...NEW[kind] }; if (kind == 'height') v.height_m = +(high(pts[0]) + SEA).toFixed(1); cor.push({ id: newId(), kind, action: 'add', pts, ...v, ...s }); sel = { kind, p: pts, h: v.height_m, cor: cor.at(-1) } }) }
function finish() {
  const p = draw; draw = null; dirty = true; if (!p) return; const q = p.filter((v, i) => !i || dist(v, p[i - 1]) > .2)
  if (tool == 'street' && q.length > 1) change(s => { for (const e of [q[0], q.at(-1)]) for (const t of [...S.values()]) { if (t.p.some(c => dist(c, e) < .02)) break; const i = t.p.findIndex((c, i) => i && onSeg(e, t.p[i - 1], c)[0] < .05); if (i > 0) { streetCor(t.id, s, { pts: [...t.p.slice(0, i), [...e], ...t.p.slice(i)] }); break } } // a common corner, so that they stay joined when one is moved
    const o = 'new-' + newId().slice(2); cor.push({ id: newId(), kind: 'street', action: 'add', osm: o, pts: q, class: 'residential', width_m: 5.6, oneway: false, name: '', ...s }); sel = { kind: 'street', id: o } })
  else if (tool == 'building' && q.length > 2) put('building', q); else if (tool == 'crossing' && q.length == 2) put('crossing', q)
}
onkeydown = e => {
  if (/INPUT|SELECT/.test(document.activeElement.tagName) && e.key != 'Escape') return; const k = e.key.toLowerCase()
  if (e.ctrlKey || e.metaKey) { if (k == 'z') { e.preventDefault(); e.shiftKey ? step(redo, undo) : step(undo, redo) } else if (k == 'y') { e.preventDefault(); step(redo, undo) } else if (k == 's') { e.preventDefault(); save() } return }
  if (tool == 'overlap' && OKEYS[k]) { e.preventDefault(); if (!e.repeat) OKEYS[k](); return }
  if (tool == 'width' && WKEYS[k]) { e.preventDefault(); if (!e.repeat) WKEYS[k](); return } // a key that is held down counts once
  if (k == 'enter') finish(); else if (k == 'escape') { draw = null; pairing = null; sel = null; document.activeElement.blur(); props(); dirty = true } else if (k == 'backspace' && draw) { draw.pop(); dirty = true } else if ((k == 'delete' || k == 'backspace') && sel) remove(sel)
  else for (const t in TOOLS) if (TOOLS[t][1].toLowerCase() == k) use(t)
}
function use(t) { tool = t; document.body.classList.toggle('w', t == 'width'); draw = null; pairing = null; $('hint').textContent = TOOLS[t][2]; for (const b of $('tools').children) b.classList.toggle('on', b.dataset.t == t); const from = sel; if (t != 'choose') sel = null; if (t == 'width') startWidths(from?.kind == 'street' ? from.id : null); if (t == 'overlap') startOverlaps(); props(); dirty = true }

// ---- the panel for what is chosen
function props() {
  const b = $('props'); b.textContent = ''; const add = (t, el) => { const l = document.createElement('label'); l.append(t, el); b.append(l) }, put_ = (t, v, kind, f, o) => { const i = document.createElement(o ? 'select' : 'input'); if (o) for (const x of o) i.add(new Option(x, x, false, x == v)); else if (kind == 'checkbox') { i.type = kind; i.checked = !!v } else { i.type = kind; i.step = 'any'; i.value = v ?? '' } i.onchange = () => { const n = kind == 'checkbox' ? i.checked : kind == 'number' ? +i.value : i.value; if (kind == 'number' && !Number.isFinite(n)) return; if (!f(n)) props() }; add(t, i) }
  if (tool == 'width') return widthPanel(b)
  if (tool == 'overlap') return overlapPanel(b)
  if (!sel || (sel.kind == 'street' && !S.has(sel.id))) { const s = document.createElement('small'); s.textContent = 'Nothing. Choose something with the arrow tool.'; b.append(s); return }
  const h = document.createElement('b'); h.textContent = { street: 'Street', building: 'House', tree: 'Tree', lamp: 'Street lamp', signal: 'Traffic signal', crossing: 'Zebra crossing', height: 'Height' }[sel.kind]; b.append(h)
  if (sel.kind == 'street') { const s = S.get(sel.id), set = k => v => change(q => streetCor(sel.id, q, { [k]: v })); put_('Name', s.n, 'text', set('name')); put_('Kind', s.k, 'text', v => change(q => streetCor(sel.id, q, { class: v, ...(s.cor?.width_m || s.hand ? {} : { width_m: WIDE[v] }) })), CLASS.includes(s.k) ? CLASS : [s.k, ...CLASS]); if (s.read) { const r = document.createElement('small'); r.textContent = `${s.w.toFixed(1)} m wide, read at ${s.read.length} place${s.read.length > 1 ? 's' : ''} with the tool Widths`; b.append(r) } else put_('Width in metres', s.w, 'number', v => v >= 2 && v <= 60 && set('width_m')(v)); put_('One-way', s.one, 'checkbox', set('oneway')); if (s.one) { const r = document.createElement('button'); r.textContent = 'Turn the direction round'; r.onclick = () => change(q => streetCor(sel.id, q, { pts: [...s.p].reverse() })); b.append(r) } }
  else {
    const c = sel.cor ? cor.find(c => c.id == sel.cor.id) : null, set = k => v => change(q => Object.assign(cor.find(c => c.id == sel.cor.id), { [k]: v }, q))
    if (sel.kind == 'building') put_('Height in metres', +(c ? c.height_m : sel.h).toFixed(1), 'number', v => v >= 2 && v <= 200 && (c ? set('height_m')(v) : change(q => { cor = cor.filter(c => c.id != sel.higher?.id); cor.push({ id: newId(), kind: 'building', action: 'change', pts: [core(sel.p)], height_m: v, ...q }); sel = { ...sel, h: v, higher: cor.at(-1) } })))
    if (c) { if (sel.kind == 'tree') { put_('Kind', c.species, 'text', set('species'), ['palm', 'broad', 'fine', 'rain', 'flower', 'banana']); put_('Height in metres', c.height_m, 'number', set('height_m')) } if (sel.kind == 'lamp') { put_('Arm points to (°, 0 north)', c.arm_deg, 'number', set('arm_deg')); put_('Two arms', c.double, 'checkbox', set('double')) } if (sel.kind == 'signal') put_('Shines towards (°, 0 north)', c.faces_deg, 'number', set('faces_deg')); if (sel.kind == 'crossing') put_('Width in metres', c.width_m, 'number', set('width_m')); if (sel.kind == 'height') put_('Metres above the sea', c.height_m, 'number', set('height_m')); const s = document.createElement('small'); s.textContent = `${c.source}, ${c.seen_on || 'no date'}, ${c.basis}`; b.append(s) }
  }
  const d = document.createElement('button'); d.textContent = 'Take away'; d.style.marginTop = '8px'; const o = sel; d.onclick = () => remove(o); b.append(d)
}

// ---- reference pictures: stay in this browser (IndexedDB). fit: a matrix from points of the picture to metres
const db = () => new Promise((ok, no) => { const r = indexedDB.open('kudla-map-editor', 1); r.onupgradeneeded = () => r.result.createObjectStore('pics', { keyPath: 'id' }); r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error) })
const store = async f => { const d = await db(); return new Promise((ok, no) => { const t = d.transaction('pics', 'readwrite'), r = f(t.objectStore('pics')); t.oncomplete = () => ok(r.result); t.onerror = () => no(t.error) }) }
const keep = p => store(s => s.put({ id: p.id, name: p.name, blob: p.blob, pairs: p.pairs, fit: p.fit, dim: p.dim }))
async function load(p) { p.img = await createImageBitmap(p.blob); pics.push(p); listPics(); dirty = true }
$('file').onchange = async e => { const f = e.target.files[0]; if (!f) return; const p = { id: newId(), name: f.name, blob: f, pairs: [], dim: .75, fit: null }; try { await load(p) } catch { say('This picture cannot be opened.', true); return } const k = (cv.width / view.s * .8) / p.img.width; p.fit = [k, 0, 0, -k, view.x - k * p.img.width / 2, view.y + k * p.img.height / 2]; await keep(p); e.target.value = ''; listPics(); dirty = true; say('Now line it up: at least two pairs of points, far apart.') }
function listPics() { const b = $('pics'); b.textContent = ''; for (const p of pics) { const d = document.createElement('div'); d.style.margin = '8px 0'; const t = document.createElement('small'); t.textContent = `${p.name}: ${p.pairs.length} pairs${p.off != null ? `, off by ${p.off.toFixed(1)} m` : ''}`; const r = document.createElement('input'); r.type = 'range'; r.min = 0; r.max = 1; r.step = .05; r.value = p.dim; r.title = 'how strongly it shows'; r.style.width = '100%'; r.oninput = () => { p.dim = +r.value; dirty = true }; r.onchange = () => keep(p); const mk = (s, f) => { const x = document.createElement('button'); x.textContent = s; x.onclick = f; x.style.marginRight = '5px'; return x }; d.append(t, r, mk('Line up', () => { pairing = { p, pic: null }; say('Click a point in the picture, for example the corner of a roof.') }), mk('Start again', () => { p.pairs = []; p.off = null; keep(p); listPics() }), mk('Remove', () => { pics = pics.filter(x => x != p); store(s => s.delete(p.id)); listPics(); dirty = true })); b.append(d) } }
const back = (f, p) => { const [a, b, c, d, e, h] = f, D = a * d - b * c, x = p[0] - e, y = p[1] - h; return [(d * x - c * y) / D, (a * y - b * x) / D] }, fwd = (f, p) => [f[0] * p[0] + f[2] * p[1] + f[4], f[1] * p[0] + f[3] * p[1] + f[5]]
function pair(p) { const q = pairing; if (!q.pic) { q.pic = back(q.p.fit, p); q.world = p; say('Now click the same point on the map.') } else { q.p.pairs.push([q.pic, p]); q.p.fit = fit(q.p.pairs, q.p.fit); q.p.off = q.p.pairs.length > 2 ? Math.sqrt(q.p.pairs.reduce((s, [a, b]) => s + dist(fwd(q.p.fit, a), b) ** 2, 0) / q.p.pairs.length) : null; q.pic = null; keep(q.p); listPics(); say(q.p.pairs.length < 2 ? 'One more pair, far away from the first. Click in the picture.' : 'Lined up. More pairs make it better; Esc ends it.') } dirty = true }
function fit(P, old) { // one pair: move. Two or three: move, turn, scale. Four or more: also slanted
  const n = P.length; if (n == 1) { const w = fwd(old, P[0][0]); return [old[0], old[1], old[2], old[3], old[4] + P[0][1][0] - w[0], old[5] + P[0][1][1] - w[1]] }
  const solve = (A, b) => { const m = A[0].length, M = [...Array(m)].map((_, i) => [...Array(m)].map((_, j) => A.reduce((s, r) => s + r[i] * r[j], 0)).concat(A.reduce((s, r, k) => s + r[i] * b[k], 0))); for (let i = 0; i < m; i++) { let k = i; for (let r = i; r < m; r++) if (Math.abs(M[r][i]) > Math.abs(M[k][i])) k = r;[M[i], M[k]] = [M[k], M[i]]; if (Math.abs(M[i][i]) < 1e-9) return null; for (let r = 0; r < m; r++) if (r != i) { const f = M[r][i] / M[i][i]; for (let c = i; c <= m; c++) M[r][c] -= f * M[i][c] } } return M.map((r, i) => r[m] / r[i]) }
  const W = 1000; let r
  if (n > 3) { const A = P.map(([a]) => [a[0] / W, a[1] / W, 1]), x = solve(A, P.map(p => p[1][0])), y = solve(A, P.map(p => p[1][1])); if (x && y) return [x[0] / W, y[0] / W, x[1] / W, y[1] / W, x[2], y[2]] }
  const A = [], b = []; for (const [[u, v], [x, y]] of P) { A.push([u / W, v / W, 1, 0], [-v / W, u / W, 0, 1]); b.push(x, y) } r = solve(A, b); return r ? [r[0] / W, r[1] / W, r[1] / W, -r[0] / W, r[2], r[3]] : old // the picture counts downwards, the map upwards
}

// ---- widths: from place to place along the streets, the two edges are clicked on the live map of Esri, which allows this (see README). Saved: { kind: 'width', osm, pts: [left edge, right edge], width_m }
const EVERY = 120, BIG = ['trunk', 'primary', 'secondary', 'tertiary'], SMALL = ['unclassified', 'residential', 'living_street', 'service'], RULE = { first: 'Start here: one place for each street', big: 'Big streets', small: 'Small streets', test: 'Test: 15 places whose width is known' }
let W = { which: 'first', touched: false, since: 0, stops: [], i: -1, bar: null, busy: false, days: new Map, zoomed: false }
const long = p => p.reduce((n, q, i) => i ? n + dist(q, p[i - 1]) : 0, 0)
function along(p, s) { // the place s metres from the start, and which way is left there
  for (let i = 1; i < p.length; i++) { const d = dist(p[i], p[i - 1]); if ((s <= d && d) || i == p.length - 1) { const t = d ? s / d : 0, u = d ? [(p[i][0] - p[i - 1][0]) / d, (p[i][1] - p[i - 1][1]) / d] : [1, 0]; return { q: [p[i - 1][0] + t * (p[i][0] - p[i - 1][0]), p[i - 1][1] + t * (p[i][1] - p[i - 1][1])], n: [-u[1], u[0]] } } s -= d }
}
function proj(p, x) { // s: how far along, t: how far to the left (right: less than 0), d: distance
  let b = { d: 1e9 }, n = 0; for (let i = 1; i < p.length; i++) { const l = dist(p[i], p[i - 1]); if (!l) continue; const [d, q] = onSeg(x, p[i - 1], p[i]); if (d < b.d) b = { d, s: n + dist(q, p[i - 1]), t: ((x[1] - q[1]) * (p[i][0] - p[i - 1][0]) - (x[0] - q[0]) * (p[i][1] - p[i - 1][1])) / l }; n += l } return b
}
const beside = (p, s, t) => { const { q, n } = along(p, s); return [q[0] + n[0] * t, q[1] + n[1] * t] }
function half(t, s) { const r = t.read; if (!r) return [t.w / 2, t.w / 2]; let i = r.findIndex(k => k.s > s); if (i == 0) return [r[0].l, r[0].r]; if (i < 0) return [r.at(-1).l, r.at(-1).r]; const a = r[i - 1], b = r[i], f = (s - a.s) / (b.s - a.s || 1); return [a.l + f * (b.l - a.l), a.r + f * (b.r - a.r)] }
const onMain = (p, more = 3) => base.main.some(m => { const [a, b] = m.box ??= [[Math.min(...m.p.map(q => q[0])) - 30, Math.min(...m.p.map(q => q[1])) - 30], [Math.max(...m.p.map(q => q[0])) + 30, Math.max(...m.p.map(q => q[1])) + 30]]; if (p[0] < a[0] || p[0] > b[0] || p[1] < a[1] || p[1] > b[1]) return false; return proj(m.p, p).d < (m.l + m.r) / 2 + more })
function findStops(which) {
  if (which == 'test') { const o = []; base.main.forEach((m, i) => { const L = long(m.p); if (!m.sure || L < 25) return; for (const f of [.5, .35, .65]) { const q = along(m.p, L * f).q; if (Math.abs(q[0]) < 1250 && !base.dividers.some(d => proj(d, q).d < Math.max(m.l, m.r) + 1)) { o.push({ id: 'main-' + i, s: L * f, q }); break } } }); const n = Math.min(15, o.length); return [...Array(n)].map((_, i) => o[Math.floor(i * o.length / n)]) }
  if (which == 'first') { // one place for each big street, and 40 small streets from all over: their widths then hold for the others of their kind
    const best = new Map; for (const c of findStops('big')) { const k = (c.n || c.id) + '|' + S.get(c.id).one, L = long(S.get(c.id).p); if (!c.n && L < 60) continue; if (!best.has(k) || best.get(k).L < L) best.set(k, { ...c, L }) } const s = findStops('small'), o = [...best.values()], n = Math.min(40, s.length); for (let i = 0; i < n; i++) o.push(s[Math.floor((i + .5) * s.length / n)]); return o
  }
  const list = which == 'big' ? BIG : SMALL, met = new Map, o = []; for (const t of S.values()) for (const q of t.p) { const k = key(q); met.has(k) ? met.get(k).add(t.id) : met.set(k, new Set([t.id])) }
  for (const t of S.values()) {
    const k = list.indexOf(t.k.replace('_link', '')), L = long(t.p); if (k < 0 || L < 25) continue; let n = 0; const joints = []; t.p.forEach((q, i) => { if (i) n += dist(q, t.p[i - 1]); if (met.get(key(q)).size > 1) joints.push(n) })
    const bins = Math.max(1, Math.round(L / EVERY)); for (let i = 0; i < bins; i++) { const a = L * i / bins, b = L * (i + 1) / bins; let best = [-1e9]; for (let s = Math.max(a, 5); s <= Math.min(b, L - 5); s += 5) { const v = Math.min(25, ...joints.map(j => Math.abs(j - s))) - Math.abs(s - (a + b) / 2) / 100; if (v <= best[0]) continue; const q = along(t.p, s).q; if (q[0] > -1396 && q[0] < 1268 && q[1] > -2228 && q[1] < 1972 && !onMain(q)) best = [v, s, q] } if (best[2]) o.push({ id: t.id, s: best[1], q: best[2], k, n: t.n }) } // away from junctions, where the edges are clear
  }
  const out = []; let at = [0, 0]; for (let k = 0; k < list.length; k++) { let rest = o.filter(c => c.k == k), name = null; while (rest.length) { let same = name ? rest.filter(c => c.n == name) : []; if (!same.length) same = rest; const c = same.reduce((a, b) => dist(a.q, at) <= dist(b.q, at) ? a : b); out.push(c); at = c.q; name = c.n; rest = rest.filter(x => x != c) } } return out // one street after the other, always the nearest place next
}
const street = id => String(id).startsWith('main-') ? base.main[+id.slice(5)] : S.get(id)
const real = r => r.action != 'add' || r.by || Math.abs(r.width_m - (base.streets.get(r.osm)?.w ?? -9)) > .06 // the first version of this tool ran on by itself while Space was held down: what it saved then is only the width the game had, nobody read it
const readAt = c => cor.find(r => r.kind == 'width' && real(r) && r.osm == c.id && (W.which == 'test') == (r.action == 'test') && street(c.id) && Math.abs(proj(street(c.id).p, r.pts.length > 1 ? [(r.pts[0][0] + r.pts[1][0]) / 2, (r.pts[0][1] + r.pts[1][1]) / 2] : r.pts[0]).s - c.s) < 40)
function startWidths(id) { W.stops = findStops(W.which); let i = id == null ? -1 : W.stops.findIndex(c => c.id === id); if (id != null && i < 0) say('This street is measured already, too short, or not in this list.', true); if (i < 0) i = W.stops.findIndex(c => !readAt(c)); if (!W.zoomed && cv.height) { view.s = cv.height / 90; W.zoomed = true } goTo(i < 0 ? 0 : i) }
function goTo(i) {
  W.i = i; W.touched = false; W.since = Date.now(); const c = W.stops[i]; if (!c) { W.bar = null; props(); dirty = true; return } const t = street(c.id), r = readAt(c); let s = c.s, l, m
  if (r?.pts.length > 1) { const a = proj(t.p, r.pts[0]), b = proj(t.p, r.pts[1]); s = (a.s + b.s) / 2; l = a.t; m = -b.t } else [l, m] = W.which == 'test' ? [4, 4] : half(t, s)
  W.bar = { id: c.id, s, l, r: m }; const q = beside(t.p, s, (l - m) / 2); view.x = q[0]; view.y = q[1]; day(q); props(); dirty = true
}
function edge(p, side) { // the edge nearer to the click goes there
  const b = W.bar; if (!b) return null; W.touched = true; const x = proj(street(b.id).p, p); if (!side) { if (x.d > 35) { say('That is far from the marked street. Skip to it with the arrow keys, or find it by its name.', true); return null } if (Math.abs(x.s - b.s) > 8) b.s = x.s; side = x.t > (b.l - b.r) / 2 ? 'l' : 'r' }
  const { q, n } = along(street(b.id).p, b.s), t = (p[0] - q[0]) * n[0] + (p[1] - q[1]) * n[1]; if (side == 'l') b.l = Math.max(2 - b.r, Math.min(60 - b.r, t)); else b.r = Math.max(2 - b.l, Math.min(60 - b.l, -t)); say(''); props(); dirty = true; return side
}
function day(q) { // when Esri's picture of this place was taken
  const k = Math.round(q[0] / 500) + ',' + Math.round(q[1] / 500); if (!W.days.has(k)) { const [o, a] = ll(q); W.days.set(k, fetch(`${LIVE}/identify?f=json&geometry=${o},${a}&geometryType=esriGeometryPoint&sr=4326&layers=all:0&tolerance=1&mapExtent=${o - .01},${a - .01},${o + .01},${a + .01}&imageDisplay=800,800,96&returnGeometry=false`, { referrerPolicy: 'no-referrer' }).then(r => r.json()).then(j => { const d = j.results[0].attributes['DATE (YYYYMMDD)']; return /^\d{8}$/.test(d) ? d.replace(/(....)(..)(..)/, '$1-$2-$3') : null }).catch(() => { W.days.delete(k); return null })) } return Promise.race([W.days.get(k), new Promise(r => setTimeout(r, 4000, null))])
}
function pictureAt(q) { const o = ll([q[0] - OFF[0], q[1] - OFF[1]]); return !!got.get('live/' + FINEST + '/' + Math.floor(ty(o[1], FINEST)) + '/' + Math.floor(tx(o[0], FINEST))) }
async function accept(unseen) {
  const b = W.bar, c = W.stops[W.i]; if (!b || W.busy) return; if (!W.touched && (Date.now() - W.since < 900 || !pictureAt(beside(street(b.id).p, b.s, 0)))) { say('Look first: is each pink line on the edge of the asphalt? Click where it is not.', true); return } W.busy = true; document.activeElement.blur(); const t = street(b.id), mid = beside(t.p, b.s, (b.l - b.r) / 2), s = { source: 'satellite picture: Esri World Imagery, live map', seen_on: await day(mid), basis: 'estimated' }, test = W.which == 'test', w = +(b.l + b.r).toFixed(2)
  change(s => { const old = r => r.kind == 'width' && r.osm === b.id && (r === readAt(c) || (r.action != 'test' && Math.abs(proj(t.p, r.pts[0]).s - b.s) < 15)); cor = cor.filter(r => !old(r)); cor.push({ id: newId(), kind: 'width', action: test ? 'test' : unseen ? 'unseen' : 'add', osm: b.id, ...(unseen ? { pts: [mid] } : { pts: [beside(t.p, b.s, b.l), beside(t.p, b.s, -b.r)], width_m: w, by: W.touched ? 'clicked' : 'looked' }), ...(test ? { known_m: +(t.l + t.r).toFixed(2) } : {}), ...s }) }, s)
  W.busy = false; if (await save()) say(test && !unseen ? `You read ${w.toFixed(1)} m, known is ${(t.l + t.r).toFixed(1)} m.` : 'Saved.'); skip(1, true)
}
function skip(d, open) { const n = W.stops.length; if (!n) return; if (open) { for (let j = 1; j <= n; j++) { const i = (W.i + j) % n; if (!readAt(W.stops[i])) return goTo(i) } say('All places of this list are done.'); goTo(W.i); return } goTo((W.i + d + n) % n) }
const WKEYS = { ' ': () => accept(), enter: () => accept(), x: () => accept(true), arrowright: () => skip(1), arrowleft: () => skip(-1) }
function widthPanel(b) {
  const el = (n, t, o = {}) => { const x = Object.assign(document.createElement(n), { textContent: t, ...o }); b.append(x); return x }, pick = el('select', ''); for (const k in RULE) pick.add(new Option(RULE[k], k, false, k == W.which)); pick.style.width = '100%'; pick.onchange = () => { W.which = pick.value; pick.blur(); startWidths() }
  const done = W.stops.filter(readAt).length, c = W.stops[W.i], t = c && street(c.id); el('b', `${done} of ${W.stops.length} places done`).style.cssText = 'display:block;margin-top:8px'; if (!t) return
  el('div', W.which == 'test' ? 'Known street' : `${t.n || 'street without a name'} (${t.k.replace('_', ' ')}${t.one ? ', one-way' : ''})`); if (W.bar) el('div', `${(W.bar.l + W.bar.r).toFixed(1)} m`, { id: 'wide' }).style.cssText = 'font-size:26px;font-weight:700;color:var(--y)'
  const go = (n, f, on) => { const x = el('button', n, { onclick: () => { x.blur(); f() } }); x.style.cssText = 'width:100%;margin-top:5px'; if (on) x.className = 'on' }; go(W.touched ? 'Save, next (Space)' : 'Already right, next (Space)', () => accept(), true); go('Cannot see it: trees, shadow (X)', () => accept(true)); go('Skip (→)', () => skip(1)); go('Back (←)', () => skip(-1))
  if (W.which == 'test') { const e = cor.filter(r => r.action == 'test' && r.width_m).map(r => r.width_m - r.known_m), m = a => a.sort((x, y) => x - y)[a.length >> 1]; if (e.length > 2) el('small', `Typical difference ${m(e.map(Math.abs)).toFixed(1)} m, on average ${(e.reduce((a, b) => a + b) / e.length).toFixed(1)} m too ${e.reduce((a, b) => a + b) > 0 ? 'wide' : 'narrow'}`).style.marginTop = '8px' }
  el('small', 'The edge is where the asphalt ends: not the footpath, not the earth beside it. Where a divider runs in the middle and each side has its own line, measure one side: from the divider to the outer edge. Click anywhere else along the street to measure there. Source and date are written down by themselves; every place is saved at once.').style.marginTop = '8px'
}
function widthScene(see, k) {
  const s = view.s, test = W.which == 'test', cur = W.bar && street(W.bar.id)
  if (!test) for (const t of S.values()) { // the edges as the game has them now
    if (!t.p.some(see)) continue; let n = 0; const L = [], R = [], at = t.p.map((q, i) => i ? n += dist(q, t.p[i - 1]) : 0).concat((t.read || []).map(r => r.s)).sort((a, b) => a - b); for (const x of at) { const [l, r] = half(t, x), a = along(t.p, Math.max(0, x - .05)).n, b = along(t.p, Math.min(n, x + .05)).n, q = along(t.p, x).q, m = [a[0] + b[0], a[1] + b[1]], d = Math.max(.6, (m[0] ** 2 + m[1] ** 2) / 2); L.push([q[0] + m[0] / d * l, q[1] + m[1] / d * l]); R.push([q[0] - m[0] / d * r, q[1] - m[1] / d * r]) }
    if (t.hid === undefined) t.hid = onMain(along(t.p, n / 2).q, 0); if (t.hid) continue; g.lineWidth = (t == cur ? 2.5 : 1.3) * k; g.strokeStyle = t.read ? '#3ddc84' : t == cur ? '#ffd43b' : '#ffd43b99'; for (const e of [L, R]) { path(e); g.stroke() }
  }
  if (!test) for (const m of base.main) if (m.p.some(see)) { let n = 0; const at = m.p.map((q, i) => i ? n += dist(q, m.p[i - 1]) : 0); g.lineWidth = 1.3 * k; g.strokeStyle = '#74c0fc'; for (const e of [m.l, -m.r]) { path(at.map(x => beside(m.p, x, e))); g.stroke() } }
  for (const c of W.stops) if (see(c.q) && s < 5) dot(c.q, 4 * k, readAt(c) ? '#3ddc84' : '#fff')
  if (!cur) return; const b = W.bar, p = cur.p, { n } = along(p, b.s), u = [n[1], -n[0]], A = beside(p, b.s, b.l), B = beside(p, b.s, -b.r), far = Math.max(b.l, b.r) + 25
  g.lineCap = 'butt'; path([beside(p, b.s, far), beside(p, b.s, -far)]); g.setLineDash([5 * k, 6 * k]); g.lineWidth = 1 * k; g.strokeStyle = '#ffffff88'; g.stroke(); g.setLineDash([]); path([A, B]); g.lineWidth = 2 * k; g.strokeStyle = '#fff'; g.stroke()
  for (const q of [A, B]) { path([[q[0] - u[0] * 9, q[1] - u[1] * 9], [q[0] + u[0] * 9, q[1] + u[1] * 9]]); g.lineWidth = 2.5 * k; g.strokeStyle = '#ff5ca8'; g.stroke(); dot(q, 5.5 * k, '#fff', '#ff5ca8') }
  const [x, y] = sc(beside(p, b.s, b.l + 6)); g.font = `700 ${17 * k}px system-ui`; g.textAlign = 'center'; g.lineWidth = 5; g.strokeStyle = '#000c'; g.strokeText((b.l + b.r).toFixed(1) + ' m', x, y); g.fillStyle = '#fff'; g.fillText((b.l + b.r).toFixed(1) + ' m', x, y)
}

// ---- what lies underneath: the tile package from this computer, areas from OpenStreetMap, contour lines
const COLOUR = { learn: '#f2b441', hospital: '#ef6f6c', worship: '#a78bda', parking: '#5b9bd5', green: '#7fc97f', water: '#6bb7e8', trade: '#f0a3a0', public: '#8d99ae', bare: '#c9b79c', homes: '#e4ddd3' }, DARK = { learn: '#7a4b00', hospital: '#8f1d1b', worship: '#4c2f85', parking: '#1d4e89', green: '#1f5f2a', water: '#125a86' }
const ROAD = { trunk: '#e5735c', primary: '#f5a35c', secondary: '#f8d568', tertiary: '#fff3a6' }
let places = [], hills = null, deepest = 0; const got = new Map
const lonx = (x, z) => x / 2 ** z * 360 - 180, laty = (y, z) => Math.atan(Math.sinh(Math.PI * (1 - 2 * y / 2 ** z))) * 180 / Math.PI, tx = (l, z) => (l + 180) / 360 * 2 ** z, ty = (l, z) => (1 - Math.asinh(Math.tan(l * Math.PI / 180)) / Math.PI) / 2 * 2 ** z
const OFF = [-.48, 1.77] // the satellite picture lies this far beside the map (29 roofs compared, 25 December 2026)
const LIVE = 'https://services.arcgisonline.com/arcgis/rest/services/World_Imagery/MapServer', FINEST = 19 // Esri has nothing sharper here
function tiles(a, b, live) { // a: lower left corner of the view in metres, b: upper right
  const z = Math.max(1, Math.min(live ? FINEST : deepest, Math.ceil(Math.log2(152600 * view.s)))), A = ll([a[0] - OFF[0], a[1] - OFF[1]]), B = ll([b[0] - OFF[0], b[1] - OFF[1]]); let n = 0; g.imageSmoothingEnabled = true
  for (let x = Math.floor(tx(A[0], z)); x <= tx(B[0], z); x++) for (let y = Math.floor(ty(B[1], z)); y <= ty(A[1], z); y++) {
    const at = z + '/' + y + '/' + x, key = (live ? 'live/' : '') + at; let i = got.get(key)
    if (i === undefined) { if (got.size > 900) for (const q of [...got.keys()].slice(0, 300)) got.delete(q); got.set(key, i = null); fetch(live ? `${LIVE}/tile/${at}` : 'picture/' + at, live ? { referrerPolicy: 'no-referrer' } : {}).then(r => r.status == 200 ? r.blob() : null).then(b => b && createImageBitmap(b)).then(b => { got.set(key, b || false); dirty = true }).catch(() => { got.delete(key); if (live) say('The live map of Esri does not answer. Is the internet on?', true) }) }
    if (!i) continue; n++; const p = xy([lonx(x, z), laty(y, z)]), q = xy([lonx(x + 1, z), laty(y + 1, z)]), u = sc([p[0] + OFF[0], p[1] + OFF[1]]), v = sc([q[0] + OFF[0], q[1] + OFF[1]]); g.drawImage(i, u[0], u[1], v[0] - u[0] + .6, v[1] - u[1] + .6)
  } return n > 0
}
function contours(w, h) { // every 2 m a thin line, every 10 m a thick one, in metres above the sea
  const thin = new Path2D, thick = new Path2D, names = []
  for (let j = 0; j < h - 1; j++) for (let i = 0; i < w - 1; i++) {
    const o = j * w + i, v = [H[o] / 100 + SEA, H[o + 1] / 100 + SEA, H[o + w + 1] / 100 + SEA, H[o + w] / 100 + SEA], lo = Math.min(...v), hi = Math.max(...v)
    for (let z = Math.ceil(lo / 2) * 2; z <= hi; z += 2) { const e = []; for (let q = 0; q < 4; q++) { const a = v[q], b = v[(q + 1) % 4]; if ((a < z) != (b < z)) { const t = (z - a) / (b - a); e.push([[i + t, j], [i + 1, j + t], [i + 1 - t, j + 1], [i, j + 1 - t]][q]) } } for (let q = 0; q + 1 < e.length; q += 2) { const p = z % 10 ? thin : thick, m = c => [c[0] * 4 - 1408, c[1] * 4 - 2240], a = m(e[q]), b = m(e[q + 1]); p.moveTo(...a); p.lineTo(...b); if (z % 10 == 0 && (i * 7 + j * 13) % 41 == 0) names.push([...a, z]) } }
  } return { thin, thick, names }
}

// ---- drawing
function path(p, shut) { g.beginPath(); p.forEach((q, i) => { const [x, y] = sc(q); i ? g.lineTo(x, y) : g.moveTo(x, y) }); if (shut) g.closePath() }
function dot(p, r, c, o = '#22252b') { const [x, y] = sc(p); g.beginPath(); g.arc(x, y, r, 0, 7); g.fillStyle = c; g.fill(); g.lineWidth = 1.5; g.strokeStyle = o; g.stroke() }
// ---- overlaps: what the builder cut or took away because it stood on a street, on the kerb or nearer than 1 m (trees). Saved: { kind: 'conflict', action, what: 'house' or 'tree', osm: the street, or '*' for all that are left }
const O = { list: [], i: 0, house: null }, BYHAND = () => ({ source: 'decision in the map editor', seen_on: new Date().toLocaleDateString('sv'), basis: 'estimated' })
const answer = (osm, what) => (cor.find(c => c.kind == 'conflict' && c.osm === osm && c.what == what) || cor.find(c => c.kind == 'conflict' && c.osm == '*' && c.what == what))?.action
const houseGone = c => c.p && cor.some(q => q.kind == 'building' && q.action == 'remove' && inside(q.pts[0], pairs(c.p)))
const settled = o => (!o.houses.some(c => !houseGone(c)) || answer(o.id, 'house')) && (!o.trees.length || answer(o.id, 'tree'))
function startOverlaps() {
  if (!O.list.length) { const m = new Map; for (const c of base.clash) { if (!m.has(c.osm)) m.set(c.osm, { id: c.osm, name: c.name, all: [], houses: [], trees: [], lost: 0 }); const o = m.get(c.osm); o.all.push(c); o[c.kind == 'house' ? 'houses' : 'trees'].push(c); o.lost += c.lost || 0 } O.list = [...m.values()].sort((a, b) => b.lost - a.lost) }
  const i = O.list.findIndex(o => !settled(o)); toStreet(i < 0 ? 0 : i)
}
function toStreet(i) { O.i = i; O.house = null; const o = O.list[i]; if (o) { const x = o.all.map(c => c.x), y = o.all.map(c => c.y), a = Math.min(...x), b = Math.max(...x), c = Math.min(...y), d = Math.max(...y); view = { x: (a + b) / 2, y: (c + d) / 2, s: Math.max(.6, Math.min(8, cv.width / (b - a + 60), cv.height / (d - c + 60))) } } props(); dirty = true }
function nextStreet(d, open) { const n = O.list.length; if (!n) return; if (open) for (let j = 1; j <= n; j++) { const i = (O.i + j) % n; if (!settled(O.list[i])) return toStreet(i) } toStreet((O.i + d + n) % n); if (open) say('Every street has an answer.') }
async function decide(what, action, all) {
  const o = O.list[O.i]; if (!o) return; const id = all ? '*' : o.id, at = o.all[0]
  change(s => { cor = cor.filter(c => !(c.kind == 'conflict' && c.osm === id && c.what == what)); cor.push({ id: newId(), kind: 'conflict', action, what, osm: id, ...(all ? {} : { pts: [[at.x, at.y]] }), ...s }) }, BYHAND())
  if (await save()) { say('Saved.'); if (settled(o)) nextStreet(1, true); else props() }
}
async function wholeHouse() { const c = O.house; if (!c) { say('Click a red house first.', true); return } change(s => cor.push({ id: newId(), kind: 'building', action: 'remove', pts: [core(pairs(c.p))], ...s }), BYHAND()); O.house = null; if (await save()) say('Saved: this house is taken away.'); props() }
function measureHere() { const o = O.list[O.i]; if (!o) return; if (!S.has(o.id)) { say('This street is no longer on the map.', true); return } const c = o.houses.slice().sort((a, b) => b.deep - a.deep)[0] || o.all[0]; use('width'); const t = street(o.id), r = t && proj(t.p, [c.x, c.y]); if (!r) return; const i = W.stops.findIndex(q => q.id === o.id); if (i >= 0) W.i = i; const [l, m] = half(t, r.s); W.touched = false; W.since = Date.now(); W.bar = { id: o.id, s: r.s, l, r: m }; view = { ...view, x: along(t.p, r.s).q[0], y: along(t.p, r.s).q[1], s: cv.height / 60 }; props(); dirty = true }
const OKEYS = { 1: () => decide('house', 'cut'), 2: measureHere, 3: () => decide('tree', 'move'), 4: () => decide('tree', 'leave out'), d: wholeHouse, arrowright: () => nextStreet(1), arrowleft: () => nextStreet(-1) }
function overlapPanel(b) {
  const el = (n, t, o = {}) => { const x = Object.assign(document.createElement(n), { textContent: t, ...o }); b.append(x); return x }, o = O.list[O.i]; if (!o) { el('small', 'Nothing stands in the way. Or the city was not built yet.'); return }
  const go = (n, f, on) => { const x = el('button', n, { onclick: () => { x.blur(); f() } }); x.style.cssText = 'width:100%;margin-top:5px;text-align:left'; if (on) x.className = 'on' }, h = o.houses.filter(c => !houseGone(c)), t = o.trees, deep = Math.max(0, ...h.map(c => c.deep)), ah = answer(o.id, 'house'), at = answer(o.id, 'tree')
  el('b', `${O.list.filter(settled).length} of ${O.list.length} streets decided`).style.cssText = 'display:block;margin-top:8px'; el('div', o.name || 'street without a name').style.cssText = 'font-size:17px;font-weight:700'
  if (h.length) { el('div', `${h.length} house${h.length > 1 ? 's' : ''} in the way, up to ${deep.toFixed(1)} m`); go('1  Street is right: cut the houses', () => decide('house', 'cut'), ah == 'cut'); go('2  Street is too wide: measure it here', measureHere) }
  if (t.length) { el('div', `${t.length} tree${t.length > 1 ? 's' : ''} in the way`).style.marginTop = '8px'; go('3  Trees: put them 1 m beside', () => decide('tree', 'move'), at == 'move'); go('4  Trees: leave them out', () => decide('tree', 'leave out'), at == 'leave out') }
  if (O.house) { el('div', `Chosen house: ${O.house.area} m², ${O.house.lost} m² of it in the way`).style.marginTop = '8px'; go('D  Take this whole house away', wholeHouse) }
  go('→  Next street', () => nextStreet(1)); go('←  Back', () => nextStreet(-1)); el('h3', 'For all streets that are left')
  go('Cut the houses', () => decide('house', 'cut', true), answer('*', 'house') == 'cut'); go('Put the trees 1 m beside', () => decide('tree', 'move', true), answer('*', 'tree') == 'move')
  el('small', 'Red: in the way. Green: where a tree would go. Until you decide, houses stay cut and trees stay away. Every answer is saved at once; Undo takes it back. It shows after "Build the city".').style.marginTop = '8px'
}
function overlapScene(see, k) { const s = view.s, now = O.list[O.i]; for (const o of O.list) for (const c of o.all) { if (!see([c.x, c.y])) continue; const mine = o === now; if (c.p) { path(pairs(c.p), true); g.fillStyle = mine ? '#ff3b3055' : '#ff3b3018'; g.fill(); g.lineWidth = c === O.house ? 4 : mine ? 2 : 1; g.strokeStyle = houseGone(c) ? '#555' : mine ? '#ff3b30' : '#ff3b3077'; g.stroke() } else { dot([c.x, c.y], Math.max(2.5, .35 * s), mine ? '#ff3b30' : '#ff3b3077'); if (mine && c.to && answer(o.id, 'tree') != 'leave out') dot(c.to, Math.max(2.5, .35 * s), '#40c057') } } }
const ONLY = {} // while widths are read, only the picture and the edges show
function paint() { requestAnimationFrame(paint); scene(tool == 'width' ? ONLY : show) }
function scene(show) {
  const k = devicePixelRatio, w = Math.round(cv.clientWidth * k), h = Math.round(cv.clientHeight * k); if (cv.width != w || cv.height != h) { cv.width = w; cv.height = h; dirty = true } if (!dirty) return; dirty = false
  g.setTransform(1, 0, 0, 1, 0, 0); g.fillStyle = '#a9bd8c'; g.fillRect(0, 0, w, h); const a = wo([0, h]), b = wo([w, 0]), see = p => p[0] > a[0] - 40 && p[0] < b[0] + 40 && p[1] > a[1] - 40 && p[1] < b[1] + 40, s = view.s
  if (show.ground && shade) { const [x, y] = sc([-1410, 1986]); g.imageSmoothingEnabled = true; g.drawImage(shade, x, y, shade.width * 4 * s, shade.height * 4 * s) }
  const live = tool == 'width' || tool == 'overlap' || show['esri live'], sat = live ? tiles(a, b, true) : show.satellite && deepest && tiles(a, b); $('thanks').hidden = !live
  if (tool == 'width') { widthScene(see, k); return }
  if (show.openstreetmap) for (const o of places) if (o.p.length > 2 && o.p.some(see)) { path(o.p, true); g.fillStyle = COLOUR[o.k] + (sat ? '40' : o.k == 'homes' ? '55' : 'cc'); g.fill(); if (o.k != 'homes') { g.lineWidth = sat ? 2 : 1; g.strokeStyle = COLOUR[o.k]; g.stroke() } }
  if (show.pictures) for (const p of pics) if (p.fit) { const f = p.fit; g.save(); g.globalAlpha = p.dim; g.setTransform(f[0] * s, -f[1] * s, f[2] * s, -f[3] * s, ...sc([f[4], f[5]])); g.drawImage(p.img, 0, 0); g.restore() }
  g.lineJoin = g.lineCap = 'round'; const over = sat || (show.pictures && pics.length)
  if (show.houses && s > .3) { g.lineWidth = 1; for (const q of base.houses) if (see(q.p[0])) { path(q.p, true); const x = G.building.length && lost('building', q.p); g.fillStyle = x ? '#ff3b3044' : over ? '#ffb27a18' : '#c9a58c'; g.fill(); g.strokeStyle = x ? '#ff3b30' : over ? '#ffb27a' : '#7a5240'; g.stroke() } for (const c of cor) if (c.kind == 'building' && c.action == 'add') { path(c.pts, true); g.fillStyle = '#ffc21a55'; g.fill(); g.strokeStyle = '#ff8f1f'; g.lineWidth = 2; g.stroke() } }
  if (show.streets) {
    g.lineCap = 'butt'; for (const m of base.main) { path(m.p); g.lineWidth = Math.max(2, (m.l + m.r) * s); g.strokeStyle = over ? '#5b6b7a55' : '#8d97a3'; g.stroke() }
    g.lineCap = 'round'; for (const t of S.values()) if (t.p.some(see) || t.p.length < 3) { path(t.p); g.lineWidth = Math.max(1.5, t.w * s); g.strokeStyle = t.cor ? '#ffc21a88' : over ? '#ffffff40' : ROAD[t.k] || '#f4efe2'; g.stroke(); g.lineWidth = over ? 2 : 1; g.strokeStyle = t.cor ? '#d96b00' : t.hand ? '#2f9e44' : over ? ROAD[t.k] || '#fff' : '#666'; g.stroke(); if (t.one && s > .8) for (let i = 1; i < t.p.length; i++) if (dist(t.p[i], t.p[i - 1]) * s > 40) { const [x, y] = sc([(t.p[i][0] + t.p[i - 1][0]) / 2, (t.p[i][1] + t.p[i - 1][1]) / 2]), r = Math.atan2(t.p[i - 1][1] - t.p[i][1], t.p[i][0] - t.p[i - 1][0]); g.save(); g.translate(x, y); g.rotate(r); g.beginPath(); g.moveTo(7, 0); g.lineTo(-5, -5); g.lineTo(-5, 5); g.fillStyle = '#2b6cb0'; g.fill(); g.restore() } }
    for (const c of cor) if (c.kind == 'street' && c.action == 'remove') { const t = base.streets.get(c.osm); if (t) { path(t.p); g.setLineDash([8, 6]); g.lineWidth = 2.5; g.strokeStyle = '#ff3b30'; g.stroke(); g.setLineDash([]) } }
  }
  const line = (p, wide, c) => { path(p); g.lineCap = 'butt'; g.setLineDash([Math.max(2, .5 * s), Math.max(2, .5 * s)]); g.lineWidth = Math.max(3, wide * s); g.strokeStyle = c; g.stroke(); g.setLineDash([]) }
  for (const z of base.zebra) line(z.p, z.w, '#ffffffdd'); for (const c of cor) if (c.kind == 'crossing') line(c.pts, c.width_m, '#ffc21a')
  if (show.trees && s > .7) for (const t of base.trees) if (see(t.p)) dot(t.p, Math.max(1.5, t.s * 1.1 * s), lost('tree', t.p) ? '#ff3b3088' : '#3f8f4a99', '#2f6b38')
  if (show.lamps && s > .7) for (const l of base.lamps) if (see(l)) dot(l, 3 * k, lost('lamp', l) ? '#ff3b30' : '#ffe27a')
  for (const q of base.signals) dot(q, 5 * k, '#e03131')
  for (const c of cor) if (c.action == 'add' && c.pts.length == 1) dot(c.pts[0], (c.kind == 'tree' ? Math.max(4, c.height_m * .1 * s) : 6 * k), { tree: '#37b24d', lamp: '#ffd43b', signal: '#e03131', height: '#7048e8' }[c.kind], '#ff8f1f')
  if (show.streets && s > .55) { g.font = `600 ${13 * k}px system-ui`; g.textAlign = 'center'; const had = new Set; for (const t of S.values()) if (t.n && !had.has(t.n)) { const m = t.p[t.p.length >> 1]; if (!see(m)) continue; had.add(t.n); const [x, y] = sc(m); g.lineWidth = 4; g.strokeStyle = '#fffd'; g.strokeText(t.n, x, y); g.fillStyle = '#22252b'; g.fillText(t.n, x, y) } }
  path([[-1408, -2240], [1280, -2240], [1280, 1984], [-1408, 1984]], true); g.setLineDash([12, 8]); g.lineWidth = 2; g.strokeStyle = '#22252b'; g.stroke(); g.setLineDash([]) // the game's map ends here
  if (show.contours && hills) { const o = sc([0, 0]); for (const [q, c, w] of [[hills.thin, sat ? '#ffe8a8aa' : '#7a552f66', 1], [hills.thick, sat ? '#ffd166' : '#6b4423', 2]]) { if (w == 1 && s < .5) continue; g.save(); g.setTransform(s, 0, 0, -s, ...o); g.lineWidth = w / s; g.strokeStyle = c; g.stroke(q); g.restore() }
    if (s > .35) { g.font = `600 ${11 * k}px system-ui`; g.textAlign = 'center'; g.textBaseline = 'middle'; const had = new Set; for (const [x, y, z] of hills.names) { const q = sc([x, y]), c = Math.round(q[0] / 170 / k) + ',' + Math.round(q[1] / 130 / k); if (q[0] < 0 || q[0] > w || q[1] < 0 || q[1] > h || had.has(c)) continue; had.add(c); g.lineWidth = 3; g.strokeStyle = '#fffc'; g.strokeText(z + ' m', ...q); g.fillStyle = '#5a3515'; g.fillText(z + ' m', ...q) } g.textBaseline = 'alphabetic' } }
  if (show.openstreetmap && s > .45) { g.font = `600 ${12 * k}px system-ui`; g.textAlign = 'center'; const had = new Set; for (const o of places) if (o.n && see(o.c)) { const q = sc(o.c), c = Math.round(q[0] / 120 / k) + ',' + Math.round(q[1] / 26 / k); if (had.has(c)) continue; had.add(c); if (o.p.length == 1) dot(o.c, 4 * k, COLOUR[o.k]); g.lineWidth = 4; g.strokeStyle = '#fffd'; g.strokeText(o.n, q[0], q[1] - 7 * k); g.fillStyle = DARK[o.k] || '#333'; g.fillText(o.n, q[0], q[1] - 7 * k) } }
  if (sel) { let c = corners(sel).map(q => drag && 'corner' in drag && key(q) == key(drag.from) ? drag.to : q); if (c.length > 1) { path(c, sel.kind == 'building'); g.lineWidth = 3; g.strokeStyle = '#1c7ed6'; g.stroke() } for (const q of c) dot(q, 5 * k, '#fff', '#1c7ed6') }
  if (draw) { const p = wo(mouse); path([...draw, tool == 'street' ? snap(p) : p], tool == 'building'); g.lineWidth = 3; g.strokeStyle = '#ff8f1f'; g.stroke(); for (const q of draw) dot(q, 4 * k, '#fff', '#ff8f1f') } else if (tool == 'street') { const p = snap(wo(mouse)); dot(p, 4 * k, '#ff8f1f') }
  if (tool == 'overlap') overlapScene(see, k)
  if (pairing?.pic) dot(pairing.world, 7 * k, '#f03e3e'); if (pairing) for (const [, q] of pairing.p.pairs) dot(q, 5 * k, '#1c7ed6')
}
function high(p) { const u = Math.max(0, Math.min(671.99, (p[0] + 1408) / 4)), v = Math.max(0, Math.min(1055.99, (p[1] + 2240) / 4)), i = u | 0, j = v | 0, a = u - i, b = v - j, h = (x, y) => H[y * 673 + x] / 100; return (h(i, j) * (1 - a) + h(i + 1, j) * a) * (1 - b) + (h(i, j + 1) * (1 - a) + h(i + 1, j + 1) * a) * b }

// ---- open and save
const gj = () => ({ type: 'FeatureCollection', features: cor.map(({ pts, ...q }) => ({ type: 'Feature', properties: q, geometry: !pts ? null : q.kind == 'building' && q.action == 'add' ? { type: 'Polygon', coordinates: [[...pts, pts[0]].map(ll)] } : pts.length > 1 || q.kind == 'street' ? { type: 'LineString', coordinates: pts.map(ll) } : { type: 'Point', coordinates: ll(pts[0]) } })) })
const post = (u, d) => fetch(u, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(d) })
async function save() { const now = JSON.stringify(cor), r = await post('corrections', gj()).catch(() => null); if (r?.ok) { saved = now; fresh(); say('Saved to data/corrections.geojson.') } else say('Not saved: ' + (r ? (await r.json().catch(() => ({}))).error || r.status : 'the program behind this page has stopped'), true); return !!r?.ok }
onbeforeunload = e => { if (JSON.stringify(cor) != saved) e.preventDefault() }
async function watch() { const j = await (await fetch('build')).json(); $('build').hidden = !j.can; $('build').disabled = j.runs; if (j.text) { $('log').hidden = false; $('log').textContent = j.text; $('log').scrollTop = 1e6 } if (j.runs) setTimeout(watch, 1000) }
$('undo').onclick = () => step(undo, redo); $('redo').onclick = () => step(redo, undo); $('save').onclick = save; $('build').onclick = async () => { if (await save()) { await post('build', {}); watch() } }
$('find').onchange = e => { const t = [...S.values()].find(t => t.n.toLowerCase() == e.target.value.toLowerCase()); if (t) { const m = t.p[t.p.length >> 1]; if (tool == 'width') return startWidths(t.id); view = { x: m[0], y: m[1], s: 2 }; sel = { kind: 'street', id: t.id }; props(); dirty = true } }
for (const i of ['skind', 'sname', 'sdate', 'sbasis']) { $(i).value = localStorage[i] ?? $(i).value; $(i).addEventListener('change', () => localStorage[i] = $(i).value) }
for (const t in TOOLS) { const b = document.createElement('button'); b.dataset.t = t; b.append(TOOLS[t][0], Object.assign(document.createElement('kbd'), { textContent: TOOLS[t][1] })); b.onclick = () => use(t); $('tools').append(b) }
for (const s in show) { const l = document.createElement('label'), i = document.createElement('input'); i.type = 'checkbox'; i.checked = show[s]; i.onchange = () => { show[s] = i.checked; dirty = true }; l.append(s, i); $('show').append(l) }
(async () => {
  use('choose'); const j = n => fetch('city/' + n).then(r => { if (!r.ok) throw Error(n + ' is missing: run tools/make_city.py once'); return r.json() }), [st, bu, th, ci, he, co, pl, pk, cl] = await Promise.all([j('streets.json'), j('buildings.json'), j('things.json'), j('city.json'), fetch('city/heights.bin').then(r => r.arrayBuffer()), fetch('corrections').then(r => r.json()), j('places.json').catch(() => ({ places: [] })), fetch('picture').then(r => r.json()), j('conflicts.json').catch(() => [])]); base.clash = cl
  deepest = pk.top; if (!deepest) { show.satellite = false; $('show').querySelector('label').hidden = true }
  places = pl.places.map(o => { const p = pairs(o[2]); return { k: o[0], n: o[1], p, c: p.reduce((a, q) => [a[0] + q[0] / p.length, a[1] + q[1] / p.length], [0, 0]) } })
  for (const s of st.streets) base.streets.set(s[0], { id: s[0], k: s[1], n: s[2], w: s[3], one: !!s[4], p: pairs(s[5]), hand: s[6] }); base.main = st.main.map(m => ({ p: pairs(m[0]), l: m[1], r: m[2], sure: m[3] }))
  for (const q in bu) { const [i, k] = q.split(',').map(Number), ox = ci.x0 + i * ci.chunk_m, oy = ci.y0 + k * ci.chunk_m; for (const b of bu[q]) base.houses.push({ p: pairs(b.slice(5)).map(c => [ox + c[0] / 10, oy + c[1] / 10]), h: b[2] / 10 }) }
  for (const q of th.kit) { const d = st.kit[q[0]] || [8, 8, 6], a = -q[3] * Math.PI / 180, x = d[0] * q[4] / 2, y = d[1] * q[5] / 2; base.houses.push({ h: d[2] * q[6], p: [[-x, -y], [x, -y], [x, y], [-x, y]].map(c => [q[1] + c[0] * Math.cos(-a) - c[1] * Math.sin(-a), q[2] + c[0] * Math.sin(-a) + c[1] * Math.cos(-a)]) }) }
  for (const h of base.houses) { const k = Math.floor(h.p[0][0] / CELL) + ',' + Math.floor(h.p[0][1] / CELL); houseAt.has(k) ? houseAt.get(k).push(h) : houseAt.set(k, [h]) }
  base.trees = th.trees.map(t => ({ p: [t[1], t[2]], s: t[3] })); base.lamps = th.lamps.map(l => [l[0], l[1]]); base.zebra = th.zebra.map(z => ({ p: [[z[0], z[1]], [z[2], z[3]]], w: z[4] })); base.dividers = th.dividers.map(d => pairs(d[3])); base.signals = (th.signals || []).map(s => [s[0], s[1]])
  H = new Int16Array(he); const w = ci.grid[0], h = ci.grid[1]; hills = contours(w, h); shade = new OffscreenCanvas(w, h); const im = new ImageData(w, h); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) { const i = y * w + x, z = H[i] / 100 + SEA, sl = (H[Math.min(i + 1, H.length - 1)] - H[i] - (H[Math.min(i + w, H.length - 1)] - H[i])) / 400, l = Math.max(.55, Math.min(1.25, .95 + sl * 1.8)), t = Math.min(1, z / 70), o = ((h - 1 - y) * w + x) * 4; im.data[o] = (150 + 60 * t) * l; im.data[o + 1] = (182 + 8 * t) * l; im.data[o + 2] = (120 + 25 * t) * l; im.data[o + 3] = 255 } shade.getContext('2d').putImageData(im, 0, 0)
  cor = co.features.map(f => { const c = f.geometry?.coordinates, t = f.geometry?.type; return { ...f.properties, ...(c ? { pts: (t == 'Point' ? [c] : t == 'Polygon' ? c[0].slice(0, -1) : c).map(xy) } : {}) } }); saved = JSON.stringify(cor)
  $('names').append(...[...new Set([...base.streets.values()].map(s => s.n).filter(Boolean))].sort().map(n => new Option(n))); for (const p of await store(s => s.getAll()).catch(() => [])) await load(p).catch(() => {}); fresh(); watch(); paint()
})().catch(e => say(String(e.message || e), true))
