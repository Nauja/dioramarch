// Turns one moment of a scene into a mesh and saves it as FBX.
//
//   1. The clock shader runs once, so the moment is frozen while the page goes on.
//   2. The GPU evaluates map() on a grid, slab by slab, and surface nets turn it into quads.
//   3. The GPU slides every vertex onto the exact surface and reads its normal, material and colour.
//   4. The mesh is written with one material per M_ constant.
//
// Rain, falling snow, smoke, fire light, beams and glows are drawn over the picture, not in map(),
// so they never reach the mesh. Settled snow does: it is part of the ground.
import { array, bool, double, FILE_DATE, FILE_ID, int, long, named, node, png, raw, setting, str, writeFbx, type FbxNode } from './fbx';

export const DETAILS = { low: 192, medium: 352, high: 640 } as const;      // cells across the scene
export type Detail = keyof typeof DETAILS;

export type ExportJob = {
  gl: WebGL2RenderingContext;
  source: string;                                 // the scene's shader
  only: number[][];                               // [kind, number] of the objects to export; empty for the whole scene
  title: string; file: string;
  clock: (into: WebGLBuffer) => void;             // fills the buffer with this moment's clock rows
  rows: number;
  cells: number;
  progress: (text: string, done: number) => void;
  cancelled: () => boolean;
};
export type ExportResult = { blob: Blob; faces: number; vertices: number; objects: string[]; stats: Record<string, number> };
export class Cancelled extends Error { constructor() { super('Export cancelled'); } }

const WIDE = 1024;                                // vertices per row of the vertex texture
const BATCH = 256;                                // rows of it per draw
const LAYERS = 4;                                 // grid layers per draw, one per colour channel

const VS = `#version 300 es
void main(){ gl_Position = vec4(vec2(gl_VertexID & 1, gl_VertexID >> 1)*4. - 1., 0., 1.); }`;

// Compilers copy map() into every place that calls it, so both jobs share one call in one loop.
// With a selection, own() takes back whatever was drawn since the last mark, unless it belongs to a
// selected object. What stays is the exact distance to those objects alone, closed where they touched others.
function shader(source: string, rows: number, only: number) {
  const has = (name: string) => new RegExp(`^float [^;(]*\\b${name}\\b`, 'm').test(source);
  return `#version 300 es
precision highp float; precision highp int;
#define DIORAMARCH_HOST
#define PASS 2
#define CONE_TILE 8
uniform vec2 uRes, uJitter; uniform vec3 uClock, uCam; uniform int uView;
uniform highp sampler2D uCone, uTrace;
layout(std140) uniform Clock { vec4 uClockRow[${rows}]; };
layout(location = 0) out vec4 outColor;
layout(location = 1) out vec4 outNormal;
layout(location = 2) out vec4 outAlbedo;
layout(location = 3) out vec4 outGlow;
${only ? `#define DIORAMARCH_OWN
uniform vec2 uKeys[${only}]; vec3 gKept = vec3(9., 0., 0.); bool gKeep = false;
void own(inout vec3 res, float kind, float n){
  if (!gKeep) res = gKept; gKept = res; gKeep = false;
  for (int i = 0; i < ${only}; i++) if (distance(uKeys[i], vec2(kind, n)) < .01) gKeep = true;
}
` : ''}${source}
${only ? 'vec3 look(vec3 p){ gKept = vec3(9., 0., 0.); gKeep = false; vec3 res = map(p); return gKeep ? res : gKept; }' : '#define look map'}
uniform highp sampler2D uPoints;
uniform vec3 uOrigin; uniform float uCell, uSea; uniform int uLayer, uGrid, uProbe; uniform float uThin; uniform vec4 uBox; uniform float uLong;
const int LAST = 84;                                  // sixteen looks at four corners each, then the material
const vec2 TET = vec2(1, -1);
vec3 corner(int i){ return i == 0 ? TET.xyy : i == 1 ? TET.yyx : i == 2 ? TET.yxy : TET.xxx; }
void main(){
  loadClock();${has('gFree') ? ' gFree = uGrid == 3 ? 0. : 2.;' : ''}${has('gSea') ? ' gSea = uSea;' : ''}${only && has('gLeaves') ? ' gLeaves = 1.;' : ''}
  ivec2 at = ivec2(gl_FragCoord.xy);
  bool grid = uGrid == 1;
  vec3 start = uGrid > 0 ? vec3(0) : texelFetch(uPoints, at, 0).xyz, p = start, g = vec3(0), n = vec3(0, 1, 0), hit = vec3(0);
  vec4 f = vec4(0), layers = vec4(0); float e = max(uGrid == 2 ? min(uCell*.06, .0004) : uCell*.06, .0001), slope = 1.;
  vec3 deep = vec3(0); float last = 0., side = 1., thick = 0.;
  ivec2 tile = at/8, cell = at - tile*8; bool print = uGrid == 2;
  int layer = 0, part = 0, steps = uProbe == 1 ? 8 : 64;
  if (grid) p = uOrigin + uCell*vec3(float(at.x), float(uLayer), float(at.y));
  // For printing: bricks of 8 x 8 x 4 points packed side by side, or (3) one point for each brick.
  if (print) p = uOrigin + uCell*vec3(texelFetch(uPoints, tile, 0).x*8. + float(cell.x), float(uLayer), texelFetch(uPoints, tile, 0).y*8. + float(cell.y));
  if (uGrid == 3) p = uOrigin + uCell*vec3(float(at.x), float(uLayer), float(at.y));
  for (int i = 0; i <= LAST; i++){
    int k = i & 3; vec3 q = p;
    if (uGrid > 1){
      // Distance to the printed solid. Two steps find the nearest surface point, then a look inwards from
      // there measures how thick the part is. Too thin for the printer: grow it by what is missing.
      q = part == 0 ? p : part < 9 ? deep + e*corner((part - 1) & 3) : part < 17 ? deep - n*uThin*float(part - 8)/8. : deep - n*thick + e*corner(part - 17);
      hit = look(q); bool next = false; float value = hit.x;${only ? '\n      if (uGrid == 3 && hit.y == 0.) value = max(value, uCell);' : ''}
      if (part == 0){
        if (print && hit.y == 0.) value = max(value, .5*uThin + 2.*uCell);
        side = value < 0. ? -1. : 1.; deep = p; g = vec3(0); f = vec4(0); part = 1;
        next = !print || abs(value) > .5*uThin + 1.5*uCell;
      } else if (part < 9){
        int c = (part - 1) & 3; g += corner(c)*hit.x; f[c] = hit.x;
        if (c == 3){
          slope = length(g)/(4.*e); if (slope > .05) n = g/(4.*e*slope);
          float d = dot(f, vec4(.25))/max(slope, .15), most = .5*uThin + 2.*uCell; deep -= n*clamp(d, -most, most); g = vec3(0);
        }
        last = -1e-5; value = side*length(p - deep); part++;
      } else if (part < 17){
        value = side*length(p - deep);
        if (hit.x > 0.){ thick = uThin*(float(part - 8) - hit.x/max(hit.x - last, 1e-6))/8.; part = 17; g = vec3(0); }
        else { next = part == 16; last = min(hit.x, -1e-5); part++; }
      } else {
        // The far side has to face the other way. At a corner it does not, and corners are strong enough.
        g += corner(part - 17)*hit.x; next = part == 20; part++;
        if (next) value = side*length(p - deep) - .5*(uThin - thick)*smoothstep(.1, .6, -dot(n, g/max(length(g), 1e-9)));
      }
      if (next){
        vec3 b = abs(vec3(p.x - uBox.x, 0., p.z - uBox.y)) - vec3(uBox.z, 0., uLong);
        layers[layer] = max(value, max(max(b.x, b.z), max(p.y - uBox.w, uOrigin.y + (print ? 2.5 : -.125)*uCell - p.y))); part = 0; layer++; p.y += uCell; if (layer > 3) break;
      }
      continue;
    }
    if (grid) q += part == 0 ? vec3(0) : part < 5 ? e*corner(part - 1) : -n*(max(layers[layer], 0.) + .45*uCell);
    else if (i < LAST){ if (i == steps - 4) e = min(e, .0012); q += e*corner(k); }
    hit = look(q);
    if (grid){
      // Four layers. Near a surface the distance is measured properly, and then a look just
      // behind the surface tells whether it is a thin sheet or a rope, which gets a wider margin.
      bool next = false;
      if (part == 0){
        if (hit.y == 0.) hit.x = max(hit.x, uCell);                     // a bounding shape is empty space
        layers[layer] = hit.x; g = vec3(0); next = hit.x <= 0. || hit.x > uCell || hit.y == 0.; part = 1;
      } else if (part < 5){
        g += corner(part - 1)*hit.x;
        if (part == 4){ slope = max(length(g)/(4.*e), .2); n = g/(4.*e*slope); layers[layer] /= slope; next = layers[layer] > uCell; }
        part++;
      } else { if (hit.x > 0.) layers[layer] = max(layers[layer] - .45*uCell, -.1*uCell); next = true; }
      if (next){ part = 0; layer++; p.y += uCell; if (layer > 3) break; }
      continue;
    }
    // One point: steps of slope and distance, a finer slope, then the material.
    f[k] = hit.x;
    if (i < LAST){
      g = (k == 0 ? vec3(0) : g) + corner(k)*hit.x;
      if (k == 3){
        slope = length(g)/(4.*e);
        if (slope > .02) n = g/(4.*e*slope);
        if (i < steps - 4){
          float d = dot(f, vec4(.25));
          p -= n*clamp(d/max(slope, .25), -uCell, uCell);
          vec3 off = p - start; float far = length(off), most = 1.6*uCell;    // stay with the cell that made it
          if (far > most) p = start + off*(most/far);
        }
      }
      if (i == steps - 1) i = LAST - 1;
    }
  }
  if (uGrid > 0){ outColor = layers; return; }
  outColor = vec4(p, hit.y);
  outNormal = vec4(n, hit.x);
  Surf s = surface(vec4(8., hit.y, hit.z, hit.x), p, n);
  if (hit.y == 2. && uSea > .5){ s.col = mix(vec3(.030, .30, .31), vec3(.60, .72, .78), ${has('gIce') ? 'clamp(gIce, 0., 1.)' : '0.'}); s.glow = vec3(0); }
  outAlbedo = vec4(s.col, 1.);
  outGlow = vec4(s.glow, ${has('gIce') ? 'gIce' : '0.'});
}`;
}

export const sleep = (ms: number) => new Promise(r => setTimeout(r, ms));

// A list of numbers that grows without being copied into a JavaScript array.
export class Grow<T extends Float32Array | Uint32Array> {
  size = 0;
  constructor(public data: T) {}
  room(n: number) { if (this.size + n > this.data.length) { const next = new (this.data.constructor as any)(Math.max(this.data.length * 2, this.size + n)); next.set(this.data); this.data = next; } }
  get all() { return this.data.subarray(0, this.size) as T; }
}

export type Mesh = { points: Float32Array; quads: Uint32Array; sides?: 3 | 4 };       // quads unless it says 3
export type Skin = { place: Float32Array; normal: Float32Array; albedo: Float32Array; glow: Float32Array };   // 4 floats a vertex; place.w = material

// Surface nets: one vertex in every cell that the surface crosses, one quad for every grid edge it
// crosses. Works on two layers at a time. Nothing is closed at the edge of the grid.
class Nets {
  points = new Grow(new Float32Array(1 << 18)); quads = new Grow(new Uint32Array(1 << 18));
  private below: Float32Array | null = null; private was: Int32Array; private now: Int32Array;
  constructor(private n: number, private cell: number, private origin: number[], private level: number) { this.was = new Int32Array(n * n).fill(-1); this.now = new Int32Array(n * n).fill(-1); }

  layer(y: number, above: Float32Array) {
    const low = this.below; this.below = above;
    if (!low) return;
    const { n, cell, origin, level, points, quads } = this, now = this.now, was = this.was, v = new Float32Array(8);
    [this.was, this.now] = [now, was];
    now.fill(-1);
    for (let z = 0; z < n - 1; z++) for (let x = 0, i = z * n; x < n - 1; x++, i++) {
      // Corners: bit 0 = x, bit 1 = y, bit 2 = z.
      const a = low[i] < level, b = low[i + 1] < level, c = above[i] < level, d = above[i + 1] < level, e = low[i + n] < level, f = low[i + n + 1] < level, g = above[i + n] < level, h = above[i + n + 1] < level;
      if (a === b && a === c && a === d && a === e && a === f && a === g && a === h) continue;
      v[0] = low[i]; v[1] = low[i + 1]; v[2] = above[i]; v[3] = above[i + 1]; v[4] = low[i + n]; v[5] = low[i + n + 1]; v[6] = above[i + n]; v[7] = above[i + n + 1];
      let sx = 0, sy = 0, sz = 0, count = 0;
      for (let k = 0; k < 8; k++) for (let axis = 1; axis < 8; axis <<= 1) {
        if (k & axis) continue;
        const p = v[k] - level, q = v[k | axis] - level;
        if (p < 0 === q < 0) continue;
        const t = p / (p - q);
        sx += (k & 1) + (axis === 1 ? t : 0); sy += (k >> 1 & 1) + (axis === 2 ? t : 0); sz += (k >> 2 & 1) + (axis === 4 ? t : 0); count++;
      }
      points.room(3);
      now[i] = points.size / 3;
      points.data[points.size++] = origin[0] + (x + sx / count) * cell;
      points.data[points.size++] = origin[1] + (y - 1 + sy / count) * cell;
      points.data[points.size++] = origin[2] + (z + sz / count) * cell;
      // Each cell owns the three edges at its first corner.
      const quad = (A: number, B: number, C: number, D: number, flip: boolean) => {
        if (A < 0 || B < 0 || C < 0 || D < 0) return;
        quads.room(4); const o = quads.data; let s = quads.size;
        if (flip) { o[s++] = A; o[s++] = D; o[s++] = C; o[s++] = B; } else { o[s++] = A; o[s++] = B; o[s++] = C; o[s++] = D; }
        quads.size = s;
      };
      if (x && z && a !== c) quad(now[i], now[i - n], now[i - n - 1], now[i - 1], !a);         // edge along y
      if (y > 1 && z && a !== b) quad(now[i], was[i], was[i - n], now[i - n], !a);              // along x
      if (y > 1 && x && a !== e) quad(now[i], now[i - 1], was[i - 1], was[i], !a);              // along z
    }
  }
  mesh(): Mesh { return { points: this.points.all, quads: this.quads.all }; }
}

export class Gpu {
  private fbo; private pack; private clock; private textures: WebGLTexture[] = []; private program!: WebGLProgram; private at = new Map<string, WebGLUniformLocation | null>();
  constructor(private job: ExportJob) {
    const { gl } = job; this.fbo = gl.createFramebuffer()!; this.pack = gl.createBuffer()!; this.clock = gl.createBuffer()!;
    gl.bindBuffer(gl.UNIFORM_BUFFER, this.clock); gl.bufferData(gl.UNIFORM_BUFFER, job.rows * 16, gl.STATIC_COPY); gl.bindBuffer(gl.UNIFORM_BUFFER, null);
    job.clock(this.clock);
  }
  check() { if (this.job.cancelled()) throw new Cancelled(); if (this.job.gl.isContextLost()) throw Error('The GPU reset during the export'); }

  async compile() {
    const { gl, source, rows } = this.job, p = this.program = gl.createProgram()!, par = gl.getExtension('KHR_parallel_shader_compile');
    const parts = [[gl.VERTEX_SHADER, VS], [gl.FRAGMENT_SHADER, shader(source, rows, this.job.only.length)]].map(([kind, src]) => { const s = gl.createShader(kind as number)!; gl.shaderSource(s, src as string); gl.compileShader(s); gl.attachShader(p, s); return s; });
    gl.linkProgram(p);
    while (par && !gl.isContextLost() && !gl.getProgramParameter(p, par.COMPLETION_STATUS_KHR)) { if (this.job.cancelled()) break; await sleep(50); }
    this.check();
    const linked = gl.getProgramParameter(p, gl.LINK_STATUS), log = parts.map(s => gl.getShaderInfoLog(s)).join('\n').trim() || gl.getProgramInfoLog(p);
    parts.forEach(s => gl.deleteShader(s));
    if (!linked) throw Error('The export shader did not compile: ' + log);
    gl.uniformBlockBinding(p, gl.getUniformBlockIndex(p, 'Clock'), 0);
  }
  private u(name: string) { if (!this.at.has(name)) this.at.set(name, this.job.gl.getUniformLocation(this.program, name)); return this.at.get(name)!; }

  private texture(slot: number, w: number, h: number, data: Float32Array | null = null) {
    const { gl } = this.job, t = this.textures[slot] ??= gl.createTexture()!;
    gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, t);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA32F, w, h, 0, gl.RGBA, gl.FLOAT, data);
    for (const k of [gl.TEXTURE_MIN_FILTER, gl.TEXTURE_MAG_FILTER]) gl.texParameteri(gl.TEXTURE_2D, k, gl.NEAREST);
    return t;
  }
  // Draws into `outputs` float targets and reads them back without stalling the page. The page
  // draws between two of these calls, so each one sets all the state it needs and leaves none.
  private async run(w: number, h: number, outputs: number, prepare: () => void): Promise<Float32Array[]> {
    const { gl } = this.job, size = w * h * 16;
    gl.useProgram(this.program); if (this.job.only.length) gl.uniform2fv(this.u('uKeys'), this.job.only.flat()); prepare();
    gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, this.clock);
    gl.bindFramebuffer(gl.FRAMEBUFFER, this.fbo); gl.viewport(0, 0, w, h); gl.disable(gl.BLEND);
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, this.pack); gl.bufferData(gl.PIXEL_PACK_BUFFER, size * outputs, gl.STREAM_READ);
    for (let i = 0; i < outputs; i++) { gl.readBuffer(gl.COLOR_ATTACHMENT0 + i); gl.readPixels(0, 0, w, h, gl.RGBA, gl.FLOAT, i * size); }
    gl.readBuffer(gl.COLOR_ATTACHMENT0);
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, null); gl.bindFramebuffer(gl.FRAMEBUFFER, null);
    const fence = gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE, 0)!; gl.flush();
    for (;;) {
      await sleep(0); this.check();
      const s = gl.clientWaitSync(fence, 0, 0);
      if (s === gl.WAIT_FAILED) throw Error('The GPU did not finish the export');
      if (s !== gl.TIMEOUT_EXPIRED) break;
    }
    gl.deleteSync(fence);
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, this.pack);
    const out = Array.from({ length: outputs }, (_, i) => { const a = new Float32Array(w * h * 4); gl.getBufferSubData(gl.PIXEL_PACK_BUFFER, i * size, a); return a; });
    gl.bindBuffer(gl.PIXEL_PACK_BUFFER, null);
    return out;
  }
  private attach(textures: WebGLTexture[]) {
    const { gl } = this.job; gl.bindFramebuffer(gl.FRAMEBUFFER, this.fbo);
    for (let i = 0; i < 4; i++) gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0 + i, gl.TEXTURE_2D, textures[i] ?? null, 0);
    gl.drawBuffers(textures.map((_, i) => gl.COLOR_ATTACHMENT0 + i));
    if (gl.checkFramebufferStatus(gl.FRAMEBUFFER) !== gl.FRAMEBUFFER_COMPLETE) throw Error('This GPU cannot render the float targets the export needs');
    gl.bindFramebuffer(gl.FRAMEBUFFER, null);
  }

  async sample(n: number, layers: number, cell: number, origin: number[], sea: boolean, done: (share: number) => void): Promise<Mesh> {
    const { gl } = this.job;
    // The nets run a little outside the surface, so that ropes and legs thinner than a cell are met.
    const nets = new Nets(n, cell, origin, .3 * cell);
    this.attach([this.texture(0, n, n)]);
    for (let y = 0; y < layers; y += LAYERS) {
      const [slab] = await this.run(n, n, 1, () => {
        gl.uniform1i(this.u('uGrid'), 1); gl.uniform1i(this.u('uLayer'), y); gl.uniform1f(this.u('uCell'), cell); gl.uniform1f(this.u('uSea'), sea ? 1 : 0);
        gl.uniform3fv(this.u('uOrigin'), origin); this.points(null);
      });
      for (let k = 0; k < LAYERS && y + k < layers; k++) { const one = new Float32Array(n * n); for (let i = 0, j = k; i < one.length; i++, j += 4) one[i] = slab[j]; nets.layer(y + k, one); }
      done(Math.min(1, (y + LAYERS) / layers));
    }
    return nets.mesh();
  }
  // One value for each brick of 8 x 8 x 8 points, four layers of bricks at a time.
  async bricks(n: number, layer: number, cell: number, origin: number[], box: number[], sea: boolean): Promise<Float32Array> {
    const { gl } = this.job; this.attach([this.texture(0, n, n)]);
    return (await this.run(n, n, 1, () => { gl.uniform1i(this.u('uGrid'), 3); gl.uniform1i(this.u('uLayer'), layer); gl.uniform1f(this.u('uCell'), cell); gl.uniform1f(this.u('uSea'), sea ? 1 : 0); gl.uniform1f(this.u('uThin'), 0); gl.uniform4fv(this.u('uBox'), box.slice(0, 4)); gl.uniform1f(this.u('uLong'), box[4]); gl.uniform3fv(this.u('uOrigin'), origin); this.points(null); }))[0];
  }
  // Where the selected objects are: a look at the whole scene, then two closer ones at what it found.
  async find(radius: number, low: number, high: number): Promise<{ lo: number[]; hi: number[] }> {
    let lo = [-radius, low, -radius], hi = [radius, high, radius];
    for (const n of [400, 160, 160]) {
      const step = Math.max(...hi.map((x, k) => x - lo[k])) / (n - 1), from = lo, a = [1e9, 1e9, 1e9], b = [-1e9, -1e9, -1e9];
      for (let y = 0; y * step < hi[1] - from[1] + step; y += LAYERS) {
        const got = await this.bricks(n, y, step, from, [0, 0, 1e3, 1e3, 1e3], false);
        for (let i = 0; i < got.length; i++) if (got[i] < .9 * step) [(i >> 2) % n, y + (i & 3), Math.floor((i >> 2) / n)].forEach((c, k) => { const x = from[k] + c * step; a[k] = Math.min(a[k], x); b[k] = Math.max(b[k], x); });
      }
      if (a[0] > b[0]) throw Error('The selected objects are not in the scene at this moment.');
      lo = a.map(x => x - step); hi = b.map(x => x + step);
    }
    return { lo, hi };
  }
  // Four layers of the bricks in the list, packed 128 to a row.
  async slab(tiles: Float32Array, count: number, layer: number, cell: number, thin: number, origin: number[], box: number[], sea: boolean): Promise<Float32Array> {
    const { gl } = this.job, rows = Math.ceil(count / 128); this.attach([this.texture(0, 1024, rows * 8)]);
    const list = this.texture(4, 128, rows, tiles.subarray(0, 128 * rows * 4));
    return (await this.run(1024, rows * 8, 1, () => { gl.uniform1i(this.u('uGrid'), 2); gl.uniform1i(this.u('uLayer'), layer); gl.uniform1f(this.u('uCell'), cell); gl.uniform1f(this.u('uSea'), sea ? 1 : 0); gl.uniform1f(this.u('uThin'), thin); gl.uniform4fv(this.u('uBox'), box.slice(0, 4)); gl.uniform1f(this.u('uLong'), box[4]); gl.uniform3fv(this.u('uOrigin'), origin); this.points(list); }))[0];
  }
  private points(t: WebGLTexture | null) { const { gl } = this.job; gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, t); gl.uniform1i(this.u('uPoints'), 0); }

  // Slides points onto the surface and reads them. probe: only a small correction, for points already there.
  async refine(points: Float32Array, cell: number, sea: boolean, probe: boolean, done: (share: number) => void): Promise<Skin> {
    const { gl } = this.job, total = points.length / 3, out = [0, 1, 2, 3].map(() => new Float32Array(total * 4));
    for (let from = 0; from < total; from += WIDE * BATCH) {
      const count = Math.min(WIDE * BATCH, total - from), h = Math.ceil(count / WIDE), data = new Float32Array(WIDE * h * 4);
      for (let i = 0; i < count; i++) for (let k = 0; k < 3; k++) data[i * 4 + k] = points[(from + i) * 3 + k];
      this.attach([0, 1, 2, 3].map(i => this.texture(i, WIDE, h)));
      const input = this.texture(4, WIDE, h, data);
      const got = await this.run(WIDE, h, 4, () => { gl.uniform1i(this.u('uGrid'), 0); gl.uniform1i(this.u('uProbe'), probe ? 1 : 0); gl.uniform1f(this.u('uCell'), cell); gl.uniform1f(this.u('uSea'), sea ? 1 : 0); this.points(input); });
      got.forEach((a, i) => out[i].set(a.subarray(0, count * 4), from * 4));
      done(Math.min(1, (from + count) / total));
    }
    return { place: out[0], normal: out[1], albedo: out[2], glow: out[3] };
  }
  free() { const { gl } = this.job; this.textures.forEach(t => gl.deleteTexture(t)); gl.deleteFramebuffer(this.fbo); gl.deleteBuffer(this.pack); gl.deleteBuffer(this.clock); if (this.program) gl.deleteProgram(this.program); }
}

const srgb = (x: number) => { x = Math.min(1, Math.max(0, x)); return x <= .0031308 ? 12.92 * x : 1.055 * x ** (1 / 2.4) - .055; };
// Positions keep 17 bits after the point (8 micrometres), which packs far better than raw floats.
const round = (x: number, k: number) => Math.round(x * k) / k;

// A fixed palette of 64 levels a channel: every face points at the texel of its colour, so the
// colours show in programs that ignore vertex colours.
const PAL = 512;
const texel = (r: number, g: number, b: number) => { const R = Math.round(r * 63), G = Math.round(g * 63), B = Math.round(b * 63); return ((B >> 3) * 64 + G) * PAL + (B & 7) * 64 + R; };
function palette() {
  const rgb = new Uint8Array(PAL * PAL * 3);
  for (let b = 0; b < 64; b++) for (let g = 0; g < 64; g++) for (let r = 0; r < 64; r++) { const i = (((b >> 3) * 64 + g) * PAL + (b & 7) * 64 + r) * 3; rgb[i] = Math.round(r * 255 / 63); rgb[i + 1] = Math.round(g * 255 / 63); rgb[i + 2] = Math.round(b * 255 / 63); }
  return png(PAL, PAL, rgb);
}

// Vertices beside an edge stop short of it, which leaves the edge chewed. Each one is moved to where
// the planes of its neighbours meet. On a ball or a rope those planes meet in the air, so the caller
// checks the new places against map() and keeps only the ones that lie on the surface.
function sharpen(mesh: Mesh, skin: Skin, cell: number): Float32Array {
  const { quads } = mesh, { place, normal } = skin, total = place.length / 4, sum = new Float64Array(total * 9), out = new Float32Array(total * 3), bend = new Float32Array(total).fill(1);
  for (let f = 0; f < quads.length; f += 4) for (let a = 0; a < 4; a++) {
    const v = quads[f + a];
    for (let b = 0; b < 4; b++) {
      const w = quads[f + b], x = normal[w * 4], y = normal[w * 4 + 1], z = normal[w * 4 + 2], s = v * 9;
      const d = x * (place[w * 4] - place[v * 4]) + y * (place[w * 4 + 1] - place[v * 4 + 1]) + z * (place[w * 4 + 2] - place[v * 4 + 2]);
      sum[s] += x * x; sum[s + 1] += x * y; sum[s + 2] += x * z; sum[s + 3] += y * y; sum[s + 4] += y * z; sum[s + 5] += z * z; sum[s + 6] += x * d; sum[s + 7] += y * d; sum[s + 8] += z * d;
      bend[v] = Math.min(bend[v], x * normal[v * 4] + y * normal[v * 4 + 1] + z * normal[v * 4 + 2]);
    }
  }
  for (let v = 0; v < total; v++) {
    const s = v * 9, P = [place[v * 4], place[v * 4 + 1], place[v * 4 + 2]];
    out.set(P, v * 3);
    if (bend[v] > .8) continue;
    // Least squares with a slight pull towards the present place, solved by Cramer's rule.
    const k = .03 * (sum[s] + sum[s + 3] + sum[s + 5]), A = sum[s] + k, B = sum[s + 1], C = sum[s + 2], D = sum[s + 3] + k, E = sum[s + 4], F = sum[s + 5] + k, X = sum[s + 6], Y = sum[s + 7], Z = sum[s + 8];
    const a = D * F - E * E, b = C * E - B * F, c = B * E - C * D, det = A * a + B * b + C * c;
    if (!(det > 1e-12)) continue;
    const move = [(a * X + b * Y + c * Z) / det, (b * X + (A * F - C * C) * Y + (B * C - A * E) * Z) / det, (c * X + (B * C - A * E) * Y + (A * D - B * B) * Z) / det];
    if (Math.hypot(...move) < .75 * cell) for (let i = 0; i < 3; i++) out[v * 3 + i] += move[i];
  }
  return out;
}

// The colour to show, 0..1 for the screen. A glowing point shows its light, not its paint.
export function tint({ albedo, glow }: Skin, i: number): [number, number, number] {
  i *= 4; const lit = Math.max(glow[i], glow[i + 1], glow[i + 2]), k = 1 / Math.max(1, lit), from = lit > .12 ? glow : albedo, by = lit > .12 ? k : 1;
  return [srgb(from[i] * by), srgb(from[i + 1] * by), srgb(from[i + 2] * by)];
}

export type Material = { name: string; lit: boolean; water: boolean; opacity: number };
export type Part = { name: string; faces: Uint32Array; kind: Uint16Array; mesh: Mesh; skin: Skin; centre: Skin };

// What the source says about the scene, and the list of materials that fills up as faces need them.
export function read(source: string) {
  const constant = (name: string) => { const m = source.match(new RegExp(`const float ${name}\\s*=\\s*(-?[\\d.]+)`)); if (!m) throw Error(`The scene does not say its ${name}`); return +m[1]; };
  const names = new Map([...source.matchAll(/^#define\s+M_(\w+)\s+(\d+)\./gm)].map(m => [+m[2], m[1][0] + m[1].slice(1).toLowerCase()]));
  const water = [...names].find(([, n]) => n === 'Water')?.[0] ?? -1, cloud = [...names].find(([, n]) => n === 'Cloud')?.[0] ?? -1;
  // Materials: one per M_ constant, plus a glowing twin for lit windows, lamps, lava.
  const materials: Material[] = [], slots = new Map<number, number>();
  const slot = (m: number, lit: boolean, ice: number, solid = false) => {
    const key = m * 2 + (lit ? 1 : 0); let s = slots.get(key);
    if (s === undefined) { slots.set(key, s = materials.length); materials.push({ name: (names.get(m) ?? 'Other') + (lit ? ' lit' : ''), lit, water: m === water, opacity: solid ? 1 : m === water ? .55 + .40 * ice : names.get(m) === 'Drop' ? .35 : 1 }); }
    return s;
  };
  return { names, water, cloud, materials, slot, radius: constant('BOUND_R'), low: constant('TABLE_Y'), high: constant('BOUND_Y'), sea: /if \(gSea > \.5\)/.test(source) };
}

export async function exportScene(job: ExportJob): Promise<ExportResult> {
  const stats: Record<string, number> = {}, t0 = performance.now(), { water, cloud, materials, slot, radius, low, high, ...info } = read(job.source), only = job.only.length > 0, sea = info.sea && !only;
  let cell = 2 * (radius + .02) / job.cells, n = job.cells + 1, layers = Math.ceil((high - low) / cell) + 4, origin = [-radius - .02, low - 1.5 * cell, -radius - .02];
  const gpu = new Gpu(job), parts: Part[] = [];
  try {
    job.progress('Preparing the export shader', 0);
    await gpu.compile(); stats.compileMs = performance.now() - t0;
    if (only) {
      // All cells go to the selection, down to a tenth of a millimetre.
      job.progress('Finding the selection', .05);
      const { lo, hi } = await gpu.find(radius, low, high), size = hi.map((x, k) => x - lo[k]), long = Math.max(...size);
      stats.findMs = performance.now() - t0 - stats.compileMs;
      cell = Math.max(long / (job.cells - 6), 1e-4); n = Math.ceil(Math.max(size[0], size[2]) / cell) + 7; layers = Math.ceil(size[1] / cell) + 7;
      origin = [(lo[0] + hi[0]) / 2 - (n - 1) / 2 * cell, lo[1] - 3 * cell, (lo[2] + hi[2]) / 2 - (n - 1) / 2 * cell];
    }
    const passes = sea ? 2 : 1;
    for (let pass = 0; pass < passes; pass++) {
      const wet = pass === 1, base = .1 + .7 * (pass ? .55 : 0), span = .7 * (passes === 1 ? 1 : pass ? .45 : .55);
      const mesh = await gpu.sample(n, layers, cell, origin, wet, s => job.progress(wet ? 'Measuring the water' : 'Measuring the scene', base + span * .7 * s));
      if (!mesh.quads.length) continue;
      const fit = (from: number, to: number) => (x: number) => job.progress('Fitting the surface', base + span * (from + (to - from) * x));
      const skin = await gpu.refine(mesh.points, cell, wet, false, fit(.7, .8)), { place, normal } = skin, { quads } = mesh, count = quads.length / 4;
      const crisp = sharpen(mesh, skin, cell), again = await gpu.refine(crisp, cell, wet, true, fit(.8, .87));
      let off = 0, snapped = 0;
      for (let i = 0, v = 0; i < place.length; i += 4, v += 3) {
        if (Math.abs(normal[i + 3]) > .1 * cell) off++;
        // The probe moved it: the planes did not meet on the surface.
        if (crisp[v] === place[i] && crisp[v + 1] === place[i + 1] && crisp[v + 2] === place[i + 2]) continue;
        if (Math.hypot(again.place[i] - crisp[v], again.place[i + 1] - crisp[v + 1], again.place[i + 2] - crisp[v + 2]) > .12 * cell) continue;
        for (let k = 0; k < 3; k++) place[i + k] = crisp[v + k]; snapped++;
      }
      // Colour and material come from the middle of each face, away from the edges.
      const middle = new Float32Array(count * 3);
      for (let f = 0; f < count; f++) for (let k = 0; k < 3; k++) middle[f * 3 + k] = (place[quads[f * 4] * 4 + k] + place[quads[f * 4 + 1] * 4 + k] + place[quads[f * 4 + 2] * 4 + k] + place[quads[f * 4 + 3] * 4 + k]) / 4;
      const centre = await gpu.refine(middle, cell, wet, false, fit(.87, 1)), kind = new Uint16Array(count), where = new Uint8Array(count);
      const drop = 255; let turned = 0, blank = 0;
      for (let f = 0; f < count; f++) {
        const F = f * 4, m = centre.place[F + 3], bright = Math.max(centre.glow[F], centre.glow[F + 1], centre.glow[F + 2]);
        const p = quads[F] * 4, q = quads[F + 1] * 4, r = quads[F + 2] * 4, s = quads[F + 3] * 4;
        // The second pass only adds the water; the ground under it came with the first.
        const wetCorner = m === water || place[p + 3] === water || place[q + 3] === water || place[r + 3] === water || place[s + 3] === water;
        const best = wet ? water : m || place[p + 3] || place[r + 3];
        if (!best) blank++;
        where[f] = wet ? (wetCorner ? 1 : drop) : best === water ? 1 : best === cloud ? 2 : 0;
        // Moving the corners can flatten a face or turn it over. Flat ones go, turned ones turn back.
        const ax = place[r] - place[p], ay = place[r + 1] - place[p + 1], az = place[r + 2] - place[p + 2], bx = place[s] - place[q], by = place[s + 1] - place[q + 1], bz = place[s + 2] - place[q + 2];
        const nx = ay * bz - az * by, ny = az * bx - ax * bz, nz = ax * by - ay * bx;
        if (nx * nx + ny * ny + nz * nz < (cell * cell * 1e-4) ** 2) where[f] = drop;
        else if (nx * centre.normal[F] + ny * centre.normal[F + 1] + nz * centre.normal[F + 2] < 0) { const t = quads[F + 1]; quads[F + 1] = quads[F + 3]; quads[F + 3] = t; turned++; }
        if (where[f] !== drop) kind[f] = slot(best, !wet && bright > .12, centre.glow[F + 3]);
      }
      if (!wet) Object.assign(stats, { offSurface: off / (place.length / 4), noMaterial: blank / count, snapped: snapped / (place.length / 4) });
      if (!wet) stats.turned = turned / count;
      ['Scene', 'Water', 'Clouds'].forEach((name, w) => {
        let c = 0; for (let f = 0; f < count; f++) if (where[f] === w) c++;
        if (!c) return;
        const faces = new Uint32Array(c); for (let f = 0, i = 0; f < count; f++) if (where[f] === w) faces[i++] = f;
        parts.push({ name: name === 'Scene' ? job.title : name, faces, kind, mesh, skin, centre });
      });
      gpu.check();
    }
  } finally { gpu.free(); }
  if (!parts.length) throw Error('There is nothing to export at this moment');
  stats.meshMs = performance.now() - t0;
  const result = await build(job, parts, materials);
  stats.totalMs = performance.now() - t0;
  return { ...result, objects: parts.map(p => p.name), stats };
}

export async function build(job: ExportJob, parts: Part[], materials: Material[]) {
  const objects: FbxNode[] = [], links: FbxNode[] = []; let last = 1000, faces = 0, vertices = 0;
  const id = () => ++last, link = (a: number, b: number, slot?: string) => links.push(node('C', [str(slot ? 'OP' : 'OO'), long(a), long(b), ...(slot ? [str(slot)] : [])]));
  const colour = (name: string, r: number, g: number, b: number) => setting(name, 'Color', '', 'A', double(r), double(g), double(b)), number = (name: string, x: number) => setting(name, 'Number', '', 'A', double(x));

  const image = id(), texture = id(), file = `${job.file}-colours.png`;
  objects.push(node('Video', [long(image), named('Colours', 'Video'), str('Clip')], [node('Type', [str('Clip')]), node('Properties70', [], [setting('Path', 'KString', 'XRefUrl', '', str(file))]), node('UseMipMap', [int(0)]), node('Filename', [str(file)]), node('RelativeFilename', [str(file)]), node('Content', [raw(await palette())])]));
  objects.push(node('Texture', [long(texture), named('Colours', 'Texture'), str('')], [node('Type', [str('TextureVideoClip')]), node('Version', [int(202)]), node('TextureName', [named('Colours', 'Texture')]), node('Properties70', [], [setting('UVSet', 'KString', '', '', str('Palette')), setting('UseMaterial', 'bool', '', '', int(1))]),
    node('Media', [named('Colours', 'Video')]), node('FileName', [str(file)]), node('RelativeFilename', [str(file)]), node('ModelUVTranslation', [double(0), double(0)]), node('ModelUVScaling', [double(1), double(1)]), node('Texture_Alpha_Source', [str('None')])]));
  link(image, texture);
  const ids = materials.map(m => {
    const me = id(), clear = 1 - m.opacity;
    objects.push(node('Material', [long(me), named(m.name, 'Material'), str('')], [node('Version', [int(102)]), node('ShadingModel', [str('phong')]), node('MultiLayer', [int(0)]), node('Properties70', [], [
      colour('DiffuseColor', 1, 1, 1), number('DiffuseFactor', 1), colour('EmissiveColor', m.lit ? 1 : 0, m.lit ? 1 : 0, m.lit ? 1 : 0), number('EmissiveFactor', m.lit ? 1.5 : 0), colour('AmbientColor', 0, 0, 0),
      colour('SpecularColor', 1, 1, 1), number('SpecularFactor', m.water ? .5 : .1), number('Shininess', m.water ? 60 : 8), number('ShininessExponent', m.water ? 60 : 8),
      colour('TransparentColor', clear, clear, clear), number('TransparencyFactor', clear ? 1 : 0), number('Opacity', m.opacity)])]));
    link(texture, me, 'DiffuseColor'); if (m.lit) link(texture, me, 'EmissiveColor');
    return me;
  });

  for (const [at, part] of parts.entries()) {
    const { quads } = part.mesh, { centre } = part, { place, normal } = part.skin, K = part.mesh.sides ?? 4, map = new Int32Array(place.length / 4).fill(-1), list: number[] = [], corners = part.faces.length * K;
    for (const f of part.faces) for (let a = 0; a < K; a++) { const v = quads[f * K + a]; if (map[v] < 0) { map[v] = list.length; list.push(v); } }
    const count = list.length, P = new Float64Array(count * 3), smooth = new Float64Array(count * 3), C = new Float64Array(count * 4);
    list.forEach((v, i) => {
      tint(part.skin, v).forEach((x, c) => { P[i * 3 + c] = round(place[v * 4 + c], K === 3 || job.only.length ? 2 ** 24 : 131072); smooth[i * 3 + c] = round(normal[v * 4 + c], 1024); C[i * 4 + c] = round(x, 256); });
      C[i * 4 + 3] = 1;
    });
    const poly = new Int32Array(corners), uvAt = new Int32Array(corners), normalAt = new Int32Array(corners), extra: number[] = [], slots = new Int32Array(part.faces.length), used = new Map<number, number>(), own = new Map<number, number>();
    part.faces.forEach((f, i) => {
      const s = part.kind[f]; if (!own.has(s)) own.set(s, own.size); slots[i] = own.get(s)!;
      // Smooth over gentle slopes, crisp across edges: a corner takes the face's own direction there.
      const F = f * K, p = quads[F] * 4, q = quads[F + 1] * 4, r = quads[F + 2] * 4, s4 = quads[F + K - 1] * 4, start = K === 3 ? p : q;       // the diagonals of a quad, two sides of a triangle
      const u3 = [0, 1, 2].map(k => K === 3 ? place[q + k] - place[p + k] : place[r + k] - place[p + k]), v3 = [0, 1, 2].map(k => place[s4 + k] - place[start + k]);
      const flat = [u3[1] * v3[2] - u3[2] * v3[1], u3[2] * v3[0] - u3[0] * v3[2], u3[0] * v3[1] - u3[1] * v3[0]], size = Math.hypot(...flat) || 1; let own3 = -1;
      for (let a = 0; a < K; a++) {
        const v = map[quads[F + a]], n = quads[F + a] * 4; poly[i * K + a] = a === K - 1 ? ~v : v;
        if ((flat[0] * normal[n] + flat[1] * normal[n + 1] + flat[2] * normal[n + 2]) / size > .82) normalAt[i * K + a] = v;
        else { if (own3 < 0) { own3 = count + extra.length / 3; extra.push(...flat.map(x => round(x / size, 1024))); } normalAt[i * K + a] = own3; }
      }
      const t = texel(...tint(centre, f)); let u = used.get(t); if (u === undefined) used.set(t, u = used.size);
      uvAt.fill(u, i * K, i * K + K);
    });
    const N = new Float64Array(smooth.length + extra.length); N.set(smooth); N.set(extra, smooth.length);
    const UV = new Float64Array(used.size * 2); for (const [t, u] of used) { UV[u * 2] = (t % PAL + .5) / PAL; UV[u * 2 + 1] = 1 - (Math.floor(t / PAL) + .5) / PAL; }

    const layer = (name: string, version: number, title: string, mapping: string, reference: string, ...data: FbxNode[]) => node(name, [int(0)], [node('Version', [int(version)]), node('Name', [str(title)]), node('MappingInformationType', [str(mapping)]), node('ReferenceInformationType', [str(reference)]), ...data]);
    const used4 = ['LayerElementNormal', 'LayerElementColor', 'LayerElementUV', 'LayerElementMaterial'], shape = id(), model = id();
    objects.push(node('Geometry', [long(shape), named(part.name, 'Geometry'), str('Mesh')], [node('Properties70'), node('GeometryVersion', [int(124)]),
      node('Vertices', [await array(P)]), node('PolygonVertexIndex', [await array(poly)]),
      layer('LayerElementNormal', 101, '', 'ByPolygonVertex', 'IndexToDirect', node('Normals', [await array(N)]), node('NormalsIndex', [await array(normalAt)])),
      layer('LayerElementColor', 101, 'Colour', 'ByVertice', 'Direct', node('Colors', [await array(C)])),
      layer('LayerElementUV', 101, 'Palette', 'ByPolygonVertex', 'IndexToDirect', node('UV', [await array(UV)]), node('UVIndex', [await array(uvAt)])),
      layer('LayerElementMaterial', 101, '', 'ByPolygon', 'IndexToDirect', node('Materials', [await array(slots)])),
      node('Layer', [int(0)], [node('Version', [int(100)]), ...used4.map(k => node('LayerElement', [], [node('Type', [str(k)]), node('TypedIndex', [int(0)])]))])]));
    objects.push(node('Model', [long(model), named(part.name, 'Model'), str('Mesh')], [node('Version', [int(232)]), node('Properties70', [], [setting('DefaultAttributeIndex', 'int', 'Integer', '', int(0)), setting('InheritType', 'enum', '', '', int(1))]), node('Shading', [bool(true)]), node('Culling', [str('CullingOff')])]));
    link(model, 0); link(shape, model); for (const s of own.keys()) link(ids[s], model);
    faces += part.faces.length; vertices += count;
    job.progress('Writing the file', .8 + .2 * (at + 1) / parts.length); await sleep(0); if (job.cancelled()) throw new Cancelled();
  }

  const kinds = new Map<string, number>(); for (const o of objects) kinds.set(o.name, (kinds.get(o.name) ?? 0) + 1);
  const whole = (name: string, x: number) => setting(name, 'int', 'Integer', '', int(x)), date = new Date();
  const data = writeFbx([
    node('FBXHeaderExtension', [], [node('FBXHeaderVersion', [int(1003)]), node('FBXVersion', [int(7400)]), node('EncryptionType', [int(0)]),
      node('CreationTimeStamp', [], [node('Version', [int(1000)]), ...([['Year', date.getFullYear()], ['Month', date.getMonth() + 1], ['Day', date.getDate()], ['Hour', date.getHours()], ['Minute', date.getMinutes()], ['Second', date.getSeconds()], ['Millisecond', 0]] as [string, number][]).map(([k, x]) => node(k, [int(x)]))]), node('Creator', [str('Dioramarch')])]),
    node('FileId', [raw(FILE_ID)]), node('CreationTime', [str(FILE_DATE)]), node('Creator', [str('Dioramarch')]),
    // Y up, right-handed, one unit is a metre.
    node('GlobalSettings', [], [node('Version', [int(1000)]), node('Properties70', [], [whole('UpAxis', 1), whole('UpAxisSign', 1), whole('FrontAxis', 2), whole('FrontAxisSign', 1), whole('CoordAxis', 0), whole('CoordAxisSign', 1), whole('OriginalUpAxis', -1), whole('OriginalUpAxisSign', 1), setting('UnitScaleFactor', 'double', 'Number', '', double(100)), setting('OriginalUnitScaleFactor', 'double', 'Number', '', double(100))])]),
    node('Documents', [], [node('Count', [int(1)]), node('Document', [long(999), str('Scene'), str('Scene')], [node('RootNode', [long(0)])])]), node('References'),
    node('Definitions', [], [node('Version', [int(100)]), node('Count', [int(objects.length + 1)]), node('ObjectType', [str('GlobalSettings')], [node('Count', [int(1)])]), ...[...kinds].map(([k, c]) => node('ObjectType', [str(k)], [node('Count', [int(c)])]))]),
    node('Objects', [], objects), node('Connections', [], links),
  ]);
  return { blob: new Blob([data as BlobPart], { type: 'application/octet-stream' }), faces, vertices };
}
