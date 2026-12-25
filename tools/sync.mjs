// Copies each shader into its //@@SCENE_BEGIN block of index.html, so the page stays one file that
// opens from disk. `node tools/sync.mjs --check` only reports whether they match.
import {readFileSync, writeFileSync} from 'node:fs';
const root = new URL('../', import.meta.url);
const page = new URL('index.html', root), html = readFileSync(page, 'utf8');
const next = html.replace(/(\/\/@@SCENE_BEGIN (\S+)\n)[\s\S]*?(\/\/@@SCENE_END)/g, (_, a, file, b) => {
  const glsl = readFileSync(new URL('shaders/' + file, root), 'utf8').trimEnd();
  if (/<\/script/i.test(glsl)) throw Error(file + ' contains </script');
  return `${a}${glsl}\n${b}`;
});
if (process.argv.includes('--check')) {
  if (next !== html) { console.error('index.html is out of date: run node tools/sync.mjs'); process.exit(1); }
  console.log('index.html matches the shaders');
} else { writeFileSync(page, next); console.log('index.html updated'); }
