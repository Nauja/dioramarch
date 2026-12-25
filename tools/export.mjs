// Presses the Export button in a headless Chrome and checks the files. Needs Node 22+ and Chrome.
//   node tools/export.mjs [scene,scene...|all] [low|medium|high|resin|filament|colour] [outDir]     (default: all low)
//   The last three are the files for 3D printing. They must be closed: every edge between exactly two faces.
//   SHOW='{"age":2.6,"day":0.4}' picks the moment.  WIDTH=100 picks the width of a print in mm.
import {spawn} from 'node:child_process';
import {mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, existsSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join, resolve} from 'node:path';
import {inflateSync} from 'node:zlib';
import {createServer} from 'vite';
const ALL = ['village', 'harbour', 'saga', 'lake', 'beach', 'volcano', 'temple', 'oasis', 'railway', 'mars', 'reef', 'undergrowth', 'maya', 'city', 'cemetery', 'dinosaurs', 'christmas', 'pirates', 'west', 'arctic', 'egypt', 'islands', 'station', 'venice', 'park'];
const [which = 'all', detail = 'low', outDir] = process.argv.slice(2), WIDE = +(process.env.WIDTH || 200), scenes = which === 'all' ? ALL : which.split(',');
const sleep = ms => new Promise(r => setTimeout(r, ms)), dir = mkdtempSync(join(tmpdir(), 'dioramarch-')), out = outDir && resolve(outDir);
if (out) mkdirSync(out, {recursive: true});
let failed = 0; const PRINT = ['resin', 'filament', 'colour'].includes(detail);
const report = (ok, text) => { if (!ok) failed++; console.log(`${ok ? 'ok  ' : 'FAIL'} ${text}`); };

// A second, separate reading of the format: every offset has to land where the next record starts.
function readFbx(b){
  if (b.toString('latin1', 0, 18) !== 'Kaydara FBX Binary') throw Error('not a binary FBX');
  const array = (at, size, get) => { const n = b.readUInt32LE(at), z = b.readUInt32LE(at + 8), d = b.readUInt32LE(at + 4) ? inflateSync(b.subarray(at + 12, at + 12 + z)) : b.subarray(at + 12, at + 12 + z); if (d.length !== n*size) throw Error('array length'); return [Array.from({length: n}, (_, i) => d[get](i*size)), at + 12 + z]; };
  const prop = at => { const c = String.fromCharCode(b[at++]);
    if (c === 'S' || c === 'R'){ const n = b.readUInt32LE(at); return [c === 'S' ? b.toString('utf8', at + 4, at + 4 + n) : b.subarray(at + 4, at + 4 + n), at + 4 + n]; }
    if (c === 'd') return array(at, 8, 'readDoubleLE'); if (c === 'i') return array(at, 4, 'readInt32LE');
    if (c === 'I') return [b.readInt32LE(at), at + 4]; if (c === 'L') return [b.readBigInt64LE(at), at + 8]; if (c === 'D') return [b.readDoubleLE(at), at + 8]; if (c === 'C') return [b[at], at + 1];
    throw Error('property type ' + c); };
  const node = at => { const end = b.readUInt32LE(at), n = b.readUInt32LE(at + 4), size = b.readUInt32LE(at + 8), len = b[at + 12]; if (!end) return [null, at + 13];
    const name = b.toString('latin1', at + 13, at + 13 + len), props = [], kids = []; let p = at + 13 + len; const from = p;
    for (let i = 0; i < n; i++){ const [v, q] = prop(p); props.push(v); p = q; }
    if (p - from !== size) throw Error(name + ': property size');
    while (p < end){ const [k, q] = node(p); p = q; if (!k) break; kids.push(k); }
    if (p !== end) throw Error(name + ': end offset'); return [{name, props, kids}, p]; };
  const roots = []; let at = 27; for (;;){ const [k, q] = node(at); at = q; if (!k) break; roots.push(k); } return roots;
}
// How many edges are not shared by exactly two triangles that run along it in opposite directions.
function openEdges(corners, points){
  const keys = new Float64Array(corners.length); for (let i = 0; i < corners.length; i++){ const a = corners[i], b = corners[i - i % 3 + (i + 1) % 3]; keys[i] = (Math.min(a, b)*points + Math.max(a, b))*2 + (a < b ? 1 : 0); }
  keys.sort(); let bad = 0; for (let i = 0; i < keys.length;){ let j = i + 1; const e = Math.floor(keys[i]/2); while (j < keys.length && Math.floor(keys[j]/2) === e) j++; if (j - i !== 2 || keys[i] === keys[i + 1]) bad++; i = j; } return bad;
}
function checkStl(file){
  const b = readFileSync(file), faces = b.readUInt32LE(80), corners = new Uint32Array(faces*3), seen = new Map(), box = [[1e9, -1e9], [1e9, -1e9], [1e9, -1e9]]; if (b.length !== 84 + faces*50) throw Error('wrong length');
  for (let i = 0; i < faces*3; i++){ const at = 84 + Math.floor(i/3)*50 + 12 + i % 3*12, p = [0, 4, 8].map(k => b.readFloatLE(at + k)); p.forEach((x, k) => { if (!Number.isFinite(x)) throw Error('a vertex is not a number'); box[k][0] = Math.min(box[k][0], x); box[k][1] = Math.max(box[k][1], x); }); const key = b.latin1Slice(at, at + 12); let v = seen.get(key); if (v === undefined) seen.set(key, v = seen.size); corners[i] = v; }
  return {faces, open: openEdges(corners, seen.size), objects: ['STL'], size: box.map(([a, b]) => +(b - a).toFixed(1))};
}
const kid = (n, name) => n.kids.find(k => k.name === name);
function check(file){
  const roots = readFbx(readFileSync(file)), geometry = roots.find(r => r.name === 'Objects').kids.filter(k => k.name === 'Geometry');
  let faces = 0, open = 0; const box = [[1e9, -1e9], [1e9, -1e9], [1e9, -1e9]];
  for (const g of geometry){
    const v = kid(g, 'Vertices').props[0], poly = kid(g, 'PolygonVertexIndex').props[0], points = v.length/3;
    v.forEach((x, i) => { if (!Number.isFinite(x)) throw Error('a vertex is not a number'); box[i % 3][0] = Math.min(box[i % 3][0], x); box[i % 3][1] = Math.max(box[i % 3][1], x); });
    const sides = poly.findIndex(i => i < 0) + 1; if (sides === 3) open += openEdges(poly.map(i => i < 0 ? ~i : i), points);
    if (poly.some((i, at) => (at % sides === sides - 1) !== (i < 0) || (i < 0 ? ~i : i) >= points)) throw Error('a face has a wrong corner');
    if (kid(kid(g, 'LayerElementNormal'), 'NormalsIndex').props[0].some(i => i < 0 || i*3 >= kid(kid(g, 'LayerElementNormal'), 'Normals').props[0].length) || kid(kid(g, 'LayerElementColor'), 'Colors').props[0].length !== points*4) throw Error('a layer has the wrong length');
    const uv = kid(g, 'LayerElementUV'), most = kid(uv, 'UV').props[0].length/2; if (kid(uv, 'UVIndex').props[0].some(i => i < 0 || i >= most)) throw Error('a wrong palette index');
    faces += poly.length/sides;
  }
  return {faces, open, objects: geometry.map(g => g.props[1].split('\0')[0]), size: box.map(([a, b]) => +(b - a).toFixed(2))};
}

const server = await createServer({cacheDir: join(dir, 'vite'), server: {port: 0, host: '127.0.0.1', watch: null, hmr: false}, logLevel: 'error'}); await server.listen();
const base = `http://127.0.0.1:${server.httpServer.address().port}/`;
const chrome = spawn(process.env.CHROME || 'google-chrome', ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${join(dir, 'profile')}`, '--no-first-run', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--window-size=1100,860', ...(process.env.CHROME_FLAGS?.split(' ') || []), base + '#' + scenes[0]]);
try {
  const port = await new Promise((res, rej) => { let s = ''; chrome.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/[^:]+:(\d+)/); if (m) res(m[1]); }); chrome.on('error', rej); setTimeout(() => rej(Error('Chrome did not start\n' + s)), 20000).unref(); });
  let tab; while (!(tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === 'page'))) await sleep(100);
  const ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
  let n = 0; const wait = new Map(); ws.onmessage = e => { const m = JSON.parse(e.data); wait.get(m.id)?.(m); wait.delete(m.id); };
  const cdp = (method, params = {}) => new Promise(r => { wait.set(++n, r); ws.send(JSON.stringify({id: n, method, params})); });
  const run = async f => { const r = await cdp('Runtime.evaluate', {expression: `(${f})()`, awaitPromise: true, returnByValue: true, userGesture: true}); if (r.result.exceptionDetails) throw Error(r.result.exceptionDetails.exception.description); return r.result.result.value; };
  await cdp('Browser.setDownloadBehavior', {behavior: 'allow', downloadPath: dir});
  for (let i = 0; !await run('() => !!window.dioramarch'); i++) { if (i > 200) throw Error('the page script failed to start'); await sleep(100); }
  for (const scene of scenes) try {
    await run(`() => { dioramarch.hold(true); location.hash = '${scene}'; }`); await sleep(100);
    for (let i = 0; !await run('() => dioramarch.isReady()'); i++) { if (i > 600) throw Error(await run('() => dioramarch.error()') || 'the scene did not load'); await sleep(200); }
    // The clock keeps the moment of the click, whatever the timeline does afterwards.
    await run(`() => { Object.assign(dioramarch.S, {play: false, t: 40}, ${process.env.SHOW || '{"age":2.4,"day":0.45}'}); window.t0 = performance.now(); document.getElementById('printWidth').value = '${WIDE}'; document.querySelector('[data-export=${detail}]').click(); }`);
    let note; while (!(note = await run(`() => document.getElementById('exportWork').hidden && document.getElementById('exportNote').textContent`))) await sleep(100);
    const took = await run('() => performance.now() - t0'), name = note.match(/Saved (\S+\.(?:fbx|stl))/)?.[1]; if (!name) throw Error(note);
    const file = join(dir, name); for (let i = 0; !existsSync(file); i++) { if (i > 100) throw Error('no download'); await sleep(100); }
    if (PRINT){
      const r = name.endsWith('stl') ? checkStl(file) : check(file), s = JSON.parse(await run('() => JSON.stringify(dioramarch.lastExport())')), wide = Math.max(...r.size)*(name.endsWith('stl') ? 1 : 1000);
      report(!r.open && Math.abs(wide - WIDE) < .03*WIDE && r.faces > 5000, `${scene}: ${note.split(': ').slice(1).join(': ')} Open edges ${r.open}, cell ${s.cellMm.toFixed(3)} mm, ${s.joined} parts put on posts, ${s.hollows} hollows filled, ${s.tries} tries, ${(took/1000).toFixed(1)} s`);
      if (out) renameSync(file, join(out, `${scene}-${detail}${name.slice(-4)}`)); continue;
    }
    const r = check(file), kinds = (await run('() => JSON.stringify(dioramarch.lastExport())')), s = JSON.parse(kinds);
    const good = r.faces > 5000 && r.size[0] < 13.5 && s.offSurface < .03 && s.noMaterial < .01;
    report(good, `${scene}: ${r.objects.join(' + ')}, ${note.split(': ')[1]} ${r.size.join(' x ')} m, ${(took/1000).toFixed(1)} s (compile ${(s.compileMs/1000).toFixed(1)}), off the surface ${(s.offSurface*100).toFixed(2)}%, no material ${(s.noMaterial*100).toFixed(2)}%, snapped ${(s.snapped*100).toFixed(1)}%, turned ${(s.turned*100).toFixed(2)}%`);
    if (out) renameSync(file, join(out, `${scene}-${detail}.fbx`));
  } catch (e) { report(false, `${scene}: ${e.message}`); }
  // Cancel stops the work and saves nothing.
  await run(`() => { document.querySelector('[data-export=high]').click(); }`); await sleep(300); await run(`() => document.getElementById('exportCancel').click()`);
  for (let i = 0; i < 100 && !await run(`() => document.getElementById('exportStatus').hidden`); i++) await sleep(100);
  report(await run(`() => document.getElementById('exportStatus').hidden && !document.querySelector('[data-export]').disabled`), 'cancel stops the export and frees the button');
  ws.close();
} catch (e) { report(false, e.message); }
finally {
  if (chrome.pid && chrome.exitCode === null) { chrome.kill(); await new Promise(r => chrome.on('exit', r)); }
  await server.close(); await sleep(300); rmSync(dir, {recursive: true, force: true, maxRetries: 5});
}
process.exit(failed ? 1 : 0);
