// Turns one moment of a scene into a single closed solid for 3D printing, in real size.
//
//   1. A coarse look finds the bricks of space that hold any surface. Only those are measured finely.
//   2. The shader measures the distance to the printed solid there. Parts thinner than the printer can make
//      are thickened first, in the distance field, so that nothing tears.
//   3. Marching cubes turns it into triangles. Each side of a triangle lies on a wall between two cells and is
//      used by one triangle of each, so the surface is closed by construction.
//   4. Closed hollows are filled and loose parts removed; then flat areas are simplified.
import { build, Cancelled, Gpu, Grow, read, sleep, tint, type ExportJob, type ExportResult, type Mesh } from './exportScene';
import type { SimplifyJob } from './simplify.worker';

export type PrintJob = ExportJob & { width: number; thin: number; format: 'stl' | 'fbx'; inside: boolean };      // millimetres

const BRICK = 8, FINEST = 1600, COARSEST = 1000;           // points across the scene

// ---- Marching cubes ----
// Corner bits: 1 = x, 2 = y, 4 = z. The 12 edges are (first corner, axis).
const EDGES: [number, number][] = []; for (const axis of [1, 2, 4]) for (let k = 0; k < 8; k++) if (!(k & axis)) EDGES.push([k, axis]);
const edgeOf = (a: number, b: number) => EDGES.findIndex(([k, axis]) => k === Math.min(a, b) && axis === (a ^ b));
const WALLS = [1, 2, 4].flatMap(axis => [0, axis].map(side => { const [u, v] = [1, 2, 4].filter(x => x !== axis); return [side, side | u, side | u | v, side | v]; }));
const sameWall = (a: number, b: number) => WALLS.some(w => [a, b].every(e => w.includes(EDGES[e][0]) && w.includes(EDGES[e][0] | EDGES[e][1])));
// For every pattern of solid corners: closed loops of edges, each cut into triangles. 12 stands for the middle of the loop.
const TABLE = Array.from({ length: 256 }, (_, solid) => {
  const next = new Map<number, number[]>(), join = (a: number, b: number) => { for (const [x, y] of [[a, b], [b, a]]) next.set(x, [...(next.get(x) ?? []), y]); };
  for (const w of WALLS) {
    const cut = [0, 1, 2, 3].filter(i => (solid >> w[i] & 1) !== (solid >> w[(i + 1) & 3] & 1)).map(i => edgeOf(w[i], w[(i + 1) & 3]));
    if (cut.length === 2) join(cut[0], cut[1]);
    // Two solid corners across from each other stay apart. The cell behind this wall decides the same.
    else if (cut.length === 4) for (let i = 0; i < 4; i++) if (solid >> w[i] & 1) join(edgeOf(w[(i + 3) & 3], w[i]), edgeOf(w[i], w[(i + 1) & 3]));
  }
  const loops: { loop: number[]; tris: number[] }[] = [], done = new Set<number>();
  for (const first of next.keys()) {
    if (done.has(first)) continue;
    const loop = [first]; done.add(first);
    for (;;) { const step = next.get(loop[loop.length - 1])!.find(e => !done.has(e)); if (step === undefined) break; loop.push(step); done.add(step); }
    // Turn it so that it faces out of the solid.
    const at = (e: number) => [1, 2, 4].map(b => (EDGES[e][0] & b ? 1 : 0) + (EDGES[e][1] === b ? .5 : 0)), area = [0, 0, 0], out = [0, 0, 0], o = at(loop[0]);
    loop.forEach((e, i) => {
      const p = at(e).map((x, k) => x - o[k]), q = at(loop[(i + 1) % loop.length]).map((x, k) => x - o[k]); for (let k = 0; k < 3; k++) area[k] += p[(k + 1) % 3] * q[(k + 2) % 3] - p[(k + 2) % 3] * q[(k + 1) % 3];
      out[[1, 2, 4].indexOf(EDGES[e][1])] += solid >> EDGES[e][0] & 1 ? 1 : -1;
    });
    if (area[0] * out[0] + area[1] * out[1] + area[2] * out[2] < 0) loop.reverse();
    // A diagonal must not lie in a wall, where the neighbour could draw the same one.
    const n = loop.length, start = n === 3 ? 0 : loop.findIndex((e, i) => loop.every((_, k) => k < 2 || k > n - 2 || !sameWall(e, loop[(i + k) % n]))), tris: number[] = [];
    if (start >= 0) for (let k = 1; k < n - 1; k++) tris.push(loop[start], loop[(start + k) % n], loop[(start + k + 1) % n]);
    else for (let k = 0; k < n; k++) tris.push(12, loop[k], loop[(k + 1) % n]);
    loops.push({ loop, tris });
  }
  return loops;
});

class Cubes {
  points = new Grow(new Float32Array(1 << 20)); faces = new Grow(new Uint32Array(1 << 21));
  // Vertices by edge: x and z edges of the lower and upper layer, y edges between. Numbers only grow, so an
  // entry below the number a layer started with is left over from an earlier one.
  private planes: Int32Array[]; private started = [0, 0]; private count = 0;
  constructor(private n: number, private cell: number, private origin: number[]) { this.planes = Array.from({ length: 5 }, () => new Int32Array(n * n).fill(-1)); }

  layer(y: number, low: Float32Array, high: Float32Array, active: Uint8Array, tiles: number) {
    const { n, cell, origin, points, faces } = this, [lx, lz, hx, hz, up] = this.planes, before = this.started[1], start = this.count, v = new Float32Array(8), at = new Int32Array(13);
    const offset = [0, 1, 0, 1, n, n + 1, n, n + 1];
    for (let tz = 0; tz < tiles; tz++) for (let tx = 0; tx < tiles; tx++) {
      if (!active[tz * tiles + tx]) continue;
      const x1 = Math.min(n - 1, (tx + 1) * BRICK), z1 = Math.min(n - 1, (tz + 1) * BRICK);
      for (let z = tz * BRICK; z < z1; z++) for (let x = tx * BRICK, i = z * n + x; x < x1; x++, i++) {
        const solid = (low[i] < 0 ? 1 : 0) | (low[i + 1] < 0 ? 2 : 0) | (high[i] < 0 ? 4 : 0) | (high[i + 1] < 0 ? 8 : 0) | (low[i + n] < 0 ? 16 : 0) | (low[i + n + 1] < 0 ? 32 : 0) | (high[i + n] < 0 ? 64 : 0) | (high[i + n + 1] < 0 ? 128 : 0);
        if (solid === 0 || solid === 255) continue;
        for (let k = 0; k < 8; k++) v[k] = (k & 2 ? high : low)[i + offset[k]];
        for (const { loop, tris } of TABLE[solid]) {
          for (const e of loop) {
            const [k, axis] = EDGES[e], j = i + offset[k], upper = k & 2, plane = axis === 2 ? up : axis === 1 ? (upper ? hx : lx) : (upper ? hz : lz);
            if (plane[j] >= (axis === 2 || upper ? start : before)) { at[e] = plane[j]; continue; }
            const a = v[k], t = Math.min(.98, Math.max(.02, a / (a - v[k | axis])));
            points.room(3); points.data[points.size++] = origin[0] + (x + (k & 1) + (axis === 1 ? t : 0)) * cell; points.data[points.size++] = origin[1] + (y + (k >> 1 & 1) + (axis === 2 ? t : 0)) * cell; points.data[points.size++] = origin[2] + (z + (k >> 2 & 1) + (axis === 4 ? t : 0)) * cell;
            at[e] = plane[j] = this.count++;
          }
          if (tris[0] === 12) {
            points.room(3); const s = points.size;
            for (let c = 0; c < 3; c++) { let sum = 0; for (const e of loop) sum += points.data[at[e] * 3 + c]; points.data[s + c] = sum / loop.length; }
            points.size += 3; at[12] = this.count++;
          }
          faces.room(tris.length); for (const e of tris) faces.data[faces.size++] = at[e];
        }
      }
    }
    this.planes = [hx, hz, lx, lz, up]; this.started = [before, start];
  }
}

// Separate pieces: the largest is the model. Hollows inside it have their surface turned inwards and go away,
// which fills them. A piece that hovers less than `gap` (5 mm) above something gets a small post under its lowest
// point, a closed shape of its own that overlaps both, as slicers expect. Higher ones cannot be printed.
// all: these are selected objects, with nothing under them to stand on. Every piece stays, as it is.
function pieces(points: Grow<Float32Array>, faces: Uint32Array, thin: number, gap: number, speck: number, all: boolean) {
  const p = points.all, root = new Int32Array(p.length / 3).map((_, i) => i), find = (a: number) => { while (root[a] !== a) a = root[a] = root[root[a]]; return a; };
  for (let f = 0; f < faces.length; f += 3) for (const k of [1, 2]) { const a = find(faces[f]), b = find(faces[f + k]); if (a !== b) root[Math.max(a, b)] = Math.min(a, b); }
  const volume = new Map<number, number>(), lowest = new Map<number, number>();
  for (let f = 0; f < faces.length; f += 3) {
    const a = faces[f] * 3, b = faces[f + 1] * 3, c = faces[f + 2] * 3, r = find(faces[f]);
    volume.set(r, (volume.get(r) ?? 0) + (p[a] * (p[b + 1] * p[c + 2] - p[b + 2] * p[c + 1]) + p[a + 1] * (p[b + 2] * p[c] - p[b] * p[c + 2]) + p[a + 2] * (p[b] * p[c + 1] - p[b + 1] * p[c])) / 6);
    for (const v of [a, b, c]) { const was = lowest.get(r); if (was === undefined || p[v + 1] < p[was + 1]) lowest.set(r, v); }
  }
  const main = [...volume].reduce((a, b) => b[1] > a[1] ? b : a)[0], parts = [...volume].filter(([r, v]) => r !== main && v > speck).map(([r]) => r), loose = all ? [] : parts, state = new Map<number, number>([[main, 1], ...(all ? parts : []).map(r => [r, 1] as [number, number])]);
  // The highest surface under each loose piece, looked up in a coarse grid of columns.
  const size = .05, column = (x: number, z: number) => Math.floor(x / size) * 4096 + Math.floor(z / size), columns = new Map<number, number[]>(), under = new Map<number, [number, number]>();
  for (const r of loose) { const v = lowest.get(r)!, c = column(p[v], p[v + 2]); columns.set(c, [...(columns.get(c) ?? []), r]); }
  for (let f = 0; f < faces.length; f += 3) {
    const a = faces[f] * 3, b = faces[f + 1] * 3, c = faces[f + 2] * 3, x0 = Math.min(p[a], p[b], p[c]), x1 = Math.max(p[a], p[b], p[c]), z0 = Math.min(p[a + 2], p[b + 2], p[c + 2]), z1 = Math.max(p[a + 2], p[b + 2], p[c + 2]);
    for (const key of new Set([column(x0, z0), column(x1, z0), column(x0, z1), column(x1, z1)])) for (const r of columns.get(key) ?? []) {
      const v = lowest.get(r)!, x = p[v], z = p[v + 2]; if (x < x0 || x > x1 || z < z0 || z > z1) continue;
      const other = find(faces[f]); if (other === r || !(other === main || loose.includes(other))) continue;
      const d = (p[b] - p[a]) * (p[c + 2] - p[a + 2]) - (p[c] - p[a]) * (p[b + 2] - p[a + 2]); if (Math.abs(d) < 1e-14) continue;
      const u = ((x - p[a]) * (p[c + 2] - p[a + 2]) - (p[c] - p[a]) * (z - p[a + 2])) / d, w = ((p[b] - p[a]) * (z - p[a + 2]) - (x - p[a]) * (p[b + 2] - p[a + 2])) / d; if (u < 0 || w < 0 || u + w > 1) continue;
      const y = p[a + 1] + u * (p[b + 1] - p[a + 1]) + w * (p[c + 1] - p[a + 1]), was = under.get(r); if (y < p[v + 1] + .1 * thin && (!was || y > was[0])) under.set(r, [y, other]);
    }
  }
  const stands = (r: number, trail: number[] = []): boolean => { if (state.has(r)) return !!state.get(r); const u = under.get(r), ok = !!u && p[lowest.get(r)! + 1] - u[0] < gap && !trail.includes(r) && stands(u[1], [...trail, r]); state.set(r, ok ? 1 : 0); return ok; };
  const posts = loose.filter(r => stands(r)), kept = new Grow(new Uint32Array(faces.length));
  for (let f = 0; f < faces.length; f += 3) if (state.get(find(faces[f]))) { kept.data[kept.size++] = faces[f]; kept.data[kept.size++] = faces[f + 1]; kept.data[kept.size++] = faces[f + 2]; }
  const extra = new Grow(new Uint32Array(1 << 10)), SIDES = 8;
  for (const r of posts) {
    const v = lowest.get(r)!, [x, y, z] = [points.data[v], points.data[v + 1], points.data[v + 2]], from = points.size / 3, bottom = under.get(r)![0] - thin; points.room(SIDES * 6 + 6); extra.room(SIDES * 12);
    for (const h of [bottom, y + .6 * thin]) for (let i = 0; i < SIDES; i++) { points.data[points.size++] = x + .55 * thin * Math.cos(i / SIDES * 2 * Math.PI); points.data[points.size++] = h; points.data[points.size++] = z + .55 * thin * Math.sin(i / SIDES * 2 * Math.PI); }
    for (const h of [bottom, y + .6 * thin]) { points.data[points.size++] = x; points.data[points.size++] = h; points.data[points.size++] = z; }
    for (let i = 0; i < SIDES; i++) { const a = from + i, b = from + (i + 1) % SIDES, c = a + SIDES, d = b + SIDES; for (const t of [a, c, b, b, c, d, from + 2 * SIDES, a, b, from + 2 * SIDES + 1, d, c]) extra.data[extra.size++] = t; }
  }
  return { faces: kept.all, posts: extra.all, joined: posts.length, loose: loose.length - posts.length, hollows: [...volume].filter(([r, v]) => r !== main && v < -speck).length, where: loose.filter(r => !state.get(r)).map(r => { const v = lowest.get(r)!; return [p[v], p[v + 1], p[v + 2], volume.get(r)!, p[v + 1] - (under.get(r)?.[0] ?? -9)]; }) };
}

// Drops the vertices that no triangle uses. pick: which old vertex each new one was.
function compact(points: Float32Array, faces: Uint32Array) {
  const map = new Int32Array(points.length / 3).fill(-1), pick = new Grow(new Uint32Array(1 << 16)), out = new Uint32Array(faces.length);
  for (let i = 0; i < faces.length; i++) { const v = faces[i]; if (map[v] < 0) { pick.room(1); map[v] = pick.size; pick.data[pick.size++] = v; } out[i] = map[v]; }
  const p = new Float32Array(pick.size * 3); for (let i = 0; i < pick.size; i++) for (let k = 0; k < 3; k++) p[i * 3 + k] = points[pick.data[i] * 3 + k];
  return { points: p, faces: out };
}

// Evens out steps the size of a cell. The second half of each round undoes the shrinking (Taubin's method).
function smooth(points: Float32Array, faces: Uint32Array, rounds: number) {
  const n = points.length, sum = new Float32Array(n), uses = new Uint8Array(n / 3);
  for (let f = 0; f < faces.length; f++) uses[faces[f]]++;
  for (let r = 0; r < rounds * 2; r++) {
    sum.fill(0);
    for (let f = 0; f < faces.length; f += 3) {
      const a = faces[f] * 3, b = faces[f + 1] * 3, c = faces[f + 2] * 3;
      for (let k = 0; k < 3; k++) { sum[a + k] += points[b + k]; sum[b + k] += points[c + k]; sum[c + k] += points[a + k]; }
    }
    const w = r & 1 ? -.53 : .5; for (let i = 0; i < n; i++) { const u = uses[i / 3 | 0]; if (u) points[i] += w * (sum[i] / u - points[i]); }
  }
}

// Every side of a triangle must be used exactly once in each direction. Returns how many are not.
function flaws(faces: Uint32Array): number {
  const count = faces.length, keys = new Float64Array(count); let max = 0; for (let i = 0; i < count; i++) if (faces[i] > max) max = faces[i];
  for (let f = 0; f < count; f += 3) for (let k = 0; k < 3; k++) { const a = faces[f + k], b = faces[f + (k + 1) % 3]; keys[f + k] = (Math.min(a, b) * (max + 1) + Math.max(a, b)) * 2 + (a < b ? 1 : 0); }
  keys.sort(); let bad = 0;
  for (let i = 0; i < count;) { const edge = Math.floor(keys[i] / 2); let j = i, up = 0; while (j < count && Math.floor(keys[j] / 2) === edge) up += keys[j++] % 2; if (j - i !== 2 || up !== 1) bad++; i = j; }
  return bad;
}

// An STL lists every triangle on its own; programs join corners that have exactly the same coordinates. Do the
// same here, so that what they see is what was checked. Triangles that lose a side this way enclose nothing.
function weld({ points, faces }: { points: Float32Array; faces: Uint32Array }) {
  const n = points.length / 3, bits = new Uint32Array(points.map(x => x + 0).buffer), size = 1 << Math.ceil(Math.log2(n * 2)), table = new Int32Array(size).fill(-1), same = new Uint32Array(n);
  for (let v = 0; v < n; v++) {
    const [a, b, c] = [bits[v * 3], bits[v * 3 + 1], bits[v * 3 + 2]]; let h = Math.imul(a, 73856093) ^ Math.imul(b, 19349663) ^ Math.imul(c, 83492791); h = (h ^ h >>> 15) & size - 1;
    while (table[h] >= 0 && (bits[table[h] * 3] !== a || bits[table[h] * 3 + 1] !== b || bits[table[h] * 3 + 2] !== c)) h = h + 1 & size - 1;
    if (table[h] < 0) table[h] = v; same[v] = table[h];
  }
  const out = new Uint32Array(faces.length); let k = 0;
  for (let f = 0; f < faces.length; f += 3) { const a = same[faces[f]], b = same[faces[f + 1]], c = same[faces[f + 2]]; if (a !== b && b !== c && a !== c) { out[k++] = a; out[k++] = b; out[k++] = c; } }
  // Two triangles on the same three corners, back to back, enclose nothing either.
  const head = new Int32Array(n).fill(-1), next = new Int32Array(k / 3).fill(-1), gone = new Uint8Array(k / 3);
  for (let f = 0; f < k / 3; f++) {
    const [a, b, c] = [out[f * 3], out[f * 3 + 1], out[f * 3 + 2]], low = Math.min(a, b, c); let g = head[low];
    for (; g >= 0; g = next[g]) if (!gone[g]) { const at = [0, 1, 2].findIndex(i => out[g * 3 + i] === a); if (at >= 0 && out[g * 3 + (at + 1) % 3] === c && out[g * 3 + (at + 2) % 3] === b) break; }
    if (g >= 0) gone[g] = gone[f] = 1; else { next[f] = head[low]; head[low] = f; }
  }
  return compact(points, out.slice(0, k).filter((_, i) => !gone[i / 3 | 0]));
}

// The simplifier may pinch a thin part until two of its sides share an edge. The surface is still closed, but
// four triangles meet there, which some slicers call damage. Take such places apart again: sort the triangles
// into proper pairs, and give each fan of paired triangles a corner of its own, a hair away from the other.
function repair(shape: { points: Float32Array; faces: Uint32Array }, hair: number) {
  let { points, faces } = shape;
  const edges = (use: (a: number, b: number, sides: number[]) => void) => {
    let max = points.length / 3; const count = faces.length, keys = new Float64Array(count), slot = new Map<number, number[]>();
    const key = (i: number) => { const a = faces[i], b = faces[i - i % 3 + (i + 1) % 3]; return a < b ? a * max + b : b * max + a; };
    for (let i = 0; i < count; i++) keys[i] = key(i);
    keys.sort(); const odd = new Set<number>(); for (let i = 0; i < count;) { let j = i + 1; while (j < count && keys[j] === keys[i]) j++; if (j - i !== 2) odd.add(keys[i]); i = j; }
    if (odd.size) for (let i = 0; i < count; i++) { const k = key(i); if (odd.has(k)) slot.set(k, [...(slot.get(k) ?? []), i]); }
    for (const [k, sides] of slot) use(Math.floor(k / max), k % max, sides);
    return odd.size;
  };
  // Corners made in this round are not in `points` yet.
  let added: number[] = [];
  const at = (v: number) => { const o = v * 3 - points.length; return o < 0 ? [points[v * 3], points[v * 3 + 1], points[v * 3 + 2]] : [added[o], added[o + 1], added[o + 2]]; }, minus = (a: number[], b: number[]) => a.map((x, i) => x - b[i]), dot = (a: number[], b: number[]) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2], cross = (a: number[], b: number[]) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
  let left = 0;
  for (let round = 0; round < 6; round++) {
    // Two triangles on the same corners, back to back, enclose nothing.
    const flat = new Set<number>(); left = edges((_a, _b, sides) => { const seen = new Map<string, number>(); for (const i of sides) { const f = i - i % 3, name = [faces[f], faces[f + 1], faces[f + 2]].sort((x, y) => x - y).join(); if (flat.has(f)) continue; const o = seen.get(name); if (o !== undefined && o !== f && !flat.has(o)) { flat.add(o); flat.add(f); } else seen.set(name, f); } });
    if (!left) break;
    if (flat.size) { faces = faces.filter((_, i) => !flat.has(i - i % 3)); continue; }
    const mate = new Map<number, number>(), touched = new Set<number>(), split: [number, number, number, number][] = [];
    left = edges((a, b, sides) => {
      const o = at(a), axis = minus(at(b), o), len = Math.hypot(...axis) || 1, z = axis.map(x => x / len), first = Math.abs(z[0]) < .8 ? [1, 0, 0] : [0, 1, 0], x = cross(z, first), lx = Math.hypot(...x), u = x.map(c => c / lx), w = cross(z, u);
      // Around the edge, material lies between a triangle that runs along it one way and the next that runs back.
      const around = sides.map(i => { const f = i - i % 3, d = minus(at(faces[f + (i + 2) % 3]), o); return { i, angle: Math.atan2(dot(d, w), dot(d, u)), up: faces[i] === a }; }).sort((p, q) => p.angle - q.angle), open = around.slice();
      while (open.length > 1) { let k = open.findIndex((p, n) => p.up !== open[(n + 1) % open.length].up && !p.up); if (k < 0) k = open.findIndex((p, n) => p.up !== open[(n + 1) % open.length].up); if (k < 0) break; const p = open[k], q = open[(k + 1) % open.length]; mate.set(p.i, q.i); mate.set(q.i, p.i); open.splice(Math.max(k, (k + 1) % (open.length)), 1); open.splice(open.indexOf(p), 1); if (mate.size > 2) split.push([a, b, p.i, q.i]); }
      touched.add(a); touched.add(b);
    });
    // Fans: around each touched corner, triangles that follow one another across paired edges.
    const fans = new Map<number, number[]>(); for (let i = 0; i < faces.length; i++) if (touched.has(faces[i])) fans.set(faces[i], [...(fans.get(faces[i]) ?? []), i]);
    added = []; const base = points.length / 3; let parted = 0;
    for (const [v, corners] of fans) {
      const side = new Map<string, number[]>(); for (const i of corners) { const f = i - i % 3, next = faces[f + (i + 1) % 3], prev = faces[f + (i + 2) % 3]; for (const [n, half] of [[next, i], [prev, f + (i + 2) % 3]]) { const m = mate.get(half), name = m === undefined ? `${n}` : `${n}:${Math.min(half, m)}`; side.set(name, [...(side.get(name) ?? []), i]); } }
      const root = new Map(corners.map(i => [i, i])), find = (i: number) => { while (root.get(i) !== i) i = root.get(i)!; return i; };
      for (const s of side.values()) for (let k = 1; k < s.length; k++) root.set(find(s[k]), find(s[0]));
      const groups = [...new Set(corners.map(find))]; if (groups.length < 2) continue; parted++;
      for (const g of groups.slice(1)) {
        const own = corners.filter(i => find(i) === g), o = at(v), to = [0, 0, 0]; for (const i of own) { const f = i - i % 3; for (const k of [1, 2]) { const d = minus(at(faces[f + (i + k) % 3]), o), l = Math.hypot(...d) || 1; for (let c = 0; c < 3; c++) to[c] += d[c] / l; } }
        const l = Math.hypot(...to) || 1, id = base + added.length / 3; added.push(...o.map((x, c) => x + to[c] / l * hair)); for (const i of own) faces[i] = id;
      }
    }
    if (!parted) {
      // Both ends hang together some other way round: cut the second pair of triangles in the middle of the edge.
      const extra: number[] = [], busy = new Set<number>();
      for (const [a, b, i, j] of split) { const fi = i - i % 3, fj = j - j % 3; if (busy.has(fi) || busy.has(fj)) continue; busy.add(fi); busy.add(fj);
        const m = base + added.length / 3, p = at(a), q = at(b), r = at(faces[fi + (i + 2) % 3]), t = at(faces[fj + (j + 2) % 3]), mid = p.map((x, c) => (x + q[c]) / 2), to = mid.map((x, c) => (r[c] + t[c]) / 2 - x), l = Math.hypot(...to) || 1; added.push(...mid.map((x, c) => x + to[c] / l * hair));
        for (const h of [i, j]) { const f = h - h % 3, n = f + (h + 1) % 3, tip = faces[f + (h + 2) % 3]; extra.push(m, faces[n], tip); faces[n] = m; } }
      const more = new Uint32Array(faces.length + extra.length); more.set(faces); more.set(extra, faces.length); faces = more;
    }
    const wider = new Float32Array(points.length + added.length); wider.set(points); wider.set(added, points.length); points = wider;
  }
  return { points, faces };
}

function simplify(task: SimplifyJob, cancelled: () => boolean): Promise<Uint32Array> {
  return new Promise((done, fail) => {
    const worker = new Worker(new URL('./simplify.worker.ts', import.meta.url), { type: 'module' }), end = (f: () => void) => { clearInterval(watch); worker.terminate(); f(); };
    const watch = setInterval(() => { if (cancelled()) end(() => fail(new Cancelled())); }, 200);
    worker.onmessage = e => end(() => e.data.failed ? fail(Error(e.data.failed)) : done(e.data.faces)); worker.onerror = e => end(() => fail(Error(e.message || 'The simplifier did not start')));
    worker.postMessage(task);
  });
}

function stl(points: Float32Array, faces: Uint32Array): Blob {
  const count = faces.length / 3, v = new DataView(new ArrayBuffer(84 + count * 50)), title = 'Dioramarch, millimetres, Z up'; for (let i = 0; i < title.length; i++) v.setUint8(i, title.charCodeAt(i));
  v.setUint32(80, count, true);
  for (let f = 0, at = 84; f < count; f++, at += 50) {
    const [a, b, c] = [0, 1, 2].map(k => faces[f * 3 + k] * 3), p = points, ux = p[b] - p[a], uy = p[b + 1] - p[a + 1], uz = p[b + 2] - p[a + 2], wx = p[c] - p[a], wy = p[c + 1] - p[a + 1], wz = p[c + 2] - p[a + 2];
    const n = [uy * wz - uz * wy, uz * wx - ux * wz, ux * wy - uy * wx], l = Math.hypot(...n) || 1;
    for (let k = 0; k < 3; k++) { v.setFloat32(at + k * 4, n[k] / l, true); for (const [i, q] of [a, b, c].entries()) v.setFloat32(at + 12 + i * 12 + k * 4, p[q + k], true); }
  }
  return new Blob([v.buffer], { type: 'model/stl' });
}

export async function printScene(job: PrintJob): Promise<ExportResult & { size: number[]; loose: number }> {
  const stats: Record<string, any> = {}, t0 = performance.now(), info = read(job.source), { water, materials, slot } = info, only = job.only.length > 0, sea = info.sea && !only, gpu = new Gpu(job);
  try {
    job.progress('Preparing the export shader', 0);
    await gpu.compile(); stats.compileMs = performance.now() - t0;
    // The block of space to print: centre x and z, half its size along x, top; half its size along z; and its floor.
    let box = [0, 0, info.radius, info.high + .02], long = info.radius, floor = info.low - .02, across = 2 * (info.radius - .07);
    if (only) {
      job.progress('Finding the selection', .03);
      const { lo, hi } = await gpu.find(info.radius, info.low, info.high), size = hi.map((x, k) => x - lo[k]); across = Math.max(...size);
      const pad = .04 * across; box = [(lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2, size[0] / 2 + pad, hi[1] + pad]; long = size[2] / 2 + pad; floor = lo[1] - pad;
    } else if (job.inside) {
      // A room: cut the block close around it and take the ceiling off, or nobody could see in.
      const n = 96, step = 2 * info.radius / n, deep = info.low - 1, from = [-info.radius + step / 2, deep + step / 2, -info.radius + step / 2], lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
      for (let y = 0; y * step < info.high - deep; y += 4) { const got = await gpu.bricks(n, y, step, from, [0, 0, 1e3, 1e3, 1e3], sea); for (let i = 0; i < got.length; i++) if (got[i] > step / 2) { const p = [from[0] + (i >> 2) % n * step, from[1] + (y + (i & 3)) * step, from[2] + Math.floor((i >> 2) / n) * step]; if (p[1] < info.high) for (let k = 0; k < 3; k++) { lo[k] = Math.min(lo[k], p[k]); hi[k] = Math.max(hi[k], p[k]); } } }
      const half = (k: number) => (hi[k] - lo[k]) / 2 + .2; box = [(lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2, half(0), lo[1] + .62 * (hi[1] - lo[1])]; long = half(2); floor = lo[1] - .2 - step; across = 2 * Math.max(box[2], long);
    }
    const thin = job.thin * across / job.width, wanted = across / (thin / 2.5), n = Math.ceil(Math.min(FINEST, Math.max(COARSEST, wanted), only ? across / 1e-4 : FINEST) / BRICK) * BRICK;
    box.push(long); const cell = (only ? 1.08 * across : 2 * Math.max(box[2], long) + .04) / (n - 5), origin = [box[0] - cell * (n - 1) / 2, floor - 2.5 * cell, box[1] - cell * (n - 1) / 2], rows = Math.ceil(((box[3] - floor) / cell + 6) / BRICK), tiles = n / BRICK;
    Object.assign(stats, { across: n, cellMm: cell * job.width / across });

    // How far from the middle of a brick a surface can be and still matter to one of its cells.
    const reach = Math.sqrt(3) * (BRICK / 2 + 1) * cell + .5 * thin, half = (BRICK - 1) / 2 * cell, middle = origin.map(x => x + half);
    const cubes = new Cubes(n, cell, origin), list = new Float32Array(Math.ceil(tiles * tiles / 128) * 128 * 4), buffers = [new Float32Array(n * n), new Float32Array(n * n)], holds = [-1, -1];
    // A selected object may stand close to the border of a cell of space whose other side knows nothing of it.
    // So each brick is looked at in eight places, and the one nearest to a surface counts.
    const near = async (row: number) => {
      const out = new Float32Array(tiles * tiles * 4).fill(1e3), wide = tiles * 2;
      for (const part of [0, 1]) {
        const got = await gpu.bricks(wide, row * 2 + part * 4, BRICK / 2 * cell, origin.map(x => x + 1.5 * cell), box, false);
        for (let i = 0; i < got.length; i++) { const at = i >> 2, to = ((at / wide >> 1) * tiles + (at % wide >> 1)) * 4 + part * 2 + ((i & 3) >> 1); if (Math.abs(got[i]) < Math.abs(out[to])) out[to] = got[i]; }
      }
      return out;
    };
    let coarse = new Float32Array(0), before = new Uint8Array(tiles * tiles), active = new Uint8Array(tiles * tiles), previous = active, now = 0, measured = 0;
    for (let row = 0; row < rows; row++) {
      if (row % 4 === 0) coarse = only ? await near(row) : await gpu.bricks(tiles, row, BRICK * cell, middle, box, sea);
      previous = active; active = new Uint8Array(tiles * tiles); let count = 0;
      for (let i = 0; i < active.length; i++) if (Math.abs(coarse[i * 4 + row % 4]) < reach) { active[i] = 1; list[count * 4] = i % tiles; list[count * 4 + 1] = Math.floor(i / tiles); count++; }
      measured += count;
      // Cells to visit: every one that could join a measured brick to anything of the other sign, so no seam stays open.
      const solid = Uint8Array.from(active, (_, i) => coarse[i * 4 + row % 4] < 0 ? 1 : 0), visit = new Uint8Array(active.length), between = new Uint8Array(active.length);
      for (let z = 0, i = 0; z < tiles; z++) for (let x = 0; x < tiles; x++, i++) {
        const right = x + 1 < tiles ? i + 1 : i, back = z + 1 < tiles ? i + tiles : i, both = x + 1 < tiles ? back + 1 : back, near = [i, right, back, both];
        if (near.some(j => active[j] || solid[j] !== solid[i])) visit[i] = 1;
        if (visit[i] || row && near.some(j => previous[j] || before[j] !== solid[i])) between[i] = 1;
      }
      before = solid;
      for (let part = 0; part < BRICK; part += 4) {
        const got = count ? await gpu.slab(list, count, row * BRICK + part, cell, thin, origin, box, sea) : null;
        for (let k = 0; k < 4; k++) {
          const y = row * BRICK + part + k, into = buffers[now ^= 1];
          if (holds[now] !== row) { holds[now] = row; for (let i = 0; i < active.length; i++) if (!active[i]) { const from = Math.floor(i / tiles) * BRICK * n + i % tiles * BRICK, x = coarse[i * 4 + row % 4]; for (let z = 0; z < BRICK; z++) into.fill(x, from + z * n, from + z * n + BRICK); } }
          if (got) for (let i = 0; i < count; i++) { const from = list[i * 4 + 1] * BRICK * n + list[i * 4] * BRICK, src = (Math.floor(i / 128) * BRICK * 1024 + i % 128 * BRICK) * 4 + k; for (let z = 0; z < BRICK; z++) for (let x = 0; x < BRICK; x++) into[from + z * n + x] = got[src + (z * 1024 + x) * 4]; }
          if (y) cubes.layer(y - 1, buffers[now ^ 1], into, part + k ? visit : between, tiles);
        }
      }
      job.progress('Measuring the scene', .05 + .55 * (row + 1) / rows); gpu.check();
    }
    stats.measured = measured / (rows * tiles * tiles); stats.sampleMs = performance.now() - t0;
    if (!cubes.faces.size) throw Error('There is nothing to print at this moment');
    job.progress('Joining the parts', .61); await sleep(0);
    smooth(cubes.points.all, cubes.faces.all, 3);
    const own = pieces(cubes.points, cubes.faces.all, thin, 5 * across / job.width, (2 * cell) ** 3, only), raw = compact(cubes.points.all, own.faces);
    Object.assign(stats, { triangles: raw.faces.length / 3, joined: own.joined, loose: own.loose, hollows: own.hollows, where: own.where });
    job.progress('Simplifying', .62); await sleep(0); gpu.check();

    // The colours have to be known first, so that a painted window is not simplified away.
    let colour: Float32Array | undefined;
    if (job.format === 'fbx') { const skin = await gpu.refine(raw.points, cell, sea, false, s => job.progress('Reading the colours', .62 + .08 * s)); colour = new Float32Array(raw.points.length); for (let i = 0; i < raw.points.length / 3; i++) colour.set(tint(skin, i), i * 3); }
    job.progress('Simplifying', .7);
    let small = raw, scale = 1, mid = [0, 0, 0], size = [0, 0, 0];
    // The mesh is closed before this. When a place cannot be repaired afterwards, simplify again and more gently.
    // A single object spans so many cells that a finer tolerance keeps them all, so there a coarser one comes first.
    for (const gentle of only ? [1, 1.4, .8, .6, .35, .2] : [1, .6, .35, .2]) {
      const less = await simplify({ points: raw.points, faces: raw.faces, error: gentle * Math.max(.12 * cell, .03 * across / job.width), colour }, job.cancelled);
      // The posts join after that: they are as simple as can be.
      const shape = compact(raw.points, less), posts = compact(cubes.points.all, own.posts), all = { points: new Float32Array(shape.points.length + posts.points.length), faces: new Uint32Array(shape.faces.length + posts.faces.length) };
      all.points.set(shape.points); all.points.set(posts.points, shape.points.length); all.faces.set(shape.faces); all.faces.set(posts.faces.map(v => v + shape.points.length / 3), shape.faces.length);

      // Real size in millimetres, Z up, standing on the bed.
      const lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9], q = all.points; for (let i = 0; i < q.length; i++) { lo[i % 3] = Math.min(lo[i % 3], q[i]); hi[i % 3] = Math.max(hi[i % 3], q[i]); }
      scale = job.width / Math.max(hi[0] - lo[0], hi[2] - lo[2], only ? hi[1] - lo[1] : 0);
      mid = [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]; size = [hi[0] - lo[0], hi[2] - lo[2], hi[1] - lo[1]].map(x => x * scale);
      if (!size.every(Number.isFinite)) throw Error('The solid has a broken corner');
      for (let i = 0; i < q.length; i += 3) { const [x, y, z] = [q[i], q[i + 1], q[i + 2]]; q[i] = (x - mid[0]) * scale; q[i + 1] = -(z - mid[2]) * scale; q[i + 2] = (y - mid[1]) * scale; }
      small = weld(all); for (let round = 0; round < 4 && (stats.flaws = flaws(small.faces)); round++) small = weld(repair(small, .01));
      stats.flaws = flaws(small.faces); stats.tries = (stats.tries ?? 0) + 1; if (!stats.flaws) break;
    }
    stats.simplifyMs = performance.now() - t0 - stats.sampleMs;
    const mm = small.points, faces = small.faces.length / 3;
    let blob: Blob;
    if (job.format === 'stl') { job.progress('Writing the file', .95); await sleep(0); blob = stl(mm, small.faces); }
    else {
      const p = new Float32Array(mm.length), metres = new Float32Array(mm.length); for (let i = 0; i < p.length; i += 3) { const [x, y, z] = [mm[i], mm[i + 2], -mm[i + 1]]; metres.set([x / 1000, y / 1000, z / 1000], i); p.set([x / scale + mid[0], y / scale + mid[1], z / scale + mid[2]], i); }
      const skin = await gpu.refine(p, cell, sea, false, s => job.progress('Reading the colours', .85 + .02 * s)), centres = new Float32Array(faces * 3);
      for (let f = 0; f < faces; f++) for (let k = 0; k < 3; k++) centres[f * 3 + k] = (p[small.faces[f * 3] * 3 + k] + p[small.faces[f * 3 + 1] * 3 + k] + p[small.faces[f * 3 + 2] * 3 + k]) / 3;
      const centre = await gpu.refine(centres, cell, sea, false, s => job.progress('Reading the colours', .87 + .03 * s)), kind = new Uint16Array(faces);
      for (let f = 0; f < faces; f++) { const m = centre.place[f * 4 + 3] || skin.place[small.faces[f * 3] * 4 + 3]; kind[f] = slot(m, m !== water && Math.max(centre.glow[f * 4], centre.glow[f * 4 + 1], centre.glow[f * 4 + 2]) > .12, 0, true); }
      for (let i = 0; i < p.length / 3; i++) for (let k = 0; k < 3; k++) skin.place[i * 4 + k] = metres[i * 3 + k];
      const mesh: Mesh = { points: metres, quads: small.faces, sides: 3 };
      blob = (await build(job, [{ name: job.title, faces: Uint32Array.from({ length: faces }, (_, i) => i), kind, mesh, skin, centre }], materials)).blob;
    }
    stats.totalMs = performance.now() - t0;
    return { blob, faces, vertices: mm.length / 3, objects: [job.title], stats, size, loose: own.loose };
  } finally { gpu.free(); }
}
