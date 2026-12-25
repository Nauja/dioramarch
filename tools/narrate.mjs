// Records the narrator: one MP3 per caption of the story scenes, in src/narration/. Run it after editing a caption.
//   node tools/narrate.mjs [scene ...]     (default: every story; only new or changed captions are recorded)
//   FORCE=1 records everything again, KOKORO=/some/dir says where kokoro-js is installed if not here.
// Needs ffmpeg and `npm install --no-save kokoro-js`. The speech model (Kokoro 82M, Apache 2.0) is downloaded once, about 330 MB,
// and then runs on this machine: no text is sent anywhere.
import {execFileSync} from 'node:child_process';
import {existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync} from 'node:fs';
import {createRequire} from 'node:module';
import {tmpdir} from 'node:os';
import {join, resolve} from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';

const VOICE = 'bm_lewis', SPEED = .9;      // the deepest voices are bm_lewis and am_onyx, both near 89 Hz
// Names the model would read wrongly, spelled as they sound.
const SAY = [[/Hrafnheim/g, 'Hravnhaym'], [/Hrafn\b/g, 'Ravvun'], [/Sigrun/g, 'Seegroon'], [/Solvarg/g, 'Sollvarg'], [/trebuchets/g, 'trebbyushets']];
// A little warmth, no silence at the ends, and the same loudness for every line.
const SOUND = 'silenceremove=start_periods=1:start_threshold=-60dB:start_silence=0.12,areverse,silenceremove=start_periods=1:start_threshold=-60dB:start_silence=0.12,areverse,bass=g=3:f=110,loudnorm=I=-19:TP=-2:LRA=7,apad=pad_dur=0.15';

const root = fileURLToPath(new URL('..', import.meta.url)), dir = join(root, 'src/narration'), source = readFileSync(join(root, 'src/engine.ts'), 'utf8');
const table = source.slice(source.indexOf('const SCENES = {'), source.indexOf('// Looks restyle')), stories = {};
for (const [block, scene] of table.matchAll(/^  (\w+): \{name:[\s\S]*?(?=^  \w+: \{name:|^  \/\/|^\};)/gm))
  [...block.matchAll(/beats:\[\[.*/g)].forEach(([line], age) => [...line.matchAll(/\[[\d.]+,'((?:[^'\\]|\\.)*)'/g)].forEach(([, text], beat) => { (stories[scene] ??= {})[`${scene}-${age}-${beat}`] = text.replace(/\\(.)/g, '$1'); }));
const wanted = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(stories);
for (const s of wanted) if (!stories[s]) { console.error(`${s} has no story. Stories: ${Object.keys(stories).join(', ')}`); process.exit(1); }

mkdirSync(dir, {recursive: true});
const kokoro = createRequire(join(resolve(process.env.KOKORO || root), 'x.js')).resolve('kokoro-js'), tmp = mkdtempSync(join(tmpdir(), 'dioramarch-voice-'));
let tts;
try {
  for (const scene of wanted) {
    const lines = stories[scene], list = join(dir, scene + '.json'), had = existsSync(list) && !process.env.FORCE ? JSON.parse(readFileSync(list, 'utf8')) : {};
    for (const [key, text] of Object.entries(lines)) {
      const mp3 = join(dir, key + '.mp3'); if (had[key] === text && existsSync(mp3)) continue;
      if (!tts) { const {KokoroTTS} = await import(pathToFileURL(kokoro)); tts = await KokoroTTS.from_pretrained('onnx-community/Kokoro-82M-v1.0-ONNX', {dtype: 'fp32', device: 'cpu'}); }
      const wav = join(tmp, key + '.wav'); await (await tts.generate(SAY.reduce((t, [a, b]) => t.replace(a, b), text), {voice: VOICE, speed: SPEED})).save(wav);
      execFileSync('ffmpeg', ['-v', 'error', '-y', '-i', wav, '-af', SOUND, '-ar', '24000', '-ac', '1', '-b:a', '56k', '-map_metadata', '-1', mp3]);
      console.log(key, text);
    }
    for (const f of readdirSync(dir)) if (new RegExp(`^${scene}-\\d+-\\d+\\.mp3$`).test(f) && !lines[f.slice(0, -4)]) rmSync(join(dir, f));      // captions that are gone
    writeFileSync(list, JSON.stringify(lines, null, 1) + '\n');
  }
} finally { rmSync(tmp, {recursive: true, force: true}); }
