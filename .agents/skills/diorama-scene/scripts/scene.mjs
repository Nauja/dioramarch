// Checks a Dioramarch scene in the real page, takes pictures, and exports the same moments as FBX.
// Run from anywhere in the repo. Needs Node 22+, Chrome and npm install.
//
//   node .agents/skills/diorama-scene/scripts/scene.mjs <scene> [options]
//     --lint             only read the source, no browser (instant)
//     --only a,b         some of: compile, safety, steps, pops, look, fbx   (default: all)
//     --at 2.4@11,2.9@20 moments as age@hour, or age@hour@distance@yaw@pitch (default: the chapters)
//     --detail medium    low, medium or high, for the FBX
//     --out DIR          where pictures, .fbx and views.json go
//     --break 'a=>b'     replace a with b in a copy of the shader: safety must then fail,
//                        or pops with --only pops
//     --rtx              run on the NVIDIA GPU of a hybrid Linux laptop
import {execFileSync, spawn} from 'node:child_process';
import {existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {dirname, join, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../../..'), args = process.argv.slice(2), scene = args.shift();
const flag = n => args.includes('--' + n), opt = (n, d) => { const i = args.indexOf('--' + n); return i < 0 ? d : args[i + 1]; };
if (!scene || scene.startsWith('-')) { console.error('usage: scene.mjs <scene> [--lint] [--only ..] [--at ..] [--detail ..] [--out DIR] [--break a=>b] [--rtx]'); process.exit(2); }
const sleep = ms => new Promise(r => setTimeout(r, ms));
let failed = 0;
const report = (ok, text) => { if (!ok) failed++; console.log(`${ok ? 'ok  ' : 'FAIL'} ${text}`); return ok; }, note = text => console.log('note ' + text);

// ---- How the scene is registered ----
const engine = readFileSync(join(root, 'src/engine.ts'), 'utf8'), sources = readFileSync(join(root, 'src/shaderSources.ts'), 'utf8');
const SCENES = new Function(engine.match(/const SCENES = \{[\s\S]*?\n\};/)[0] + ' return SCENES;')();
const path = sources.match(new RegExp(`import ${scene} from '\\.\\./(shaders/[^?']+)\\?raw'`))?.[1], meta = SCENES[scene];
if (!path || !meta) { report(false, `${scene} is not registered: ${path ? '' : 'import it in src/shaderSources.ts. '}${meta ? '' : 'Add it to SCENES in src/engine.ts.'}`); process.exit(1); }
const src = readFileSync(join(root, path), 'utf8'), code = src.replace(/\/\/.*$/gm, '');
// Yearly scenes name stretches of the year instead of moments: stand in the middle of each, at noon or in the middle of its hours.
if (!meta.chapters && meta.spans) meta.chapters = meta.spans.map(([name, from, to, hours, first]) => { const [a, b] = hours || [12, 12]; return [name, first ?? (from ? 2 : 0), (from + to)/2, (a + (b < a ? b + 24 : b))/2 % 24]; });
const span = meta.ages?.length, POP = 12;

// ---- Rules that the page and the FBX export rely on, read from the source ----
function lint(){
  const has = (re, text) => report(re.test(code), text);
  for (const c of ['TABLE_Y', 'BOUND_R', 'BOUND_Y']) has(new RegExp(`^const float ${c}\\s*=\\s*-?[\\d.]+\\s*;`, 'm'), `const float ${c} is a plain number`);
  has(/^struct Surf \{ vec3 col, glow; float spec, gloss; \};/m, 'struct Surf { vec3 col, glow; float spec, gloss; }');
  has(/^Surf surface\(vec4 hit, vec3 p, vec3 n\)/m, 'Surf surface(vec4 hit, vec3 p, vec3 n)');
  has(/^vec3 map\(vec3 p\)/m, 'vec3 map(vec3 p)');
  has(/^vec4 render\(vec2 frag, vec2 res, vec3 cam\)/m, 'vec4 render(vec2 frag, vec2 res, vec3 cam)');
  has(/^vec3 cameraTarget\((float dist|vec3 cam)\)/m, 'cameraTarget(float dist) or cameraTarget(vec3 cam)');
  has(/^\s*void mainImage\(/m, 'mainImage, so the file still runs on Shadertoy');
  // surface() is also run by the export, which has no ray, light or neighbours.
  const body = code.match(/^Surf surface\([\s\S]*?^\}/m)?.[0] ?? '', bad = [...new Set(body.match(/\b(map|shadow|occlusion|normalAt|march|backdrop|rays)\s*\(|\b(gl_FragCoord|uRes|uCam|uView|gLCol|dFdx|dFdy|fwidth)\b/g) ?? [])];
  report(!bad.length, `surface() is paint only${bad.length ? ', but uses ' + bad.join(' ') : ''}`);
  const ids = [...src.matchAll(/^#define\s+(M_\w+)\s+(\S+)/gm)].map(m => [m[1], m[2]]), numbers = ids.map(i => i[1]);
  report(ids.length > 0 && numbers.every(n => /^[1-9]\d*\.$/.test(n)) && new Set(numbers).size === ids.length, `${ids.length} materials, each "#define M_NAME n." with its own whole number from 1`);
  report(ids.some(([n, v]) => n === 'M_WATER' && v === '2.'), 'M_WATER is 2., even without water');
  const used = [...new Set(code.match(/\bM_[A-Z0-9_]+\b/g))].filter(n => !ids.some(i => i[0] === n)); report(!used.length, `every material used is defined ${used.join(' ')}`);
  // Marks for picking: kinds numbered from 1, all defined and all used, and the block that makes own() vanish elsewhere.
  const kinds = [...src.matchAll(/^#define\s+(O_\w+)\s+(\S+)/gm)].map(m => [m[1], m[2]]), marks = new Set([...code.matchAll(/\bown\(res, ([^;]*)\);/g)].flatMap(m => m[1].match(/\bO_[A-Z0-9_]+\b/g) ?? []));
  const odd = [...[...marks].filter(n => !kinds.some(k => k[0] === n)).map(n => n + ' is not defined'), ...kinds.filter(k => !marks.has(k[0])).map(k => k[0] + ' is never used')];
  report(kinds.length > 0 && kinds.every(([, v], i) => v === `${i + 1}.`) && !odd.length && /#ifndef DIORAMARCH_OWN/.test(src), `${kinds.length} kinds of objects marked with own() ${odd.join(', ')}`);
  if (/if\s*\(\s*gSea/.test(code)) has(/if \(gSea > \.5\)/, 'the water test is written exactly "if (gSea > .5)"');
  const borders = [...code.matchAll(/if \((wall|mid|open_|wedge)[^)]*<\s*res\.x[^;{]*/g)].filter(m => !/gFree/.test(m[0]));
  if (borders.length) note(`${borders.length} empty border(s) without a gFree test. Fine if they stay well away from surfaces: watch "off the surface" below`);
  // Clock: every global that setClock writes has to travel through clockRow and loadClock.
  const part = re => code.match(re)?.[0] ?? '', set = part(/^void setClock\([\s\S]*?^\}/m), row = part(/^vec4 clockRow\([\s\S]*?^\}/m), load = part(/^void loadClock\([\s\S]*?^\}/m);
  const written = [...new Set([...set.matchAll(/\b(g[A-Z]\w*)(?:\[[^\]]*\])?(?:\.\w+)?\s*[-+*/]?=(?!=)/g)].map(m => m[1]))], name = g => new RegExp(`\\b${g}\\b`);
  const macro = g => new RegExp(`^\\s*#define \\w+\\(i\\) ${g}\\[`, 'm').test(code), lost = written.filter(g => !name(g).test(row) || !name(g).test(load) && !macro(g)),      // a list may be read from the buffer through a macro
    local = lost.filter(g => (code.match(new RegExp(`\\b${g}\\b`, 'g')) ?? []).length > (set.match(new RegExp(`\\b${g}\\b`, 'g')) ?? []).length + 1);
  report(!local.length, `${written.length} clock values, all in clockRow() and loadClock()${local.length ? '. Missing: ' + local.join(', ') : ''}`);
  const rows = [...row.matchAll(/i == (\d+)/g)].map(m => +m[1]); report(Math.max(...rows, 0) < 63, `clock rows stay below 63 (row 63 is the camera target)`);
  if (meta.lens) report(Math.abs(meta.lens - +(src.match(/#define LENS\s+\(?([\d.]+)/)?.[1] ?? 0)) < 1e-6, 'lens in SCENES equals LENS in the shader');
  report(span ? meta.ages.every(a => a.name && a.date && a.beats?.[0]?.[0] === 0) : meta.chapters.length > 3, span ? `${span} ages, each with a name, a date and a beat at 0` : `${meta.chapters.length} chapters`);
}
lint();
if (flag('lint')) process.exit(failed ? 1 : 0);

// ---- Moments ----
const moments = opt('at') ? opt('at').split(',').map(m => { const [age, hour, dist = 8.2, yaw = .62, pitch = .47] = m.split('@').map(Number); return {name: `${age}`.replace('.', '_') + '-' + `${hour}h`.replace('.', '_'), age, day: hour/24, dist, yaw, pitch}; })
  : meta.chapters.filter(c => c[0] !== 'New Year').map(([name, year, s, hour, dist]) => { const beat = meta.ages?.[year]?.beats.findLast(b => b[0] <= s); return {name: name.toLowerCase().replace(/[^a-z0-9]+/g, '-'), age: year + s, day: hour/24, dist: dist ?? beat?.[2] ?? 8.2, yaw: beat?.[3] ?? .62, pitch: beat?.[4] ?? .47}; });
const only = (opt('only') ?? 'compile,safety,steps,pops,look,fbx').split(','), does = x => only.includes(x), out = opt('out') && resolve(opt('out')), detail = opt('detail', 'medium');
if (out) mkdirSync(out, {recursive: true}); else if (does('look') || does('fbx')) note('no --out folder: pictures and FBX files are not kept');

// ---- Browser ----
const {createServer} = await import('vite'), dir = mkdtempSync(join(tmpdir(), 'diorama-scene-'));
const server = await createServer({root, cacheDir: join(dir, 'vite'), server: {port: 0, host: '127.0.0.1', watch: null, hmr: false}, logLevel: 'error'}); await server.listen();
if (flag('rtx')) Object.assign(process.env, {__NV_PRIME_RENDER_OFFLOAD: '1', __GLX_VENDOR_LIBRARY_NAME: 'nvidia', __EGL_VENDOR_LIBRARY_FILENAMES: '/usr/share/glvnd/egl_vendor.d/10_nvidia.json'});
const flags = process.env.CHROME_FLAGS ?? (process.platform === 'linux' ? '--use-angle=gl-egl' : '');
let command = [process.env.CHROME || 'google-chrome', '--headless=new', '--remote-debugging-port=0', `--user-data-dir=${join(dir, 'profile')}`, '--no-first-run', '--ignore-gpu-blocklist', '--enable-unsafe-swiftshader', '--window-size=900,700', ...flags.split(' ').filter(Boolean), `http://127.0.0.1:${server.httpServer.address().port}/#${scene}`];
// A shader that calls map() too often can eat all memory while it compiles. Cap it, so that only this browser dies.
const unit = `diorama-${process.pid}`; let capped = false;
try { execFileSync('systemd-run', ['--user', '--scope', '--quiet', 'true'], {stdio: 'ignore'}); command = ['systemd-run', '--user', '--scope', '--quiet', `--unit=${unit}`, '-p', 'MemoryMax=9G', '-p', 'MemorySwapMax=0', ...command]; capped = true; } catch { note('no systemd-run here: memory is not capped'); }
const peak = () => { try { const g = execFileSync('systemctl', ['--user', 'show', '-p', 'ControlGroup', '--value', unit + '.scope'], {encoding: 'utf8'}).trim(); return +readFileSync(`/sys/fs/cgroup${g}/memory.peak`, 'utf8')/1e9; } catch { return 0; } };
const chrome = spawn(command[0], command.slice(1)); let gone = false; chrome.on('exit', () => gone = true);
try {
  const port = await new Promise((res, rej) => { let s = ''; chrome.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/[^:]+:(\d+)/); if (m) res(m[1]); }); chrome.on('error', rej); setTimeout(() => rej(Error('Chrome did not start\n' + s)), 20000).unref(); });
  let tab; while (!(tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === 'page'))) await sleep(100);
  const ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
  let n = 0; const wait = new Map(); ws.onmessage = e => { const m = JSON.parse(e.data); wait.get(m.id)?.[0](m); wait.delete(m.id); };
  ws.onclose = () => { for (const [, rej] of wait.values()) rej(Error('the browser died, most likely out of memory: map() has too many call sites')); };
  const cdp = (method, params = {}) => new Promise((r, j) => { wait.set(++n, [r, j]); ws.send(JSON.stringify({id: n, method, params})); });
  const run = async f => { const r = await cdp('Runtime.evaluate', {expression: `(${f})()`, awaitPromise: true, returnByValue: true, userGesture: true}); if (r.error) throw Error(r.error.message); if (r.result.exceptionDetails) throw Error(r.result.exceptionDetails.exception.description); return r.result.result.value; };
  for (let i = 0; !await run('() => !!window.dioramarch'); i++) { if (i > 200) throw Error('the page script failed to start'); await sleep(100); }
  await run('() => { dioramarch.hold(true); dioramarch.S.play = false; }');
  const from = Date.now(); while (!await run('() => dioramarch.isReady()')) { const e = await run('() => dioramarch.error()'); if (/did not compile|GPU reset/.test(e)) throw Error(e); if (Date.now() - from > 9e4) throw Error('no picture after 90 s'); await sleep(200); }
  const gpu = await run(`() => { const g = dioramarch.gl, e = g.getExtension('WEBGL_debug_renderer_info'); return g.getParameter(e ? e.UNMASKED_RENDERER_WEBGL : g.RENDERER); }`);
  if (/swiftshader|llvmpipe/i.test(gpu)) note('software renderer: slow. Set CHROME_FLAGS for your GPU');
  // Draws one state and runs `body` with the pixels p, their number N, and size w, h.
  const pixels = (set, scale, body) => `() => { const d = dioramarch, g = d.gl; Object.assign(d.S, ${JSON.stringify({follow: false, t: 40, yaw: .62, pitch: .47, dist: meta.inside ? 3 : 8.2, ...set})}); d.draw(${scale}, true); d.bind();
    const [w, h] = d.size(), p = new Uint8Array(w*h*4), N = w*h; g.readPixels(0, 0, w, h, g.RGBA, g.UNSIGNED_BYTE, p); ${body} }`;
  const year = span ? i => i/24*span + .02 : i => (i % 3 ? 2 : 0) + i/24;

  if (does('compile')) {
    report(true, `the page's shaders compile on ${gpu}`);
    const err = await run(`async () => { const g = dioramarch.gl, s = g.createShader(g.FRAGMENT_SHADER); g.shaderSource(s, '#version 300 es\\nprecision highp float; precision highp int; uniform vec3 iResolution; uniform float iTime; uniform vec4 iMouse; out vec4 c;\\n' + dioramarch.source('${scene}') + '\\nvoid main(){ mainImage(c, gl_FragCoord.xy); }'); g.compileShader(s); return g.getShaderParameter(s, g.COMPILE_STATUS) ? '' : g.getShaderInfoLog(s); }`);
    report(!err, 'the Shadertoy version compiles ' + err);
    if (capped) { const gb = peak(); report(gb < 4, `compiling took ${gb.toFixed(2)} GB of memory (aim for 2 or less)`); }
  }
  const safety = async every => { let bad = 0, tested = 0; const where = [];
    for (let i = 0; i < 24; i += every) { const [b, t] = await run(pixels({mode: 4, t: 10 + i*3.7, age: year(i), day: (.3 + i*.137) % 1}, .6, 'let b = 0, n = 0; for (let i = 0; i < N; i++) { if (p[i*4] > 128) b++; if (p[i*4] + p[i*4+1]) n++; } return [b, n];')); bad += b; tested += t; if (b) where.push(`${year(i).toFixed(2)}:${b}`); }
    return {bad, tested, where}; };
  if (does('safety')) {
    const {bad, tested, where} = await safety(1);
    report(!bad && tested > 1e5, `safety: ${bad} unsafe distances in ${tested.toLocaleString('en')} samples${where.length ? ', by age ' + where.join(' ') : ''}${tested > 1e5 ? '' : '. Too few samples: aim safetyTest() at solid things'}`);
    if (!opt('break')) note('no --break given: nothing proves yet that the safety test can catch an error in this scene');
  }
  if (does('steps')) { const all = []; for (const m of moments) all.push([await run(pixels({...m, name: undefined, mode: 1}, .5, 'let a = 0; for (let i = 0; i < N; i++) if (p[i*4] > 250) a++; return 100*a/N;')), m.name]); const [over, at] = all.sort((a, b) => b[0] - a[0])[0]; report(over < 1, `steps: at most ${over.toFixed(2)}% of pixels use two thirds of the budget (${at})`); }
  const pops = async () => {
    // Compare neighbouring moments patch by patch, 8 x 8 pixels, so that something small counts too. Then
    // halve the step ten times around each change: honest motion shrinks away, a pop stays.
    const parts = span ? span*8 : 32, first = span ? 0 : 2, size = (span || 1)/parts;
    const list = await run(pixels({mode: 0, day: .45, age: first}, .4, `
      const shot = age => { d.S.age = age; d.draw(.4, true); d.bind(); const q = new Uint8Array(N*4); g.readPixels(0, 0, w, h, g.RGBA, g.UNSIGNED_BYTE, q); return q; }, W = Math.ceil(w/8);
      const change = (a, b) => { const sum = new Float32Array(W*Math.ceil(h/8)); for (let y = 0, i = 0; y < h; y++) for (let x = 0; x < w; x++, i += 4) sum[(y >> 3)*W + (x >> 3)] += Math.abs(a[i] - b[i]) + Math.abs(a[i+1] - b[i+1]) + Math.abs(a[i+2] - b[i+2]); return Math.max(...sum)/192; };
      const out = []; let A = shot(${first});
      for (let k = 0; k < ${parts}; k++) { let a = ${first} + k*${size}, b = Math.min(a + ${size}, ${first} + ${span || 1} - 1e-4), pa = A, pb = A = shot(b), d = change(pa, pb);
        for (let i = 0; i < 10 && d > 4; i++) { const c = (a + b)/2, pc = shot(c), l = change(pa, pc), r = change(pc, pb); d = Math.max(l, r); if (l > r) { b = c; pb = pc; } else { a = c; pa = pc; } }
        out.push([d, (a + b)/2]); }
      return out;`)), worst = list.sort((x, y) => y[0] - x[0])[0];
    return worst; };
  if (does('pops')) { const worst = await pops(); report(worst[0] < POP, `pops: the largest change that does not shrink with time is ${worst[0].toFixed(1)} (limit ${POP}) at age ${worst[1].toFixed(4)}`); }
  const views = [];
  if (does('look') || does('fbx')) for (const m of moments) {
    const {name, ...set} = m, png = await run(`() => { const d = dioramarch; Object.assign(d.S, ${JSON.stringify({follow: false, mode: 0, t: 40, look: 'natural', ...set})}); d.still(12); return document.getElementById('view').toDataURL('image/png').split(',')[1]; }`);
    // Row 63 of the clock buffer is where the camera looks.
    const target = await run(`() => { const g = dioramarch.gl, a = new Float32Array(4); g.bindBuffer(g.UNIFORM_BUFFER, g.getIndexedParameter(g.UNIFORM_BUFFER_BINDING, 0)); g.getBufferSubData(g.UNIFORM_BUFFER, 63*16, a); g.bindBuffer(g.UNIFORM_BUFFER, null); return [...a].slice(0, 3); }`), [w, h] = await run('() => { const c = document.getElementById("view"); return [c.width, c.height]; }');
    const dist = meta.inside ? Math.min(meta.far ?? 16, Math.max(meta.near ?? 0, m.dist)) : m.dist, view = {name, scene, inside: !!meta.inside, target, width: w, height: h, tan: h/(.9*Math.min(w, h))/(meta.lens ?? 2.7), eye: [target[0] + dist*Math.cos(m.pitch)*Math.sin(m.yaw), target[1] + dist*Math.sin(m.pitch), target[2] + dist*Math.cos(m.pitch)*Math.cos(m.yaw)]};
    // What each ray of the page hits, distance and material, for blender_check.py to repeat.
    if (does('fbx') && out) { const [hw, hh, data] = await run(`() => { const d = dioramarch, g = d.gl; d.draw(.5, true); const [w, h] = d.size(), t = d.hits(), f = g.createFramebuffer(), a = new Float32Array(w*h*4), b = new Float32Array(w*h*2); g.bindFramebuffer(g.FRAMEBUFFER, f); g.framebufferTexture2D(g.FRAMEBUFFER, g.COLOR_ATTACHMENT0, g.TEXTURE_2D, t, 0); g.readPixels(0, 0, w, h, g.RGBA, g.FLOAT, a); g.deleteFramebuffer(f);
        for (let i = 0; i < w*h; i++) { b[i*2] = a[i*4]; b[i*2+1] = a[i*4+1]; } const u = new Uint8Array(b.buffer); let s = ''; for (let i = 0; i < u.length; i += 32768) s += String.fromCharCode(...u.subarray(i, i + 32768)); return [w, h, btoa(s)]; }`); writeFileSync(join(out, name + '.hits'), Buffer.from(data, 'base64')); Object.assign(view, {cell: 2*(+src.match(/const float BOUND_R\s*=\s*([\d.]+)/)[1] + .02)/{low: 192, medium: 352, high: 640}[detail], hits: name + '.hits', hitSize: [hw, hh], materials: Object.fromEntries([...src.matchAll(/^#define\s+M_(\w+)\s+(\d+)\./gm)].map(m => [m[2], m[1][0] + m[1].slice(1).toLowerCase()]))}); }
    if (does('look') && out) { writeFileSync(join(out, name + '.png'), Buffer.from(png, 'base64')); view.png = name + '.png'; }
    if (does('fbx')) try {
      const [size, faces] = await run(`async () => { const r = await dioramarch.makeFbx('${detail}'); window.fbx = r.blob; return [r.blob.size, r.faces]; }`), s = await run('() => dioramarch.lastExport()');
      report(s.offSurface < .03 && s.noMaterial < .01, `fbx ${name}: ${faces.toLocaleString('en')} faces, ${(size/1e6).toFixed(1)} MB, off the surface ${(100*s.offSurface).toFixed(2)}% (limit 3), no material ${(100*s.noMaterial).toFixed(2)}% (limit 1)`);
      if (out) { const parts = []; for (let i = 0; i < size; i += 6e6) parts.push(Buffer.from(await run(`async () => { const u = new Uint8Array(await window.fbx.slice(${i}, ${i + 6e6}).arrayBuffer()); let s = ''; for (let i = 0; i < u.length; i += 32768) s += String.fromCharCode(...u.subarray(i, i + 32768)); return btoa(s); }`), 'base64')); writeFileSync(join(out, name + '.fbx'), Buffer.concat(parts)); view.fbx = name + '.fbx'; }
    } catch (e) { report(false, `fbx ${name}: ${e.message}`); }
    views.push(view);
  }
  if (out && views.length) { writeFileSync(join(out, 'views.json'), JSON.stringify(views, null, 1)); console.log(`${views.length} moments in ${out}`); }
  if (opt('break')) {
    const [a, b] = opt('break').split('=>'); if (!b || src.split(a).length !== 2) report(false, `--break: "${a}" must occur exactly once in ${path}`);
    else { await run(`() => dioramarch.use(${JSON.stringify(src.replace(a, b))})`); 
      if (does('pops') && !does('safety')) { const [d, age] = await pops(); report(d >= POP, `control: the broken copy pops by ${d.toFixed(1)} at age ${age.toFixed(4)} (must be ${POP} or more)`); }
      else { const {bad} = await safety(3); report(bad > 0, `control: the broken copy gives ${bad} unsafe distances (must not be 0)`); } }
  }
  const e = await run('() => dioramarch.gl.getError()'); report(!e, `no GL error ${e || ''}`);
  ws.onclose = null; ws.close();
} catch (e) { report(false, e.message); }
finally {
  if (chrome.pid && !gone) { chrome.kill(); await new Promise(r => { chrome.on('exit', r); setTimeout(r, 5000).unref(); }); }
  await server.close(); await sleep(300); rmSync(dir, {recursive: true, force: true, maxRetries: 5});
}
process.exit(failed ? 1 : 0);
