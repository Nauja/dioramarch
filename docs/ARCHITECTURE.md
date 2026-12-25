# Architecture

## Frame

The host splits a frame into passes. Shadertoy runs the same functions in a single pass (`PASS 4`), as does the host on GPUs that cannot render to float textures.

| Pass | Size | Work |
|---|---|---|
| 0 clock | 32 vertices | `setClock` once per frame, captured by transform feedback into a uniform block |
| 1 cone | 1/8 | one cone per 8×8 tile finds how far all its rays can skip, or that they all miss |
| 2 trace | full | finishes each primary ray: distance, material, instance, steps |
| 3 shade | full | normal, shadow, AO, lights, weather; linear HDR light, alpha = distance |
| resolve | canvas | temporal anti-aliasing and upscaling, lens blur size into alpha |
| half, lens | 1/2 | depth of field |
| down, up | 1/4 to 1/128 | bloom |
| develop | canvas | combine, tone curve, gamma, vignette |
| post | canvas | sharpen, look, dither |

"Full" is the scene buffer, which Auto quality resizes. The table and backdrop are analytic. A new clock global must be added to `clockRow` and `loadClock`, or it reads as zero in the host.

## Uniforms

| Host uniform | Meaning | On Shadertoy |
|---|---|---|
| `uRes` | scene buffer size | `iResolution` |
| `uClock.x` | t in seconds: wind, gait, falling leaves and snow | `iTime` |
| `uClock.y` | age in years; the fraction is the season | `.06 + iTime/90` |
| `uClock.z` | time of day, 0..1 | `.36 + iTime/30` |
| `uCam` | yaw, pitch, distance | `iMouse` |
| `uView` | 0 beauty, 1 steps, 2 normals, 3 materials, 4 safety | `VIEW` |

## Time

`t` is the only thing that advances. Both calendars are linear in it:

    age = timeline
    day = fract(dayOffset + timeline * yearSeconds / daySeconds)
    t = timeline * yearSeconds

Each scene has one scrubber. Annual scenes span three years (`YEARS`); story scenes span all their ages. The scrubber drives the season, day/night and shader animation together. No state is simulated.

The names on the scrubber come from `spans` in annual scenes and from the ages in stories, one `chapters` entry per age. A span gives the season and hours in which the shader really shows the event, so change it together with the shader's `pulse` windows.

- `s = 0` is 1 March: spring 0, summer .25, autumn .5, winter .75. The sample equations started snow at .45, which is early autumn here, so it was moved to .74.
- Seasonal envelopes use `pulse(s, a, b, c, d)`, a smoothstep window on a circle. It is continuous over the year boundary, which plain `smoothstep(.., s)` is not.
- Anything that must not reset each year uses `age`: houses rise during year 1, trees mature over about two.
- **Never write `t * strength(t)`.** Its rate is `strength + t * strength'`, so motion races whenever the strength changes. Modulate amplitude, or cross-fade two constant speeds as `snowfall` does.

| Envelope | Rises | Falls | Drives |
|---|---|---|---|
| `leafEnv` | .03–.15 | .62–.76 | canopy radius |
| `gBloom` | .07–.15 | .18–.27 | petals |
| `gAutumn` | .44–.60 | .97–1.04 | leaf and grass colour |
| `gShed` | .53–.60 | .69–.75 | falling leaves |
| `gSnow` | .74–.85 | .94–1.05 | snow depth, coverage, pond ice |
| `gStorm` | .790 and .875 | .860 and .930 | wind, blizzard, villagers going home |

## Materials

`map()` returns `vec3(distance, material, instance)`. The instance seeds each object's own colours and window hours.

1 ground, 2 water, 3 wall, 4 roof, 5 bark, 6 leaf, 7 pine, 8 citizen, 9 lamp bulb, 10 lamp post, 11 plinth, 12 falling leaf.

## Space

| Region | Radius | Top | Content |
|---|---|---|---|
| March cylinder | 3.35 | 1.85 | everything; bottom is the table at −0.78 |
| Old tree | sphere, 1.08 | – | 11 branch capsules, 6 canopy spheres |
| Citizens | 1.18–2.10 | .32 | 8 agents on the ring road at 1.35 |
| Houses and lamps | 1.50–2.42 | .92 | 8 sectors, one holds the pond |
| Outer trees | 2.22–3.14 | 1.12 | 14 sectors |

Away from a region, `map()` returns the distance to its bound instead of its contents. If you make something bigger, grow its bound too.

**Domain repetition.** Only the current sector's occupant is evaluated, then clamped:

    d = min(d_occupant, distance_to_sector_wall + gap)

`gap` is the least distance any occupant keeps from its own wall. The clamp is a lower bound on the neighbour's distance, and continuous at the wall. Falling leaves use the same rule on a grid.

**Citizens** are not simulated. `citizenPos(i, hour, t)` gives home → road → one lap with stops → home. Storms wind the same path back. Stride phase follows path length, so feet do not slide.

# Pitfalls and profiling

## Overshooting

A step is safe if `f` never exceeds the true distance. What breaks that, and the fix used here:

| Cause | Fix |
|---|---|
| Displacement `A sin(ωx) sin(ωy) sin(ωz)` | divide that primitive by `1 + Aω` |
| Height field `y − h(x,z)` | multiply by `1/sqrt(1 + |∇h|²)` (.88 here) |
| Scaling `p / s` | multiply the result by `s` |
| Bending the domain for sway | move capsule endpoints instead, which stays exact |
| Repetition | clamp to wall + gap |

Correct each primitive locally. One global 0.5 step factor would make every ray pay for the leaves. Polynomial `smin` needs no correction: it blends gradients, so it cannot steepen them.

*Find it:* the **Safety test** view picks a solid point `q` and a nearby `p`, and checks `f(p) <= |p − q|`. Red is a violation. `tools/check.mjs` runs it across the year, and also on a deliberately broken copy to prove the test still catches errors. It is a sampled test, so it can miss very rare violations.

In this evenly spaced layout, removing the sector clamp produced almost no violations. It matters once occupants differ more in size or spacing.

## Normals

- **Epsilon** must track pixel size (`.00035 * distance`). Too small gives float noise; too large rounds off detail and mixes surfaces at edges.
- **Grazing hits** can return normals that face away from the camera, seen as dark specks. `render` removes the away-facing part.
- **Running out of steps** at a silhouette must not count as a miss. `march` accepts the surface if it is within a few pixels.
- **Fine detail** such as roof tiles and windows is painted in `shade`, which costs no distance evaluations.

*Find it:* the **Normals** view. Speckle means epsilon; bands at sector borders mean a discontinuous field.

## GPU cost

Cost is roughly pixels × `map()` calls × cost of `map()`. A lit pixel makes its march steps, 4 calls for the normal, 4 for AO and up to 30 for the shadow.

`tools/profile.mjs` removes one feature at a time and times the rest. On an Intel UHD (Tiger Lake GT1) at 1920×1080, scene passes only:

| Moment | One big pass | Now |
|---|---|---|
| Village, blossom | 104 ms | 35 ms |
| Village, leaf fall | 122 ms | 45 ms |
| Harbour, summer | 85 ms | 36 ms |
| Harbour, aurora and ice | 167 ms | 69 ms |

What made the difference:

- `setClock` ran per pixel and cost about a sixth of a village frame. It is now computed once.
- The cone pass skips most empty space before full-size rays start.
- Tracing and shading are separate, smaller shaders. Compile time also fell, from about 11 s to 4 s for the harbour.
- A region is skipped when its bound is farther than the best distance so far. The result is identical.
- Pack ice looked up 34 Voronoi cells per `map()`. Limiting the jitter to .25 brought that to 13.

Worth trying next: half-resolution shadows, fewer `SHADOW_STEPS`, fewer `WATER_STEPS`. All three trade away some quality. Beyond that, cost is linear in pixels.

*Find it:*
- The **March steps** view shows where rays struggle. Silhouettes should be brightest; a bright flat area means a loose bound or an over-cautious divisor.
- The page shows GPU milliseconds when the browser offers `EXT_disjoint_timer_query_webgl2`, otherwise fps, which vsync caps.
- Set Quality to Full first, or Auto will hide any change you make.
- To cost a feature, return early from it and compare milliseconds. Per-line costs need a vendor tool such as Nsight, RGP or Xcode.
- First load is slow where the driver inlines `map()` repeatedly. `normalAt` loops over its four taps to limit that.

# Village events

Market and balloons follow the village rule: one object per sector, and the wall distance plus a known gap bounds the neighbours. `market()` has six sectors on the plaza, `balloons()` five that turn slowly. `gMarket` and `gFest` are their seasons and also their size, so they grow in and shrink away. Balloon baskets stay above 1.12, the tallest tree of the ring.

# The lake scene

`shaders/lake.glsl` started from the harbour: same water passes, weather and lights. Objects are placed in local axes, `loc()` and `wor()` convert.

- **The fisherman's day is one number**, `P` in `setClock`: 0 at home, .36 at the jetty, 1 fishing. The hour drives it and the season scales it, so he turns back before autumn storms. Boat season and ice season never overlap, so `gCold` can switch while he is indoors.
- **Fishing** is a 15 second loop: wait, bite, strike, catch, release. `gTip`, `gBob` and `gCatch` are computed once per frame.
- **Forest, reeds and lilies** are one object per grid cell. Each stays inside its cell by a known gap, so the distance to the cell wall plus that gap bounds all neighbours. Cheap rejections come before `ground()`.
- **`shore()`** is the lake outline and roughly the distance inland. Everything that hugs the waterline uses it. It never changes faster than `SHORE_G`; raise that if you make the outline wilder.
- **Water** adds a third march, along the mirror ray, of up to `MIRROR_STEPS`. It is stronger than physics, or nothing would reflect at this camera height.
- **Ice** is shading only: it replaces the water colour, and the fishing hole is cut out of it.
- **Safety samples** are aimed at the animals and the fisherman half of the time. Random ones would mostly hit trees.

**Cost:** about 30 ms in summer and 16 ms in winter at 1920×1080 on an RTX A2000 laptop GPU. On Intel UHD graphics it takes 59 and 35 ms at 1100×545, and the first compile about 26 s. Shadows, forest, mirror, refraction and reeds take 5 to 7 ms each in summer.

**Bears and camper.** `bears()` and `camp()` each have one bounding sphere and a season (`gBears`, `gCamp`), and `forest()` keeps trees out of both places. The cubs grow with `gCub` from spring to autumn. The fire is a light in `localLight`, like the jetty lamp.

**Cell walls** must not darken anything: `occlusion()` sets `gFree`, and `shadow()` ignores material 0. Without that the forest grid shows as pale stripes on the hill.

# The beach scene

`shaders/beach.glsl` uses the lake's local axes. Most things are placed by (f, c): f inland from the mean waterline, c along the shore. `at()` turns that into a position and is the exact inverse of `shore()`.

- **Waves** follow the shore through `phase()`. `seaAt()` makes them swell, lean and break, and `foamAt()` puts foam on the same phase. They move at constant speed (`WAVE_W`); a storm only changes their height.
- **The surfer** loops over three waves. `rideAt()` solves the wave phase for the crest, so the board stays on a real wave, then paddles back out. Change `WAVE_K` or `WAVE_W` and the ride follows.
- **`seaMap()`** holds what a ray under water can meet, and the refraction march uses it instead of `map()`. That took a frame from 45 to 30 ms. Put new things that touch the water there, or they vanish below the surface.
- **Palms** compute fronds for the two nearest crowns only and use the third as a bound. At most two crowns may overlap.
- **Shadows** ignore material 0. The edge of an empty grid cell would otherwise draw a faint line.
- **Shadow rays** take small steps, .4 of the penumbra's width, while they are inside a penumbra. With the usual shortest step of .015 some rays jump over a thin roof and its neighbours do not, which draws stripes in the shadow.
- **Rain** streaks are never thinner than a pixel, and they fall along their own slant. Sideways drift or thinner streaks break into dots in motion.

**Cost:** 28 ms by day and 25 ms in the evening at 1920×1080 on an RTX A2000 laptop GPU. On Intel UHD graphics it takes 46 and 43 ms at 1100×545, and the first compile about 16 s.

# The volcano scene

`shaders/volcano.glsl` tells a story in ages, like the saga: `setClock` gives each part of the island a curve over `gAge` (height, crater, heat, ash, moss, trees, temple).

- **The cut-away quarter** is `cutAway()`, a signed distance that land, water and crater lake are intersected with. `landColor` paints layers, conduit and magma chamber on the cut. The chamber is paint, not geometry. Refracted rays stop where they leave through the cut.
- **`ground()`** must not be steeper than 1.75, which sets the .49 land factor. The temple shelf is cut with cones of fixed slope for that reason.
- **Lava** is `stream()`: distance across the nearest flow and how much of it is there. It moves by scrolling the crust noise at constant speed.
- **Ash** is a 30 step march inside a cylinder around the crater. Bombs and steam are analytic, one closest approach each.

**Cost:** 16 ms at the temple and 9 ms during the eruption at 1920×1080 on an RTX A2000 laptop GPU.

# The temple scene

`shaders/temple.glsl` follows the seasons like the village: `gBloom`, `gGreen`, `gMaple` and `gRed` drive the trees, `gPetal` and `gLeaves` what falls from them.

- **The mountain** is `cliff()`: a union of `mass()`es, not a height field, so it can be nearly vertical. A mass is a footprint (rounded for the terraces, eight-sided for the peaks) that widens downwards. `rough()` displaces the sides only, and fades out under each edge, so terraces stay level and buildings stand on `T1`, `T2` and `T3`. The peaks are cut away in the gorge, or their feet would bury the waterfall.
- **One stair** climbs all three terraces. `stair(z)` is its height, and also places the gates and the visitors.
- **The stage** in front of the hall is a folded lattice. The fold is symmetric, so it needs no clamp.
- **Trees** are twelve instances whose crowns never overlap, so `trees()` computes the nearest one and uses the next as a bound. Keep new trees apart. **Cedars** are plain cones in a constant list.
- **The pagoda** computes the storey at the height of the point and its two neighbours. Unbuilt storeys must stay out of that choice.
- **The fall** leans out, and its box has to include it.
- **The pond** adds a short mirror march, as in the lake. Lily pads, foam and drifting petals are shading.
- **`mist()`** has two layers: the pond at dawn, and a belt of cloud round the mountain that is always there.
- **Rain, snow, petals and leaves** share `weather()`. Only one falls at a time.

**Cost:** about 25 ms at 1920×1080 on an RTX A2000 laptop GPU, where the harbour takes 14 measured the same way. The first version took 144. What helped:

- **Lists in a loop:** read trees, cedars, people, carp and clouds with `TREE(i)`, `CEDAR(i)`, `WALK(i)`, `KOI(i)` and `CLOUD(i)`, straight from the clock buffer. Copied into global arrays by `loadClock()`, as the other scenes do, they took a frame from 50 to 117 ms once there were enough of them.
- **`rays()`** is one loop for all that the shading asks of `map()`, as in the undergrowth. It saved 9 ms. Do not add a second call.
- **`march()`** takes steps a third longer than is safe, and goes back when the balls round two points do not touch.
- **Trees and cedars** are sorted into those of the garden and those of the mountain, so most points skip half the list or all of it. Keep to the ranges and bounds in `trees()` and `cedars()` when you move one.
- **`cliff()`** tests smooth, swollen shapes first and adds the roughness only close to the rock.

# The oasis scene

`shaders/oasis.glsl` is mostly sand. `ground()` is a skewed sine whose phase moves one wavelength a year (`gDrift`), kept flat around the pool, house, camp and ruin.

- **`gCover`** buries the temple under a mound of sand. The spring storm blows it away and winter brings it back.
- **The storm** is a 16 step march through streaked noise in `dust()`.
- **The caravan** walks a fixed arc, `trail()`. Camels and gazelles are the same function, `beast()`, with and without a hump.
- **Columns** have different heights, so each one also returns a bound for its neighbours.
- **Stars** are small lights hung over the slab, because the camera looks down and rarely sees the sky.

**Cost:** 12 to 13 ms at 1920×1080 on an RTX A2000 laptop GPU. The palms take 5 of them.

# The railway scene

`shaders/railway.glsl` has a circular line, so angle and radius give the exact place on it. `onLine()` converts a point to rail coordinates.

- **Arc length** overstates distance inside the curve. Objects placed with `onLine()` need a factor of about r / `TR`.
- **The timetable** is `lap()`: a 44 s lap with a stop at the station. Everything about the train follows from `gHead`.
- **Smoke** is 14 puffs. Each stays where the chimney was when it left, found by asking `headAt()` for that moment.
- **The train** computes one carriage per point and bounds the next.
- **`gFree`** tells the forest that `occlusion()` is asking. Without it the cell walls draw a grid on fresh snow.

**Cost:** 24 to 27 ms at 1920×1080 on an RTX A2000 laptop GPU. The forest takes 11 of them.

# The cemetery scene

`shaders/cemetery.glsl` is a yearly scene with no water. Its year lasts 144 s (`yearSeconds`), exactly three days, so each date always comes at the same hour: 31 October at half past eight in the evening, the summer storm at night. Change one of the two lengths and Halloween moves into daylight.

- **`gHallow`** is Halloween: a window of the year times the night. Ghosts, the witch, the hand, the green crypt and the purple sky hang on it. The faces of the pumpkins (`carved()`) hang on the date only.
- **`ground()`** is a sum of round hills. The steepest slope is .97, measured numerically; `STEEP` allows 1.02.
- **`graves()`** has one grave in a cell, and every row is shifted at random. A grave stays .034 inside its cell; the wall may be crossed in steps of that size, so a larger gap is faster. `plot()` keeps the path, the buildings and the trees free, and is asked only when the grave is near.
- **`bare()`** is a dead tree: six forks, each one fold of space, five for shadows. A fold never lengthens a distance. The big tree has an extra branch for the crows.
- **`crowAt()`** takes all eight crows up every 29 s, round the hills and back to their own `perch()`. The score uses the same clock.
- **Low things** are in two layers above the ground, .52 and .30 high. Rays above them skip the lot.
- **Crows and bats** cast no shadow (`gCoarse`): testing them cost more than it showed.
- **`fog()`** takes ten samples of a slow noise that is thick near the ground, after the march, so it is not in the export. Glows, lightning and will-o'-the-wisps are drawn after it too.
- **`gFlash`** is one flash every 11 s during the storm. Keep it single and rare: fast flicker is dangerous to some viewers.
- `rays()` and `march()` are those of the reef.

**Cost:** about 24 ms by day and 30 ms on Halloween night at 1920×1080 on an RTX A2000 laptop GPU, where the temple takes 23 and the harbour 14. Half of it is `rays()`. A hit counts from `.0003*t`, half of what other scenes use: with more, thin iron looks fat and the export no longer matches the page. That is 2 ms of it.

# The pirate scene

`shaders/pirates.glsl` is a story in eight ages, 1697 to today.

- **`gShip`** holds two ships in four rows: place and heading, then roll, pitch, sail and size, for the galleon and for the navy. `ship()` draws both. The galleon is never swapped for a wreck: `gBreak` opens a hole, takes her masts and sails, and `setClock` lays her on the bed.
- **The water** asks `map()` nothing. The bed is `ground()`, and the part of the wreck below the surface is painted on it by `shadeWater()`, with the ship's own hull formula. Change the hull in both places.
- **`MARK`** is the X. The chest goes down there in 1698 and comes up in the last age; the two moments share `gHole`, `gChest` and `gGold`.
- **The people** are seven, with one place each per age. They change places only while their size is 0, or by walking.
- **The battle** is drawn in `air()`: twelve guns, six to a side, each with a flash, smoke and a splash beside the other ship.
- `gFlash` is lightning. It is in the sky's light, so it also lights the clouds and the sea.

**Cost:** 20 to 22 ms at 1920×1080 on an RTX A2000 laptop GPU, at the party and in the battle.

# The Wild West scene

`shaders/west.glsl` is a story in eight ages, 1848 to today.

- **Noon is a fixed hour of the page.** A story's day lasts 48 s and an age 45 s, so the sun is highest at age 4.567 and again at 7.767. The two duels sit on those numbers (`gShot`, `gDown`, and `c.at()` in `src/sound.ts`). Change the length of an age or a day and the duel is no longer at noon.
- **`SHOP`** lists the six fronts of the street: place, half width, height. Anything taller than .35 gets an upper floor and a balcony. Signs are only painted strokes, no letters.
- **`gTrain.x`** is the front of the engine. The train is always a full train; what lies outside the disc is cut away in `train()`, so it comes in and leaves through the edge.
- **`folk()`** has seven people with a place for each age. In the last age they become two actors and a film crew.
- **`gRust`** greys the wood and leans the houses; `gFilm` paints the fronts again, and only the fronts.

**Cost:** 20 ms at 1920×1080 on an RTX A2000 laptop GPU. The people cost most of it: they stand all over the disc.

# The Arctic scene

`shaders/arctic.glsl` is a yearly scene whose year lasts 144 s, three days.

- **`gUp`** is the sun's height, from the hour and the season together: `.55*sin(hour) + .75*cos(season)`. Above .55 of season it never sets, below -.55 it never rises. Light, lamps and aurora all follow it, not the clock. `src/sound.ts` repeats the formula: change both.
- **The sea ice** is painted by `shadeWater()`, not built: `crack()` measures the distance to the nearest crack, and `gIce` narrows the cracks until the sheet is closed. The floes are geometry and stay all year.
- **`station()`** is one line of four modules, repeated along x. Module 0 is the red one, with the stairs.
- **The balloon** goes up every day at noon and bursts three hours later.
- **The aurora** is marched in `air()`, 22 steps, only while `gAurora` is above 0. Snow and aurora do not overlap.

**Cost:** 8 to 11 ms at 1920×1080 on an RTX A2000 laptop GPU.

# The Egypt scene

`shaders/egypt.glsl` is a story in eight ages, 3000 BC to today.

- **`gPyr.x`** is how far the great pyramid is built. The stones are cut off at that height, and the ramp, the hauled stones and the people on it are all worked out from the same number in `setClock`.
- **The casing** is a colour, not a second surface: `gCase` puts it on, `gStrip` takes it off again. The second pyramid keeps its white tip, as the real one does.
- **`gTide`** is the level of the river. The two floods only raise it: the fields go under because `ground()` is low there.
- **`gSand`** raises `ground()` round the sphinx. The sphinx does not move.
- **`gHome`** holds the ground under the nine houses. Asking `ground()` for them on every step cost 15 ms.

**Cost:** 16 to 17 ms at 1920×1080 on an RTX A2000 laptop GPU.

# The Islands scene

`shaders/islands.glsl` has no land: `ground()` is the top of a sea of clouds.

- **`gIsle`** holds the place and radius of the five islands. Castle, mill, trees, lake and people are written in the frame of their island, so they rise, sway and settle with it.
- **The waterfalls** start at the rim of their island and end in the clouds, whatever the height of the island at that moment.
- **The dragon** is a chain of nine points on one curve, `flight(w)`, worked out in `setClock`. Its wings hang on the fourth point.
- **The trees** ask `plot()`, which knows the paths, the lake and the houses of each island.

**Cost:** 17 to 19 ms at 1920×1080 on an RTX A2000 laptop GPU.

# The Orbit scene

`shaders/station.glsl` has a planet for land: `ground()` is the top of a large sphere, and one day is one orbit.

- **Continents, clouds and cities** are paint. They slide over the sphere with `gT`; the shape never changes, so the planet costs one square root.
- **`aboard(q)`** goes into the station's frame, `outside(l)` comes back. The ring, its spokes and gardens turn by `gSpin` inside that frame; hub, panels and visitors do not.
- **`gRing`** is how much of the ring is built, 0 to 1. The ring is one shape cut at two angles, and `cut` is the distance to the nearer end.
- **There is no weather**: `gRain` and `gFall` stay 0.

**Cost:** 7 to 10 ms at 1920×1080 on an RTX A2000 laptop GPU.

# The Venice scene

`shaders/venice.glsl` is one flat plate with the canals cut out of it.

- **`wet(q)`** is the distance to the nearest water, below 0 on the water. The quays, the house lots, the foam and the colour of the water all ask it. The big canal is the curve `grand(z)`, the small ones are `side(i, x)`.
- **`gTide`** is the level of the water. In November `gHigh` lifts it over the pavement and puts planks on the square.
- **`plot()`** decides where a house may stand: not over a canal, not on the square, not at the foot of a bridge.
- **`SHADOW_STEPS` is 44 here**, 27 elsewhere: a ray leaving a narrow street takes many short steps, and with 27 it stopped below the clouds and drew bright holes in their shadows.

**Cost:** 20 to 22 ms at 1920×1080 on an RTX A2000 laptop GPU.

# The Fairground scene

`shaders/park.glsl` is a season at the fair.

- **`track(a)`** is the coaster: one closed curve. The clock stores 32 points of it, and `coaster()` draws straight rails between them. The train asks the curve itself.
- **`gOpen`** is the season. It lights the lamps, brings the visitors and swings the chairs out. The rides never quite stop: a standstill would jump when the season starts.
- **`gBare`** also ages the paint: colours fade and rust in winter and come back in spring.
- **Clearings**: `trees()` first asks how far it is to the edge of the nearest clearing, so rays in the middle of the park skip the trees. That halved the cost of the scene.
- **`SHADOW_STEPS` is 36 here**, for the same reason as in Venice.

**Cost:** 22 ms at 1920×1080 on an RTX A2000 laptop GPU.

# The Christmas scene

`shaders/christmas.glsl` is a yearly scene whose year lasts 144 s, three days, like the cemetery's.

- **`open`** in `SCENES` gives it its own opening, 17 December at eight in the evening. From there 24 December always comes at half past nine at night. Change the opening, the length of the year or the length of a day, and the sleigh flies in daylight. `tools/check.mjs` knows the two numbers too.
- **`gYule`** is the market, the bulbs and the decorations; `gEve` only the night of the sleigh; `gIce` the pond, also for the export.
- **`HOUSE`** is a list of places, turns and sizes. Roofs carry their snow as a second slab above the first (`gSnow`), so it is in the export; trees and stalls are only painted white.
- **`greatTree()`** has seven skirts with the baubles repeated round each. Its lights are painted by `surface()`.
- **`lift()`** measures along the cable and across it. The cabins hang at the same sag formula as the cable: change both.
- **The skiers** go down only. They shrink at the bottom and grow at the top.
- The steepest slope is measured numerically, see `STEEP`.

**Cost:** 19 to 25 ms at 1920×1080 on an RTX A2000 laptop GPU. Fences round the market, the pond, the slope and the pasture save 7 of them: a crowd costs every ray that has to ask about it.

# The dinosaur scene

`shaders/dinosaurs.glsl` is a story in eight ages, like Mars: one valley from a nest to a museum.

- **`ground()`** has a volcano with a hollow top and, from `gHit` on, a second crater. The steepest slope is 1.32, measured numerically.
- **The animals** (`giant()`, `hunter()`, `horned()`) look along +z and stand on y = 0 at size 1. `setClock()` puts place, heading and size of each in `gHerd` and `gSize`; `ring()` walks them round a centre at constant speed. Change a phase to move one closer, never the speed.
- **`bones()`** is the hunter without flesh, in the same pose. It lies in the ash, then in the trench, then stands in the museum; keep its joints equal to those of `hunter()`.
- **`plants()`** turns its grid, so no row lies along the edge. The kinds of the old world shrink before the modern trees grow: an exchange would pop.
- **The impact** takes place between 5.205 and 5.25. `gHit` is the ground, `gFlash` the light, `gDust` the cloud, `gGloom` the dark sky of the winter, `gCold` its ash. `air()` draws the meteor, the shock wave and the smoke, so they are not in the export.
- **`shadeWater()`** asks `map()` nothing: the bed is `ground()`, and only the sky is mirrored.

**Cost:** 10 to 19 ms at 1920×1080 on an RTX A2000 laptop GPU.

# The Mars scene

`shaders/mars.glsl` is a story scene like the saga and the volcano: `age` counts chapters, and `setClock()` turns it into the state of every object.

- **The domes** are only frames in `map()`. `glass()` intersects the exact spheres and adds sky and sun, so glass costs no marching.
- **`scatter()`** holds one rock or tree per cell. It asks for the terrain height only when the object can be nearer than what is already found.
- **`gAir`** is the thickness of the air. It drives sky, clouds, stars and sunsets, which are blue until there is enough of it.
- **The crater** is dry until `gTide` rises in the age of the first rain.
- **Safety samples** aim at the ground surface too. The water starts far below ground here, and samples near water level would never test the land.

**Cost:** 29 ms with lit domes and 37 ms at the lake, at 1920×1080 on an RTX A2000 laptop GPU. The trees take 15 ms of the lake.

# The reef scene

`shaders/reef.glsl` is the only scene seen through water, and `map()` contains none.

- **`ground()`** is a plateau with hills and a lagoon, cut by a trench. `axis()` is the middle of the trench and `across()` the distance from it; ledges come from a sine on the wall profile. The steepest slope is 2.93, measured numerically; `STEEP` allows 3.04. Measure again if you change the shape.
- **What a height field cannot do** is in `rock()`: the arch is added, the grotto is cut out.
- **`heads()`** makes the reef a system instead of a lawn: 0 in the winding sand channels, 1 on the coral heads. It follows one level of a slow noise. `ground()` raises the heads a little, and `corals()` and `turf()` take how many and how large from it.
- **`corals()`** has three grids: great colonies, middle size, small. Each is turned its own way and every row is shifted at random, so no lines show and the sizes overlap. The place of a coral comes from the largest it could be, so `ground()` is asked once for each. A great colony grows only 1.10 or more from the middle of the trench; `trench` relies on that.
- **`species()`** picks one of thirteen corals from the depth, and a slow noise makes neighbours alike, so they grow in stands. Each must fit a radius of .150 and a height of .31 before scaling. One row of cells in the middle grid takes its height from the arch instead of the ground.
- **`turf()`** is a finer grid still, turned and shifted too, and it grows in patches: knobs, fingers and cups on rock, sea grass and garden eels on sand. Shadow and occlusion rays skip it (`gCoarse`).
- **Shadow rays** use a looser slope factor (`gSteep`). An overshoot there costs a little softness, not a hole.
- **`away()`** tests a sphere before anything is turned into a swimmer's frame.
- **`rays()`** is one loop for normal, occlusion and shadow, as in the undergrowth and the temple, and `march()` is the temple's. Together they saved 20 ms. Do not add a second call.
- **`sunAt()`** takes red first and more with depth. The deep has its own lights: vents, glass sponges, hatchetfish and the anglerfish.
- **`sea()`** intersects the ray with a cylinder of water. It adds colour by distance, ten samples of light shafts, and the skin of the surface.
- **`net()`** draws the caustics. The same function lights the bottom and the shafts, so they agree.
- **Schools** repeat one fish in a small moving box of cells. Fish must stay .010 inside their cell. With a smaller gap, rays run out of steps and the school turns into a solid block.
- **`weather()`** shows coral eggs that rise instead of rain that falls.

**Cost:** about 42 ms at 1920×1080 on an RTX A2000 laptop GPU, where the version with one coral grid takes 40 measured the same way. The corals take about half of it.

# The undergrowth scene

`shaders/undergrowth.glsl` shows a few centimetres of forest floor in levels: ferns and wings, mushrooms, litter, a nest inside a cut bank, a puddle, and dew on a leaf.

- **Two grounds.** `up()` is the forest floor behind the bank, `low()` the hollow in front of it, `cut()` the line between them. Their steepest slopes are .87 and .52, measured numerically.
- **The bank** is a clean cut, so everything in it lives in face coordinates `f`: x, height, and distance out of the bank. `dug()` removes the rooms and galleries of the nest, `dug2()` the burrows of its neighbours.
- **`map()` tests each level once** (forest floor, bank, hollow) before the objects in it. That took a frame from 51 to 34 ms, and `rays()` from there to 25. An object that moves between levels must stand outside these groups, like the butterfly and the dragonfly.
- **`rays()`** is the only place where the shading pass calls `map()`: normal, occlusion, shadow, mirror and safety test share one loop. The compiler copies `map()` into every place that calls it. With eight such places this scene took 4.2 GB of memory to compile and crashed browsers; now it takes 1.3 GB. Do not add a second call. If another scene grows this large, give it the same loop.
- **Ants outside** repeat along `trailZ()` in two lanes, out with empty jaws and home with a piece of leaf. The seven in the nest come from `setClock()` and walk on its back wall.
- **`fern()`** is one arc per frond. In spring the arc is short and closes on itself, which is the rolled-up frond.
- **`dewdrop()`** paints a bead of dew as clear water: the leaf through it, sunlight gathered on the far side, sky on top. Nothing behind it is marched. The heights in `DEW` follow the curve of the leaf, so work them out again if you move either.
- **`web()`** is thinner than a pixel, so it is drawn on its plane after shading. Dew shows in the morning and in rain.
- **`puddle()`** is a flat skin with one short mirror march.
- **`canopy()`** is sunlight through leaves above the picture. The ground and the shafts in the air use the same function.
- **`threads()`** draws the fungus in the soil. Its signals glow at night.

**Cost:** 24 to 26 ms at 1920×1080 on an RTX A2000 laptop GPU. Shadows take about 6 of them.

# The lost temple scene

`shaders/maya.glsl` is the only scene seen from inside. The hall surrounds the camera, which never leaves it.

**In the app** (`src/engine.ts`, `SCENES.maya`)

- **`inside: true`** gives the scene its own saved view, lets the camera look up, and switches Follow off when somebody drags. `near` and `far` limit the zoom.
- **`lens`** is the focal length. It must equal `LENS` in the shader, or the anti-aliasing blurs every move. The other scenes use 2.7.
- **Beats** may hold five values: season, caption, distance, yaw, pitch. Yaw .62 looks from the entrance to the altar.

**In the shader**

- **`cameraTarget(vec3 cam)`** keeps the camera between walls, floor and vault, and moves the target by the same amount. `gLook` is the point the story looks at, in local axes here. The page passes the whole camera when it finds this signature.
- **People must not walk through the camera.** `home` steps aside when somebody leaves. It looks like a jump in the picture.
- **The popping check** works differently here: it halves the time step until honest motion has shrunk away, and measures the mean change, because the usual limit misses pops in the dark.
- **`hollow()`** is everything carved out of the rock. Minus `hollow()` is the distance to the nearest wall.
- **`opening()`** says how much sun reaches a point through the two holes in the roof. Only points with some sun send a sun ray. All others may send one to `gKey`, the light that casts shadows: a carried torch, or else a brazier.
- **`shaft()`** draws the beams. In coordinates that lean with the sun a beam is a box, so its length is exact and nothing is marched.
- **The traps** are curves in `setClock()`: `gDarts`, `gBag`, `gBridge`, `gDoor` (the wall across the lane), `gBall`, `gBroken`, `gQuake`. `gTomb` opens the stone in front of the tomb. Move one and its beat in `SCENES` must move too.
- **The professor** follows `WAY` (age 5) and `OUT_` (age 6). The priests and the expedition use `WAY` at their own times.
- **`rays()`** is shared with the undergrowth scene: one call of `map()` keeps compiling below 1 GB.
- **Cost** at 1920 x 1080 on an RTX A2000: 39 ms on the bridge, 35 ms with the boulder, 22 ms in the jungle age. Torch shadows are the largest part, about 10 ms.

# The city scene

`shaders/city.glsl` is a story scene. One building stands on each lot of a grid, and streets run along the borders.

- **`lotClock()`** gives every lot its own time, up to 0.15 age before or after the others. A building sinks at the end of its age and the next one rises.
- **Only an oak and a church** stay through all ages.
- **`traffic()`** has two streets without crossings. The same slots carry carts, cars and flying cars.
- **`wallColor()`** draws all windows. In the last age it adds vines.
- **Puddles** are one short mirror march, only while it rains.
- **The cut edge** shows what each age left behind, and the underground trains.

**Cost:** 12 ms with glass towers and 22 ms in the neon rain, at 1920×1080 on an RTX A2000 laptop GPU.

# Effects

The scenes know nothing about these. Under the host, `render` stops before the tone curve and returns light and distance; on Shadertoy it finishes the picture itself with the same curve.

- **Anti-aliasing** moves the sample point inside each pixel every frame (`uJitter`, half a pixel at most, which the cone margin already covers) and averages with the last frames. Each pixel is traced back with its distance, both cameras and both camera targets, which `cameraTarget` puts in the last clock row. History is limited to colours found nearby now, so moving things leave no ghosts.
- **Upscaling** comes with it: the history has canvas size even when Auto quality traces fewer pixels.
- **Paused**, it averages 48 frames without that limit, at full size if the GPU can do that in 60 ms, then stops drawing.
- **Snow and rain** move too fast to average and would fade out. Scenes mark those pixels with a negative distance (`gFlake`), and they mostly use the current frame.
- **Depth of field** focuses on the camera target. Blur in front is weaker than behind, to keep the near edge readable.
- **Bloom** takes light above 1.1 before the tone curve, so white walls in daylight do not glow.
- **Looks with ink** read the raw trace buffer, which would shimmer with a moving sample point. They use FXAA instead.
- **Without float render targets** there is only FXAA, and the Effects button is hidden.

- **The sky** (`#sky`) adds fireworks, a rainbow and shooting stars to the shaded light, before anti-aliasing and bloom. They exist once, in the page, not in every shader, so the pasted Shadertoy versions do not have them. `events()` returns the strength of each from the year, the hour and the scene's `wet` list; at zero the pass does not run. It reads the trace distance, so everything stands behind the diorama. Its alpha pulls the distance towards the focus, otherwise depth of field would blur the sparks.
    - `wet` in `SCENES` repeats the rain windows of the shader's `gRain`. Change both together.
    - Story scenes have no New Year. Oasis and Mars draw their own stars. Scenes marked `calm` (reef, undergrowth) have none of the three.

`develop` in the page runs the chain; `buffer` and `pass` are its helpers. Settings live in `S.fx`, defaults in `FX`.

# Picking

`map()` marks its objects: `own(res, O_ANT, n)` says that everything after it, up to the next `own()`, is ant number `n`. The kinds are listed at the top of each scene, and their names appear in the page. The instance that `map()` returns cannot serve for this: it is a seed for colours, and all ants on the trail share one.

`own()` is an empty macro unless the host defines `DIORAMARCH_OWN` and its own version, so the normal programs are unchanged. The first click in a scene compiles one more program from the same source. It asks `map()` once per pixel, at the point that `trace` already found. A click reads kind and number around the pointer, with a preference for the pixel itself, then for the nearest object within 8 pixels. While something is selected, the same program draws a white mask every frame, and `outline.glsl` draws the line around it.

`own()` keeps the smallest distance so far, so it works before early returns, in loops and after `continue`. In a copy of `res` with scaled distances, mark before the scaling.

`own(res, 0., 0.)` ends the ground, before the first object and before water that is drawn after objects. Without it water would belong to the last object, and the export of a selection would lose what is buried, because objects are skipped where the ground is nearer.

A number must not change in the middle of an object. When it comes from the position, as for the boulders of the lake, the border has to run between the objects.

# Photo mode

A scene places its camera at target + distance × direction, and depth of field focuses at that distance. So a free camera needs only its own target: the page computes the one that puts the camera where it stands, at the wanted focus distance, and hands it over in `uAim`. `uShot` adds zoom and tilt. In the shaders these are the macros `AIM`, `TILT`, `ZOOM` and `REACH`, which do nothing unless the page defines them. `REACH` keeps rain and snow around the viewer when the camera stands inside the scene. The clock row with the camera target holds the free one too, so the effect chain needs no special case.

The pick program also answers for the camera: four samples of `map()` around it give the distance and direction of the nearest surface, and the camera steps back to 3 cm. Material 0 is only a bounding shape and does not stop it. A fifth pixel reads the traced distance for autofocus. Until that program is compiled the camera turns but does not move.

A photo is drawn at full size, averaged over 32 frames. One frame is timed first, and the size is limited so that no frame takes longer than about 0.4 s, or the GPU could be reset.

# Gamepad

`padStep` reads the gamepad once per frame, before anything moves, and calls the same functions as the mouse and keyboard. In photo mode the left stick only fills `pad.move`, so walls stop it like the keys. Gamepads that the browser does not map to the standard layout are ignored, because a trigger at rest can report the same value as a stick pushed to the end. A page without focus ignores them all.

# Export

`src/exportScene.ts` makes the mesh, `src/fbx.ts` writes the file. The clock pass runs once into a buffer of its own, so the moment is frozen while the page goes on. Then one program, with one `map()` call in one loop, does two jobs:

With a selection the exporter brings its own `own()`: it takes back everything drawn since the last mark unless that belonged to a selected object. What `map()` returns is then the distance to the selected objects alone, closed where they touched others. `Gpu.find` looks for them in three steps, and the grid is laid around what it finds. The print looks at each brick in eight places instead of one, because a cell of repeated space does not know what stands just across its border.

1. **Grid.** It measures the distance on a grid, four layers per draw. Surface nets turn that into quads. The nets run .3 of a cell outside the surface, and .75 around anything so thin that a point just behind its surface is outside again. Without that, sails get holes.
2. **Points.** It slides points onto the surface with 16 looks at slope and distance, and reads normal, material and `surface()` colour. It runs for the vertices, again for vertices moved onto sharp edges (`sharpen()`; a move that leaves the surface is undone), and for face centres, which give each face its colour and material.

Rules for scenes:

- `surface(hit, p, n)` must give the colour without light, camera or `map()`.
- Paint moves with the thing it is on. A pattern drawn from the place in the world swims over an animal that walks. In the newer scenes `body(id, k, q)` gives the point in the coordinates of the animal, boat or train, and `surface()` draws noise and stripes from that. For the dragon it is the distance along the chain.
- Material 0 is a bounding shape and counts as empty space. The export sets `gFree` to 2. A border that is only a millimetre or so from real surfaces, like the lane divider in the city, must switch off there, or vertices get stuck on it.
- Anything drawn after the trace (rain, snow, smoke, light) never reaches the mesh. Anything in `map()` always does.
- Water is a second run with `gSea = 1` that keeps only `M_WATER` faces.

## For 3D printing

`src/printScene.ts` uses the same program in two more modes and makes one closed solid, water included:

1. **Bricks.** One look per brick of 8 x 8 x 8 points finds the bricks near a surface, about a tenth of them. Only those are measured, on a grid of 1000 to 1600 points across.
2. **Thickness.** Near a surface the shader finds the nearest surface point, then walks inwards to the far side. If that is closer than the printer's thinnest part, the surface moves out by half of what is missing.
3. **Marching cubes.** The table is worked out in the code. Two solid corners across a cell wall always stay apart, so both cells draw the same line on the wall and the surface has no gaps. A light smoothing removes the steps.
4. **Pieces.** Hollows are filled. Loose pieces get a post or go.
5. **Simplifying.** meshoptimizer merges flat areas in a worker, within 0.03 mm or .12 of a cell. That can pinch thin parts, so `weld()` and `repair()` take corners with the same coordinates together and separate places where more than two triangles share an edge. `flaws()` counts what is left; the result must be 0. If it is not, the simplifier runs again with a smaller allowance, up to three more times.

# Sound

`src/sound.ts` synthesises everything, and nothing exists before the button is pressed. `tick()` runs ten times a second and calls the scene's score in `SCORES`, which uses the same clock and the same season windows as `setClock` in the shader. Move an event in a shader and its sound must move too.

| In a score | For |
|---|---|
| `bed(name, level)` | quiet continuous layers, mostly wind and water. Filtered pink or brown noise, never white. Keep them low: they hide everything else |
| `calls(voice, perSecond)` | what happens now and then: birds, talk, hammers |
| `beat(phase, voice)` | what repeats on screen. The voice sounds each time `phase(t)` passes a whole number |
| `at(age, voice)`, `hours(list, voice)` | one moment of a story, a time of day |

`beat` looks a little ahead and starts the voice at its exact time, so waves, wheels and trebuchets stay in step at any speed. A jump on the timeline is not played through. Rain comes from `wet` in `SCENES` and fireworks from `events()`, for every scene. `dioramarch.listen(seconds)` renders the sound into a buffer, to measure it.

**The narrator** (`src/narrator.ts`) reads the caption on screen, from `src/narration/<scene>-<age>-<beat>.mp3`. The other sounds go down while a line is spoken. A line that is still being read when the next caption appears is finished first; at double speed that can skip a caption. A jump on the timeline cuts it off, a pause holds it. `tools/narrate.mjs` records what is new or changed, and the `<scene>.json` beside the recordings says which text each one holds, so `check.mjs` notices a caption without its recording. The first time the sound is turned on during the first chapter, `tellFromStart()` takes the story back to its beginning, so no line is missed. It does not if the timeline was moved by hand.

# Looks

Looks live in the post pass, so scenes need no code for them and Shadertoy copies do not include them. Each is a line of settings in `LOOKS`; missing values come from `LOOK_DEFAULTS`. To add an effect, add a uniform to the post shader, a default, and use it in a look.

| Setting | Effect |
|---|---|
| `uInk`, `uInkWidth`, `uInkColor` | outlines from traced distance, material and instance, so shadows and painted detail draw no lines |
| `uPaint` | Kuwahara filter, reads as brush strokes |
| `uSteps`, `uDuo` + `uDark`, `uLight` | flat brightness bands; dark-to-light colour ramp |
| `uHatch`, `uDots`, `uPixel` | cross-hatching, two-ink halftone, pixel grid with ordered dither |
| `uBloom` | reads the scene buffer's mip chain, a nearly free wide blur |
| `uLift`, `uContrast`, `uSaturation`, `uWarmth`, `uChroma`, `uGrain`, `uVignette`, `uPaper` | grading and surface |

Stroke sizes are relative to canvas height, so a look is the same at any resolution. Without float render targets there is no trace buffer, and outlines fall back to brightness edges. Debug views always ignore the look. The GPU time on the page includes the look.

# The harbour scene

`shaders/harbour.glsl` keeps the village's uniforms, clock, march loop, camera and views. It is a complete file so that it also pastes into Shadertoy, which means the shared helpers exist in both files: fix them in both.

**Water** is part of `map()` only while the global `gSea` is 1. Primary rays see it; shadow, AO and refracted rays do not. A water pixel costs one mirror lookup (backdrop only) plus a second march of up to 40 steps along the refracted ray, tinted by the distance travelled. That second march makes water the costliest surface here. Lower `WATER_STEPS` first.

**Foam** is `map(p).x` evaluated on the water surface without water: anything solid nearby gets a white edge. Material 0 marks a bound, not a surface, and must be ignored or invisible cell walls grow foam.

**The ghost ship** is not in `map()`. `ghost()` marches her own distance function inside a sphere, after the picture is shaded, and blends the result over it. So the sea shows through her, she casts no shadow, and the safety test does not cover her. The water calls the same function for her reflection. `fog()` is laid over both. Seasons and hours run at a fixed ratio, so in free play a year may pass without her; the chapter stops the year.

**Pack ice** is Voronoi plates. The distance to the plate edge plus the narrowest gap bounds every neighbour, the same rule as the village sectors.

**The mountain** is `headland()`, in (along D, along T) from the slab centre, and is part of `terrain()`. Its slope reaches 1.82, which sets the .48 land factor in `map()`: measure again if you reshape it. Keep the summits below 1.25, where the beam sweeps, and the low saddle behind the tower.

**Beam** glow is analytic, from the closest approach of the view ray to the beam. **Aurora** is 20 samples through a thin curtain, only on winter nights.

| Envelope | Rises | Falls | Drives |
|---|---|---|---|
| `gStorm` | .555 and .665 | .640 and .730 | swell, rain, whitecaps, dark clouds |
| `gPort` | .49–.56 | 1.02–1.08 | the fleet stays in |
| `gIce` | .77–.88 | .93–1.02 | pack ice, calmer sea, whale stays under |
| `gSnow` | .75–.84 | .93–1.03 | snow on land |
| `gAurora` | .76–.82 | .93–.99 | aurora, at night |

The tide is `sin(4π · day)`: two cycles a day, so it closes at midnight.

# The saga scene

`shaders/saga.glsl` tells a story with the same clock. `age` counts ages of history (0 to 8), each about a century long and shown as one symbolic year, so battles come in late summer and every age ends in winter. The host gives the story one timeline across all eight ages, with captions and camera distances at its beats (`SCENES.saga.ages`).

| Age | Event | Changed by |
|---|---|---|
| 0 landing | ships, camps, first huts | `gShip`, `gFire`, `gK.x` |
| 1 first raid | West burns East | `battle(1, ...)`, `burnE` |
| 2 revenge | East burns West | `battle(2, ...)`, `burnW` |
| 3 valley battle | stone castles, arrows, no winner | `battle(3, ...)`, `gShot` |
| 4 siege | trebuchets break the East keep | `gTreb`, `gM[1]` |
| 5 black winter | snow all year, few people | `grim` in `setClock` |
| 6 cannons | both keeps ruined | `gGuns`, `gM` |
| 7 union | one town, ivy on the ruins | `gUnion` |

**To change the story**, edit `setClock`. `era()` holds one value per age (people, forest), `span()` is a window on the line of history, and `battle(age, line, gap, sizes, losses)` marches, fights and returns. Keep the captions in `SCENES` in `src/engine.ts` in step.

**Armies** are domain repetition: 60 soldiers a side for the price of one, clamped by cell wall + gap. Outside the block, the clamp must use the distance to the next rank. A constant there stalls rays into visible slivers.

**Forest and soldiers** stand on the ground, so (distance to ground − their height) bounds them all.

**Terrain** has the steepest slope of any scene, 2.6 measured numerically, so it is scaled by .36 near the mountains. If you sharpen the ridges, measure again; the safety check fails if you forget.

In front of the line `FOOT` no mountain matters, so `map()` skips them there and uses the milder valley factor .51.

**Cost.** This is the heaviest scene: 35 ms at 1920×1080 in the valley battle on an RTX A2000 laptop GPU. Removing shadows saves about 16 ms and removing the forest about 12 ms. The best next steps are baking the terrain height into a texture once (it never changes) and tracing shadows at half resolution.

**Camera.** Below a distance of about 7.6, the view target slides to `gLook`, where the story is happening.

## Adding a scene

1. Write `shaders/name.glsl` with `setClock(t, age, day)`, `render(frag, res, cam)` and `mainImage`.
2. Add the scene source import and entry to `SCENE_SOURCES` in `src/shaderSources.ts`, then add its metadata to `SCENES` in `src/engine.ts`: `wet` for rain windows, `sound` for beds and calls, `spans` for the names on the timeline, or for a story `ages` and one chapter per age.
3. Add its chapter cases and a safety sabotage to `tools/check.mjs`.
4. Sample dry land in `safetyTest` too. If the water lies far below the ground, random points rarely hit the surface, and a broken terrain passes unseen. The newer scenes take some samples just under it.
