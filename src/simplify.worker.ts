// Merges triangles where the surface is flat and its colour even. Runs beside the page, because it takes seconds.
import { MeshoptSimplifier } from 'meshoptimizer/simplifier';

export type SimplifyJob = { points: Float32Array; faces: Uint32Array; error: number; colour?: Float32Array };
self.onmessage = async (e: MessageEvent<SimplifyJob>) => {
  const { points, faces, error, colour } = e.data;
  try {
    await MeshoptSimplifier.ready;
    // Colour differences count as if they were distances: a tenth of the range weighs as much as the allowed error.
    const w = error * 10, out = colour
      ? MeshoptSimplifier.simplifyWithAttributes(faces, points, 3, colour, 3, [w, w, w], null, 0, error, ['ErrorAbsolute'])[0]
      : MeshoptSimplifier.simplify(faces, points, 3, 0, error, ['ErrorAbsolute'])[0];
    (self as unknown as Worker).postMessage({ faces: out });
  } catch (x) { (self as unknown as Worker).postMessage({ failed: String(x) }); }
};
