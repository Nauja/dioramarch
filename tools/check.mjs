// Headless check of the page as Vite serves it. Needs Node 22+, Chrome (set CHROME to its path if it is not on PATH) and npm install.
//   node tools/check.mjs [scene] [outDir]     (default: village)
// Nine browsers run side by side, or fewer if memory is short:
//   safety   f(p) <= |p - q| for solid q, across the year
//   control  the same test on a deliberately broken copy, which must fail
//   popping  (two: seasons, hours) small steps in time must give small changes in the image
//   looks    every look changes the picture and Natural does not (one PNG each)
//   effects  anti-aliasing converges on the 48-sample picture, survives orbiting, each effect shows
//   fallback the page still draws on a GPU without float render targets
//   ui       the controls do what they say
//   views    both entry points compile, step budget per chapter, PNGs if outDir is given
import {spawn} from 'node:child_process';
import {mkdtempSync, mkdirSync, readFileSync, rmSync, writeFileSync} from 'node:fs';
import {freemem, tmpdir} from 'node:os';
import {join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {createServer} from 'vite';
const SCENES = ['village', 'harbour', 'saga', 'lake', 'beach', 'volcano', 'temple', 'oasis', 'railway', 'mars', 'reef', 'undergrowth', 'maya', 'city', 'cemetery', 'dinosaurs', 'christmas', 'pirates', 'west', 'arctic', 'egypt', 'islands', 'station', 'venice', 'park'];
const args = process.argv.slice(2), scene = SCENES.includes(args[0]) ? args.shift() : 'village', out = args[0];
const cache = mkdtempSync(join(tmpdir(), 'dioramarch-vite-'));
const server = await createServer({root: fileURLToPath(new URL('..', import.meta.url)), cacheDir: cache, server: {port: 0, host: '127.0.0.1', watch: null, hmr: false}, logLevel: 'error'}); await server.listen();
const page = `http://127.0.0.1:${server.httpServer.address().port}/#${scene}`;
const sleep = ms => new Promise(r => setTimeout(r, ms));
let failed = 0;
const report = (ok, text) => { if (!ok) failed++; console.log(`${ok ? 'ok  ' : 'FAIL'} ${text}`); };

// early: a script that runs before the page's own.
async function browser(name, job, early) {
  const dir = mkdtempSync(join(tmpdir(), 'dioramarch-'));
  let chrome;
  try {
    chrome = spawn(process.env.CHROME || 'google-chrome', ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${join(dir, 'profile')}`, '--no-first-run',
      '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--window-size=1100,860', ...(process.env.CHROME_FLAGS?.split(' ') || []), 'about:blank']);
    const port = await new Promise((res, rej) => { let s = ''; chrome.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/[^:]+:(\d+)/); if (m) res(m[1]); }); chrome.on('error', rej); setTimeout(() => rej(Error('Chrome did not start\n' + s)), 20000).unref(); });
    let tab; while (!(tab = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === 'page'))) await sleep(100);
    const ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
    let n = 0; const wait = new Map();
    ws.onmessage = e => { const m = JSON.parse(e.data); wait.get(m.id)?.(m); wait.delete(m.id); };
    const cdp = (method, params = {}) => new Promise(r => { wait.set(++n, r); ws.send(JSON.stringify({id: n, method, params})); });
    const run = async f => { const r = await cdp('Runtime.evaluate', {expression: `(${f})()`, awaitPromise: true, returnByValue: true, userGesture: true}); if (r.result.exceptionDetails) throw Error(r.result.exceptionDetails.exception.description); return r.result.result.value; };
    if (early) { await cdp('Page.enable'); await cdp('Page.addScriptToEvaluateOnNewDocument', {source: `(${early})()`}); }
    await cdp('Page.navigate', {url: page});
    for (let i = 0; !await run('() => !!window.dioramarch'); i++) { if (i > 300) throw Error('the page script failed to start'); await sleep(100); }
    await run('() => { dioramarch.hold(true); dioramarch.S.play = false; }');
    for (let i = 0; !await run('() => dioramarch.isReady()'); i++) { if (i > 300) throw Error(await run('() => dioramarch.error()')); await sleep(200); }
    await job(run, cdp);
    ws.close();
  } catch (e) { report(false, `${name}: ${e.message}`); }
  finally {
    if (chrome?.pid && chrome.exitCode === null) { chrome.kill(); await new Promise(r => chrome.on('exit', r)); }
    await sleep(300); rmSync(dir, {recursive: true, force: true, maxRetries: 5});
  }
}

const pixels = (set, scale, body) => `() => { const d = dioramarch, g = d.gl; Object.assign(d.S, ${JSON.stringify(set)}); d.draw(${scale}, true); d.bind();
  const [w, h] = d.size(), p = new Uint8Array(w*h*4), N = w*h; g.readPixels(0, 0, w, h, g.RGBA, g.UNSIGNED_BYTE, p); ${body} }`;

const safety = control => async run => {
  if (control) await run(`() => { const d = dioramarch, src = d.source('${scene}'), broken = src.replace(...${JSON.stringify(BREAK)}); if (broken === src) throw Error('the control no longer matches the shader'); d.use(broken); }`);
  const every = control ? 6 : 1;                         // the control only has to be caught
  let bad = 0, tested = 0, where = '';
  for (let i = 0; i < 24; i += every) {
    const age = AGES ? i/24*8 + .06 : (i % 2 ? 2 : 0) + i/24;
    const [b, n] = await run(pixels({mode: 4, t: 10 + i*3.7, age, day: (.3 + i*.137) % 1}, ['village', 'saga'].includes(scene) ? .7 : .5, 'let b = 0, n = 0; for (let i = 0; i < N; i++) { if (p[i*4] > 128) b++; if (p[i*4] + p[i*4+1]) n++; } return [b, n];'));
    if (b) where += ` ${age.toFixed(2)}:${b}`;
    bad += b; tested += n;
  }
  const text = `${bad} unsafe distances in ${tested.toLocaleString('en')} samples`;
  if (control) report(bad > 0, `control (one Lipschitz correction removed) is caught: ${text}`);
  else report(bad === 0 && tested > 1e5, `safety: ${text}${where && '; by age' + where}`);
};

// Scenes that tell a story in ages: first readout, timeline position and the caption there.
const AGES = {saga: ['The landing, ', 3.5, 'under the arrows'], volcano: ['The vent, ', 6.45, 'Everyone reaches the boats'], mars: ['The landing, ', 5.6, 'Everyone stands at the glass'], maya: ['The builders, ', 6.5, 'thought of everything'], city: ['The farm, ', 6.5, 'It rains for a week'], dinosaurs: ['The nest, ', 6.5, 'something small and warm'], pirates: ['The landing, ', 6.5, 'There she is'], west: ['The creek, ', 6.5, 'It rains once'], egypt: ['The river, ', 6.5, 'Somebody trips over a step']}[scene];
// Removes one Lipschitz correction. The safety test has to notice.
const BREAK = {village: ['/(1. + 20.*amp)', '*1.5'], harbour: ['SEA_R, .85, .01)*.48', 'SEA_R, .85, .01)*1.6'], beach: ['SEA_R, .62, .01)*.86', 'SEA_R, .62, .01)*2.'], lake: ['SEA_R, .62, .01)*.60', 'SEA_R, .62, .01)*1.6'],
  saga: ['max(land*.36, min(land*.51, q.x - FOOT))', 'land*1.2'], volcano: ['SEA_R, .90, .01)*.49', 'SEA_R, .90, .01)*1.6'], temple: ['SEA_R, .62, .01)*.62', 'SEA_R, .62, .01)*1.6'], oasis: ['SEA_R, .62, .01)*.55', 'SEA_R, .62, .01)*1.6'], railway: ['SEA_R, 1.05, .01)*.45', 'SEA_R, 1.05, .01)*1.6'], mars: ['SEA_R, .80, .01)*.49', 'SEA_R, .80, .01)*1.6'], reef: ['(q.y - gGround)*gSteep', '(q.y - gGround)*1.6'], undergrowth: ['(q.y - gUp)*STEEP, (f.z', '(q.y - gUp)*2.2, (f.z'], maya: ['max(-hollow(q), q.y', 'max(-hollow(q)*1.4, q.y'], city: ['BASE - .62, 0), SEA_R, .62, .01);', 'BASE - .62, 0), SEA_R, .62, .01)*1.8;'], cemetery: ['(q.y - gGround)*gSteep);', '(q.y - gGround)*1.6);'], dinosaurs: ['(q.y - gGround)*gSteep);', '(q.y - gGround)*1.6);'], christmas: ['(q.y - gGround)*gSteep), M_LAND', '(q.y - gGround)*1.6), M_LAND'], pirates: ['(q.y - gGround)*gSteep), M_LAND', '(q.y - gGround)*1.6), M_LAND'], west: ['(q.y - gGround)*gSteep), M_LAND', '(q.y - gGround)*1.6), M_LAND'], arctic: ['(q.y - gGround)*gSteep), M_LAND', '(q.y - gGround)*1.6), M_LAND'], egypt: ['(q.y - gGround)*gSteep), M_LAND', '(q.y - gGround)*1.6), M_LAND'], islands: ['put(res, d*.72, M_ISLE', 'put(res, d*1.6, M_ISLE'], station: ['(q.y - gGround)*gSteep), M_LAND', '(q.y - gGround)*1.6), M_LAND'], venice: ['q.y - QUAY), -w), M_QUAY', 'q.y - QUAY), -w)*1.6, M_QUAY'], park: ['(q.y - gGround)*gSteep), M_LAND', '(q.y - gGround)*1.6), M_LAND']}[scene];
const CHAPTERS = {village: {founding: [.30, 10], blossom: [2.16, 9.5], summer: [2.36, 14], leaffall: [2.635, 16.2], snow: [2.79, 13], night: [2.90, 19.5], thaw: [2.985, 11], balloons: [2.40, 19.6], market: [2.872, 18]},
  harbour: {raising: [.21, 10], gorse: [2.17, 8], fleet: [2.36, 11], lights: [2.47, 21.5], gale: [2.595, 15], ice: [2.90, 12], aurora: [2.86, 22], ghost: [2.51, .6]},
  beach: {empty: [.06, 10], turtles: [2.33, 23.2], surf: [2.37, 11], evening: [2.30, 17.6], glow: [2.43, 21.6], storm: [2.63, 15], lanterns: [2.90, 20.6], hatchlings: [2.48, 6.9]},
  lake: {fills: [.14, 10], ducklings: [2.17, 9], fishing: [2.36, 10], birches: [2.60, 15.5], fireflies: [2.40, 22.4], ice: [2.90, 12.5], mist: [2.53, 6.9], rain: [2.685, 14], bears: [2.50, 9.5], camp: [2.33, 21.7]},
  saga: {landing: [.17, 9], raid: [1.53, 21.5], revenge: [2.53, 19.2], valley: [3.49, 11], siege: [4.53, 20.6], winter: [5.90, 12.5], cannons: [6.52, 9.5], union: [7.55, 20.8]},
  volcano: {vent: [.6, 11], birth: [1.45, 18.2], fire: [2.55, 20.5], green: [3.8, 10], rain: [3.51, 14], temple: [5.6, 10], eruption: [6.55, 20.2], lake: [7.8, 10]},
  temple: {foundations: [.30, 10], blossom: [2.095, 10], rain: [2.30, 15], maples: [2.65, 15.5], fireflies: [2.38, 21.6], floating: [2.456, 20.4], snow: [2.90, 16], dawn: [2.55, 6.2]},
  oasis: {palms: [.05, 9], storm: [2.207, 15], king: [2.38, 17], bloom: [2.68, 9.5], rain: [2.604, 13], stars: [2.90, 21.8], caravan: [2.80, 8.2]},
  railway: {laying: [.25, 10], spring: [2.15, 9.5], balloon: [2.36, 11], golden: [2.65, 15.6], rain: [2.547, 15], nightrun: [2.44, 22], snow: [2.90, 16.6]},
  mars: {landing: [.17, 9], crew: [1.6, 18], dust: [2.55, 13], glass: [3.9, 20.5], rain: [5.64, 14], launch: [4.535, 20], green: [6.8, 10], lake: [7.6, 10]},
  reef: {young: [.12, 11], growth: [2.10, 11], dive: [2.36, 10], jelly: [2.76, 22], bleach: [2.54, 12.5], night: [2.212, 22], recovery: [2.72, 15], trench: [2.30, 13]},
  undergrowth: {sprouts: [.10, 10], ants: [2.22, 13.5], beetles: [2.36, 15], mushrooms: [2.64, 13.5], glow: [2.42, 22.6], rain: [2.547, 14], winter: [2.90, 12.5], unrolling: [2.10, 10]},
  maya: {builders: [.45, 10], idol: [1.50, 20], sealing: [2.10, 18], professor: [5.52, 21], jungle: [3.85, 10.5], rain: [3.62, 14], expedition: [4.52, 16], altar: [6.08, 21], boulder: [6.50, 15], after: [7.80, 12], owner: [7.46, 12]},
  city: {farm: [.5, 10], market: [1.6, 11], town: [2.6, 19.6], motor: [4.6, 20], factories: [3.6, 17], glass: [5.6, 10], rain: [6.58, 22], forest: [7.8, 9]},
  cemetery: {digging: [.20, 10], flowers: [2.17, 8.7], storm: [2.40, 1.3], halloween: [2.668, 20.6], midnight: [2.715, 24], crows: [2.49, 7.7], ripening: [2.58, 14.3], snow: [2.88, 11.9], night: [2.02, 21.9]},
  dinosaurs: {nest: [.45, 10], giants: [1.55, 12], hunter: [2.48, 11], volcano: [3.55, 19.5], summer: [4.6, 14], impact: [5.262, 4.5], winter: [6.35, 12], dig: [7.40, 12], museum: [7.80, 20]},
  christmas: {building: [.22, 11], thaw: [2.04, 13.6], cows: [2.32, 9.8], eve: [2.816, 21.5], larches: [2.66, 10.2], market: [2.785, 19.2], storm: [2.76, 17.4], skiing: [2.96, 7.8]},
  pirates: {landing: [.34, 12.5], digging: [1.78, 21], hideout: [2.80, 20.5], navy: [3.55, 13], storm: [4.16, 2.5], jungle: [5.62, 11.5], divers: [6.62, 10], beach: [7.84, 13]},
  west: {creek: [.48, 12], rush: [1.46, 14], town: [2.80, 20.5], railway: [3.62, 14], duel: [4.565, 12], robbery: [5.66, 13], rain: [6.46, 7.5], film: [7.20, 21.5]},
  arctic: {building: [.20, 11], breakup: [2.14, 10], midnight: [2.30, .5], aurora: [2.72, 22], ship: [2.46, 14], freezing: [2.64, 12], night: [2.768, 20], sleds: [2.97, 11]},
  egypt: {river: [.30, 12], pyramid: [1.50, 13], burial: [2.36, 11], show: [7.16, 22], robbers: [3.12, 3.5], flood: [4.56, 12], rain: [5.82, 17], diggers: [6.70, 12]},
  islands: {rising: [.16, 11], blossom: [2.14, 9], summer: [2.25, 14.5], lanterns: [2.355, 22], dragon: [2.48, 8], storm: [2.675, 21], snow: [2.86, 10.4], red: [2.62, 16]},
  station: {building: [.45, 12], walk: [2.12, 12], rocks: [2.48, 10], party: [2.86, 23], aurora: [2.72, 23], quiet: [2.95, 6.8]},
  venice: {rising: [.22, 11], summer: [2.25, 14.5], regatta: [2.54, 11.4], lamps: [2.36, 22], high: [2.70, 17], fog: [2.775, 7.5], carnival: [2.95, 16.9], rain: [2.65, 17]},
  park: {building: [.26, 11], opening: [2.14, 9], summer: [2.25, 14.5], neon: [2.36, 22], autumn: [2.58, 15], rain: [2.63, 17], closed: [2.76, 10], snow: [2.88, 11.5]}}[scene];
async function views(run, cdp) {
  report(true, 'host shader compiles on ' + await run(`() => { const g = dioramarch.gl, e = g.getExtension('WEBGL_debug_renderer_info'); return g.getParameter(e ? e.UNMASKED_RENDERER_WEBGL : g.RENDERER); }`));
  const err = await run(`() => { const g = dioramarch.gl, s = g.createShader(g.FRAGMENT_SHADER);
    g.shaderSource(s, '#version 300 es\\nprecision highp float; precision highp int; uniform vec3 iResolution; uniform float iTime; uniform vec4 iMouse; out vec4 c;\\n' + dioramarch.source('${scene}') + '\\nvoid main(){ mainImage(c, gl_FragCoord.xy); }');
    g.compileShader(s); return g.getShaderParameter(s, g.COMPILE_STATUS) ? '' : g.getShaderInfoLog(s); }`);
  report(!err, 'Shadertoy entry point compiles ' + err);
  if (out) mkdirSync(out, {recursive: true});
  for (const [name, [age, hour]] of Object.entries(CHAPTERS)) {
    // In the March-steps view red is clamp(3x - 1), so it saturates at two thirds of the budget.
    const over = await run(pixels({mode: 1, t: 40, age, day: hour/24}, .5, 'let a = 0; for (let i = 0; i < N; i++) if (p[i*4] > 250) a++; return 100*a/N;'));
    report(over < 1, `${name}: ${over.toFixed(2)}% of pixels use over two thirds of the step budget`);
    if (!out) continue;
    const png = await run(`() => { const d = dioramarch; d.S.mode = 0; d.follow(1e6); d.still(8); const u = document.getElementById('view').toDataURL('image/png'); d.ui(); return u.split(',')[1]; }`);
    writeFileSync(join(out, name + '.png'), Buffer.from(png, 'base64'));
  }
  if (!out) return;
  for (const [name, width, height] of [['page', 1100, 860], ['phone', 390, 800]]) {
    await cdp('Emulation.setDeviceMetricsOverride', {width, height, deviceScaleFactor: 1, mobile: false});
    await run('() => { const d = dioramarch; Object.assign(d.S, {age: 2.6, day: .655}); d.follow(1e6); d.ui(); d.still(8); }');
    const s = await cdp('Page.captureScreenshot'); writeFileSync(join(out, name + '.png'), Buffer.from(s.result.data, 'base64'));
  }
}

// Render pairs a third of a day (or 40 seconds) apart and count pixels that jump.
const popping = clock => async run => {
  const shot = set => pixels({mode: 0, t: 40, ...set}, .4, 'return 0;').replace('return 0;', 'const was = window.was; window.was = p; if (!was) return 0; let a = 0; for (let i = 0; i < N*4; i += 4) if (Math.abs(p[i]-was[i]) + Math.abs(p[i+1]-was[i+1]) + Math.abs(p[i+2]-was[i+2]) > 120) a++; return 100*a/N;');
  let worst = [0, ''];
  const pair = async (name, a, b) => { await run(shot(a)); const d = await run(shot(b)); if (d > worst[0]) worst = [d, name]; };
  // Inside a room the camera travels and people pass close by, so honest motion changes many pixels, and
  // in the dark even a real pop changes each one only a little. So take the mean change instead, halve the
  // step six times, and follow the half that changes more: motion shrinks away, a pop stays (5 or more).
  if (clock === 'season' && scene === 'maya') {
    const at = age => run(pixels({mode: 0, t: 40, day: .45, age}, .4, 'const was = window.was; window.was = p; if (!was) return 0; let s = 0; for (let i = 0; i < N*4; i++) s += Math.abs(p[i] - was[i]); return s/N/3;'));
    const change = async (a, b) => { await at(a); return at(b); };
    let moving = 0;
    for (let i = 0; i < 240; i++) {
      let a = Math.max(i/30 - .0005, 0), b = i/30 + .0005, d = await change(a, b);
      if (d > 1.5) { moving++; for (let k = 0; k < 6; k++) { const m = (a + b)/2, l = await change(a, m), h = await change(m, b); [a, b, d] = l > h ? [a, m, l] : [m, b, h]; } }
      if (d > worst[0]) worst = [d, 'age ' + (i/30).toFixed(2)];
    }
    return report(worst[0] < 2, `popping by season: ${moving} of 240 steps looked at closely, at worst a mean change of ${worst[0].toFixed(2)} remains, at ${worst[1]}`);
  }
  if (clock === 'season') for (let i = 0; i < (AGES ? 120 : 50); i++) { const age = AGES ? i/15 : i < 25 ? i/25 : 2 + (i - 25)/25; await pair('age ' + age.toFixed(2), {age: Math.max(age - .0005, 0), day: .45}, {age: age + .0005, day: .45}); }
  else for (let i = 0; i < 48; i++) await pair('hour ' + i/2, {age: 2.4, day: (i/48 + .9998) % 1}, {age: 2.4, day: i/48 + .0002});
  report(worst[0] < .5, `popping by ${clock}: at worst ${worst[0].toFixed(3)}% of pixels jump, at ${worst[1]}`);
};

const TOLD = AGES ? JSON.parse(readFileSync(new URL(`../src/narration/${scene}.json`, import.meta.url), 'utf8')) : {};
async function ui(run) {
  const bad = await run(`async () => {
    const d = dioramarch, $ = id => document.getElementById(id), S = d.S, bad = [], ok = (c, m) => c || bad.push(m), rest = ms => new Promise(r => setTimeout(r, ms));
    const slide = (id, v) => { $(id).value = v; $(id).dispatchEvent(new Event('input', {bubbles: true})); }, choose = (kind, v) => document.querySelector('[data-' + kind + '="' + v + '"]').click();
    const story = ${JSON.stringify(AGES ?? null)}, pressed = id => $(id).getAttribute('aria-pressed') === 'true', near = (a, b) => Math.abs(a - b) < 1e-6;
    ok(document.activeElement === document.body, 'nothing is focused on load');
    slide('timeline', story ? story[1] : 1.55); d.ui(); ok(Math.abs(S.age - (story ? story[1] : 1.55)) < .002, 'timeline slider ' + S.age);
    if (story) ok($('tale').textContent.includes(story[2]), 'caption ' + $('tale').textContent);
    let a = {...S}; $('seekBack').click(); ok(near(S.age, a.age - 1), 'back one year ' + S.age); $('seekForward').click(); ok(near(S.age, a.age), 'forward one year ' + S.age);
    for (let i = 0; i < 9; i++) $('seekBack').click(); d.ui(); ok(S.age === 0 && +$('timeline').value === 0, 'back stops at the start ' + S.age);
    slide('timeline', 2.6); slide('timeline', $('timeline').min); ok(S.age === 0, 'the left end of the slider is the start ' + S.age); slide('timeline', $('timeline').max); ok(S.age > ${AGES ? 7.99 : 2.99}, 'the right end is the end ' + S.age);
    { const bar = $('timelineSegments').getBoundingClientRect(), total = +$('timeline').max; let sum = 0, off = 0, thin = 9;
      for (const e of $('timelineSegments').children) { off = Math.max(off, Math.abs(e.getBoundingClientRect().left - bar.left - sum/total*bar.width)); sum += +e.style.flexGrow; if (!e.classList.contains('segment-none')) thin = Math.min(thin, +e.style.flexGrow); }
      ok(off < 1 && Math.abs(sum - total) < .01, 'the chapter pieces sit at their time, off by ' + off.toFixed(1) + ' px'); ok(thin >= .01, 'no sliver of a chapter ' + thin); }
    choose('view-mode', 2); ok(S.mode === 2, 'view menu'); choose('view-mode', 0); choose('quality-mode', '0.4'); ok(S.quality === '0.4', 'quality menu');
    choose('look-mode', 'woodblock'); d.ui(); ok(S.look === 'woodblock' && $('lookValue').textContent === 'Woodblock', 'look menu');
    choose('speed', 2); d.ui(); ok(S.speed === 2 && $('speedToggle').textContent === '2x', 'speed menu');
    const other = '${scene}' === 'village' ? 'harbour' : 'village', kept = () => JSON.stringify([S.look, S.quality, S.speed, S.mode, S.fx]), was = kept();
    for (const k of [other, '${scene}']) { $('go-' + k).click(); await rest(100); for (let i = 0; i < 300 && !d.isReady(); i++) await rest(100); ok(d.isReady() && pressed('go-' + k) && $('sceneToggle').textContent === $('go-' + k).textContent, 'switch to ' + k); }
    ok(kept() === was, 'settings survive a scene switch'); ok(near(S.age, story ? 0 : ${scene === 'christmas' ? 1.795 : 1.6}) && near(S.day, story ? .2175 : ${scene === 'christmas' ? .832 : .655}), 'a story opens at its start, a yearly scene in its second autumn ' + S.age + ' ' + S.day);
    { const put = t => { S.timeline = S.age = t; }, press = () => $('sound').click(), playing = S.play, t0 = S.timeline; S.play = false;
      put(.4); press(); ok(S.timeline === (story ? 0 : .4), 'the first sound starts a story again, and only a story ' + S.timeline);
      if (story){ S.play = true; let now = ''; for (let i = 0; i < 50 && !now; i++) { await rest(100); now = d.ears().voice.speaking(); } S.play = false; ok(now === '${scene}-0-0', 'the first line is heard ' + now); }
      press(); put(.4); press(); ok(S.timeline === .4, 'the second time it goes on ' + S.timeline); press(); S.play = playing; put(t0); }
    if (story) slide('timeline', 0);
    choose('look-mode', 'natural'); choose('speed', 1); S.play = false; d.hold(false); $('play').click();
    a = {...S}; await rest(1500); ok(S.play && S.t > a.t && S.age > a.age && S.day !== a.day, 'play');
    $('play').click(); await rest(200); a = {...S}; await rest(400); ok(!S.play && S.t === a.t && S.age === a.age, 'pause');
    d.ui(); ok($('when').textContent.startsWith(story ? story[0] : 'Year 2, '), 'readout ' + $('when').textContent); ok($('follow').hidden === !story, 'the follow button belongs to stories');
    if (story){
      if (!S.follow) $('follow').click(); slide('timeline', 5.1); S.dist = 14; $('play').click(); await rest(1500);
      ok(S.dist < 13, 'camera follows the story ' + S.dist);
      slide('timeline', 7.995); await rest(1500); ok(!S.play && S.age < 8 && S.age > 7.99, 'the story stops at its end ' + S.age);
      $('play').click(); await rest(300); ok(S.play && S.age < 1, 'play starts it again ' + S.age); $('play').click();
    }
    d.touch(); await rest(100); let n = -1; for (let i = 0; i < 100 && n < 48; i++) { await rest(200); n = d.seen(); } await rest(300); ok(n === 48 && d.seen() === 48, 'a paused picture settles and stops ' + n);
    $('fxOpen').click(); ok(!$('fx').hidden, 'effects panel'); slide('fx-bloom', 80); ok(S.fx.bloom === .8, 'bloom slider');
    $('fx-on').click(); d.ui(); ok(!S.fx.on && $('fx-bloom').disabled, 'effects off'); $('fxReset').click(); ok(S.fx.on && S.fx.bloom === .5, 'effects reset'); $('fxOpen').click();
    a = {...S}; $('photoOpen').click(); ok(d.photo() && !$('photo').hidden, 'photo mode opens'); slide('photoTilt', 10); ok(d.photo()?.roll > .1, 'photo tilt');
    $('photoExit').click(); ok(!d.photo() && $('photo').hidden && S.yaw === a.yaw && S.dist === a.dist, 'photo mode closes and gives the view back');
    // Sound: nothing before the button, live beds after it, nothing again after a second press.
    ok(!d.ears(), 'silent on load'); S.play = true; $('sound').click(); await rest(900); const e = d.ears();
    ok(e && Object.values(e.beds).some(b => b.gain.value > .001) && pressed('sound'), 'sound on ' + e?.ac.state + ' ' + JSON.stringify(Object.values(e?.beds || {}).map(b => b.gain.value))); S.play = false; $('sound').click(); await rest(100);
    ok(!d.ears() && !pressed('sound'), 'sound off');
    // The narrator: every caption has its recording, and the one on screen is read. After editing a caption, run tools/narrate.mjs.
    if (story) { const told = ${JSON.stringify(TOLD)}; for (const [key, text] of d.captions()) ok(told[key] === text, 'no recording of the caption ' + key);
      slide('timeline', 5.1); S.play = true; $('sound').click(); let now = ''; for (let i = 0; i < 50 && !now; i++) { await rest(100); now = d.ears().voice.speaking(); } ok(now.startsWith('${scene}-5-'), 'the narrator speaks ' + now);
      S.play = false; await rest(400); ok(!d.ears().voice.speaking(), 'the narrator pauses'); $('sound').click(); }
    // A change of scene silences everything at once, until the next one is on screen.
    S.play = true; $('sound').click(); await rest(1500); const loud = () => d.ears().playing() + Object.values(d.ears().beds).filter(b => b.gain.value > .0001).length; ok(loud() > 0, 'sound before a scene switch');
    $('go-' + other).click(); await rest(150); const stood = S.t; await rest(200); ok(d.isReady() || S.t === stood, 'the last scene stands still while the next one loads');
    ok(d.isReady() || !loud() && !d.ears().voice.speaking(), 'a scene switch silences the last scene ' + loud()); S.play = false; $('sound').click();
    $('go-${scene}').click(); for (let i = 0; i < 300 && !d.isReady(); i++) await rest(100);
    // Eight places in the year or story, four seconds each, rendered instead of played: heard, and never clipped.
    for (let i = 0; i < 8; i++) { S.timeline = story ? i + .5 : 2 + (i + .5)/8; S.age = S.timeline; S.day = (.4 + i*.3) % 1;
      const b = (await d.listen(4)).getChannelData(0); let peak = 0, sum = 0; for (const x of b) { peak = Math.max(peak, Math.abs(x)); sum += x*x; } const rms = Math.sqrt(sum/b.length); ok(rms > .001 && peak < 1, 'sound at ' + S.age.toFixed(2) + ': rms ' + rms.toFixed(4) + ', peak ' + peak.toFixed(2)); }
    return bad.join(', '); }`);
  report(!bad, 'ui: timeline, menus, scene switch, year buttons, play and pause, effects, photo mode, sound ' + bad);
}

// Looks are one shared post pass, so one moment per scene is enough.
async function looks(run) {
  const [age, hour] = Object.values(CHAPTERS)[3];
  const shot = look => run(`() => { const d = dioramarch; Object.assign(d.S, {mode: 0, t: 40, age: ${age}, day: ${hour/24}, look: '${look}'}); d.follow(1e6); d.still(1);
    const g = d.gl, w = g.drawingBufferWidth, h = g.drawingBufferHeight, p = new Uint8Array(w*h*4); g.readPixels(0, 0, w, h, g.RGBA, g.UNSIGNED_BYTE, p);
    const was = window.plain ??= p; let sum = 0; for (let i = 0; i < p.length; i++) sum += Math.abs(p[i] - was[i]);
    return {diff: sum/p.length, err: g.getError(), png: ${!!out} ? document.getElementById('view').toDataURL('image/png').split(',')[1] : ''}; }`);
  const bad = [], names = await run('() => Object.keys(dioramarch.LOOKS)');
  await shot('natural');
  for (const k of names) {
    const full = await shot(k);
    if (full.err) bad.push(`${k}: GL error ${full.err}`);
    if (k !== 'natural' && full.diff < 2) bad.push(`${k} has no visible effect`);
    if (out) { mkdirSync(out, {recursive: true}); writeFileSync(join(out, `look-${k}.png`), Buffer.from(full.png, 'base64')); }
  }
  const back = await shot('natural'); if (back.diff > 0) bad.push('natural is not restored');
  report(!bad.length, `looks: ${names.join(', ')} ${bad.join('; ')}`);
}

// Pictures are compared by mean difference per channel, out of 255.
const FLAKES = .85;                       // .47 to .74 when flakes are averaged like the rest, .90 to .96 now
async function effects(run) {
  const [age, hour] = CHAPTERS.siege || Object.values(CHAPTERS)[3];      // dry: rain is not averaged
  const wet = CHAPTERS.night || CHAPTERS.gale || CHAPTERS.valley || CHAPTERS.rain || CHAPTERS.storm || CHAPTERS.winter, [wetAge, wetHour] = wet || [age, hour];
  const r = await run(`() => { const d = dioramarch, g = d.gl, S = d.S, plain = {on: true, aa: false, bloom: 0, dof: 0, sharp: 0, vignette: 0, sky: false};
    Object.assign(S, {mode: 0, t: 40, age: ${age}, day: ${hour/24}, look: 'natural'}); d.follow(1e6);
    const grab = () => { const w = g.drawingBufferWidth, h = g.drawingBufferHeight, p = new Uint8Array(w*h*4); g.readPixels(0, 0, w, h, g.RGBA, g.UNSIGNED_BYTE, p); return p; };
    const diff = (a, b) => { let s = 0; for (let i = 0; i < a.length; i++) s += Math.abs(a[i] - b[i]); return s/a.length*4/3; };
    const shot = (fx, n = 1) => { S.fx = {...plain, ...fx}; d.still(n); return grab(); };
    const out = {}, base = shot({}), yaw = S.yaw;
    const settled = shot({aa: true}, 48);
    out.one = diff(shot({aa: true}, 1), settled); out.eight = diff(shot({aa: true}, 8), settled); out.off = diff(base, settled);
    for (const k of ['bloom', 'dof', 'sharp', 'vignette']) out[k] = diff(shot({[k]: 1}), base);
    // Orbit to the same place frame by frame, at about 10 degrees a second. Low scale also exercises upscaling.
    for (const [k, sc] of [['orbit', 1], ['orbitLow', .6]]) {
      S.fx = {...plain, aa: true}; S.yaw = yaw - .06; d.still(1); for (let i = 1; i <= 20; i++) { S.yaw = yaw - .06 + .003*i; d.draw(sc, false, false); } out[k] = diff(grab(), settled);
    }
    S.yaw = yaw;
    S.fx = {...plain}; d.draw(.6); out.low = diff(grab(), settled);
    // Fireworks, rainbow, shooting stars: wherever the page says there is one, it must be in the picture, and nothing else may be.
    out.sky = [0, 1, 2].map(k => { let top = 0, at = null;
      for (let i = 0; i < 400 && top < .9; i++) for (const hour of [23, 11]) { S.age = ${AGES ? 'i/50' : '2 + i/400'}; S.day = hour/24; const e = d.events(), v = e[k]*(1 - .5*Math.max(0, ...e.filter((_, j) => j !== k))); if (v > top + .05) { top = v; at = [S.age, S.day]; } }
      if (!at) return -1;
      [S.age, S.day] = at; let most = 0; for (let j = 0; j < 12; j++) { S.t = 40 + j*1.37; const off = shot({}); most = Math.max(most, diff(shot({sky: true}), off)); } return most; });
    S.t = 40; Object.assign(S, {age: 2.30, day: .5}); out.noon = d.events().every(v => v < .001) ? diff(shot({sky: true}), shot({})) : 0;
    // Falling snow or rain must stay as visible in motion as in a still. Fine contrast measures it.
    const fine = p => { let s = 0; for (let i = 4; i < p.length; i += 4) s += Math.max(0, Math.abs(p[i] - p[i-4]) - 6); return s; };
    Object.assign(S, {age: ${wetAge}, day: ${wetHour/24}}); d.follow(1e6); S.fx = {...plain, aa: true}; d.still(16); const rest = fine(grab());
    S.t -= .32; d.still(1); for (let i = 0; i < 20; i++) { S.t += .016; d.draw(1, false, false); } out.flakes = fine(grab())/rest;
    out.err = g.getError(); return out; }`);
  const [fire, bow, star] = r.sky; delete r.sky; Object.assign(r, {fireworks: fire, rainbow: bow, stars: star});
  const say = Object.entries(r).map(([k, v]) => `${k} ${v.toFixed(2)}`).join(', '), bad = [];
  if (r.err) bad.push('GL error');
  if (!wet && scene !== 'station') bad.push('no chapter with rain or snow to test');      // there is no weather in space
  if (wet && !(r.flakes > FLAKES)) bad.push('falling snow or rain fades while it moves');
  if (!(r.eight < r.off*.6)) bad.push('eight frames should be far closer to the settled picture than none');
  // Without motion tracking these are about 1.8 and 2.5 times as large as without anti-aliasing.
  if (!(r.orbit < r.off*.9)) bad.push('orbiting loses the anti-aliasing');
  if (!(r.orbitLow < r.low*1.2)) bad.push('orbiting at low scale smears');
  for (const k of ['bloom', 'dof', 'sharp', 'vignette']) if (!(r[k] > .05)) bad.push(k + ' has no effect');
  const stories = !!AGES, calm = ['reef', 'undergrowth', 'maya', 'cemetery', 'dinosaurs', 'arctic', 'station'].includes(scene), dry = calm || ['village', 'christmas'].includes(scene), noStars = calm || ['oasis', 'mars'].includes(scene);
  if (stories || calm ? fire !== -1 : !(fire > .05)) bad.push('fireworks');
  if (dry || scene === 'volcano' && bow === -1 ? bow !== -1 : !(bow > .05)) bad.push('rainbow');
  if (noStars ? star !== -1 : !(star > .001)) bad.push('shooting stars');
  if (r.noon) bad.push('the sky pass changes an empty sky');
  report(!bad.length, `effects: ${say} ${bad.join('; ')}`);
}
const noFloat = `() => { const get = WebGL2RenderingContext.prototype.getExtension; WebGL2RenderingContext.prototype.getExtension = function(name) { return name === 'EXT_color_buffer_float' ? null : get.call(this, name); }; }`;
async function fallback(run) {
  const r = await run(`() => { const d = dioramarch, g = d.gl; d.still(1); if (d.hits()) throw Error('the page still uses float targets'); const w = g.drawingBufferWidth, h = g.drawingBufferHeight, p = new Uint8Array(w*h*4); g.readPixels(0, 0, w, h, g.RGBA, g.UNSIGNED_BYTE, p);
    const seen = new Set(); for (let i = 0; i < p.length; i += 4) seen.add(p[i] << 16 | p[i+1] << 8 | p[i+2]); return [g.getError(), seen.size]; }`);
  report(!r[0] && r[1] > 1000, `fallback without float targets draws (${r[1]} colours, GL error ${r[0]})`);
}

// Compiling a scene takes up to 2 GB of memory. Nine at once can fill a small machine, and Linux
// then kills whatever it likes, so start only as many browsers as fit in what is free now.
const jobs = [
  () => browser('safety', safety(false)),
  () => browser('control', safety(true)),
  () => browser('popping by season', popping('season')),
  () => browser('popping by hour', popping('hour')),
  () => browser('ui', ui),
  () => browser('looks', looks),
  () => browser('effects', effects),
  () => browser('fallback', fallback, noFloat),
  () => browser('views', views),
];
const lanes = Math.max(1, Math.min(jobs.length, Math.floor(freemem()/3e9)));
if (lanes < jobs.length) console.log(`${lanes} browser${lanes > 1 ? 's' : ''} at a time: ${(freemem()/1e9).toFixed(1)} GB of memory is free`);
await Promise.all(Array.from({length: lanes}, async () => { while (jobs.length) await jobs.shift()(); }));
await server.close(); rmSync(cache, {recursive: true, force: true, maxRetries: 5});
process.exit(failed ? 1 : 0);
