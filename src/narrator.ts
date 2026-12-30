// Reads the captions of the story scenes aloud. The recordings are made by tools/narrate.mjs and loaded one at a time, when needed.
// Not eager: the dev server would then request one small module per recording, for every scene, as the page opens.
const FILES = Object.fromEntries(Object.entries(import.meta.glob<string>('./narration/*.mp3', {query: '?url', import: 'default'})).map(([path, url]) => [path.slice(12, -4), url]));

export function openNarrator(ac: AudioContext, duck: (quiet: boolean) => void){
  const out = ac.createGain(); out.gain.value = 1.1; out.connect(ac.destination);
  let said = '', wanted = '', since = 0, line: {key: string; buffer: AudioBuffer | null; from: number; began: number; node: AudioBufferSourceNode | null} | null = null;
  const halt = () => { if (line?.node){ line.node.onended = null; line.node.stop(); line.node = null; line.from += ac.currentTime - line.began; } duck(false); };
  const go = () => { const l = line!; const n = ac.createBufferSource(); n.buffer = l.buffer; n.connect(out); n.onended = () => { if (line === l) line = null; duck(false); }; n.start(0, l.from); l.node = n; l.began = ac.currentTime; duck(true); };
  // key: the caption on screen, or '' for none. jumped: the timeline was moved by hand, so do not finish the old sentence.
  function tick(key: string, run: boolean, jumped: boolean){
    if (key !== wanted || jumped){ wanted = key; since = ac.currentTime; }
    if (line && line.key !== key && (jumped || line.key.split('-')[0] !== key.split('-')[0])){ halt(); line = null; }
    if (jumped && line?.key !== key) said = '';
    if (!run) return halt();
    if (line) { if (line.buffer && !line.node) go(); return; }                  // still speaking, or paused in the middle
    if (!key || key === said || ac.currentTime - since < .3 || !FILES[key]) return;
    const l = line = {key, buffer: null as AudioBuffer | null, from: 0, began: 0, node: null}; said = key;
    FILES[key]().then(url => fetch(url)).then(r => { if (!r.ok) throw Error(String(r.status)); return r.arrayBuffer(); }).then(b => ac.decodeAudioData(b)).then(b => { l.buffer = b; }).catch(() => { if (line === l) line = null; });      // the caption is still there to read
  }
  const cut = () => { halt(); line = null; said = wanted = ''; };
  return {tick, cut, speaking: () => line?.node ? line.key : '', has: (key: string) => key in FILES};
}
