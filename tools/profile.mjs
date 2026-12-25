// Where does the GPU time go? Times the scene pass with one feature removed at a time.
//   node tools/profile.mjs [scene] [comma-separated words to pick cuts, or effects, looks]
// SIZE=1920x1080 sets the resolution. Runs alone on the real GPU: do not run anything else on the GPU meanwhile.
import {spawn} from 'node:child_process';
import {mkdtempSync, rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
const ALL = {village: {summer: [2.36, 14], night: [2.90, 19.5], balloons: [2.40, 19.6], market: [2.872, 18]}, harbour: {fleet: [2.36, 11], aurora: [2.86, 22], ghost: [2.51, .6]}, saga: {valley: [3.49, 11], siege: [4.53, 20.6]}, lake: {fishing: [2.36, 10], ice: [2.90, 12.5], camp: [2.33, 21.7]}, beach: {surf: [2.37, 11], evening: [2.43, 21.6]}, volcano: {temple: [5.6, 10], eruption: [6.55, 20.2]}, temple: {blossom: [2.095, 10], lanterns: [2.456, 20.4]}, oasis: {bloom: [2.68, 9.5], stars: [2.90, 21.8]}, railway: {balloon: [2.36, 11], night: [2.44, 22]}, mars: {glass: [3.9, 20.5], lake: [7.6, 10]}, reef: {dive: [2.36, 10], jelly: [2.76, 22]}, undergrowth: {beetles: [2.36, 14], glow: [2.42, 22.6], autumn: [2.64, 13.5]}, maya: {professor: [5.52, 21], boulder: [6.50, 15], jungle: [3.85, 10.5]}, city: {glass: [5.6, 10], neon: [6.58, 22]}};
const scene = process.argv[2] in ALL ? process.argv[2] : 'village', MOMENTS = ALL[scene];
// name: [pattern, replacement]. A pattern that no longer matches is an error.
const only = process.argv[3]?.split(',');               // e.g. ice,aurora
const CUTS = {
  'full frame': null,
  ...(['undergrowth', 'maya'].includes(scene) ? {'without shadows': [/if \(!sees \|\| /, 'if (true || '], 'without AO': [/ask = (drop_ \? SUN : )?OCCLUSION;/, 'ask = SUN;']} : {
  'without shadows': [/(float shadow\(vec3 ro, vec3 rd\)\{)/, '$1 return 1.;'],
  'without AO': [/(float occlusion\(vec3 p, vec3 n\)\{)/, '$1 return 1.;'],
  'without normals': [/(vec3 normalAt\(vec3 p, float e\)\{)/, '$1 return vec3(0, 1, 0);']}),
  ...(scene === 'village' ? {'without market': [/\n  market\(res, p, r\);/, ''], 'without balloons': [/\n  balloons\(res, p, r\);/, '']} : {}),
  ...(scene === 'saga' ? {
    'without forest': [/if \(gWoods > 0\.\) forest\([^;]*;/, ''], 'without armies': [/if \(gArmy\[0\]\.w \+ gArmy\[1\]\.w > 0\.\)/, 'if (false)'],
    'without forts': [/(void fort\([^{]*\{)/, '$1 return;'], 'without air': [/(vec3 fires\([^{]*\{)/, '$1 return col;'], 'without mountains': [/if \(q\.x < FOOT\)\{/, 'if (false){']} : {}),
  ...(scene === 'lake' ? {'without mirror': [/vec4 g = march\(p \+[^;]*;/, 'vec4 g = vec4(-1.);'], 'without refraction': [/vec4 h = march\(q, rf[^;]*;/, 'vec4 h = vec4(-1.);'],
    ...Object.fromEntries(['forest', 'reeds', 'lilies', 'herd', 'bears', 'camp', 'shoal', 'ducks', 'fisherman'].map(k => ['without ' + k, [new RegExp('\\n  ' + k + '\\(res, q\\);'), '']]))} : {}),
  ...(scene === 'beach' ? {'without refraction': [/vec4 h = marchSea[^;]*;/, 'vec4 h = vec4(-1.);'],
    ...Object.fromEntries(['palms', 'bushes', 'reef', 'sunshades', 'campfire', 'arch'].map(k => ['without ' + k, [new RegExp('\\n  ' + k + '\\(res, q\\);'), '']]))} : {}),
  ...(scene === 'volcano' ? {'without refraction': [/vec4 h = marchSea[^;]*;/, 'vec4 h = vec4(-1.);'], 'without plume': [/col = plume\([^;]*;/, ''],
    ...Object.fromEntries(['jungle', 'temple', 'moai'].map(k => ['without ' + k, [new RegExp('\\n  ' + k + '\\(res, q\\);'), '']]))} : {}),
  ...(scene === 'temple' ? {'without refraction': [/vec4 h = marchSea[^;]*;/, 'vec4 h = vec4(-1.);'], ...Object.fromEntries(['trees','bamboo','pagoda','approach','hall','folk'].map(k => ['without ' + k, [new RegExp('\\n  ' + k + '\\(res, q\\);'), '']]))} : {}),
  ...(scene === 'oasis' ? {'without refraction': [/vec4 h = marchSea[^;]*;/, 'vec4 h = vec4(-1.);'], ...Object.fromEntries(['palms','ruin','mesa','house','camp','caravan'].map(k => ['without ' + k, [new RegExp('\\n  ' + k + '\\(res, q\\);'), '']]))} : {}),
  ...(scene === 'railway' ? {'without refraction': [/vec4 h = marchSea[^;]*;/, 'vec4 h = vec4(-1.);'], ...Object.fromEntries(['track','viaduct','train','village','forest','crossing'].map(k => ['without ' + k, [new RegExp('\\n  ' + k + '\\(res, q\\);'), '']]))} : {}),
  ...(scene === 'mars' ? {'without refraction': [/vec4 h = marchSea[^;]*;/, 'vec4 h = vec4(-1.);'], ...Object.fromEntries(['domes','base_','lander','port','scatter'].map(k => ['without ' + k, [new RegExp('\\n  ' + k + '\\(res, q\\);'), '']]))} : {}),
  ...(scene === 'reef' ? {'without turf': [/\n  if \(gCoarse < .5\) turf\(res, q\);/, ''], ...Object.fromEntries(['corals','vents','rock','wreck','schools','manta','turtle','shark','jellies','diver'].map(k => ['without ' + k, [new RegExp('\\n  ' + k + '\\(res, q\\);'), '']]))} : {}),
  ...(scene === 'undergrowth' ? {'without puddle': [/if \(rd\.y < 0\.\) col = puddle\([^;]*;/, ''], 'without shafts': [/col = air_\([^;]*;/, ''],
    ...Object.fromEntries(['log_', 'agarics', 'bonnets', 'fern', 'bush', 'trail', 'toad', 'twigs', 'nest', 'neighbours', 'centipede', 'dropAndLeaf', 'litter', 'sprouts'].map(k => ['without ' + k, [new RegExp('(void ' + k + '\\([^{]*\\{)'), '$1 return;']]))} : {}),
  ...(scene === 'maya' ? Object.fromEntries(['altar', 'pit', 'bridge', 'lurker', 'croc', 'darts', 'nest', 'crawlers', 'plants', 'tomb', 'roots', 'boulder', 'torches', 'people', 'cat', 'bats'].map(k => ['without ' + k, [new RegExp('(void ' + k + '\\([^{]*\\{)'), '$1 return;']])) : {}),
  ...(scene === 'city' ? {...Object.fromEntries(['lots','traffic','folk'].map(k => ['without ' + k, [new RegExp('\\n  ' + k + '\\(res, q\\);'), '']]))} : {}),
  'find surfaces only': [/(vec4 render\(vec2 frag, vec2 res, vec3 cam\)\{)/, '$1 return vec4(gL + gLCol, 1.);'],
  ...(scene === 'harbour' ? {'without ghost': [/if \(gGhost\.y > \.01 && lim\.y > lim\.x\)/, 'if (false)'], 'without fog': [/if \(gFog > \.01 && [^)]*\)/, 'if (false)'], 'without refraction': [/vec4 h = march\(q, rf[^;]*;/, 'vec4 h = vec4(-1.);'],
    'without ice': [/if \(gIce > \.25\) floes\(res, p\);/, ''],
    'without aurora': [/if \(gAurora > 0\. && lim/, 'if (false && lim'],
    'without snow, rain': [/(vec3 weather\([^{]*\{)/, '$1 return col;'],
    'without local lights': [/(vec3 localLight\(vec3 p, vec3 n\)\{)/, '$1 return vec3(0);']} : {}),
};
const dir = mkdtempSync(join(tmpdir(), 'dioramarch-')), sleep = ms => new Promise(r => setTimeout(r, ms));
const chrome = spawn(process.env.CHROME || 'google-chrome', ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${dir}`, '--no-first-run', '--ignore-gpu-blocklist',
  ...(process.env.CHROME_FLAGS || '--use-angle=gl-egl').split(' '), '--window-size=1100,860', new URL('../index.html', import.meta.url).href + '#' + scene]);
try {
  const port = await new Promise((res, rej) => { let s = ''; chrome.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/[^:]+:(\d+)/); if (m) res(m[1]); }); setTimeout(() => rej(Error('Chrome did not start\n' + s)), 20000).unref(); });
  let tab; while (!(tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === 'page'))) await sleep(100);
  const ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
  let n = 0; const wait = new Map(); ws.onmessage = e => { const m = JSON.parse(e.data); wait.get(m.id)?.(m); };
  const run = async f => { const r = await new Promise(r => { wait.set(++n, r); ws.send(JSON.stringify({id: n, method: 'Runtime.evaluate', params: {expression: `(${f})()`, awaitPromise: true, returnByValue: true}})); }); if (r.result.exceptionDetails) throw Error(r.result.exceptionDetails.exception.description); return r.result.result.value; };
  while (!await run('() => !!window.dioramarch')) await sleep(100);
  await run('() => { dioramarch.hold(true); dioramarch.S.play = false; }');
  while (!await run('() => dioramarch.isReady()')) await sleep(200);
  console.log(scene, 'on', await run(`() => { const g = dioramarch.gl; return g.getParameter(g.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL); }`));
  for (const [name, cut] of Object.entries(CUTS)) {
    if (cut && only && !only.some(w => name.includes(w))) continue;
    const row = await run(`() => { const d = dioramarch, g = d.gl, px = new Uint8Array(4); let src = d.source('${scene}');
      ${cut ? `const next = src.replace(${cut[0]}, ${JSON.stringify(cut[1])}); if (next === src) throw Error('pattern not found: ${name}'); src = next;` : ''}
      const c0 = performance.now(); d.use(src); d.S.mode = 0; d.follow(1e6);
      ${process.env.SIZE ? `Object.assign(document.getElementById('view').style, {width: '${process.env.SIZE.split('x')[0]}px', height: '${process.env.SIZE.split('x')[1]}px'});` : ''} d.S.t = 40;
      const frame = () => { d.draw(1, true); d.bind(); g.readPixels(0, 0, 1, 1, g.RGBA, g.UNSIGNED_BYTE, px); };
      const out = []; frame(); const compile = performance.now() - c0;
      for (let i = 0; i < 25; i++) frame();        // drivers run a new program slowly for its first 10 to 20 frames
      for (const [age, hour] of ${JSON.stringify(Object.values(MOMENTS))}) { d.S.age = age; d.S.day = hour/24; d.follow(1e6); frame();
        const t = []; for (let i = 0; i < 7; i++) { const a = performance.now(); frame(); t.push(performance.now() - a); } t.sort((a, b) => a - b); out.push(t[3]); }
      return {out, compile, size: d.size()}; }`);
    if (!cut) console.log(`${row.size.join(' x ')}, median ms per frame: ${Object.keys(MOMENTS).join(', ')}`);
    console.log(name.padEnd(22), row.out.map(x => x.toFixed(1).padStart(7)).join(' '), `   (compile ${(row.compile/1000).toFixed(1)} s)`);
  }
  // Effects: whole frame with one switched on, against none.
  if (!only || only.includes('effects')) {
    const off = {on: true, aa: false, bloom: 0, dof: 0, sharp: 0, vignette: .5};
    const sets = {'no effects': off, 'anti-aliasing': {...off, aa: true}, 'bloom': {...off, bloom: .5}, 'depth of field': {...off, dof: .5}, 'sharpness': {...off, sharp: .5}, 'all effects': {...off, aa: true, bloom: .5, dof: .5, sharp: .5}};
    const rows = await run(`() => { const d = dioramarch, g = d.gl, px = new Uint8Array(4), sets = ${JSON.stringify(sets)}, names = Object.keys(sets); d.use(d.source('${scene}')); d.S.look = 'natural';
      const times = names.map(() => []);
      names.forEach((k, j) => { d.S.fx = sets[k]; for (let i = 0; i < 14; i++) { const a = performance.now(); d.draw(1); g.readPixels(0, 0, 1, 1, g.RGBA, g.UNSIGNED_BYTE, px); if (i > 2) times[j].push(performance.now() - a); } });
      d.S.fx = {...d.FX}; return names.map((k, j) => [k, times[j].sort((a, b) => a - b)[5]]); }`);
    for (const [k, ms] of rows) console.log(k.padEnd(22), ms.toFixed(1).padStart(7), `   (${(ms - rows[0][1]).toFixed(1)} ms more than no effects)`);
  }
  // Looks: whole frame including the post pass, so compare with natural.
  if (!only || only.includes('looks')) {
    const rows = await run(`() => { const d = dioramarch, g = d.gl, px = new Uint8Array(4), names = Object.keys(d.LOOKS); d.use(d.source('${scene}')); d.S.strength = 1;
      const times = names.map(() => []);
      for (let i = 0; i < 10; i++) names.forEach((k, j) => { d.S.look = k; const a = performance.now(); d.draw(1); g.readPixels(0, 0, 1, 1, g.RGBA, g.UNSIGNED_BYTE, px); if (i) times[j].push(performance.now() - a); });
      return names.map((k, j) => [k, times[j].sort((a, b) => a - b)[4]]); }`);
    for (const [k, ms] of rows) console.log(`look ${k}`.padEnd(22), ms.toFixed(1).padStart(7), `   (${(ms - rows[0][1]).toFixed(1)} ms more than natural)`);
  }
  ws.close();
} catch (e) { console.error(e.message); process.exitCode = 1; }
finally { chrome.kill(); await new Promise(r => chrome.exitCode !== null ? r() : chrome.on('exit', r)); await sleep(300); rmSync(dir, {recursive: true, force: true, maxRetries: 5}); }
