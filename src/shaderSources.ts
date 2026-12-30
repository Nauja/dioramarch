import resolve from './shaders/resolve.glsl?raw';
import sky from './shaders/sky.glsl?raw';
import half from './shaders/half.glsl?raw';
import lens from './shaders/lens.glsl?raw';
import down from './shaders/down.glsl?raw';
import up from './shaders/up.glsl?raw';
import develop from './shaders/develop.glsl?raw';
import post from './shaders/post.glsl?raw';
import outline from './shaders/outline.glsl?raw';

// Every shaders/<scene>.glsl, fetched when its scene is first shown.
export const SCENE_SOURCES = Object.fromEntries(Object.entries(import.meta.glob<string>('../shaders/*.glsl', { query: '?raw', import: 'default' })).map(([path, load]) => [path.slice(11, -5), load]));

export const CHAIN_SOURCES: Record<string, string> = {
  resolve,
  sky,
  half,
  lens,
  down,
  up,
  develop,
  post,
  outline,
};
