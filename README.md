# dioramarch

Tabletop dioramas raymarched in real time. In each one, geometry, materials and life are all one function of space and time, f(x, y, z, t).

| Scene | Shader | Address | What time does |
|---|---|---|---|
| Village | `shaders/village.glsl` | `index.html#village` | houses rise, trees bloom and shed, snow settles, villagers walk home, a balloon festival in summer, a market on the plaza in winter |
| Harbour | `shaders/harbour.glsl` | `index.html#harbour` | tides, gales, a small fleet, a whale, pack ice, a mountain that changes with the seasons, a sweeping light, aurora, a ghost ship on foggy autumn nights |
| Saga | `shaders/saga.glsl` | `index.html#saga` | two Nordic kingdoms through eight ages: landing, raids, castles, a siege, plague, cannons, union |
| Lake | `shaders/lake.glsl` | `index.html#lake` | a fisherman's day, ice fishing, ducks, heron, deer, fish, lilies, reeds, birches, mist, fireflies, a bear with two cubs, a camper's tent and fire |
| Beach | `shaders/beach.glsl` | `index.html#beach` | breaking waves and tides, a surfer, sandcastles, bonfires, glowing plankton, turtles nesting and hatching, dolphins, storms, a lantern festival |
| Volcano | `shaders/volcano.glsl` | `index.html#volcano` | an island through eight ages: a vent on the sea bed, birth, lava, jungle, a temple, an eruption, a crater lake; cut open to show the magma |
| Temple | `shaders/temple.glsl` | `index.html#temple` | a temple on a mountain: three terraces below snowy peaks, one long stair under torii gates, a pagoda, a hall on a timber stage over the drop, a bridge across a gorge with a waterfall, a koi pond; cherry blossom, summer rain, fireflies, floating lanterns, red maples, snow |
| Oasis | `shaders/oasis.glsl` | `index.html#oasis` | drifting dunes, a caravan, a sandstorm that uncovers a buried temple, one rare rain, the desert in bloom, campfire and stars |
| Railway | `shaders/railway.glsl` | `index.html#railway` | a steam train on a loop line: station, tunnel, viaduct, level crossing, balloon, golden larches, snow, lit carriages at night |
| Cemetery | `shaders/cemetery.glsl` | `index.html#cemetery` | an old cemetery on foggy hills: crooked graves, bare trees, a leaning chapel, a crypt, crows that rise together and come back; a keeper with a lantern, a summer thunderstorm, pumpkins that ripen, and Halloween night with carved lanterns, ghosts, a witch, a full moon and a hand in the open grave |
| Dinosaurs | `shaders/dinosaurs.glsl` | `index.html#dinosaurs` | a valley through eight ages: a nest hatches, long-necks circle the lake, a tyrannosaur follows two triceratops, a volcano opens, a new star grows, one night it lands; ash, ferns again, and a dig that puts the hunter back on its feet |
| Christmas | `shaders/christmas.glsl` | `index.html#christmas` | a mountain village round a great tree: chalets under snow, a market, skaters, skiers and a cable car; a sleigh crosses the moon on Christmas Eve; crocuses, cows and golden larches the rest of the year |
| Pirates | `shaders/pirates.glsl` | `index.html#pirates` | a cove with a skull for a rock, in eight ages: a galleon at anchor, buried gold, a tavern on stilts, a sea battle, a storm, a wreck, divers, and a child with a spade |
| Wild West | `shaders/west.glsl` | `index.html#west` | one street under the red buttes, in eight ages: a nugget in the creek, tents, a town, the railway, a duel at noon, a train robbery, a ghost town, and a film about it all |
| Arctic | `shaders/arctic.glsl` | `index.html#arctic` | a research station on the ice: a midnight sun and a polar night with aurora, sea ice that closes and breaks up, polar bears, narwhals, dog sleds and an icebreaker |
| Egypt | `shaders/egypt.glsl` | `index.html#egypt` | five thousand years on the Nile in eight ages: a pyramid goes up stone by stone, a burial, tomb robbers, the yearly flood, sand up to the neck of the sphinx, diggers, balloons and a light show |
| Islands | `shaders/islands.glsl` | `index.html#islands` | five islands floating above a sea of clouds: a castle, a mill, a great tree and a shrine, waterfalls into the sky, airships, a night of lanterns, a thunderstorm and a passing dragon |
| Orbit | `shaders/station.glsl` | `index.html#station` | a ring turning above a planet, one orbit a day: modules added one by one, shuttles and a freighter, gardens under glass, asteroids, city lights and an aurora below |
| Venice | `shaders/venice.glsl` | `index.html#venice` | a year on the canals: gondolas under a stone bridge, a domed church, the bell tower on its square, a regatta, high water, fog and carnival |
| Fairground | `shaders/park.glsl` | `index.html#park` | a season at the fair: a big wheel, a wooden roller coaster, a carousel, flying chairs and a big top, neon at night, rain, and rust and snow when it is closed |
| Mars | `shaders/mars.glsl` | `index.html#mars` | a colony in eight ages: landing, first crew, dust storm, domes, rocket launch, first rain, green Mars, open water |
| Reef | `shaders/reef.glsl` | `index.html#reef` | a coral reef on the edge of a deep trench: terraced walls, a rock arch, a grotto and black smokers, with other species at each depth; growth, one spawning night, bleaching and recovery, a wreck, a diver, jellyfish that light the winter nights |
| Undergrowth | `shaders/undergrowth.glsl` | `index.html#undergrowth` | a hand's width of forest floor at insect size: ferns, fly agarics and glowing bonnets, a hollow log with a toad, leaf-cutter ants and their nest in a cut bank, duelling beetles, a spider's web, a puddle, and dew on a leaf |
| Lost temple | `shaders/maya.glsl` | `index.html#maya` | seen from inside: the hall of a Maya temple through eight ages: builders, a golden idol, the sealing, the jungle, a lost expedition, a professor with a hat, a boulder, and what he missed; darts, spikes, snakes, spiders, a rope bridge and a secret tomb |
| City | `shaders/city.glsl` | `index.html#city` | one piece of land in eight ages: farm, market, old town, factories, motor cars, glass towers, neon rain, forest |

Every scene has one video-style timeline. Annual scenes span three years, from the first building to full growth; story scenes span all their ages. It drives the seasons, day/night and shader motion together. Point at the timeline to see the name of what is on at that moment.

The scenes share the camera, quality and debug views, which carry over when you switch.

- **Run:** `npm install`, then `npm run dev`. The site uses Vite and requires a WebGL2 browser.
- **Build:** `npm run build`; `npm run preview` serves the production output locally.
- **Shadertoy:** paste any shader file into the Image tab, or use the page's "Copy code" button. The app bundles scene source directly from `shaders/`.
- **Publish:** run the **Publish to GitHub Pages** workflow manually from the Actions tab.
- **Check:** `node tools/check.mjs [scene] [outDir]` (Node 22+, Chrome). It serves the page with Vite and tests distance safety, popping, step budget, looks, effects and controls, and saves PNGs if you name a folder.
- **Write a scene:** the agent skill in `.agents/skills/diorama-scene/` holds the rules, a checker for the page (`scripts/scene.mjs`) and one for the FBX in Blender (`scripts/blender_check.py`).
- **Profile:** `node tools/profile.mjs [scene]` times the frame on the real GPU with one feature removed at a time.
- Checks use a slow software renderer by default. `CHROME_FLAGS=--use-angle=gl-egl` runs them on the GPU on Linux.

Drag or use the arrow keys to orbit, scroll to zoom, space to pause. Click an object to outline it, Shift+click to add more, Escape to clear. The outline follows it as it moves.

Design, time model and pitfalls: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Photo mode

The camera button, or P, freezes time and frees the camera. Drag to look around, move with W A S D (the same places on any keyboard), Q and E for down and up, Shift for faster and Alt for slower. On a touch screen, two fingers move and pinching goes forward or back. The camera does not pass through solid things or into water.

Lens (14 to 200 mm), focus, blur, tilt and look can be set. Scroll to zoom, click to focus on something, Space to let time run. **Take photo**, or Enter, saves a PNG without the controls, up to three times the size of the page and 14 megapixels. On a slow GPU it is made smaller. Escape goes back to the view you came from.

## Gamepad

Any gamepad with the browser's standard layout works, once a button has been pressed. The page then names the buttons as they are on Xbox, PlayStation or Nintendo gamepads. The View button shows or hides the list. Names below are those of Xbox.

| | Diorama | Photo mode |
|---|---|---|
| Right stick | orbit | look around |
| Left stick | pointer for selecting | move, press to go faster |
| LT, RT | zoom out, in | down, up |
| LB, RB | back, forward in time | tilt |
| Right stick press | follow the story | level the camera |
| D-pad up, down | look | zoom |
| D-pad left, right | scene | focus nearer, farther |
| A | select | take the photo |
| B | clear the selection | exit |
| X | add to the selection | autofocus |
| Y | photo mode | look |
| Menu | play, pause | run, freeze time |
| View | list of controls | hide the panel |

## Effects

The **Effects** button has anti-aliasing, bloom, depth of field, sharpness, vignette, and a sky with fireworks at New Year, a rainbow after rain and shooting stars at night. They apply to every scene, under any look. Press E to compare with and without. Pausing refines the picture for about a second.

## Export

The **Export** button saves the moment on the timeline, for the screen or for a 3D printer.

**For the screen** it writes an FBX mesh in low, medium or high detail (about 0.1, 0.3 and 1 million faces). It opens in Blender and other programs that read FBX 7.4.

- One unit is one metre and Y is up. The scene, the water and the clouds are separate objects, with one material per kind of surface; lit windows and lamps get a glowing one.
- Colours come from a small palette image inside the file, and again as vertex colours.
- With objects selected, only those are exported, each complete, also where the ground hides it. All the detail goes to them, so one ant can be printed as large as a whole scene. The print width is then the longest side. Parts that hang in the air stay, and need supports from the slicer. Select nothing to export the whole scene.
- Rain, falling snow, smoke, flames, beams and glows are not solid, so they are left out. Settled snow stays. Lights and animation are not exported.
- Details smaller than a cell of the grid (1 cm at high detail) come out rough, and the mesh is not closed. Do not print these files.

**For 3D printing** it writes one closed solid, 100 to 300 mm wide, with a flat base and the water as part of it:

| Choice | File | Thinnest part |
|---|---|---|
| Resin printer | STL, millimetres, Z up | 0.3 mm |
| Filament printer | STL, millimetres, Z up | 0.8 mm |
| Colour printer | FBX with colours, real size | 0.8 mm |

- Anything thinner than that is thickened, so ants keep their legs. A wider print keeps more of the true shape.
- A part that hovers up to 5 mm above something gets a small post. Higher ones, such as clouds and birds, are left out, and the page says how many.
- The Lost temple is cut out of its rock without its ceiling.
- Overhangs still need supports from the slicer.

`node tools/export.mjs [scene|all] [low|medium|high|resin|filament|colour] [outDir]` presses the button in a headless Chrome and checks the files.

## Sound

The **Sound** button plays what happens in the scene: waves as they break, the train on its rails, the market, battles, the eruption, birds by day and crickets by night. It is off until you press it. Everything is synthesised in the page.

In Volcano, Mars, Lost temple, City and Saga a narrator also reads the captions. These are recordings, made with the open Kokoro speech model. After editing a caption, run `node tools/narrate.mjs` to record it again; the top of that file says what it needs.

## Looks

The **Look** menu restyles any scene: Natural, Cinema, Storybook, Engraving, Woodblock, Riso print, Pixel art. Press L to cycle, and use Strength to blend a look with the natural picture. To add one, add a line to `LOOKS` in `src/engine.ts`.
