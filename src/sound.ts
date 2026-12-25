// Everything heard is synthesised here. Each scene has a score: a function of the same clock that drives its shader.
// A score may use four things. bed: a quiet continuous layer. calls: a voice now and then, by chance. beat: a voice in step with
// something that repeats on screen. at: a voice at one moment of the story. Numbers copied from a shader's setClock say so.

export interface Moment { scene: string; t: number; age: number; day: number; unit: number; night: number; wet: number }   // unit: seconds per year or age
type Voice = (at: number, loud: number) => void;
type Bed = 'wind' | 'leaves' | 'rain' | 'sea' | 'stream' | 'fire' | 'rumble' | 'drone' | 'traffic';

const TAU = Math.PI*2, rnd = (a = 1, b = 0) => b + (a - b)*Math.random(), pick = <T,>(list: T[]) => list[Math.floor(Math.random()*list.length)];
const ramp = (a: number, b: number, x: number) => { const k = Math.min(1, Math.max(0, (x - a)/(b - a))); return k*k*(3 - 2*k); };
const span = (x: number, a: number, b: number, c: number, d: number) => ramp(a, b, x)*(1 - ramp(c, d, x));
const pulse = (s: number, a: number, b: number, c: number, d: number) => { const x = s - a - Math.floor(s - a); return ramp(0, b - a, x)*(1 - ramp(c - a, d - a, x)); };
const hash = (p: number) => { p = (p*.1031) % 1; p *= p + 33.33; p *= p + p; return p % 1; };      // h11 of the shaders

// Colour, filter, Hz, Q, volume at level 1. No bed is white noise.
const BEDS: Record<Bed, ['pink' | 'brown', BiquadFilterType, number, number, number]> = {
  wind: ['pink', 'bandpass', 260, 1.6, .17], leaves: ['pink', 'bandpass', 2400, .7, .05], rain: ['pink', 'bandpass', 1100, .4, .055], sea: ['brown', 'lowpass', 260, .3, .09],
  stream: ['pink', 'bandpass', 620, .8, .055], fire: ['brown', 'bandpass', 210, .6, .16], rumble: ['brown', 'lowpass', 75, .9, .12], drone: ['brown', 'lowpass', 160, .5, .022], traffic: ['brown', 'bandpass', 120, .7, .22],
};
const ECHO: Record<string, number> = {maya: .75, reef: .55, temple: .3, saga: .25, undergrowth: .08};

export function openSound(ac: BaseAudioContext){
  const under = ac.createGain();                                                                 // turned down while the narrator speaks
  const out = ac.createGain(), limit = ac.createDynamicsCompressor(), wetGain = ac.createGain(), rate = ac.sampleRate;
  out.gain.value = 1.9; limit.threshold.value = -14; limit.ratio.value = 12; limit.attack.value = .002; out.connect(limit).connect(under).connect(ac.destination); wetGain.connect(limit); wetGain.gain.value = 0;
  const buffer = (seconds: number, fill: (i: number, n: number) => number) => { const n = Math.floor(rate*seconds), b = ac.createBuffer(1, n, rate), d = b.getChannelData(0); for (let i = 0; i < n; i++) d[i] = fill(i, n); return b; };
  const level = (b: AudioBuffer) => { const d = b.getChannelData(0); let s = 0; for (const x of d) s += x*x; const k = .25/Math.sqrt(s/d.length); for (let i = 0; i < d.length; i++) d[i] *= k; return b; };
  let a0 = 0, a1 = 0, a2 = 0, low = 0;
  const noise = {
    white: level(buffer(2, () => rnd(1, -1))),
    pink: level(buffer(7, () => { const w = rnd(1, -1); a0 = .99765*a0 + w*.0990460; a1 = .96300*a1 + w*.2965164; a2 = .57000*a2 + w*1.0526913; return a0 + a1 + a2 + w*.1848; })),
    brown: level(buffer(9, () => low = low*.996 + rnd(1, -1)*.06)),
  };
  let soft = 0; const room = buffer(2.2, (i, n) => { soft += (rnd(1, -1) - soft)*.25; return soft*(1 - i/n)**3; });
  const newEcho = () => { const e = ac.createConvolver(); e.buffer = room; out.connect(e).connect(wetGain); return e; };
  let echo = newEcho();
  const playing = new Set<AudioScheduledSourceNode>(), track = (n: AudioScheduledSourceNode) => { playing.add(n); n.onended = () => playing.delete(n); };      // voices started or about to start

  // ---- Beds ----
  const beds = {} as Record<Bed, GainNode>, filters = {} as Record<Bed, BiquadFilterNode>;
  for (const [k, [colour, type, hz, q]] of Object.entries(BEDS) as [Bed, (typeof BEDS)[Bed]][]){
    const n = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
    n.buffer = noise[colour]; n.loop = true; f.type = type; f.frequency.value = hz; f.Q.value = q; g.gain.value = 0; n.connect(f).connect(g).connect(out); n.start(0, rnd(5)); beds[k] = g; filters[k] = f;
  }
  for (const hz of [55, 82.6, 110.4]){ const o = ac.createOscillator(), a = ac.createGain(); o.type = 'triangle'; o.frequency.value = hz; a.gain.value = 8/hz; o.connect(a).connect(beds.drone); o.start(); }

  // ---- Voices ----
  const place = (g: AudioNode, side: number) => { const p = ac.createStereoPanner(); p.pan.value = side; g.connect(p).connect(out); };
  const shape = (at: number, len: number, loud: number, attack: number, side: number) => { const g = ac.createGain(), t = ac.currentTime + Math.max(0, at);
    g.gain.setValueAtTime(.0001, t); g.gain.exponentialRampToValueAtTime(Math.max(loud, .0002), t + Math.max(.002, len*attack)); g.gain.exponentialRampToValueAtTime(.0001, t + len); place(g, side); return {g, t}; };
  const tone = (type: OscillatorType, from: number, to: number, at: number, len: number, loud: number, attack = .2, side = 0, through?: [BiquadFilterType, number, number]) => {
    const {g, t} = shape(at, len, loud, attack, side), o = ac.createOscillator(); o.type = type; o.frequency.setValueAtTime(from, t); o.frequency.exponentialRampToValueAtTime(to, t + len);
    if (through){ const f = ac.createBiquadFilter(); f.type = through[0]; f.frequency.value = through[1]; f.Q.value = through[2]; o.connect(f).connect(g); } else o.connect(g);
    o.start(t); o.stop(t + len + .02); track(o); };
  const puff = (colour: keyof typeof noise, type: BiquadFilterType, from: number, to: number, q: number, at: number, len: number, loud: number, attack = .02, side = 0) => {
    const {g, t} = shape(at, len, loud, attack, side), n = ac.createBufferSource(), f = ac.createBiquadFilter(); n.buffer = noise[colour]; n.loop = true; f.type = type; f.Q.value = q;
    f.frequency.setValueAtTime(from, t); f.frequency.exponentialRampToValueAtTime(to, t + len); n.connect(f).connect(g); n.start(t, rnd(1.5)); n.stop(t + len + .02); track(n); };
  const bell = (hz: number, parts: number[], len: number): Voice => (at, v) => parts.forEach((p, i) => tone('sine', hz*p, hz*p*.999, at, len/(1 + i*.55), v*.12/(1 + i*.7), .004));
  const side = () => rnd(.8, -.8);

  const V = {
    // Animals
    bird: (at, v) => { const p = side(), hz = rnd(4200, 2300), n = 2 + Math.floor(rnd(4)), up = Math.random() < .5; for (let i = 0; i < n; i++) tone('sine', hz*rnd(1.15, .95), hz*(up ? rnd(1.4, 1.15) : rnd(.85, .7)), at + i*rnd(.16, .11), rnd(.11, .06), .085*v, .25, p); },
    jungle: (at, v) => { const p = side(), hz = rnd(1500, 700); if (Math.random() < .5) for (let i = 0; i < 3; i++) tone('triangle', hz, hz*1.6, at + i*.24, .2, .0765*v, .4, p); else for (let i = 0; i < 7; i++) tone('sine', hz*2, hz*1.7, at + i*.075, .05, .068*v, .2, p); },
    gull: (at, v) => { const p = side(), n = 2 + Math.floor(rnd(4)); for (let i = 0; i < n; i++) tone('sawtooth', rnd(1450, 1250), rnd(900, 760), at + i*.30, .26, .0935*v, .2, p, ['bandpass', 1700, 2.5]); },
    sheep: (at, v) => { const p = side(), hz = rnd(470, 380); for (let i = 0; i < 8; i++) tone('sawtooth', hz*(i % 2 ? .94 : 1.04), hz*(i % 2 ? .92 : 1), at + i*.062, .07, .075*v*Math.sin((i + 1)/9*Math.PI), .3, p, ['bandpass', 1250, 3]); },
    raven: (at, v) => { const p = side(); for (let i = 0; i < 2; i++) tone('sawtooth', 520, 330, at + i*.36, .24, .13*v, .15, p, ['bandpass', 1150, 3]); },
    owl: (at, v) => { const p = side(); [0, .55, .75, .95].forEach((d, i) => tone('sine', 390, 360, at + d, i ? .16 : .38, .119*v, .3, p)); },
    duck: (at, v) => { const p = side(), n = 2 + Math.floor(rnd(3)); for (let i = 0; i < n; i++) tone('sawtooth', 330, 220, at + i*.21, .13, .187*v, .1, p, ['bandpass', 1050, 4]); },
    frog: (at, v) => { const p = side(); for (let i = 0; i < 5; i++) tone('sawtooth', 210, 260, at + i*.045, .04, .119*v, .3, p, ['bandpass', 750, 3]); },
    cricket: (at, v) => { const p = side(), hz = rnd(4500, 3900); for (let k = 0; k < 3; k++) for (let i = 0; i < 4; i++) tone('sine', hz, hz*.99, at + k*.36 + i*.042, .032, .018*v, .3, p); },
    cicada: (at, v) => { const p = side(); for (let i = 0; i < 22; i++) tone('triangle', 3500, 3300, at + i*.055, .05, .014*v*Math.sin((i + 1)/23*Math.PI), .4, p); },
    bee: (at, v) => { const p = side(); tone('sawtooth', rnd(210, 170), rnd(230, 160), at, rnd(1.5, .7), .0595*v, .5, p, ['lowpass', 900, 1]); },
    flutter: (at, v) => { const p = side(); for (let i = 0; i < 9; i++) puff('pink', 'bandpass', 480, 300, 1, at + i*.05, .04, .17*v, .3, p); },
    whale: (at, v) => { const hz = rnd(170, 110), p = side(); tone('sine', hz, hz*1.8, at, 1.7, .10*v, .5, p); tone('sine', hz*1.8, hz*.8, at + 1.5, 2.1, .10*v, .3, p); },
    shrimp: (at, v) => puff('white', 'bandpass', rnd(4200, 2200), 2000, 3, at, .012, .12*v, .1, side()),
    bear: (at, v) => tone('sawtooth', 95, 62, at, .8, .255*v, .3, side(), ['lowpass', 380, 2]),
    snake: (at, v) => puff('white', 'bandpass', 3800, 3000, 2.5, at, .8, .0765*v, .3, side()),
    bat: (at, v) => { const p = side(); for (let i = 0; i < 4; i++) tone('sine', 6200, 4200, at + i*.07, .03, .0425*v, .2, p); },
    ants: (at, v) => { const p = side(); for (let i = 0; i < 6; i++) tone('sine', rnd(2300, 1500), 900, at + i*rnd(.06, .03), .010, .051*v, .1, p); },
    snap: (at, v) => { tone('sine', 260, 1100, at, .06, .16*v, .1); puff('pink', 'bandpass', 1700, 900, 1, at + .05, .05, .15*v); },
    clack: (at, v) => { const p = side(); for (const d of [0, .08]) { tone('triangle', 640, 420, at + d, .05, .16*v, .03, p); puff('pink', 'bandpass', 1500, 1000, 2, at + d, .03, .14*v, .05, p); } },
    // Water
    drop: (at, v) => { const hz = rnd(2100, 700); tone('sine', hz, hz*1.35, at, rnd(.035, .015), rnd(.030, .008)*v, .1, side()); },
    drip: (at, v) => { const hz = rnd(1100, 600), p = side(); tone('sine', hz*.7, hz*1.7, at, .09, .13*v, .08, p); },
    bubble: (at, v) => { const hz = rnd(620, 230); tone('sine', hz, hz*1.6, at, rnd(.11, .04), rnd(.045, .015)*v, .3, side()); },
    breath: (at, v) => { for (let i = 0; i < 16; i++){ const hz = rnd(420, 160); tone('sine', hz, hz*1.9, at + i*.075 + rnd(.05), rnd(.14, .07), .07*v*(1 - i/20), .3, .3); } },
    lap: (at, v) => { const p = side(); puff('pink', 'lowpass', 300, 900, .5, at, .9, .16*v, .45, p); for (let i = 0; i < 3; i++) V.bubble(at + rnd(.8, .3), v*.8); },
    wave: (at, v) => { puff('brown', 'lowpass', 120, 520, .6, at - .9, 1.9, .55*v, .75); puff('pink', 'bandpass', 900, 420, .4, at + .1, 2.3, .22*v, .14); puff('pink', 'bandpass', 1500, 2300, .6, at + 1.1, 2.2, .045*v, .4); },
    splash: (at, v) => { puff('pink', 'bandpass', 1500, 500, .6, at, .55, .32*v, .04); for (let i = 0; i < 7; i++) V.bubble(at + rnd(.6, .05), v*1.5); },
    oar: (at, v) => { tone('triangle', 190, 150, at, .16, .05*v, .3, .2, ['bandpass', 700, 5]); puff('pink', 'bandpass', 500, 900, .8, at + .25, .55, .14*v, .4); },
    ice: (at, v) => { const p = side(); tone('sine', rnd(2600, 1500), rnd(260, 130), at, rnd(.5, .25), .09*v, .01, p); tone('sine', 95, 60, at, .5, .14*v, .02, p); },
    hiss: (at, v) => puff('pink', 'highpass', 1300, 2400, .3, at, 1.6, .11*v, .15, side()),
    // Weather and ground
    thunder: (at, v) => { puff('white', 'bandpass', 1800, 300, .5, at, .25, .096*v, .02); puff('brown', 'lowpass', 220, 55, .6, at + .05, 2.8, .66*v, .06); puff('brown', 'lowpass', 130, 60, .6, at + .9, 2.2, .3*v, .3); },
    boom: (at, v) => { tone('sine', 110, 34, at, .7, .33*v, .01); puff('brown', 'lowpass', 420, 60, .6, at, 1.1, .54*v, .01); },
    thud: (at, v) => { tone('sine', 95, 42, at, .28, .375*v, .02); puff('brown', 'lowpass', 500, 120, .6, at, .22, .375*v, .02); },
    rocks: (at, v) => { for (let i = 0; i < 9; i++){ const d = at + i*.09 + rnd(.08), hz = rnd(420, 130); tone('triangle', hz, hz*.6, d, .08, .16*v*(1 - i/12), .03, side()); puff('pink', 'bandpass', hz*3, hz*2, 1, d, .06, .18*v*(1 - i/12), .03, side()); } },
    grind: (at, v) => { for (let i = 0; i < 5; i++) puff('brown', 'bandpass', rnd(260, 150), rnd(200, 120), 2.5, at + i*.09, .16, .7*v, .4); },
    crackle: (at, v) => { const p = side(); puff('white', 'bandpass', rnd(3200, 900), 700, 2, at, rnd(.03, .008), rnd(.30, .05)*v, .05, p); },
    // People and their things
    talk: (at, v) => { const p = side(), hz = rnd(220, 105), n = 2 + Math.floor(rnd(5)); for (let i = 0; i < n; i++){ const f = hz*rnd(1.15, .9); tone('sawtooth', f, f*rnd(1.08, .85), at + i*rnd(.19, .15), rnd(.17, .09), .102*v, .3, p, ['bandpass', pick([420, 560, 720, 900]), 4]); } },
    laugh: (at, v) => { const p = side(), hz = rnd(430, 320); for (let i = 0; i < 4; i++) tone('sawtooth', hz*(1 - i*.05), hz*(.85 - i*.05), at + i*.14, .10, .102*v, .2, p, ['bandpass', 1050, 4]); },
    shout: (at, v) => { const p = side(), hz = rnd(260, 150); tone('sawtooth', hz, hz*.75, at, rnd(.45, .22), .221*v, .15, p, ['bandpass', rnd(950, 650), 3]); },
    chant: (at, v) => { const hz = pick([98, 110, 131]); for (const k of [1, 1.004, 1.5]) tone('sawtooth', hz*k, hz*k, at, 2.6, .045*v, .35, 0, ['bandpass', 430, 3]); },
    step: (at, v) => puff('brown', 'bandpass', 320, 170, 1, at, .09, .5*v, .08, rnd(.3, -.3)),
    hammer: (at, v) => { const p = side(), hz = rnd(900, 620), n = 2 + Math.floor(rnd(3)); for (let i = 0; i < n; i++){ tone('triangle', hz, hz*.6, at + i*.34, .06, .221*v, .02, p); puff('pink', 'bandpass', 1400, 700, 1, at + i*.34, .05, .34*v, .02, p); } },
    chisel: (at, v) => { const p = side(); for (let i = 0; i < 4; i++) tone('triangle', 2350, 2200, at + i*.27, .07, .119*v, .01, p); },
    hooves: (at, v) => { const p = side(); for (let i = 0; i < 8; i++) tone('triangle', i % 2 ? 520 : 640, 300, at + i*.17, .04, .153*v*Math.sin((i + 1)/9*Math.PI), .05, p*(1 - i/4)); },
    creak: (at, v) => { const hz = rnd(170, 100), p = side(); for (let i = 0; i < 12; i++) tone('sawtooth', hz*(1 + i*.03), hz*(1 + i*.03), at + i*.05, .03, .085*v, .2, p, ['bandpass', 800, 6]); },
    chime: (at, v) => { const p = side(); for (let i = 0; i < 3; i++){ const hz = pick([1175, 1319, 1568, 1760, 2093]); tone('sine', hz, hz, at + i*rnd(.45, .15), 1.3, .0595*v, .008, p); } },
    clash: (at, v) => { const hz = rnd(2700, 1500), p = side(); for (const k of [1, 1.47, 2.09]) tone('triangle', hz*k, hz*k*.99, at, rnd(.32, .12), .0765*v, .005, p); puff('white', 'bandpass', 2600, 1800, 1, at, .03, .17*v, .05, p); },
    arrow: (at, v) => { const p = side(); puff('pink', 'bandpass', 2300, 700, 4, at, .32, .374*v, .4, p); tone('triangle', 240, 150, at + .33, .06, .17*v, .03, p); },
    dart: (at, v) => { const p = side(); puff('pink', 'bandpass', 3000, 1400, 4, at, .13, .30*v, .2, p); tone('triangle', 900, 500, at + .13, .04, .14*v, .02, p); },
    warhorn: (at, v) => { for (const k of [1, 1.5]) tone('sawtooth', 138*k, 147*k, at, 1.9, .11*v/k, .2, 0, ['lowpass', 620, 1]); },
    foghorn: (at, v) => { for (const k of [1, 1.01, 2]) tone('sawtooth', 88*k, 84*k, at, 2.6, .12*v/k, .12, 0, ['lowpass', 300, 1]); },
    drum: (at, v) => tone('sine', 150, 72, at, .24, .34*v, .02),
    pluck: (at, v) => { const hz = pick([294, 330, 392, 440, 494, 587]); tone('triangle', hz, hz*.998, at, .7, .10*v, .01, -.2); tone('sine', hz*2, hz*2, at, .3, .03*v, .01, -.2); },
    jingle: (at, v) => { for (let i = 0; i < 6; i++) for (const hz of [2650, 3520]) tone('sine', hz*rnd(1.02, .98), hz, at + i*.2, .13, .0306*v, .02, .3); },
    camel: (at, v) => { for (const k of [1, 2.4]) tone('sine', 620*k, 615*k, at, .45, .0935*v/k, .01, side()); },
    church: bell(330, [.5, 1, 1.19, 1.5, 2, 2.74], 3.6), gong: bell(131, [1, 1.62, 2.41, 3.3], 6), buoy: bell(620, [1, 1.48, 2.3], 1.7), gate: bell(1050, [1, 1.5], .4),
    // Machines
    burner: (at, v) => puff('brown', 'bandpass', 380, 620, .6, at, 1.3, .55*v, .15, side()),
    chuff: (at, v) => { puff('pink', 'bandpass', 620, 330, .9, at, .16, .42*v, .08); tone('sine', 85, 60, at, .10, .16*v, .05); },
    whistle: (at, v) => { for (const [d, len] of [[0, .35], [.5, .9]]) for (const hz of [587, 740, 880]) tone('triangle', hz*.97, hz, at + d, len, .045*v, .12); },
    rail: (at, v) => { for (const d of [0, .11]) tone('triangle', 330, 170, at + d, .045, .11*v, .03); },
    piston: (at, v) => { V.thud(at, v*.5); puff('pink', 'bandpass', 1100, 700, .8, at + .28, .24, .10*v, .2); },
    siren: (at, v) => tone('triangle', 420, 640, at, 2.2, .09*v, .3, .3),
    car: (at, v) => { const p = side(), hz = rnd(95, 65); tone('sawtooth', hz*1.12, hz*.86, at, 2.4, .13*v, .5, p, ['lowpass', 420, 1]); puff('brown', 'bandpass', 420, 260, .6, at, 2.4, .20*v, .5, p); },
    horn: (at, v) => { const p = side(); for (let i = 0; i < 2; i++) for (const hz of [349, 440]) tone('sawtooth', hz, hz, at + i*.26, .17, .035*v, .1, p, ['lowpass', 1500, 1]); },
    flyer: (at, v) => { const p = side(), hz = rnd(420, 240); tone('sine', hz*1.4, hz*.7, at, 1.8, .08*v, .5, p); tone('triangle', hz*.71, hz*.35, at, 1.8, .06*v, .5, p); },
    metro: (at, v) => { puff('brown', 'lowpass', 90, 130, .8, at, 4, .75*v, .5); for (let i = 0; i < 9; i++) V.rail(at + .7 + i*.33, v*.25); },
    rover: (at, v) => tone('triangle', rnd(240, 190), rnd(300, 200), at, rnd(1.4, .6), .0935*v, .3, side(), ['bandpass', 520, 2]),
    beep: (at, v) => { for (let i = 0; i < 3; i++) tone('sine', pick([880, 1175, 1320]), 1100, at + i*.13, .08, .0595*v, .05, .4); },
    off: (at, v) => tone('sawtooth', 240, 28, at, 2.6, .16*v, .02, 0, ['lowpass', 700, 2]),
    gust: (at, v) => puff('pink', 'bandpass', 240, 620, 1.8, at, 2.6, .32*v, .5, side()),
  } satisfies Record<string, Voice>;

  let heard = NaN, lastRun = 0;
  // Called about ten times a second. Beats are looked for a little ahead and started at their exact time.
  function tick(m: Moment, on: boolean, speed: number, show = 0){
    const now = ac.currentTime, dt = Math.min(.3, Math.max(0, now - lastRun)); lastRun = now;
    const levels: Partial<Record<Bed, number>> = {}, end = m.t + .16*speed;
    if (!(Math.abs(heard - m.t) < .7*Math.max(1, speed))) heard = m.t;                               // a jump on the timeline is not played through
    const from = heard, gust = .5 + .28*Math.sin(now*.61) + .22*Math.sin(now*.37 + 2);
    const beat = (phase: (t: number) => number, voice: Voice, loud = 1) => { if (!on || loud <= .02) return; let was = Math.floor(phase(from)); const n = Math.ceil((end - from)/.01);
      for (let i = 1; i <= n; i++){ const t = from + (end - from)*i/n, k = Math.floor(phase(t)); if (k > was) voice((t - m.t)/speed, loud); was = k; } };
    const clock = {
      ...m, s: m.age - Math.floor(m.age), h: m.day*24, light: 1 - m.night, V, beat,
      bed: (k: Bed, v: number) => { levels[k] = Math.max(levels[k] || 0, v); },
      calls: (voice: Voice, perSecond: number, loud = 1) => { if (on && loud > .02) for (let p = perSecond*dt; p > 0; p--) if (Math.random() < p) voice(rnd(.1), loud*rnd(1, .55)); },
      at: (age: number, voice: Voice, loud = 1) => beat(t => t >= age*m.unit ? 1 : 0, voice, loud),
      hours: (list: number[], voice: Voice, loud = 1) => { for (const h of list) beat(t => m.day + (t - m.t)/48 - h/24, voice, loud); },      // DAY_S
    };
    SCORES[m.scene]?.(clock);
    if (m.wet){ clock.bed('rain', m.wet); clock.calls(V.drop, 34*m.wet, 1); }
    if (levels.fire) clock.calls(V.crackle, 13*levels.fire, .5 + .5*levels.fire);
    if (levels.stream) clock.calls(V.bubble, 13*levels.stream, 1);
    if (show > .3) beat(t => t/2.9*5 - 1.5, (at, v) => { V.boom(at, v*rnd(.45, .2)); for (let i = 0; i < 6; i++) V.crackle(at + rnd(.8, .25), v*.25); });       // the shells of sky.glsl
    heard = Math.max(from, end); if (!on) heard = m.t;
    for (const k in beds){ const b = k as Bed, windy = b === 'wind' || b === 'leaves', v = on ? levels[b] || 0 : 0;
      beds[b].gain.setTargetAtTime(v*BEDS[b][4]*(windy ? .3 + .9*gust*gust : 1), now, windy ? .5 : .25); if (windy) filters[b].frequency.setTargetAtTime(BEDS[b][2]*(.65 + .7*gust)*(b === 'wind' ? 1 + .5*Math.min(1, v) : 1), now, .6); }
    wetGain.gain.setTargetAtTime(ECHO[m.scene] ?? .12, now, .2);
  }
  // Silence at once, echo included. For a change of scene.
  function cut(){
    for (const n of playing) n.stop(); playing.clear(); heard = NaN;
    for (const g of Object.values(beds)){ g.gain.cancelScheduledValues(ac.currentTime); g.gain.setValueAtTime(0, ac.currentTime); }
    out.disconnect(echo); echo.disconnect(); echo = newEcho();
  }
  return {ac, beds, tick, cut, playing: () => playing.size, duck: (quiet: boolean) => { under.gain.setTargetAtTime(quiet ? .38 : 1, ac.currentTime, quiet ? .15 : .5); }};
}

type Clock = Moment & { s: number; h: number; light: number; V: Record<string, Voice>; bed(k: Bed, v: number): void; calls(v: Voice, perSecond: number, loud?: number): void;
  beat(phase: (t: number) => number, v: Voice, loud?: number): void; at(age: number, v: Voice, loud?: number): void; hours(list: number[], v: Voice, loud?: number): void };

const hold = (h: number, a: number, b: number) => span(h, a, a + .8, b - .8, b), evening = (h: number) => { const x = (h + 12) % 24; return span(x, 6.6, 7.6, 11.4, 12.4); };
// What a temperate day sounds like. The green half of the year has more of it.
function country(c: Clock, birds = 1, crickets = 1){
  const dry = 1 - Math.min(1, c.wet*1.5), warm = 1 - pulse(c.s, .70, .76, .95, 1.01), dawn = 1 + 1.5*span(c.h, 4.5, 5.5, 8, 10);
  c.calls(c.V.bird, .55*birds*c.light*dry*warm*dawn); c.calls(c.V.cricket, .9*crickets*c.night*dry*pulse(c.s, .12, .24, .55, .66)); c.calls(c.V.owl, .05*birds*c.night*dry);
}

const SCORES: Record<string, (c: Clock) => void> = {
  village(c){
    const storm = pulse(c.s, .790, .815, .835, .860) + pulse(c.s, .875, .895, .905, .930), day = hold(c.h, 7, 21), market = pulse(c.s, .755, .785, .930, .965)*ramp(.68, .72, c.age), fest = pulse(c.s, .300, .345, .450, .490)*ramp(1, 1.1, c.age);
    c.bed('wind', .16 + .75*storm); c.bed('leaves', .5*pulse(c.s, .10, .25, .60, .74)); country(c);
    c.calls(c.V.hammer, .55*(1 - ramp(.75, .95, c.age))*day); c.calls(c.V.talk, (.22 + 1.1*market + .5*fest)*day*ramp(.2, .5, c.age), .8); c.calls(c.V.laugh, .16*Math.max(market, fest)*day);
    c.calls(c.V.jingle, .13*market*day); c.calls(c.V.burner, .28*fest); c.calls(c.V.step, .8*day*ramp(.2, .5, c.age), .35);
  },
  harbour(c){
    const storm = pulse(c.s, .555, .580, .610, .640) + pulse(c.s, .665, .685, .705, .730), ice = pulse(c.s, .77, .88, .93, 1.02), fog = pulse(c.s, .44, .47, .550, .575)*c.night*ramp(.45, .5, c.age), open = 1 - ice;
    c.bed('sea', .35*open + .8*storm); c.bed('wind', .14 + .8*storm); c.calls(c.V.lap, .55*open, .7 + .5*storm); c.beat(t => t/4.6, c.V.wave, .9*storm);
    c.calls(c.V.gull, .24*c.light*open*(1 - .8*storm)); c.beat(t => t*1.4/TAU, c.V.creak, .35*open + .4*storm); c.beat(t => t/5.3 + .15*Math.sin(t), c.V.buoy, .35*open + .35*storm);
    c.calls(c.V.hammer, .55*(1 - ramp(.40, .55, c.age))*c.light); c.calls(c.V.ice, .32*ice); c.beat(t => (t*.42 - .9)/TAU, c.V.splash, .8*open*(1 - ramp(.05, .35, ice)));       // the whale leaps
    c.beat(t => t/11, c.V.foghorn, .8*fog); c.calls(c.V.creak, .4*fog);
  },
  lake(c){
    const ice = pulse(c.s, .77, .85, .93, 1.01), open = (1 - ice)*ramp(.05, .26, c.age), boats = pulse(c.s, .10, .14, .64, .69)*ramp(.50, .54, c.age), icy = pulse(c.s, .855, .880, .915, .940), P = Math.min(1, Math.max(0, Math.min((c.h - 4)/3.5, (21 - c.h)/3.5)))*Math.max(boats, icy);
    const row = icy > 0 ? 0 : ramp(.42, .50, P)*(1 - ramp(.93, 1, P)), fishing = ramp(.96, 1, P), camp = pulse(c.s, .270, .295, .500, .525)*ramp(1.2, 1.25, c.age);
    c.bed('wind', .13 + .12*ice); c.bed('sea', .12*open); c.bed('leaves', .4*pulse(c.s, .10, .25, .62, .74)); country(c, 1, 1); if (c.age < .26) c.bed('stream', .8);
    c.calls(c.V.lap, .28*open, .5); c.calls(c.V.duck, .16*pulse(c.s, .05, .09, .66, .73)*c.light*open); c.calls(c.V.frog, .5*pulse(c.s, .08, .16, .46, .54)*c.night*open);
    c.beat(t => t/2.2, c.V.oar, row); c.beat(t => t/15 - .64, c.V.splash, .7*fishing); c.beat(t => t/15 - .94, c.V.splash, .5*fishing); c.beat(t => (t*.30 + .75)/TAU, c.V.splash, .7*open);      // the catch, its release, the fish that leaps
    c.calls(c.V.ice, .22*ice); c.bed('fire', .7*camp*evening(c.h)); c.calls(c.V.bear, .07*pulse(c.s, .07, .11, .67, .72)*ramp(1.02, 1.06, c.age)*c.light);
  },
  beach(c){
    const storm = pulse(c.s, .56, .60, .66, .70), season = pulse(c.s, .10, .15, .50, .55)*ramp(.46, .54, c.age), day = season*ramp(8, 9, c.h)*(1 - ramp(17.8, 18.8, c.h)), fest = pulse(c.s, .82, .86, .93, .96)*evening(c.h), fire = Math.max(season*evening(c.h), fest);
    c.beat(t => (1.5*t - Math.PI/2)/TAU, c.V.wave, .55 + .5*storm + .15*pulse(c.s, .28, .34, .42, .48));      // WAVE_W
    c.bed('sea', .22 + .5*storm); c.bed('wind', .10 + .85*storm); c.bed('leaves', .35 + .8*storm); c.calls(c.V.gull, .14*c.light*(1 - storm)); c.calls(c.V.cricket, .5*c.night*(1 - storm));
    c.calls(c.V.talk, .5*day + .9*fire, .7); c.calls(c.V.laugh, .22*day + .15*fire); c.bed('fire', .7*fire); c.calls(c.V.pluck, 2.2*fire, .8); c.beat(t => (t*.42 - .35)/Math.PI, c.V.splash, .6);      // the dolphins
  },
  volcano(c){
    const A = c.age, under = 1 - ramp(1.02, 1.14, A), plume = Math.max(span(A, 1.05, 1.2, 1.7, 1.95), .4*span(A, 2.05, 2.2, 2.7, 3.2), .22*span(A, 5.6, 5.9, 6.2, 6.4), span(A, 6.24, 6.38, 6.70, 6.92)), flow = Math.max(.9*span(A, 1.36, 1.46, 1.72, 1.92), span(A, 2.12, 2.24, 2.72, 2.98), span(A, 6.32, 6.40, 6.74, 6.98));
    const heat = Math.max(.55*span(A, .05, .3, .95, 1.1), span(A, 1.02, 1.15, 1.75, 2), .85*span(A, 2.02, 2.2, 2.75, 3.3), .3*span(A, 5.55, 5.95, 6.2, 6.35), span(A, 6.22, 6.36, 6.72, 6.95));
    const tree = ramp(3.55, 4.4, A) - ramp(6.02, 6.10, A) + .85*ramp(7.15, 7.8, A), folk = span(A, 4.62, 4.72, 6.26, 6.34), dry = 1 - Math.min(1, c.wet), sea = 1 - under;      // the birds leave first
    c.bed('rumble', .75*heat + .25*plume); c.bed('drone', .8*under); c.calls(c.V.bubble, 9*under*heat + 1.5*under, 1.3); c.calls(c.V.thud, .5*under*heat, .6);
    c.bed('sea', .25*sea); c.beat(t => t/5.2, c.V.wave, .35*sea); c.bed('wind', .16*sea); c.calls(c.V.boom, 1.1*(plume > .3 ? plume : 0), .8); c.calls(c.V.rocks, .5*plume); c.calls(c.V.hiss, .7*flow); c.bed('fire', .6*flow);
    if (plume > .55) c.beat(t => hash(Math.floor(t*2.3) + 3) >= .8 ? 1 : 0, c.V.thunder, .5*plume);      // lightning()
    c.calls(c.V.jungle, .55*tree*c.light*dry); c.calls(c.V.bird, .35*tree*c.light*dry); c.calls(c.V.cricket, .8*tree*c.night*dry); c.bed('leaves', .5*Math.max(0, tree)); c.calls(c.V.gull, .12*ramp(3.05, 3.2, A)*(1 - span(A, 6, 6.05, 7, 7.2))*c.light);
    c.calls(c.V.talk, .45*folk, .7); c.beat(t => t/.62, c.V.drum, .5*folk*c.night); c.calls(c.V.chisel, .5*span(A, 4.8, 4.9, 5.35, 5.5)*c.light); c.bed('fire', .5*ramp(7.42, 7.52, A)*c.night); c.calls(c.V.shout, 1.1*span(A, 6.24, 6.27, 6.38, 6.46));
  },
  temple(c){
    const rainy = 1 - Math.min(1, c.wet), snow = pulse(c.s, .77, .84, .94, 1.02), walk = ramp(6.5, 7.5, c.h)*(1 - ramp(20.5, 21.5, c.h))*ramp(.46, .52, c.age);
    c.bed('stream', .85 - .35*snow); c.bed('wind', .10 + .10*snow); c.bed('leaves', .3*pulse(c.s, .1, .2, .6, .7) + .6*pulse(c.s, .60, .67, .75, .78)); country(c, 1, 1.1);
    c.calls(c.V.cicada, .30*pulse(c.s, .20, .28, .46, .54)*c.light*rainy); c.hours([6, 12, 18], c.V.gong, .8*ramp(.6, .8, c.age)); c.calls(c.V.chime, .16*ramp(.6, .8, c.age));
    c.calls(c.V.hammer, .6*(1 - ramp(.55, .8, c.age))*c.light); c.calls(c.V.step, .8*walk, .4); c.calls(c.V.frog, .3*pulse(c.s, .1, .2, .45, .52)*c.night);
    c.calls(c.V.chant, .22*pulse(c.s, .435, .445, .468, .478)*ramp(.55, .9, c.night), .7);      // floating lanterns
  },
  oasis(c){
    const storm = pulse(c.s, .160, .185, .225, .250), camp = pulse(c.s, .24, .30, .97, 1.1)*ramp(.24, .36, c.age)*(1 - storm), trek = (1 - storm)*(1 - pulse(c.s, .26, .32, .52, .57))*ramp(.14, .22, c.age);
    c.bed('wind', .20 + 1.3*storm); c.bed('leaves', .25 + storm); c.calls(c.V.gust, .7*storm); c.calls(c.V.lap, .16*(1 - storm), .35);
    c.calls(c.V.camel, 1.1*trek, .8); c.calls(c.V.step, 1.6*trek, .3); c.calls(c.V.talk, .28*camp*(evening(c.h) + .3*c.light), .7); c.bed('fire', .6*camp*evening(c.h)); c.calls(c.V.pluck, 1.1*camp*evening(c.h), .6);
    c.calls(c.V.cricket, .6*c.night*(1 - storm)); c.calls(c.V.bird, .16*c.light*(1 - storm)*(1 - c.wet)); c.calls(c.V.bee, .5*pulse(c.s, .625, .655, .715, .760)*c.light);
  },
  railway(c){
    // lap() of railway.glsl: seven seconds in the station, then 37 to go round. TUN_A to TUN_B is 16.3 to 23.9 s.
    const way = (t: number) => { const x = t % 44 - 7; return Math.floor(t/44) + (x < 0 ? 0 : x < 5 ? x*x/320 : x < 32 ? (x - 2.5)/32 : 1 - (37 - x)**2/320); }, x = c.t % 44, runs = ramp(.46, .50, c.age), inside = x > 16.3 && x < 23.9, once = (k: number) => (t: number) => (t - k)/44;
    c.bed('wind', .13); c.bed('leaves', .3*pulse(c.s, .1, .25, .62, .74)); country(c, .8, .8); c.calls(c.V.hammer, .8*(1 - ramp(.40, .48, c.age))*c.light);
    const work = x < 12 ? 1 : x > 39 ? .4 : .7; c.beat(t => way(t)*84, c.V.chuff, runs*work*(inside ? .35 : 1)); c.beat(t => way(t)*26, c.V.rail, runs*(inside ? .4 : .8)); if (inside) c.bed('rumble', .22*runs);
    c.beat(once(5.6), c.V.whistle, runs); c.beat(once(15.4), c.V.whistle, .7*runs); if (x < 7 || x > 43) c.calls(c.V.hiss, .7, .5*runs); if (x > 41 || x > 4 && x < 18) c.beat(t => t/.55, c.V.gate, .35*runs);      // gGate
    c.beat(once(43.2), c.V.creak, runs); c.calls(c.V.talk, x < 6 ? .8*runs*c.light : 0, .6); c.calls(c.V.burner, .16*c.light*pulse(c.s, .16, .19, .60, .63)*(1 - c.wet)*ramp(.55, .65, c.age), .6); c.hours([8, 12, 18], c.V.church, .7*runs);
  },
  cemetery(c){
    const V = c.V, eve = pulse(c.s, .600, .630, .755, .790)*c.night, storm = pulse(c.s, .365, .385, .420, .440), up = c.t/29 + .30 - Math.floor(c.t/29 + .30), hush = 1 - .8*storm;      // up: crowAt() of cemetery.glsl
    c.bed('wind', .22 + .20*c.night + .9*storm); c.bed('drone', .25*c.night + .55*eve); c.bed('leaves', .30*pulse(c.s, .1, .25, .70, .80)); c.calls(V.gust, .10 + .5*storm, .6);
    c.calls(V.raven, (up > .52 && up < .96 ? 1.1 : .16)*hush); if (up > .52 && up < .60) c.calls(V.flutter, 3, .8);
    c.calls(V.owl, .16*c.night*hush); c.calls(V.bat, .30*c.night*hush, .7); c.calls(V.cricket, .4*c.night*pulse(c.s, .1, .2, .5, .6)*hush); c.calls(V.bird, .25*c.light*pulse(c.s, .02, .10, .40, .52)*(1 - c.wet));
    c.calls(V.creak, .12 + .14*c.night, .6); c.beat(t => t*3/Math.PI, V.step, .35*ramp(.25, .6, c.night)); c.beat(t => t/11 - .010, V.thunder, storm*c.night);      // the keeper; gFlash
    c.hours([0, 6, 12, 18], V.church, .7); c.calls(V.chant, .10*eve, .5); c.calls(V.chime, .16*eve, .5); c.calls(V.laugh, .05*eve, .5); c.bed('fire', .10*eve);
    c.calls(V.hammer, .25*(1 - ramp(.30, .42, c.age))*Math.max(.4, c.light), .6);
  },
  christmas(c){
    const V = c.V, yule = pulse(c.s, .752, .778, .872, .892), snow = pulse(c.s, .705, .755, .985, 1.075), eve = pulse(c.s, .800, .806, .826, .834)*c.night, ice = pulse(c.s, .735, .775, .980, 1.040)*ramp(.6, .7, c.age), graze = pulse(c.s, .11, .17, .56, .62)*ramp(.1, .2, c.age), ski = ramp(.6, .9, snow)*ramp(.41, .44, c.age), folk = ramp(.3, .5, c.age);
    c.bed('wind', .14 + .20*snow); c.bed('leaves', .25*pulse(c.s, .1, .25, .60, .70)); country(c, .6*(1 - snow), .5*(1 - snow)); c.calls(V.hammer, .7*(1 - ramp(.30, .45, c.age))*Math.max(.4, c.light));
    c.calls(V.talk, (.15 + .8*yule)*folk*Math.max(c.light, evening(c.h)), .6); c.calls(V.laugh, .16*yule*evening(c.h) + .12*ice*c.light, .6); c.calls(V.step, .7*yule, .35); c.bed('fire', .25*yule*evening(c.h));
    c.calls(V.chime, .55*yule*evening(c.h) + .6*eve, .6); c.beat(t => t/.42, V.jingle, .55*eve); c.calls(V.hiss, .5*ice + .25*ski, .22); c.calls(V.gate, .9*graze*c.light, .35); c.calls(V.rail, .12*ramp(.36, .44, c.age), .4);      // the bells of the cows; the cable car
    c.hours([8, 12, 18, 21.5], V.church, .8*ramp(.3, .42, c.age));
  },
  pirates(c){
    const A = c.age, V = c.V, storm = span(A, 4.02, 4.09, 4.36, 4.48), war = span(A, 3.40, 3.43, 3.70, 3.73), crew = span(A, .54, .60, 4.44, 4.52)*(1 - .7*storm), party = span(A, 2.66, 2.72, 3.0, 3.06), afloat = 1 - ramp(4.27, 4.40, A), wild = ramp(4.9, 5.3, A)*(1 - ramp(6.9, 7.1, A)), now = ramp(6.96, 7.06, A);
    c.bed('sea', .35 + .7*storm); c.bed('wind', .12 + 1.0*storm); c.calls(V.lap, .5*(1 - storm), .7); c.beat(t => t/4.6, V.wave, .35 + .6*storm); c.bed('leaves', .20 + .30*wild); c.calls(V.gull, .22*c.light*(1 - storm)); c.calls(V.cricket, .4*c.night*(1 - storm)); c.calls(V.jungle, (.15 + .45*wild)*c.light*(1 - storm), .7);
    c.beat(t => t*1.1/TAU, V.creak, afloat*(.30 + .5*storm)); c.beat(t => t*.21, V.thunder, .7*storm); c.beat(t => t*.137 + .4, V.thunder, .9*storm); c.at(.31, V.splash, .8);      // gFlash; the anchor
    c.at(4.255, V.boom, 1.1); c.at(4.27, V.snap, 1.2); c.at(4.29, V.creak, 1.2); c.at(4.32, V.splash, 1);
    if (war) for (let i = 0; i < 12; i++){ c.beat(t => t*.23 + hash(i + 3), V.boom, .26*war); c.beat(t => t*.23 + hash(i + 3) - .20, V.splash, .22*war); }      // each gun of the two broadsides, and where its ball falls
    c.calls(V.shout, .5*war, .6); c.beat(t => t/1.9, V.oar, .5*(span(A, .40, .42, .51, .53) + span(A, 4.55, 4.58, 4.86, 4.92))); c.calls(V.grind, .9*(span(A, .52, .54, .58, .60) + span(A, 4.46, 4.48, 4.53, 4.55)), .4);
    c.calls(V.talk, .4*crew + .5*party + .35*now*Math.max(.5, c.light), .6); c.calls(V.laugh, .15*crew + .5*party + .15*now*Math.max(.5, c.light), .5); c.calls(V.pluck, .8*party, .25); c.beat(t => t/1.3, V.drum, .25*party); c.bed('fire', .5*Math.max(span(A, .56, .60, 1.10, 1.14), span(A, 1.62, 1.66, 1.97, 2), span(A, 2.60, 2.64, 3.02, 3.06)));
    c.calls(V.chisel, .5*span(A, 1.62, 1.64, 1.70, 1.72) + .4*span(A, 1.92, 1.93, 1.96, 1.97) + .4*span(A, 7.60, 7.62, 7.72, 7.74), .5); c.calls(V.hammer, .6*span(A, 2.12, 2.16, 2.40, 2.44)); c.at(7.80, V.chime, 1); c.calls(V.jingle, .5*Math.max(span(A, 1.56, 1.60, 1.78, 1.82), ramp(7.8, 7.84, A)), .7);
    c.calls(V.bubble, .6*span(A, 6.42, 6.50, 6.86, 6.92), .5); c.calls(V.car, .8*(span(A, 6.34, 6.36, 6.44, 6.46) + span(A, 6.90, 6.92, 7.0, 7.02)), .5);      // the motor boat
  },
  west(c){
    const A = c.age, V = c.V, rain = span(A, 6.32, 6.43, 6.52, 6.62), rust = ramp(5.92, 6.25, A)*(1 - ramp(6.94, 7.06, A)), camp = span(A, .90, 1.10, 1.84, 1.92), town = span(A, 2.30, 2.45, 5.88, 6.02), film = ramp(6.94, 7.06, A), hush = 1 - Math.max(span(A, 4.40, 4.50, 4.62, 4.70), span(A, 7.70, 7.74, 7.80, 7.82));
    const run = Math.max(span(A, 3.22, 3.26, 3.46, 3.56), span(A, 3.80, 3.84, 3.96, 4.04), span(A, 5.32, 5.36, 5.50, 5.58), span(A, 5.80, 5.84, 5.94, 6.02)), idle = Math.max(span(A, 3.50, 3.56, 3.80, 3.84), span(A, 5.52, 5.58, 5.80, 5.84)), ride = Math.max(span(A, 5.36, 5.40, 5.54, 5.60), span(A, 5.80, 5.84, 5.92, 5.98));
    c.bed('wind', .16 + .45*rust + .25*(1 - hush)); c.bed('stream', .30*(1 - .5*town)); c.calls(V.cricket, .7*c.night*(1 - rain)); c.calls(V.cicada, .30*c.light*hush*(1 - rain)*(1 - film)); c.calls(V.owl, .10*c.night); c.calls(V.raven, .16*c.light*(.4 + rust));
    c.calls(V.drip, .4*span(A, .16, .24, 1.84, 1.92), .4); c.calls(V.chisel, .6*Math.max(camp, .5*town)*Math.max(.4, c.light)*hush, .5); c.calls(V.hammer, .6*Math.max(span(A, 1.94, 2, 2.4, 2.5), span(A, 2.66, 2.70, 3.16, 3.22), .6*span(A, 6.94, 6.97, 7.03, 7.06)));
    c.calls(V.talk, (.4*camp + .5*town + .35*film)*hush, .6); c.calls(V.laugh, .3*town*hush*evening(c.h), .6); c.calls(V.pluck, .75*town*hush*evening(c.h), .22); c.calls(V.hooves, .06*span(A, 2.40, 2.50, 5.06, 5.16)*hush, .4); c.calls(V.rail, .30*ramp(1.35, 1.6, A)*Math.max(camp, town)*hush, .22);      // hitched horses stamp; the mine cart
    c.beat(t => t/.46, V.hooves, .7*ride);
    c.beat(t => t/.36, V.chuff, .75*run); c.calls(V.rail, .6*run, .3); c.calls(V.hiss, .5*idle, .6); c.at(3.27, V.whistle, 1); c.at(3.79, V.whistle, 1); c.at(5.36, V.whistle, .9); c.at(5.795, V.whistle, .9);
    c.at(4.545, V.church, .9); c.at(4.575, V.snap, 1.6); c.at(4.578, V.boom, .5); c.at(4.587, V.thud, .8); c.at(5.622, V.boom, 1.5); c.at(5.63, V.rocks, 1); c.calls(V.creak, .5*rust, .8); c.calls(V.shout, 1.2*Math.max(span(A, 5.58, 5.59, 5.61, 5.62), span(A, 5.66, 5.68, 5.76, 5.80)), .7);
    c.at(7.72, V.clack, 1); c.at(7.775, V.snap, 1.6); c.at(7.778, V.boom, .5); c.at(7.787, V.thud, .8); c.at(7.85, V.clack, 1); c.at(7.952, V.snap, 1.6); c.at(7.955, V.boom, .5); c.at(7.964, V.thud, .8);
  },
  arctic(c){
    const V = c.V, up = .55*Math.sin((c.h - 6)/12*Math.PI) + .75*Math.cos(TAU*(c.s - .307)), sun = ramp(-.2, .16, up), snow = Math.max(pulse(c.s, .575, .595, .620, .640), pulse(c.s, .742, .756, .780, .794), .8*pulse(c.s, .045, .055, .070, .080)), ice = pulse(c.s, .605, .690, 1.055, 1.115), haul = pulse(c.s, .20, .24, .52, .57)*ramp(.2, .3, c.age), sled = pulse(c.s, .895, .915, 1.040, 1.060)*ramp(.6, .62, c.age), ship = pulse(c.s, .375, .390, .538, .553)*ramp(.35, .36, c.age), work = ramp(6.6, 7.4, c.h)*(1 - ramp(20.6, 21.4, c.h));      // the sun's height as in the shader
    c.bed('wind', .20 + 1.0*snow); c.bed('sea', .30*(1 - ice)); c.calls(V.lap, .45*(1 - ice), .6); c.calls(V.ice, .20*ice + .8*pulse(c.s, .05, .09, .14, .20)); c.bed('drone', .28*(1 - sun)*(1 - snow));
    c.calls(V.gull, .24*(1 - ice)*sun*(1 - snow)); c.hours([12], V.hiss, .5*ramp(.45, .5, c.age));      // the weather balloon is let go
    c.calls(V.bear, .05*ramp(.55, .62, c.age)); c.calls(V.whale, .14*haul, .8); for (let i = 0; i < 3; i++) c.beat(t => (t*.95 + i*2.3 - .9)/TAU, i === 1 ? V.splash : V.hiss, .28*haul); c.calls(V.bear, .16*haul, .45); c.calls(V.duck, .10*haul, .3);      // each narwhal comes up to breathe; the walruses
    c.beat(t => t/.5, V.jingle, .30*sled); c.calls(V.hiss, .45*sled, .3);
    c.calls(V.hammer, .6*(1 - ramp(.35, .45, c.age))*work); c.calls(V.talk, .22*work*(1 - snow), .55); c.beat(t => t/9, V.beep, .15*ramp(.4, .5, c.age)); c.beat(t => t/14, V.foghorn, .7*ship); c.bed('rumble', .18*ship);
  },
  egypt(c){
    const A = c.age, V = c.V, flood = Math.max(span(A, .42, .58, .72, .90), span(A, 4.26, 4.44, 4.66, 4.88)), rain = span(A, 5.70, 5.80, 5.85, 5.95), build = span(A, 1.08, 1.13, 1.88, 1.94), sand = ramp(4.95, 5.4, A)*(1 - ramp(6.04, 6.3, A)), dig = span(A, 6.14, 6.22, 6.88, 6.94), sailing = ramp(.1, .4, A), now = ramp(7.0, 7.1, A), rob = span(A, 3.01, 3.03, 3.24, 3.26), cross = span(A, 2.02, 2.04, 2.16, 2.20);
    const folk = Math.max(span(A, .10, .16, .93, .99), build, span(A, 3.32, 3.40, 3.92, 3.98), span(A, 4.02, 4.10, 4.90, 4.98), span(A, 5.26, 5.34, 5.66, 5.72), dig, now), show = now*ramp(.4, .9, c.night);      // when there is anybody: s1 and s2 of egypt.glsl
    c.bed('wind', .14 + .60*sand); c.bed('stream', .22 + .35*flood); c.calls(V.lap, .30, .6); c.calls(V.cricket, .7*c.night*(1 - rain)); c.calls(V.frog, .35*c.night*(1 - sand)); c.calls(V.bird, .25*c.light*(1 - sand)*(1 - rain)); c.calls(V.duck, .10*c.light*(1 - sand)); c.bed('leaves', .15);
    c.calls(V.chisel, .8*build*Math.max(.4, c.light) + .5*span(A, 5.30, 5.36, 5.66, 5.72) + .5*dig*(1 - ramp(6.58, 6.64, A)), .3); c.beat(t => t/2.4, V.shout, .22*build); c.calls(V.grind, .5*build, .6); c.beat(t => t/1.8, V.drum, .45*span(A, 2.12, 2.18, 2.60, 2.70)); c.calls(V.chant, .5*span(A, 2.12, 2.18, 2.60, 2.70), .6);
    c.calls(V.hammer, .4*(span(A, 2.52, 2.60, 2.92, 2.98) + span(A, 3.02, 3.06, 3.36, 3.40)*(1 - rob))*Math.max(.4, c.light)); c.calls(V.step, .5*rob, .4); c.calls(V.gate, .5*rob, .7); c.calls(V.raven, .10*sand*c.light); c.calls(V.camel, .10*ramp(3.42, 3.55, A), .8); c.beat(t => t/2.1, V.oar, .6*cross); c.calls(V.creak, .12*sailing, .4); c.calls(V.grind, 1.1*span(A, 6.36, 6.38, 6.57, 6.60), .7);      // the funeral boat, the sails, the door of the tomb
    c.calls(V.talk, .38*folk*Math.max(c.light, evening(c.h)), .6); c.calls(V.laugh, .12*now); c.at(6.60, V.chime, 1.1); c.at(6.62, V.gong, .7); c.calls(V.burner, .5*span(A, 7.38, 7.42, 7.78, 7.83), .5); c.bed('drone', .6*show); c.calls(V.chant, .14*show, .4);      // balloons; the light show
  },
  islands(c){
    const V = c.V, storm = pulse(c.s, .632, .655, .690, .712), snow = pulse(c.s, .765, .830, .960, 1.040), fest = pulse(c.s, .315, .335, .385, .400)*c.night*ramp(.49, .5, c.age), drake = pulse(c.s, .420, .428, .555, .563)*ramp(.59, .6, c.age), town = ramp(.24, .46, c.age), dry = 1 - storm;
    const w = (c.t*.062 - Math.floor(c.t*.062))*1.32, up = drake*span(w, .08, .16, .98, 1.10), folk = town*ramp(6.4, 7.2, c.h)*(1 - ramp(21.2, 22, c.h))*dry;      // up: the dragon is above the clouds, flight() of islands.glsl
    c.bed('wind', .24 + .85*storm + .10*snow); c.bed('stream', .40*(1 - .6*snow)); c.bed('leaves', .22*(1 - snow)); country(c, .5*(1 - snow)*dry, .4*(1 - snow)*dry); c.calls(V.gull, .06*c.light*dry); c.bed('drone', .12*ramp(.3, .4, c.age)*dry);
    c.calls(V.creak, .3 + .4*storm, .6); c.beat(t => t*.23, V.thunder, .7*storm); c.beat(t => t*.151 + .4, V.thunder, .9*storm); c.calls(V.hammer, .6*span(c.age, .24, .28, .42, .46)*Math.max(.4, c.light)); c.calls(V.talk, .26*folk, .5); c.calls(V.sheep, .12*town*c.light*dry, .5); c.calls(V.chime, .12*c.night + .5*fest, .5); c.calls(V.laugh, .3*fest); c.calls(V.pluck, .7*fest, .25); c.hours([8, 12, 18], V.church, .6*town);
    c.beat(t => (t*3.4 - 1.57)/TAU, V.gust, .5*up); c.beat(t => (t*.9 - .5)/TAU, V.bear, 1.2*up); c.beat(t => (t*.9 - .85)/TAU, V.burner, 1.1*up); c.calls(V.burner, .08*town, .4);      // the wings, a roar, then the fire; the airships
  },
  station(c){
    const V = c.V, build = span(c.age, .06, .12, .78, .84), party = pulse(c.s, .825, .840, .885, .900)*c.night*ramp(.79, .8, c.age), walk = Math.max(build, c.age < 1 ? 0 : pulse(c.s, .05, .08, .33, .37), pulse(c.s, .40, .43, .53, .56)*(c.age < 1 ? 0 : 1)), rocks = pulse(c.s, .40, .43, .53, .56), weld = span(c.age, .24, .26, .78, .80), glow = pulse(c.s, .60, .66, .78, .84)*c.night;
    c.bed('drone', .55); c.bed('rumble', .10 + .10*rocks); c.beat(t => t/3.1, V.beep, .16); c.calls(V.hiss, .18 + .25*walk, .5); c.calls(V.breath, .35*walk, .6); c.calls(V.talk, .12 + .2*party, .8); c.calls(V.clack, .5*build, .6); c.calls(V.grind, .25*build, .5); c.calls(V.crackle, 2.5*weld, .5); for (const f of [0, .5]){ c.beat(t => t*.021 + f - .34, V.clack, .9*ramp(.13, .16, c.age)); c.beat(t => t*.021 + f - .355, V.hiss, .6*ramp(.13, .16, c.age)); c.beat(t => t*.021 + f - .63, V.hiss, .7*ramp(.13, .16, c.age)); }      // a shuttle docks, a shuttle leaves
   
    c.calls(V.chime, .10 + .22*glow, .3);  c.beat(t => t*2, V.drum, .40*party); c.calls(V.pluck, .8*party, .3); c.calls(V.laugh, .4*party); c.calls(V.siren, .05*rocks, 1);
  },
  venice(c){
    const V = c.V, rain = pulse(c.s, .600, .625, .672, .695), fog = pulse(c.s, .725, .755, .790, .822), race = pulse(c.s, .500, .512, .568, .580)*ramp(.59, .6, c.age), party = pulse(c.s, .895, .910, .985, .998)*ramp(.59, .6, c.age), town = ramp(.10, .42, c.age), dry = 1 - rain, high = pulse(c.s, .615, .660, .700, .745), folk = town*ramp(6.6, 7.4, c.h)*(1 - ramp(22.4, 23.4, c.h))*dry;
    c.bed('sea', .10); c.bed('wind', .08 + .25*rain); c.calls(V.lap, .55 + .8*high, .7); c.calls(V.siren, .5*town*pulse(c.s, .606, .612, .628, .636), .7); c.calls(V.flutter, .10*c.light*dry, .5);      // the high water and its warning; the pigeons
    c.calls(V.gull, .22*c.light*dry); c.calls(V.bird, .16*c.light*dry); c.beat(t => t*1.6/TAU, V.oar, .35*town*dry); c.calls(V.creak, .25*town, .5);
    c.hours([8, 12, 18], V.church, .9*town); c.calls(V.talk, (.30 + .25*race + .3*party)*folk, .5); c.calls(V.hammer, .5*span(c.age, .04, .08, .46, .52)*Math.max(.4, c.light)); c.calls(V.chisel, .4*span(c.age, .10, .13, .38, .42)*Math.max(.4, c.light));
    c.beat(t => t*4/TAU, V.oar, .8*race); c.beat(t => t/1.1, V.piston, .14*town*(1 - race)); c.beat(t => t/37, V.foghorn, .35*town*(1 - race));      // the rowers; the steamer
    c.calls(V.shout, .5*race, .3); c.calls(V.foghorn, .35*fog, 1.2); c.calls(V.laugh, .5*party + .10*evening(c.h)*town*dry, .5); c.calls(V.pluck, .7*party + .25*evening(c.h)*town*dry, .3); c.beat(t => t*1.6, V.drum, .3*party);
  },
  park(c){
    const V = c.V, rain = pulse(c.s, .590, .612, .650, .672), snow = pulse(c.s, .800, .860, .960, 1.035), open = pulse(c.s, .06, .12, .66, .72)*ramp(.42, .56, c.age), day = open*ramp(8.2, 9.2, c.h)*(1 - ramp(23, 23.8, c.h)), folk = day*(1 - rain), shut = 1 - open;
    // The first car of the coaster, as in park.glsl: the long drop is from 3.8 to 4.6, a small one at 2.3, the chain pulls from 5.6 to 6.28.
    const run = (t: number) => t*.30 + .22*Math.sin(t*.30 - .4), climb = (t: number) => { const a = run(t)/TAU, k = Math.floor(a); return k*9 + 8.99*Math.min(1, Math.max(0, ((a - k)*TAU - 5.6)/.68)); };
    c.bed('wind', .08 + .30*shut); c.bed('leaves', .15*(1 - snow)); c.calls(V.bird, .25*c.light*(1 - rain)*(1 - snow)); c.calls(V.owl, .10*c.night*shut); c.calls(V.creak, .15 + .5*shut, .5);
    c.calls(V.talk, .45*folk, .35); c.calls(V.laugh, .40*folk, .5); c.beat(t => t/2.6, V.pluck, .30*day); c.beat(t => t/2.6*3, V.chime, .16*day); for (const a of [3.95, 4.10, 4.30]) c.beat(t => (run(t) - a)/TAU, V.shout, .6*folk); c.beat(t => (run(t) - 2.25)/TAU, V.laugh, .5*folk); c.beat(t => (run(t) - 4.0)/TAU, V.gust, .5*open); c.beat(climb, V.clack, .30*open); c.calls(V.rail, .5*open, .4); c.calls(V.beep, .10*day, 1);
    c.calls(V.hammer, .6*span(c.age, .0, .04, .42, .46)*Math.max(.4, c.light)); c.calls(V.clack, .4*span(c.age, .02, .06, .44, .50)*c.light); c.calls(V.gate, .12*shut, .9);
  },
  dinosaurs(c){
    const A = c.age, V = c.V, green = 1 - ramp(5.25, 5.30, A), now = ramp(6.95, 7.08, A), herd = ramp(.55, .85, A)*(1 - ramp(5.29, 5.36, A)), rex = span(A, 1.92, 2.08, 5.29, 5.36), hunt = span(A, 2.2, 2.3, 2.7, 2.8), lava = span(A, 3.22, 3.34, 3.74, 3.98), dust = span(A, 5.252, 5.27, 5.62, 5.98), dig = span(A, 7.08, 7.22, 7.46, 7.52);
    c.bed('wind', .16 + .9*dust + .30*span(A, 5.6, 5.9, 6.6, 6.9)); c.bed('leaves', .35*green + .25*now); c.calls(V.jungle, .45*green*c.light, .7); c.calls(V.cricket, .6*c.night*Math.max(green, now)); c.calls(V.frog, .22*green, .6); c.calls(V.bird, .4*now*c.light);
    c.beat(t => t*2.1/Math.PI, V.thud, .32*herd); c.calls(V.whale, .13*herd, 1); c.calls(V.bear, .06*rex*(1 - hunt), 1.2); c.beat(t => (t*1.7 - 1.2)/TAU, V.bear, 1.3*hunt); c.calls(V.duck, .35*span(A, .34, .52, 1.55, 1.9), .4); c.calls(V.gull, .10*herd, .5); c.calls(V.snap, .6*span(A, .30, .34, .48, .52), .6);      // two steps of the giants in one turn of the legs
    c.bed('rumble', .25*span(A, 3.10, 3.24, 3.8, 4) + .7*lava + 1.1*dust); c.bed('fire', .7*lava + .8*span(A, 5.252, 5.26, 5.5, 5.8)); c.calls(V.boom, .7*lava, .8); c.calls(V.rocks, .4*lava + .5*dust); c.calls(V.thunder, .12*dust);
    c.at(5.205, V.gust, 1.2); c.at(5.25, V.boom, 1.6); c.at(5.252, V.thunder, 1.5); c.at(5.27, V.rocks, 1.4); c.bed('drone', .8*span(A, 5.27, 5.5, 6.4, 6.9)); c.calls(V.ants, .5*span(A, 6.10, 6.22, 6.9, 7), .7);
    c.calls(V.chisel, .7*dig*Math.max(.4, c.light), .6); c.calls(V.talk, .5*now*Math.max(.5, c.light), .7); c.calls(V.laugh, .08*now); c.calls(V.hammer, .5*span(A, 7.48, 7.52, 7.66, 7.72));
  },
  mars(c){
    const A = c.age, air = ramp(4.9, 7.2, A), storm = span(A, 2.36, 2.46, 2.66, 2.80), jet = 1 - ramp(.29, .32, A), fire = ramp(4.395, 4.42, A)*(1 - ramp(4.60, 4.68, A)), town = ramp(3.4, 3.9, A)*(1 - storm);
    c.bed('wind', .22 + 1.2*storm + .05*air); c.bed('drone', .7*(1 - air)); c.calls(c.V.gust, .6*storm); c.bed('rumble', Math.max(.8*jet, 1.2*fire)); c.bed('fire', .6*Math.max(jet, fire)); c.at(.305, c.V.thud, 1); c.at(.33, c.V.hiss, 1); c.at(4.40, c.V.boom, 1);
    c.calls(c.V.rover, .45*ramp(.42, .50, A)*(1 - ramp(6.6, 6.9, A))*(1 - storm)); c.calls(c.V.beep, .18*ramp(.33, .4, A)*(1 - ramp(4.9, 5.4, A))); c.calls(c.V.hammer, .4*span(A, 1.05, 1.12, 1.7, 1.8)); c.calls(c.V.talk, .5*town, .55); c.calls(c.V.laugh, .10*town, .7);
    c.bed('leaves', .6*ramp(6.15, 7.3, A)); c.bed('sea', .25*ramp(5.8, 6.3, A)); c.calls(c.V.lap, .55*ramp(5.8, 6.3, A), .8); c.calls(c.V.bee, .14*ramp(6.3, 7, A)*c.light, .7);
  },
  reef(c){
    const x = c.t % 5.2, dive = c.light*ramp(.25, .35, c.age)*(1 - pulse(c.s, .74, .78, .96, .99)), alive = 1 - .75*pulse(c.s, .40, .50, .56, .82)*ramp(.5, 1.2, c.age);      // a bleached reef is a quiet one
    c.bed('drone', 1.2); c.bed('sea', .12); c.calls(c.V.shrimp, 5.5*alive*(.4 + .6*ramp(0, 1.3, c.age)), .6); c.calls(c.V.bubble, 1.1); c.beat(t => t/5.2, c.V.breath, .8*dive); if (x > 3 && x < 3.2) c.calls(c.V.hiss, 5, .25*dive);
    c.calls(c.V.whale, .09, .9); c.calls(c.V.frog, .16*alive, .5); c.calls(c.V.chime, .22*c.night*Math.max(pulse(c.s, .60, .68, .93, .99), pulse(c.s, .185, .200, .222, .240)), .7);
  },
  undergrowth(c){
    const snow = pulse(c.s, .76, .84, .94, 1.02), out = pulse(c.s, .06, .12, .64, .73), dry = 1 - Math.min(1, c.wet), newt = pulse(c.s, .03, .08, .66, .74);
    c.bed('wind', .10 + .14*snow); c.bed('leaves', .35*(1 - snow)); country(c, .6, 1.5); c.calls(c.V.ants, 1.6*out*dry, .9); c.calls(c.V.ants, .25, .5); c.calls(c.V.drip, 2.2*c.wet + .12*(1 - snow), .8);
    c.beat(t => (t*.9 - Math.PI/2)/TAU, c.V.clack, pulse(c.s, .24, .29, .48, .53)*ramp(.2, .5, c.age)); c.beat(t => t/9 - .49, c.V.snap, .9*newt*dry);      // the beetles push, the newt strikes
    c.calls(c.V.bee, .35*pulse(c.s, .20, .27, .50, .56)*c.light*dry); c.calls(c.V.flutter, .3*Math.max(pulse(c.s, .39, .43, .64, .70)*c.light, pulse(c.s, .18, .25, .60, .70)*c.night)*dry, .7);
  },
  maya(c){
    const A = c.age, V = c.V, wild = ramp(2.8, 3.3, A), quake = span(A, 6.17, 6.20, 6.72, 6.84), torch = Math.max(span(A, .92, 1, 2.46, 2.6), span(A, 4.05, 4.10, 4.66, 4.82), span(A, 5, 5.05, 7, 7.2)), hero = span(A, 5, 5.03, 6.76, 6.80);
    c.bed('drone', .7); c.bed('wind', .10 + .08*wild); c.calls(V.drip, .10 + .35*wild, .7); c.bed('fire', .55*torch); c.calls(V.chisel, .8*span(A, .04, .08, .88, .94)); c.calls(V.hammer, .3*span(A, .04, .08, .88, .94), .7); c.calls(V.talk, .3*span(A, .04, .08, .88, .94), .6);
    c.calls(V.chant, .55*span(A, 1.02, 1.08, 2.40, 2.55)); c.beat(t => t/1.45, V.drum, .5*span(A, 1.02, 1.08, 1.95, 2.05)); if (A > 2.18 && A < 2.32 || A > 7.56 && A < 7.70 || A > 6.235 && A < 6.31) c.beat(t => t/.45, V.grind, .9);
    c.at(2.32, V.thud, 1); c.at(7.70, V.thud, .6); c.at(6.31, V.thud, 1); c.calls(V.jungle, .28*wild*c.light, .55); c.calls(V.bat, .16*wild); c.calls(V.snake, .12*wild + .5*span(A, 5.40, 5.43, 5.62, 5.66)); c.at(3.02, V.rocks); c.at(3.16, V.rocks);
    const walks = Math.max(span(A, 4.08, 4.12, 4.50, 4.53), hero*(1 - span(A, 5.76, 5.77, 6.15, 6.17))); c.beat(t => t/(A > 6.17 ? .26 : .52), V.step, .7*walks); c.at(4.585, V.creak, 1.5); c.at(4.59, V.shout, 1.1); c.at(4.63, V.thud, .6);
    if (A > 5.21 && A < 5.43) c.calls(V.dart, 3.2); c.at(6.12, V.clack, 1); c.at(6.205, V.creak, 1.5); c.at(6.215, V.rocks, 1.4); c.bed('rumble', Math.max(.55*quake, span(A, 6.305, 6.32, 6.68, 6.75))); c.calls(V.rocks, .8*quake, .8);
    c.at(6.31, V.boom, 1); if (A > 6.31 && A < 6.70) c.beat(t => t/.42, V.thud, .55); c.at(6.75, V.boom, 1);      // gBall drops, rolls and plugs the entrance
  },
  city(c){
    const A = c.age, V = c.V, works = span(A, 3.08, 3.30, 4.25, 4.50), carts = span(A, .10, .20, 3.85, 4), cars = span(A, 4.05, 4.20, 6.05, 6.20), fly = span(A, 6.02, 6.20, 6.88, 6.98), folk = span(A, .05, .12, 6.86, 6.95), neon = span(A, 5.95, 6.25, 6.88, 7.02), wild = ramp(6.98, 7.55, A), day = hold(c.h, 6.5, 22), green = Math.max(1 - ramp(2, 3.1, A), wild);
    c.bed('wind', .10 + .10*green); c.bed('leaves', .5*wild + .25*(1 - ramp(.8, 1.4, A))); c.calls(V.bird, .6*c.light*Math.max(.12, green)*(1 - c.wet)); c.calls(V.cricket, .7*c.night*Math.max(1 - ramp(1, 2, A), wild)); c.calls(V.owl, .06*c.night*green);
    c.calls(V.creak, .3*(1 - ramp(3, 3.3, A)), .6); c.calls(V.hooves, .30*carts*day); c.calls(V.talk, folk*day*(A < 1 ? .1 : A < 2 ? 1.2 : .45), .7); c.calls(V.hammer, .5*day*Math.max(span(A, 1.02, 1.08, 1.32, 1.42), span(A, 1.9, 1.95, 2.1, 2.2)));
    c.hours([8, 12, 18], V.church, span(A, 1.40, 1.45, 6.80, 6.9)); c.beat(t => t/.95, V.piston, .6*works); c.calls(V.hiss, .16*works, .6); c.hours([6, 14, 20], V.siren, works); c.bed('traffic', .5*cars + .2*works);
    c.calls(V.car, .42*cars); c.calls(V.horn, .13*cars*day); c.beat(t => t/14, V.metro, .7*span(A, 4.4, 4.5, 6.8, 6.9)); c.calls(V.flyer, .55*fly); c.bed('drone', 1.1*neon); c.at(6.90, V.off, 1);
  },
  saga(c){
    const A = c.age, V = c.V, n = Math.floor(A), x = A - n, war = [1, 2, 3, 4, 6].includes(n), fight = war ? span(x, .38, .42, .58, .62) : 0, march = war ? Math.max(span(x, .22, .25, .38, .42), span(x, .60, .63, .76, .80)) : 0, grim = span(A, 5.02, 5.2, 5.93, 6.06), snow = Math.max(pulse(c.s, .76, .85, .92, 1.03), grim);
    const burn = Math.max(span(A, 1.44, 1.50, 1.68, 1.80), span(A, 4.45, 4.52, 4.68, 4.80), span(A, 6.46, 6.52, 6.68, 6.82), span(A, 2.44, 2.50, 2.68, 2.80)), feast = span(A, 7.24, 7.34, 7.62, 7.72), ships = Math.max(span(A, .005, .02, .20, .35), span(A, 7.12, 7.2, 7.36, 7.5)), calm = (1 - Math.max(fight, march))*(1 - snow);
    c.bed('wind', .20 + .75*grim + .12*snow); c.bed('sea', .15 + .25*ships); c.calls(V.lap, .2 + .6*ships, .5); c.beat(t => t/2.1, V.oar, ships); c.calls(V.creak, .4*ships); c.calls(V.bird, .4*c.light*calm*(1 - c.wet)); c.calls(V.cricket, .5*c.night*calm); c.calls(V.raven, .16*Math.max(grim, war ? span(x, .60, .64, .85, .95) : 0) + .02);
    c.calls(V.hammer, .6*Math.max(.4, c.light)*(n < 5 || n === 6 ? span(x, .02, .05, .18, .22) : 0)); c.calls(V.hammer, .5*Math.max(.4, c.light)*span(A, 7.08, 7.12, 7.3, 7.4)); c.bed('fire', Math.max(burn, .8*feast, .25*span(A, .10, .18, .80, .95)*c.night));
    if (war){ c.at(n + .24, V.warhorn); c.at(n + .38, V.warhorn, .8); } c.beat(t => t/.5, V.drum, .55*march); c.beat(t => t/.25, V.step, .6*march);
    c.calls(V.clash, (n === 6 ? 1 : 4.5)*fight); c.calls(V.shout, 1.6*fight); if (n === 3) for (let i = 0; i < 6; i++) c.beat(t => t*.55 + i*.37, V.arrow, .6*fight);      // gShot
    if (n === 4) for (let i = 0; i < 4; i++) c.beat(t => t*.30 + i*.37, (at, v) => { V.rocks(at, v); V.thud(at, v); V.creak(at + .1, v); }, .8*fight); if (n === 6) for (let i = 0; i < 6; i += 2) c.beat(t => t*.55 + i*.37, V.boom, .75*fight);
    c.calls(V.talk, .9*feast + .2*calm*c.light*(n === 5 ? 0 : 1), .7); c.calls(V.laugh, .3*feast); c.beat(t => t/.36, V.pluck, .8*feast); c.beat(t => t/.72, V.drum, .3*feast);
  },
};
