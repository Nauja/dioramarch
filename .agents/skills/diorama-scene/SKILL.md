---
name: diorama-scene
description: Write, change or check a Dioramarch scene shader (shaders/*.glsl), so that it renders correctly, compiles without exhausting memory, and also exports cleanly to FBX. Use when asked to add a scene or diorama, change what a scene contains, fix artefacts, popping, slow frames or compile crashes in a scene, or check an FBX export in Blender.
---

# Dioramarch scenes

A scene is one GLSL file: a signed distance field over space and time. The same file has three users: the page (four passes), Shadertoy (one pass), and the FBX exporter, which samples `map()` on a grid and calls `surface()` for colours. Most mistakes break only one of them, so check all three.

Paths are relative to the repo root. `docs/ARCHITECTURE.md` explains the design; read "Overshooting", "Export" and the section of the scene nearest to yours before writing.

## Workflow

1. **Plan** what time does. Annual scenes span one year; story scenes have `ages`. Decide the 7–8 moments worth stopping at: they become the chapters, and also the test moments.
2. **Copy the nearest existing scene** and replace its content. Never start from an empty file: the passes, camera, march, shadow, cone and safety code must keep their exact form. Good starting points: `temple.glsl` (annual, water), `mars.glsl` (ages, water), `city.glsl` (ages, repeated lots), `undergrowth.glsl` (dense small things), `maya.glsl` (a room seen from inside).
3. **Register** it: import and entry in `src/shaderSources.ts`, then `SCENES` in `src/engine.ts` (chapters, `wet`, `near`; `ages` with `beats` for a story), and a score in `SCORES` in `src/sound.ts`. For a story, record the captions with `tools/narrate.mjs`.
4. **Build in layers**: ground, large shapes, small things, life, light. After each layer run `--lint` and `--only compile,safety`. An error is easy to find in the last layer and hard to find in 800 lines.
5. **Check** in the page, then **in Blender** (below). Look at the pictures yourself; the numbers cannot tell you that a scene is dull or a hat floats.
6. **Document**: a row in the README table and a section in `docs/ARCHITECTURE.md`, and the scene name in `ALL` in `tools/export.mjs`.

## What the file must contain

`--lint` checks these. The exporter and page find them by text, so the spelling matters.

| Needed | Rule |
|---|---|
| `const float TABLE_Y, BOUND_R, BOUND_Y` | one plain number each. Nothing in `map()` may reach outside this cylinder: the page clips it and the export cuts it open |
| `#define M_NAME n.` | whole numbers from 1, no duplicates, one per kind of surface. The name becomes the material's name in the FBX (`M_ROOF` → `Roof`) |
| `M_WATER` is `2.` | always, even without water. `M_CLOUD` becomes the separate object Clouds |
| material `0.` | a bounding volume, never a real surface |
| `vec3 map(vec3 p)` | returns distance, material, instance |
| `struct Surf { vec3 col, glow; float spec, gloss; }` and `Surf surface(vec4 hit, vec3 p, vec3 n)` | outside any `#if PASS` |
| `setClock`, `clockRow`, `loadClock` | a global written in `setClock` must be in both others, or it is zero on the page. At most 63 rows |
| `own(res, O_NAME, n);` | before each object in `map()`, inside loops and after the cell is known. Copy the block with `DIORAMARCH_OWN` from another scene and list the kinds as `#define O_NAME n.` The page shows the name. `n` must be the same for all parts of one object, different between neighbours, and stay with the object when it moves. Mirrored copies need the side in `n`, taken before `abs()`. Ground and water have no mark: write `own(res, 0., 0.)` after the ground, and again before water drawn after objects. The export of a selection takes back everything drawn under other marks, so never call `own()` on a copy of `res` with scaled distances: mark before the scaling |
| `ZOOM`, `AIM`, `TILT`, `REACH`, `LENS` | hooks for the photo mode. Copy the block before `cameraTarget` and all of `cameraRay` from another scene, use `LENS` for the focal length everywhere, and pass `REACH(ro, cam.z)` to `weather` |
| `cameraTarget`, `render`, `mainImage`, `safetyTest` | keep the signatures of the scene you copied |

## Distance rules

- **Never overestimate.** `map(p)` must not exceed the true distance. Multiply a height field by `1/sqrt(1 + slope²)`, divide a displaced shape by `1 + amplitude*frequency`, multiply by `s` after scaling space by `1/s`. Correct each shape on its own, not everything at once.
- **Bound every group.** Skip it when its bounding shape is farther than the best distance so far, and return the bound as material 0. Grow the bound when the content grows.
- **Repeat with a wall.** In a cell, clamp to the distance to the cell wall plus the gap that every occupant keeps from it. Occupants must really stay inside their cell.
- **An object scaled to zero has distance zero everywhere.** Return early when its size is below about .02.
- **Never write `t * strength(t)`.** Motion races when the strength changes. Change amplitudes, or fade between constant speeds.
- **Nothing may pop.** Grow, sink, fade or walk things in and out with `smoothstep`; no `step()` on age, and no loop count that depends on age. Looping paths must close, also from the end of a year to its start.
- **`surface()` paints fine detail** (windows, tiles, bark). It costs no distance evaluations.
- **Patterns on moving things use the thing's own coordinates**, not the world's, or the colours swim as it moves (`body()` in `west.glsl`).
- **Things on slopes take the ground under their own wheels or keel**, not the ground of their neighbour (`gCart` in `west.glsl`, `gBoat` in `pirates.glsl`).

## Memory: `map()` call sites

The compiler copies all of `map()` into every place that calls it. A few careless call sites once used all the memory and crashed the browser. Call it from loops, never several times in a row (`normalAt` loops over four corners for this reason), and do not add a `map()` call inside a lighting helper. For a heavy scene use the shared `rays()` loop of `undergrowth.glsl` or `maya.glsl`: one call for normal, shadow, occlusion and reflection. Stay near 2 GB, and compile in one capped browser before you open several. `scene.mjs` caps its browser at 9 GB and prints the peak.

## Rules for the FBX export

**What is in `map()` is exported, what is drawn afterwards is not.** So:

- Rain, falling snow, smoke, flames, sparks, light beams and glows belong after the trace, as in every scene. Never put them in `map()`.
- Anything a user expects in the model must be in `map()`. Puddles, webs or ropes drawn as light will be missing.
- Settled snow is ground: add its depth to the height field and its colour in `surface()`.

**`surface()` is paint only.** The exporter calls it without ray, light or neighbours. No `map()`, shadow, occlusion, sun colour, camera, `gl_FragCoord` or derivatives in it. Reflection and light go in the shading function around it. Light that comes from the surface itself goes in `glow`; above .12 the face gets the glowing twin of its material.

**Water.** Declare `float gSea;`, put the water in `map()` behind exactly `if (gSea > .5)`, and give it `M_WATER`. The export runs once with 0 for the solid scene and once with 1 for the water. A global `gIce` from 0 to 1 also turns the exported water into pale, less transparent ice.

**Borders of empty space.** Cell walls and lane dividers stop rays early, but vertices get stuck on them. Declare `float gFree = 0.;` and test it: `if (wall < res.x && gFree < .5)`. Occlusion sets it to 1 and the export to 2. If changing occlusion would alter the picture, test `gFree < 1.5` instead, which only the export switches off.

**Size.** The export samples a grid. With `BOUND_R` 3.35 a cell is 3.5 cm at low, 1.9 at medium and 1.05 at high detail (one unit is a metre). Thin sheets and ropes are found by a special test, but:

- shapes smaller than a cell come out rough or bloated, and gaps narrower than a cell may close;
- a larger `BOUND_R` makes every cell larger. The temple room (6.70) needs high detail for its ferns;
- sheets need some thickness. Keep a half-thickness of at least .003.

**3D printing.** The print choices (`resin`, `filament`, `colour`) make one closed solid from `map()` with `gSea = 1`, on a much finer grid, and thicken what is too thin. For a scene that prints well:

- let things touch what carries them. A part up to 5 mm above something (at the printed size) gets a post, anything higher is left out;
- rest objects a little inside the ground, not exactly on it;
- keep distances honest near surfaces. The grid skips a brick when `map()` says the surface is far away, so an exaggerated distance makes a hole.

## Check in the page

```bash
C=.agents/skills/diorama-scene/scripts
node $C/scene.mjs NAME --lint                           # instant, no browser
node $C/scene.mjs NAME --only compile,safety            # while building
node $C/scene.mjs NAME --out DIR --break 'a=>b'         # everything, about a minute
```

`DIR` belongs in a temporary folder, not in the repo. Add `--rtx` to use the NVIDIA GPU of a hybrid Linux laptop, `--at 2.4@11,2.9@20` for other moments (age@hour, or age@hour@distance@yaw@pitch), `--detail high` for a finer export.

| Line | What a failure means |
|---|---|
| safety | distances are too large at the ages listed. Correct the slope or scale of the shape that changed |
| control | the safety test is blind. Aim `safetyTest()` at solid ground and at small things |
| steps | rays struggle: a loose bound, or a divisor that is too careful |
| pops | something jumps at that age. Look just before and after it |
| fbx, off the surface | vertices are stuck, usually on a border without a `gFree` test |
| fbx, no material | the exporter met a bounding shape: a material 0 distance reaches zero |

**Always give `--break`.** It swaps one text in a copy of the shader and the safety test must then fail; otherwise "0 unsafe" proves nothing. Choose a slope correction, for example `'SEA_R, .62, .01)*.62=>SEA_R, .62, .01)*1.6'` in the temple. With `--only pops`, use it to replace a `smoothstep` with a `step`.

Do not relax a limit to get a pass. Village, Harbour, Undergrowth, City, Saga, Lost temple, Volcano and Mars have small old pops and fail that line, and Reef fails steps in its trench close-up; a new scene should not. `node tools/check.mjs name` runs the same kinds of test on a registered scene, plus the page's controls, looks and effects.

## Check in Blender

After a run with `--out DIR`:

```bash
blender -b --python-exit-code 1 -P $C/blender_check.py -- DIR            # or: -- DIR name,name
```

It imports every exported moment, checks objects, materials, colours and mesh, then sends the page's own rays through the mesh and compares where they stop. It also renders each moment from the page's camera.

- **Too late, parts missing:** a sheet or rope was not found. Thicken it, or check that `map()` contains it at all.
- **Too early, parts too fat:** details smaller than a cell. Use `--detail high` or make them larger.
- **"Other" among the materials:** a face without a material, from a bounding shape.

**Then open the `NAME-compare.png` files** (page left, Blender right) and look for: missing or extra objects, holes, torn or bloated thin parts, rough edges, wrong colours, floating pieces, rain or smoke that should not be there. Also check a close view of the smallest things with `--at age@hour@4`. Differences that are expected: Blender's own light and sky, no glow, haze or water pattern, plainer water, and no table.

A room is black in other programs until somebody adds a light; the script brings its own lamps for scenes with `inside: true`.

## Before you say it is done

- The full `scene.mjs` run passes, including the control, and so does `blender_check.py`.
- You looked at the page picture and the comparison of every chapter.
- `npm run build` passes, and after a change in `src/exportScene.ts` or `src/fbx.ts` also `node tools/export.mjs all low`. After a change in `map()` or `src/printScene.ts`, run `node tools/export.mjs SCENE resin`; it must report 0 open edges.
- If you changed shared code or refactored a scene, its picture is unchanged where it should be.
- Report what you did not run, and anything the export leaves out that people may miss.
