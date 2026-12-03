# ARCHITECTURE.md

Technical reference for caapi. Read [CLAUDE.md](CLAUDE.md) for design authority, implementation, completion and verification policy. The descriptions here identify the current implementation and its technical contracts; they do not authorize changing the intended design. Check the relevant source before editing. In particular, debug scene machinery is not a substitute for integrated spawn points and routes in Worlds.

## What this is

caapi is a voxel game engine set in hyperbolic 3-space, written in D with `-betterC` and built with dub and LDC. One engine has three front ends: `caapi` (Vulkan window: X11 with XInput2 on Linux, Cocoa on macOS), `caapi-headless` (behavior tests, benchmarks, dumps; no graphics) and a browser build (wasm and WebGL packed into the single page `caapi.html`). Worlds and game content come from plugins under `plugins/`.

## Commands

The dflags in `dub.sdl` are LDC-only. A dub that defaults to dmd fails on them, so pass `--compiler=ldc2`.

```

dub build -q -b release --compiler=ldc2                                     # ./caapi (needs glslc, Vulkan, X11, libXi)

dub run -q -b release --compiler=ldc2 -c headless -- tests                  # builds ./caapi-headless and runs every behavior test

dub run -q -b release --compiler=ldc2 -c headless -- tests flat/walk gene/  # the arguments are name prefixes: one test and one group

dub build -q -b release --compiler=ldc2 :web                                # caapi.html and obj/web/check.html (needs lld, and wasi-libc under /usr/lib/wasm32-wasi)

./caapi-headless claims gravity flat/                       # run tests and print every check of a law with what was measured; arguments are topics or test name prefixes

./caapi-headless wiki --out <file>                          # the laws as one Markdown page: a map of the systems, then a linked section for each; all, or by topic or prefix

./caapi-headless --out laws.txt laws                        # run every test and write each law and whether it held, which the law plaques read from laws.txt beside the executable; fails if a plate names a law no test states

./caapi-headless views                                      # run the screenshot scripts without rendering; films does the same for the films

./caapi-headless content-check                              # place every world, check every item can be reached and has uses; what a world lays is sampled from its terrain, its structures near the anchor, the bottom rock under nearby ground vertices and the feet of the dressed grounds it made

./caapi-headless world-digest                               # two lines: the world around its root, then a column under its entrance eight edges down; the default world, or the one --worldgen names

./caapi-headless --worldgen structure city check-repaint    # a dropped tile repaints identically

./caapi-headless --worldgen structure lattice check-forget  # evicted structure state regenerates identically

./caapi-headless --worldgen debug tower check-repaint       # a debug structure goes after the word debug

./caapi-headless --out <file> capture-sample                # play the capture/replay test's session through the window's CaptureWriter and write the capture

./caapi --replay <file> --film <directory>                  # render a capture offscreen, no window needed

./caapi-headless --help                                     # the rest: dumps, censuses, bench-*, biology-tables, content-graph

./caapi --help                                              # --worldgen, --creative, --screenshot <png> <view>, --film, --drive, --record

```

- For the integrated acceptance gates and when to run them, see CLAUDE.md. `world-digest` has two lines: `digest` samples around spawn, and `deep` samples a column under spawn through the crust and into what hangs below it, tiles included. Neither reaches a port. With `--worldgen structure <world>` the same two lines are of that world. A change not intended to alter generation must preserve these samples; they do not establish global order independence.

- The figure constants in `source/shaders/marker.vert` (cube vertex count, parts, sides, bands) must match `source/client/drawing.d`. Check both sides when modifying the representation; do not assume it has an automated check.

- The headless configuration leaves out `source/client/graphics/`, and nothing but `:web` compiles `web/`. A rename is only checked once the application and `:web` build as well.

- The performance policy and before/after measurement schedule are in CLAUDE.md. `bench-gen` and `bench-drive` take `--worldgen` as well; `bench-gen` ends with how many tiles, lines and brushes the blueprint came to hold. Work that cannot be seen (under an unbroken ground, past the fog) is the first thing to examine for unnecessary cost.

- `./caapi --bench-load --profile` is the measure of streaming and needs a GPU. It loads the default world from spawn until it settles, flies six legs paced at 60 frames a second and prints: time and memory to settle, the profile of the main thread and of the workers, the step's phases, how much of the 4 unit ball stayed loaded in flight, how many of the flight's frames ran past 16.7 ms (one line, `flight:`), every mesh against a fresh one once the load has settled and again once the flight has (`meshes checked=`: the count that draws fewer faces than it should has to be 0; after a flight some chunks draw more, the faces against a neighbor whose node was unloaded), the world by distance shell (nodes by content, tiles, faces), and the nodes holding chunks by their nearest ground, above it and below it. The `live/` walls are bound by the step budget (each step uses it up while anything is pending), so they show overshoot, not how much work was done. The bench prints some 30 KB without `--profile` and more with it; a run is compared by its first line (frames and seconds to settle), its `flight:` line and its two `meshes checked=` lines. The main thread's profile includes the bench's own bookkeeping, which runs outside the timed frame: `checkMeshes` while loading and `LoadedAround.count` in flight; discount them when reading shares. Its times drift within a day on one tree, so a change is compared with a build that lacks it run in the same hour, not with numbers from the morning; a change that lives in content or settings is taken out there for the comparison and put back.

- `./caapi --bench-load --from <place>` measures from a named place instead of spawn; `./caapi --help` lists the places (the `LOAD_PLACES` table in `app/scripts/tests.d`). `--brief` prints only the lines two runs are compared by.

- The tests are behavior tests (`app/scripts/tests.d`): scripted play sessions run by `caapi-headless tests`, so rebuild the headless configuration first. Each prints `== name` and a `session:` line, the run ends with `N passed, M failed`, and a test that runs past 120 s ends the whole run with a backtrace. There are no unit tests.

- Every build of the root package first rebuilds all world plugins into `lib/` in that build's type. `caapi` and `caapi-headless` load `lib/*.so` from their own directory at startup, so they run whatever plugins the last build left there.

- `--worldgen` takes `plane <tilt in degrees>`, `structure <world>` or `debug <structure>`, and without it the default world starts; an unknown name lists the valid ones, and a debug structure given to `structure` is refused with where it goes.

- `./caapi --screenshot <png> <view>` runs the view script, writes the PNG to the path given and exits, so a view can be looked at without playing. `views` only runs the scripts; a view that passes there can still face a wall.

- `caapi` reads `caapi.cfg` from the working directory and saves to `saves/<world>-<number>.save`; starting a world continues the newest playable save for that world and mode. User content overrides go in `settings.conf` beside the executable, keyed by mod name.

- The `:webdrive` subpackage builds `obj/web/tool/drive`, which drives the pages in a Firefox started with `--marionette` (`drive play`, `drive check <mode>`), run from the repository root, and ends its session without closing Firefox. Its screenshots go to `.firefox-check/`. Firefox needs WebGL2: on a machine without a display, run it on Xvfb (`Xvfb :99`, then `DISPLAY=:99 firefox --marionette --new-instance --profile .firefox-check/profile`). The game starts at the world picker, so the check page enters its world through `web_enter` (the world's newest save under the page's rules, or a new one), the same `WorldFlow` path the picker uses; `drive play` uses real input: it clicks "new world", the first world and its start button at fixed canvas points (constants in `web/tool/drive.d`, tied to the menu's layout at its window size), then plays. `drive check bench` waits out each 16.7 ms frame like a display would and counts the frames past it; under software GL its GPU times measure the rasterizer, not the game. `drive check lens` takes the rising lens from the creative catalog by clicking at canvas points (defaults in `web/check.js`, tied to the catalog's order) and sets it down.

- There is no linter or formatter configuration. CI (`.github/workflows/pages.yml`) only builds `:web` in release and publishes `caapi.html` to GitHub Pages; it runs no tests.

## Code structure

- `dub.sdl`: the root package with two configurations (`application`, `headless`) and a subpackage per world plugin, plus `web`, `wasm`, `webpack` and `webdrive`. Both configurations compile `source/`, the three gameplay plugins and `app/`. Which source files each leaves out is decided here: graphics and platform code are absent from headless.

- `source/` is the engine. It imports no plugin code but `plugins/api`. Items, recipes and bodies belong to the gameplay plugins, and hidden families, tree shapes and events are named by the mods that define them.

- `source/base/`: what the engine uses in place of druntime and Phobos. `Array`, `HashMap`, `Slab`, `Maybe`/`MaybeIndex`, `Flags`, typed quantities (`units.d`), hashing (`murmur.d`), random numbers (`splitmix.d`), the worker pool (`parallel.d`), the min-heap of work the workers take from and its lock (`heap.d`), crash and hang backtraces (`crash.d`).

- `source/geometry/`: hyperbolic math in the Lorentz model (`lorentz.d`: `Point`, `Motion`, `Normal`) and the honeycomb's tables, computed at compile time (`honeycomb.d`).

- `source/common/`: the engine, free of windowing and rendering.

  - Space: `graph.d` (`Graph`), `view.d` (`GraphView`), `node.d` (chunks, voxels, `ChunkLayout`), `position.d`, `neighbors.d`, `traversal.d`, `raycast/`, `edits.d`, `eviction.d`.

  - `worldgen/`: `generation.d` (a chunk's voxels), `climate.d`, `horospheres.d` (grounds and gravity, and `Footprint`, the shape of the ground flattened around each foot line, rolled per ground; a structure that opens a horosphere with `openHorosphere` makes every node find its grounds and rise choices again (`forgetDiscoveries`), so the forced rise reaches nodes discovered before it ran), `zones.d` (boxes along lines that declare their own down and weight, which `gravityAt` answers with in place of the grounds; structures declare them with `api.zone`), `lineage.d` (the seeds a node inherits from its parents), and the structure pipeline in `structure.d`, `blueprint.d`, `building.d`, `strokes.d`, `store.d`.

  - `content/`: the content graph, its three parsers, mod ordering and the load pipeline (`load.d`).

  - Tables built from content, each with its schema as a D string in the same module: `material.d` (materials, hidden families, groups), `perception.d` (the channels the engine reads, each with its dial in `DIALS` (group, title, range, step and the unit its value is read in), which `viewOf` clamps with and the senses screen draws; a sense per hidden family; presets. Its spectral filters are separate, each a band of its own thing with a centre, a width and a gain: world shapes and surface color (the three octaves in `SHAPE_FREQUENCIES`), the five bands of the color spectrum, and the four noise octaves of texture grain (`GRAIN_FREQUENCIES`); the last two also shift. A material with a `lens` edge to a preset is a lens block: `lensOf` turns the preset into a `Lens`, the map light takes through it (`SpectrumMap`, a 5x5 map of the bands: the preset's spectrum filter, then its eye directions in place of the first three bands) and the hidden families it reveals. `color.d` is the eye: three directions in five dimensions, whose dot products with a color, after the spectrum filter, are what is seen (`BandSeeing`, one column per band, which `ColorMatrix` folds into the 3x3 matrix the shaders take), `look.d`, `worldgen/palette.d` (the terrain's rules, the ground dresses a dropped ground can wear, trees, the tree forms plugins register, and the terrain's numbers: the climate processes' keep and spread, mountain height, water level, soil and rock band depths, tree, plant and vein densities, all fields of the one `terrain` node, which the base mod fills).

  - `character/`: the character controller (walking, flying, noclip, floating where a zone declares a weight under `floating-below`, and with `Kick.able` in its input a jump in the air beside a steep face that pushes off it at jump speed) and its collision sweep. `settings.d` holds the chunk dimension and `CharacterConfig`, the controller's inputs, which has no numbers of its own: the game mod's `settings.conf` gives the body its speeds, gravity, jump and sizes.

- `source/client/`: `world.d` (`LocalWorld`), `streaming.d`, `tasks.d` and `arrivals.d` (background generation), `meshing.d`, `detail.d` (what the world shape and surface color filters read: at each corner of a face, how far the surface stands out of itself smoothed over 2, 4 and 8 blocks and the color of the exposed blocks at those sizes. A value is made from the cells incident to its corner, however many that is, so every chunk sharing a corner gets the same one. It is sampled only for chunks within the filters' range, and the draw list (`graphics/voxels/drawlist.d`) shows it only once every chunk that was due has it), `plugins.d` (finding and loading plugins, and the lists of worlds, debug structures with the parameters of those that take them, rigs that exist to be refused, rising kinds, landmarks, tree forms and void worlds they register), `structures.d` and `tiles.d` (the host side of the plugin `Api`), `sowing.d` (grown structures a world sows over its root ground with `api.sow`: whether a ground vertex holds one is a function of its hash, the ground's heights around it, and what else claims it, and it runs when its vertex's origin node is first looked at), `sights.d` (what a world declares can be found with `api.sight`: a fixed place, a kind of ground, or a rule asked of ground vertices, each searched for from the world's start; and the nearest block of a material), `camera.d`, `arguments.d`, `drawing.d` (the vertex and marker types a HUD hands the renderers), `text.d` and `font.d`, `stencil.d` (the letters a lettered material shows on its faces), `laws.d` (the laws a test run wrote to `laws.txt`, read from beside the executable), `lenses.d` (`PlacedLenses`: the lens blocks among the player's edits, gathered again when `EditStore.revision` moves), and `graphics/` (the Vulkan renderer; `uniforms.d` builds the `Common` block both renderers upload, including `lensUniforms`).

- `source/shaders/`: GLSL shared by Vulkan and WebGL. `spv/` is written by glslc during the application build.

- `source/bindings/`: C files that pull Vulkan, X11 and Linux system headers into D.

- `plugins/api/`: the interface between engine and plugins. `api.d` (`Api`, `Registry`, `Site`, `Material`, `Form`), `content.d` (`Content`, `Manifest`, `Happening`, `Hook`), `binding.d` (content to D structs), `flags.d`.

- The gameplay is three plugins linked into every program (`LINKED` in `app/linked.d`). Each imports the engine and only the plugins before it:

  - `plugins/crafting/`: `items.d`, `inventory.d` (a stack of living things is a bundle of strains; whatever uses a stack takes the strain on top, turning changes which that is, and lifting from a bundle takes the top strain whole), `crafting.d` (stations, recipes, upgrades, insights, planning: a missing ingredient is only planned from recipes at stations the player has), `roles.d`, and the schema `crafting.decl`.

  - `plugins/game/`: `game.d` (`Game`, the whole session, with the extension points `Extension` and `Work`), `clones.d` (recording what the player does as a `Tape`, and the `Clone`s that play it back, each with its own inventory; a clone breaks and places through the same `Game.collectBroken` and `Game.settlePlaced` as the player; a recording is stood out to a whole number of seconds with idle frames of its own step (`Tape.retime`); a spool editor opens a screen that retimes the held spool's loop in whole seconds and copies it lossily; the collating desk copies without loss, `collateSpool`, which takes three blank spools), `dropping.d` (stacks dropped into the world with the drop key or by clicking outside a window: they fly like a thrown block, rest, are picked up within reach after a delay, and are saved in their own section), `play.d` (the names of the events it fires, and `Play`), `mining.d` (break times, the tier a block needs, material titles, and the `mining-tier` of wares: pickaxes are wares, and the best one an inventory holds is the tier its owner mines with, player or clone), `roles.d`, `hud.d` (`Hud`, `Display`), `screens.d` (sheets, machine screens, the menu of saves, the new-world screen, cheats, the senses dials (docked so the world shows beside them) and the map), `input.d` (`Controls`), `bindings.d` (`Action`, `Bindings`, `addAction`), `config.d`, `turning.d` (blocks with a `turns` edge, which become the block it names when used; clones repeat a use), `holding.d` (a block with a `springs` edge falls back to the block it names once neither the player nor a clone holds use while looking at it), `records.d` (gauge blocks, whose readings are computed from their place and the time, and logbook blocks, whose rows are saved in their own section; the instruments caught lying, each once, whose third earns gauge-sense, the outline `Hud.buildMarkers` draws on lying instruments nearby; and the failing part inside a gauge, a lensed marker), `switching.d` (switching cards: the steps content gives a card, followed as blocks near it are turned), `around.d` (the block at a position, the walk from a block through its neighbors that records and cards use, and `blocksWithin`, every block of a set within a distance), `conditioning.d` (how used the body is to each weight in spun places, which scales turnsick and mining, and the worn motion strip), `plaques.d` (blocks that show a law and whether the laws file says it held), `tags.d` (who set each block down and when, which the tag reader tells), `catches.d` (the catches a lock scale has weighed, worked out from play time and the scale's place), `stacking.d` (stacking consoles: noisy exposures that add up to a shape when aligned on the right reference), `storage.d` (chests: blocks marked `container` that hold an inventory's worth of stacks, saved in their own section and emptied into whoever breaks them), `chipping.d` (holding use on rock marked `chips` with a chisel chips a piece off now and then; clones carrying a chisel do the same from their tape), `config.d` (the client's settings and the ranges the settings screen's sliders cover), `air.d` (the air at a place, `airAt`, and where the body is, which also sets how fast a planted strain ripens: a dressed ground's layers by height, plain air inside a zone and on every other ground; furnaces work at its burn factor; its `radiation` adds to breeding's mutation odds and mutates the genes wild things take from the place, its `vapor` is breathed in as a molecule shaped to the content's vital site (as are the `fumes` of the material underfoot), its `catalysis` of 1 stands in for a lab reaction's reagent, and its `fabricated` share of helium is what a public board books as nitrogen; also that board), the glide (zoom) and the wall kick, both of which need a carried glider (`game:glider-role`), `landing.d` (insights learned by standing on a named ground, and the rewards insights earn, an upgrade or an item: walking out onto both moons earns a glider), `finding.d` (the creative map's go-to for everything the world declares), `save.d` (`Section`), `restart.d` (starting a world, and `WorldPick` to `Worldgen`), `session.d` (`WorldFlow`: listing, choosing, entering, retreating from and deleting saved worlds, the same for the window and the browser, which hand it a `SaveStore` for where the bytes live and `SessionHooks` for what each front end adds, such as capture recording; nothing is generated until a world is entered), `clicks.d` (`clickHud`, the one place a click on a screen is decided, for both front ends and the replay alike, and `hudClickOf`, which turns a button number into a click), with `game.decl`, `game.content` and `settings.conf` (the body's numbers).

  - `plugins/pharmacology/`: the biology (`molecule.d`, `pocket.d`, `tape.d` (the BFF machine: a receptor's pocket and the compound in it, or an enzyme's program and a compound, joined as one tape and run; what a run rewrites in a receptor's trigger and brake cells drives the signals, the share of the pocket it rewrites turns the receptor, and what it leaves in the compound's half is the product), `occupancy.d`, `kinetics.d`, `metabolism.d`, `signaling.d`, `genome.d`, `organism.d`, `wild.d`, `breeding.d`, `air.d`), `synthesis.d`, `machines.d`, `drives.d` (onto senses: the signals, each receptor's own answer once it passes `FELT_THRESHOLD`, and harm; `organism.d` also keeps what wear has taken from each receptor, built by how much of its pocket a compound rewrites, and the harm of compounds that settle in the content's `vital-site`), `player.d` (its state on the player and what the player does with it, eating and drinking included: materials that `quench` keep the body watered, which slows wear and adaptation, and ones that `purge` clear every compound), `panels.d` (its sheets, screens and HUD parts), `saved.d` (its save section), with `pharmacology.decl` and `pharmacology.content`.

- `plugins/turtle/`, `plugins/carve/`: helpers compiled into the plugins that use them. `Turtle` wraps `Api` and a `Site`, and `turtle.d` holds what tiles of different plugins have to agree on: `PORT`, `settled`, `strongestAround`, `strongestNear`, `Hashes`, a stair's frame, hand and phase along a line (`flightAt`, `wound`) and the well's tread (`wellTreadAt`, `WELL_TREADS`).

- `plugins/box`, `buildings`, `connector`, `blocks`, `rooms`, `horospheres`: building code other plugins share, each also a mod with content. `plugins/caves`, `lattice`: worlds whose code (`caves.d`, `lattice.d`) the default world also compiles in, with the world and the mod in `plugin.d`; `lattice.d` also holds the void's layers the default world paints and the tile of the maze that hangs under its root (`maze`). `plugins/base`: the base content mod (materials and terrain) and the tree forms its trees name (`forms.d`). `plugins/worlds` is the default world, `worlds`, the one `terrain` names: its content sets `world` on the `terrain` node, `Worldgen.makeDefault` starts the world named there, the world lists put it first, and plane worlds take their root's lineage from the same name. The plugin also registers the treehouse grove (`grove.d`) as a landmark and as the `grove` debug structure, and the finds under its grounds (`finds.d`: crystal geodes, bunkers and labs rolled by ground vertex hash, and ruins and temples on the bottom rock, each set wholly within one edge of the vertical line under its vertex and painted by that edge's tile, for every filled ground the edge tile runs over), and declares what the creative map can find (`sights.d`; the kinds of ground it lists are `worlds-sight` content). `city`, `backrooms`, `library` and `vaults` are the other world plugins. Where a library's stacks have an end (a ground with a crust, as in the default world), the well's last segment is the copy room with the collating desk, posts at the well's mouth say so, and a thread in the library floor runs to the well; the debug structure `copyroom` is that end alone, and the default world keeps the library's bookshelf pass off every vertex straight under a well. `plugins/skies` holds three abstract worlds on a bare ground (`terraces`, `garden`, `trellis`), each also registered as a rising kind that rises from the default world with a connector up to it. `tower`, `crown`, `palace`, `arbor`, `babel`, `road`, `trail` and `fixtures` (the rigs the tests and views name) register debug structures. `plugins/ship` is the Ship: the trunk (`trunk.d`), the tethers (`tether.d`) and the lattice of cabins and pivots (`lattice.d`). Its weight is spin weight, so down in a cabin, a tether and a pivot is the same way and every floor lies across it: a tether is a spoke that climbs from outside a cabin's end wall, against the cabin's down, to the pivot over it, where it comes up through the floor of one arm. A link is a path of 28 edges from pivot to pivot (an arm's edge, seven down, twelve of cabin, seven up, an arm's edge), and `bendAfter`, `onwardFrom` and `backFrom` walk it. The lattice grows pivot by pivot as it is approached, gives each cabin its spin (43 s, or 45 s and lighter) and sends a trunk down from each cabin to a ground of its own. `ship.d` grows a whole Ship from a ground vertex (`seedShip`: the trunk edge by edge, then both ways from its keel); the default world sows it over its root ground, and the debug scene calls it. `rooms.d` is the table of which room is on which deck of each cabin, and what is in it. `moons.d` holds the face tiles of the grounds the trunks drop to: basalt terraces on a Monu (heavy cabins), sandstone spires and towers with a kick-frame on each roof on an Ochre (light cabins), and sulfur vents with blooms on their flanks on the toxic moon; an Ochre tower stands whole inside one corner's quarter of a face, with a stair round its inside up to a hatch in the roof (middle cabins other than the one over the trunk the Ship was sown from); terraces, spires and vents need dry faces, towers stand from the higher of their ground and the plane; Monu and Ochre faces also roll rings of ice over their corners, the ice lenses are cut from. `probeRelief` is in edges and the module works in cells (`reliefCellsAt`). It is shared code that the default world compiles in, with the mod and the debug structure `ship` in `ship-mod`. The palace's halls are shared code (`palace.d`) that the default world also compiles in, with the debug structure and landmark in `palace-mod`.

- `app/`: the programs and the tests. `main.d` (the windowed game), `headless.d` with `worldcheck.d` and `check.d`, `stress.d` (`bench-edits`: many clones walking, mining and placing on open ground, the same clones falling from high above, then many player edits around spawn and the clones again in that clutter, with step times and a digest of every body's final state), `caves.d` (counting the connected cave spaces under a ground, for `cave-census` and the tests), `meals.d` (what one eaten compound does to a fresh body, and the tally over many wild ones, for `wild-census` and the tests), `linked.d`, `script.d` (`Script`), `drive.d`, `capture.d` (`--capture` writes what the window fed the game, with a keyframe wherever a world is entered and the body and camera after each step; `--replay` with `--film` steps a `Replay` through it and renders a PNG each thirtieth of a second), and `scripts/`, the tables of named scripts: `tests.d` (`TESTS`), `views.d` (`VIEWS`), `films.d` (`FILMS`), `drives.d` (`DRIVES`), with shared helpers in `walk.d` and `climb.d`. `claims.d` holds what the tests state about the game: `Topic`, `claim`, `link`, `Place` and `passage` (trips a test made), the ledger of a run and the writers behind `claims` and `wiki`.

- `web/`: `main.d` (the wasm exports, `web_*`, and `WORLD_PLUGINS`, the world plugins linked into the page), `renderer.d` (WebGL renderer), `glue.js` (the JS side: GL, input, storage; implements the imports listed in `imports.syms`), `play.js` and `check.js` (what drives the game page and the check page), `shell.html`, `tool/pack.d` (inlines the wasm and scripts into the pages), `tool/drive.d`.

## Architecture

### Space

Space is tiled by right-angled dodecahedra (12 faces, 20 corners). Each cell is a node of `Graph`, and each node is cut into 20 cube chunks, one per corner, of `CHUNK_DIMENSION`^3 voxels. A `Position` is a `NodeId` plus a `Motion` inside that node; crossing a face mirrors the motion into the neighbor (`Graph.normalized`).

The graph is endless and built lazily. A `NodeId` is a hash chained from a parent's id and the face crossed, starting at `ROOT_NODE`, so the same node gets the same id however it is reached. Live nodes sit in numbered slots that are reused after eviction: `NodeId` and `ChunkId` name things durably, slot numbers and `ChunkSlot` only while the node is loaded.

### Working in hyperbolic space

- Lengths are in units of the curvature radius. The model is the hyperboloid: `Vec4.minkowski` has signature (+,+,+,-), a `Point` has `<p,p> = -1` and a `Normal` has `<n,n> = +1`.

- Distances come out of products as hyperbolic functions: `cosh d = -<p,q>` between two points (`Point.coshDistance`) and `sinh d = <n,p>` from a plane (`PlaneMeasure.sinhDistanceTo`). Where only a comparison is needed, the code compares the products and skips the inverse function (`Thread.rewoundTo`, `isRayApart`).

- `tanh d` is a radius in the Klein chart. The character controller's displacements are Klein vectors in the body's frame: `movedBy` moves the body by `atanh` of their length.

- A `Motion` is a Lorentz matrix stored column-major (`m.c[col][row]`). `inverse()` is the Minkowski transpose, so it is only right for a matrix that still is one: a frame is moved by multiplying on the right and then `orthonormalized()`. A motion can be a reflection (`isMirroring`), and crossing a face is one.

- There are no global coordinates. A place is a node and a motion inside it, and anything remembered across nodes is carried through the faces between them (`Plane.carriedAlong`, `HorosphereRef.across`). Carrying around a loop turns things: `demo/holonomy` walks five equal legs with a right turn after each and ends where it began, facing the way it first faced, after a turn and a quarter.

- What the code calls a horosphere is a geodesic plane. `Plane` holds a unit normal as `up` and `height`, and `distanceTo` is the signed distance from it. The height is that distance at the center of the plane's own node, so code that wants the distance there reads `height` and does not ask `distanceTo` of the origin. The surface at a fixed height above a plane is not a plane and it curves: `flat/curve` checks that a body moving at speed `v` at height `h` falls slower by `v^2 tanh(h)`.

- Far from a plane `cosh` overflows, so `PlaneMeasure` carries the logarithm of its scale (`logCosh`) and changes formula past `LARGEST_DIRECT_SCALE`.

- Space grows exponentially with distance (`demo/growth` checks that the cells within reach more than double with each step), so whatever reaches outward has a named reach or a budget.

- A point far along a line loses float precision. Move to the nearest edge (`forwarded`, then `moveToLevel`) before `columnPoint`, including for route stops.

- A chunk's grid is not a piece of Z^3. Cells are spaced geometrically (`ChunkLayout.gridToCube`, `cellRatio`), so convert with `gridToCube` and `cubeToGrid`, never by dividing by the dimension. Stepping off a chunk does not continue the coordinate either: past the low end of an axis lies the same corner's chunk in the node across that face, mirrored, and past the high end lies another corner's chunk in the same node with its axes permuted (`AxisMap`). Go through `hopCell`, `acrossBorder` or `materialNear`.

### Generation and threads

Nodes and chunks are evicted and made again, so everything generated has to be a function of node identity, the worldgen and the content, never of visiting order or time. Randomness comes from `SplitMix` seeded by the node's `spice()`. The headless commands `world-digest`, `check-repaint` and `check-forget` exist to catch violations. What the player changes is kept apart in `graph.edits`.

Both tile passes, planning and painting, run with `Foresight.provisional`: a worker that needs a ground nobody has made yet makes a temporary one of its own (`GraphView.foresee`, a `HorosphereId` with the provisional bit) and works on, where a `blocking` view would give up and be tried again. `finish` makes no ground for such a pass: the main thread makes the real one for what the pass kept (`madeReal`), and a node's list that names a temporary ground is not stored.

Only the main thread changes the `Graph`. `graph.view` is the owning `GraphView` and creates nodes and state in place. Workers get `graph.threadViews[worker]`, which reads the graph, invents virtual nodes for what is missing and keeps what it discovers to itself; `ThreadViews.finish` merges that back on the main thread. `ThreadViews.begin` empties every view, so a parallel pass is finished before the main thread uses what it was about or another pass begins: what a pass found and nobody merged, the main thread works out again by itself. A worker whose view ends up `isBlocked` drops what the view discovered (`view.forget()`), because lists gathered after the block are incomplete and `finish` would merge them into real nodes; chunk parameters, exposure and tile planning also drop the result and the work is tried again later, and tile runs must not publish incomplete or order-dependent paint (check the current tile-run commit/retry path before changing it). Any new parallel pass over worker views does the same before `finish`. Worldgen code is written against `GraphView` so it runs both ways.

One pass is open across the end of a frame. `WorkerPool.run` is `start` and `join`, and after its chunk update the renderer plans the tiles the next step would paint first, in parallel and joined at once, then starts painting them (`LocalWorld.planAhead`, through the `Grower` hooks `startAhead` and `finishAhead`, which reach `TileWork.startAhead` and `finishAhead`), so the workers paint while the main thread waits for the display. Planning is the cheap half and has to be merged on the main thread before its tasks exist; painting is the costly half. `LocalWorld.joinAhead` joins the paint, merges its views and applies the painted tiles in task order, as `runTasks` would; its time is charged to the step. Tasks are never kept across a step: eviction could free their start slots or forget a dropped tile record a restoring task names. Nothing may change the graph or begin another pass between the two, so `joinAhead` is the first thing in `Game.step`, in the play loop after the wait for the display, in `LocalWorld.update` and in `release`, and the last thing in a render outside a frame loop (`SettledFrame.render` in `app/main.d`, for screenshots and films). Whatever else renders and then changes the graph without a step calls it first.

A chunk is generated in two parts: `ChunkParams.make` gathers what it depends on (structure, grounds, climate), then `generateVoxels` computes from the params alone. `ChunkSupply.streamed` does this in the background under a per-frame budget (`Streamer`); `ChunkSupply.onDemand` does it synchronously, which is what the headless tests use until a script calls `live()`. The budget of a step follows the idle time the front end reports for the frame before (`LocalWorld.paceBy`): it grows by a quarter of what was spare, and once the world has settled for the first time a frame that left too little idle gives the whole shortfall back at once, a step is at most 8 ms (steps overshoot by 4 to 8 ms, and a late frame is a hitch the player sees), and what a step runs past that comes out of the same frame's mesh pass (`LocalWorld.stepOverrun`).

What is loaded follows what can be seen, and three things decide the cost:

- The load reach (`loadRadius` in `source/client/world.d`) is where the fog around the camera hides things (`FOG_FAINT_THRESHOLD`), but never farther than where the open sky's fog leaves `FOG_LOAD_THRESHOLD` of the light. The number of nodes inside a reach grows as e^(2r), so half a unit of reach is nearly three times the nodes: under a short fog the full reach is cheap, in the open the far cap is the first thing that decides cost.

- Every node has a `NodeContent`. A node wholly below the surface of a ground is `deep`: a camera above ground loads it only within the capped reach of the fog under that ground (`deepRadius`), a camera that is itself under a ground loads it as far as everything else, and it is never painted ahead. A node wholly above everything a ground near it can fill, with no building, is filled as air in one step (`Streamer.fillAir`). The two proofs are `probeBuried` and `probeClear` in `horospheres.d`. They are exact, from the relief of the 63 nodes that share a vertex with the node (a chunk's relief is interpolated from those), and so they run on workers: in the tile planner and in the parallel pass at the head of the streamer's scan. On the main thread only the loose `probeDeep` runs. A slack in place of the exact span lets the whole underground through. What the proofs find is kept on the node (`Node.exposure`), so a node is judged once however often it is planned or scanned.

- Tiles. An edge tile that paints nothing is a bit on its node (`NodeStructure.blankEdges`), not a record, and a world's `edgeCeiling` lets the engine skip edges its tile can never paint. Painting ahead plans only about as many candidate nodes as its task budget can take (`TileWork.candidatesFor`), because a planned candidate that does not fit the budget is planned again the next frame. Its allowance of time and candidates is larger while the first nearby set is being built than in flight (`LocalWorld.paintAllowance`, `paintCandidates`): ahead is the parallel way to do what the scan otherwise does a node at a time, and a spawning player is not flying. The scan paints ahead of itself as well: at a node nobody painted it hands that node and the unpainted ones after it in its window to the painter in one pass, while the step has the time (`Streamer.paintFrom`). Live tile records are chained from the node whose face, vertex or edge they belong to; the evictor drops them when its sweep finds that node outside the nearby set, and a node with live tiles is not evicted. A risen ground's face tile is asked for by every node within `RISE_REACH` of its plane, far above and below it, unless the world gave that ground's tile a reach (`api.tileReach`, or `above` and `below` on a `RisingKind`): then only a node within that many cells of the plane and `REACH_AHEAD` more, or on the foot line, asks, and a tile that paints into a node past that is refused. Most of the brushes a session holds belong to tiles far from the camera that were asked for from the sky over their ground, so a ground whose tile is low says so. The margin is a look-ahead and not slack: with none, a tile is painted in the very frames its ground comes into reach, and flight has more late frames than with no reach at all.

Chunk and building requests wait in two `WorkHeap`s keyed by the hyperbolic cosine of their distance from the camera, and a worker takes from whichever heap's top is nearer. The streamer re-keys both as the camera travels and drops fresh-chunk and building requests that fell out of range.

Under any ground the fill is soil over the climate's rock bands with ore veins, the same under a built ground as under terrain (`underAt` in `climate.d`). A ground with a crust ends there: below it nothing is generated but what tiles paint, and its underside swings with relief (`UNDERSIDE_SWING`). A ground that also has an abyss is rock again from `BOTTOM_GAP` below its abyss, swinging with relief by `BOTTOM_SWING` (`Crust.bottom`, `bottomOf`, `isHollowAt`), so the open under a crust is a bounded band and the deep below it is rock; the chunk fast paths ask `isBelowBottom` and `isSolidBand` as well. A crust can have a thick and a thin number, and then its thickness is a field: a slow climate value (`shield`) read where the cell is, turned into a thickness by `crustAt` in `horospheres.d`, which is the only place a thickness is computed. The field lives in space and is not projected down from the ground, so under a thin roof the deep is masses of rock with open void between them. The chunk fast paths (`isClearOf`, `isFullOf`, the uniform and deferred fills) each ask `isBelowCrust` or `isWithinCrust` with the chunk's thickest and thinnest possible crust, so a new fast path has to as well; a chunk whose shield range crosses a threshold cannot be proven whole and is generated cell by cell.

### Plugins and structures

A plugin exports one entry function, named by `ENTRY` in `plugins/api/api.d`. The number in that name is the plugin ABI version: a library without exactly that symbol is skipped. Whatever changes the layout of `Api`, `Registry` or `Risen` raises that number, and new `Api` and `Registry` members go at the end. The entry gets a `Registry` and uses it to declare its mod `Manifest` and to add worlds, debug structures, rising kinds, landmarks, tree forms and void worlds. A void world (`registry.addVoid`) is a function that fills one edge in the open under a crust; a world's edge tile hands an edge to one by the tag of its name (`api.paintVoid`), and the default world names its layers' void worlds in content (`worlds:voids`), so a mod can put a void world of its own under it. The lattice registers its passes this way (`lattice:hang`, `drift`, `branch`, `stars`, `colossus`). Natively each world plugin is a shared library found in `lib/` beside the executable. The wasm build links them all in statically, from the hand-kept list `WORLD_PLUGINS` in `web/main.d`. A new world plugin therefore needs a subpackage and a `preGenerateCommands` line in `dub.sdl`, and an entry in that list. The gameplay plugins (`crafting`, `game`, `pharmacology`) are linked into every program instead, from `LINKED` in `app/linked.d`, and are entered before the libraries are loaded.

Shared building code (`box`, `buildings`, ...) is a `sourceLibrary` compiled into every plugin that depends on it, next to a `<name>-mod` library holding only `plugin.d` and the mod's content. Each dependent plugin gets its own copy of that code's `__gshared` state and has to fill it by calling the library's `resolve*` from its own `Manifest.resolve` (see `plugins/tower/plugin.d`).

A world (`registry.add`) is a place to play in: the world menu and `--worldgen structure` list worlds and nothing else. A debug structure (`registry.addDebug`) is one building, a piece other structures build, or a test rig; `--worldgen debug`, the scripts (`Script.structure` takes either), `api.build` and the world menu under creative rules reach it. The menu calls it a scene: a `WorldPick` is a world or a scene and its number, and a session in a scene is never saved. `content-check` places both. Caves under a world are such a piece: a world that wants them calls `build("underground")`, which the `caves` plugin registers. This describes the registry and debug fixtures, not the intended player-facing spawn-point contract in Worlds.

A debug structure with choices is registered with `addParametric` and gets them through its data. A rig that exists to be refused uses `addRefused`: it loads by name and is never listed. `probeBalance` is the room over a ground, limited both by the ground below and by any ground risen from it.

A world is a `Structure` function called once with an `Api` (a table of function pointers) and a `Site`, a frame on the honeycomb that it moves with `forward` and `turn`. It paints boxes of cells, queues further structures with `place`, and registers tile callbacks and horosphere kinds. A box is painted one of three ways: `paint` goes over whatever is there, `fill` takes only cells the ground generated as air, and `replace` takes only cells it generated as solid, which is how a cave's floors and formations stop where the rock stops. `StructureHost` in `source/client/structures.d` implements the `Api` for world and placed structures, recording into the graph's `Blueprint`; queued structures run as the graph grows deeper, and a node's `Building` is derived from the blueprint before its chunks generate. `source/client/tiles.d` implements the same `Api` for tile callbacks, which run in no fixed order and so may not `place`. Several calls are only allowed from the world's own structure. A refused call becomes a `StructureProblem` that stops the world from starting.

Tiles are the unit everything endless is made of, and three facts about them decide how plugins share a place:

- A face tile belongs to a ground kind. A world may register several edge tiles (`api.tileEdges`, once per tile); an edge task runs each in the order they were registered, and each runs once for the root ground and once more for each filled ground near its edge, with `Risen` (`tag`, `form`, `hasRisen`) saying which, so one callback serves the caves under every ground (`runOverGrounds` in `tiles.d`). A world whose edge tiles only work at or under the ground says so with `api.edgeCeiling(cells)`, one ceiling for all of them: no edge tile is then run along an edge whose two ends are both higher than that over every ground it would run over, which is most edges there are.

- A site's hash is asked for its vertex, face, edge or line (`SitePart`); every edge of one straight line of edges answers the same line hash, which is how something endless along a line (the void's girders) is chosen from one edge's tile.

- Placed structures paint first, and tile paints go over them in an order set by the tile's hash. Two tiles that could paint the same cells therefore decide from hashes alone who paints (`probeOwner`, `settled`), or keep out of each other's cells.

- Anything centred on a ground vertex is painted by the vertical edge tiles there: the upward edge at or above the plane, the downward edge below it, and what is below must be symmetric, because the two may see the quarter mirrored.

- A tile draws with a pen only inside its own column. A stroke that reaches a node which never asks for the tile is in that node's building only if the tile was painted before the building was made, so the node's voxels depend on the order of painting, and nothing checks it. A pen starts within an edge of where it draws: move the turtle by whole edges first. The one exception is a foot tile given a spread (the last argument of `api.foot`, or `RisingKind.footSpread`): a share of its ground's rise. Every node between the two grounds within that share of the rise, plus a node's radius, of the foot line asks for the face tile that owns the foot (`isWithinFootSpread`, `visitFootOwner` in `tiles.d`), so the foot tile may draw that far out. The connector's straight flight uses it, and draws with `Drawing.limbBuilt` (`api.limbBuilt`, `StrokeForm.built`): a solid stroke laid after the box paints instead of before them (`generateStrokes(StrokeLayer.overStructure)` in `generation.d`), so what is built through other structures, such as the flight through a city's buildings, cuts through them.

- A pen lays a route stop where it stands with `Drawing.stop` (`api.penStop`): the host finds the corner chunk the pen is in and makes a site there whose x axis is the cube axis nearest the pen's heading, so the body that enters a route starts behind a first stop that points the way to go (`siteSpotOf` in `structures.d`).

- Before using a glowing material, check it is not hidden in a family: a hidden material draws nothing for an undosed player.

- A port is how they keep out. `api.ports(odds)` rolls ports per ground vertex, `api.portRule` gives one ground a rule of its own (the engine still rolls first, against the largest share the rule can take, and asks the rule only about the vertices under it, with a site that lies in the ground; a rule that rolls is refused), and `probePort` asks; a tile leaves the `PORT` cells each way around a port open from its floor down, and the cave tile sinks a stair well there. `probePort` says no at the world's root vertex, at the foot of a risen ground and where a ground rises, because routes, entrances and connectors stand there.

The world's own structure also says what lies under its grounds, per ground: `KindTag.init` names the root ground and a tag names every risen ground of that kind. `api.under` changes the look and fog below a depth under the ground and `api.underCrust` below a depth under the crust, wherever that is; `api.crust` gives the ground a bottom and `api.thinCrust` a second, thinner one for the thickness to vary between; all in edges. `api.tileReach` says how many cells above its plane and how many below a ground's face tile paints. `probeCrust` tells any structure or tile how far below the ground plane the rock ends at a site, swing included, and answers infinity for a ground with no crust without touching the graph; `probeBottom` likewise tells how far below it the rock starts again at the bottom, and answers infinity for a ground with no abyss. Tiles are planned in every node down to the bottom (`probeBelowBottom` asks `isWhollyBelowBottom`), so a tile can build on the bottom rock; only nodes wholly in the rock below it plan none. What the caves under a ground are is content too: a `caves-stack` names a ground's tag and lists layers, each a depth in edges and a `caves-theme`, and a theme names how its formations are made; a stack marked `over: risen` holds only for a ground that rose (a world's root can carry the same tag as its risen grounds), and a ground with no stack takes the caves' `open` or `sealed` default by whether it is terrain or built. A `connector-ground`'s `bridge` is `built`, `hidden` or `none`: a stair to a `hidden` ground (vaults) is always the hidden style, a `none` ground gets no connector, and nothing rises by a connector from a ground that is not `built`. A ground kind's connector is its foot tile (`api.foot(tag, tile, data, size)` for a kind the world gives, the `foot` fields of a `RisingKind` for the others; the connector's is `connector.footTile`): the engine runs it in the same task as the face tile whose face owns the risen ground's foot vertex (`runFoot` in `tiles.d`, by the same lowest-face-hash rule as `api.probeOwns`), right after that face tile, so the stair is painted over the ground's own cells and never under them, and a new ground kind cannot forget it. The city still builds its connectors from its lots (`blocks.risenRootAt`).

A ground can also hang. `api.hanging` gives a bare kind with the number of edges it hangs, and the tag of the ground it hangs under; only the root hangs one, because only the root's rising list is asked by every node, however deep. It is rolled per vertex like a rising kind, and its plane is the one perpendicular to the vertical line through the vertex that many edges down, facing up toward the root (`risenHorosphere` turns the tower down). It fills nothing, nothing rises from it, it flattens no relief and has no foot line or connector. A node looks for it only when the root lies close enough above for the plane to be within `RISE_REACH` (`isAboveHangingReach`), and asks for its face tile on its own side of the midway between it and the root (`probeRisenSide`). It takes no part in the weighing of grounds for gravity: it holds a body only within `HANGING_HOLD` over its plane (`heldByHanging`), so a body standing on it walks it and one that falls off falls on under the root's pull.

A bare ground may be given a bottom with `api.abyss` without a crust, and a hanging one needs one, or every node under it would go on asking for tiles.

### Content

Everything a mod defines is data in one content graph (`source/common/content/`), assembled at startup from three texts each mod embeds with `import()`:

- `<mod>.decl` is the schema: `kind`, `extend` and `type` declarations, fields with ranges and defaults, edges with a cardinality (`one`, `optional`, `many`, `some`, `n..m`). An `extend` that declares an edge again adds target kinds to it. The engine's own schemas are D strings in the modules that read them (`material.d`, `perception.d`, `worldgen/palette.d`, `content/content.d`).

- `<mod>.content` is the data: `kind mod:name { key: value  edge -> target }`, with `?->` for optional edges, and `remove` and `unlink` to change what earlier mods defined.

- `settings.conf` is the mod's tunables as `key: value`; nesting and lists flatten to dotted keys.

`loadContent` (`load.d`) runs in a fixed order: engine declarations, then each mod in dependency order, then `freeze` (check against the declarations, drop what does not fit and whatever depended on it, fill defaults), then the engine's `build*` passes that turn the graph into runtime tables, then each mod's `resolve`. A mod whose dependencies are not met, or whose `resolve` reports a problem, is refused along with its worlds. Content problems go to stderr as `content from '<mod>': ...` and refusals as `<plugin file>: ...`.

Names are `mod:kebab-name`. `plugins/api/binding.d` fills D structs from content by reflection, mapping camelCase fields to kebab-case keys (`content.bound!T(name)`, `content.settingsOf!T(mod)`). A `Material` is the ordinal of a `material` node in a `ubyte`, with `engine:air` as 0, so there are at most 256. A plugin that needs a specific block or item names a role (`game:beacon-role`, `pharmacology:bench-role`, ...) that a mod fills with a `fills` edge.

Three things the engine takes from mods instead of naming them. A `hidden-family` is its own sense: `Perception` holds a level per fixed channel and one per family, a `Sense` names either, and a preset's `sets` edge may point at a channel or a family. A tree's `shape` is the name of a `Form` a plugin registered with `registry.addForm`: a function from a cell of the tree's frame to wood, heart, leaves or nothing. And what happens in a session reaches the mods' hooks as a `Happening`, an event name and a subject name; the game plugin names its events in `plugins/game/play.d`.

### Game, scripts and front ends

`Game` (`plugins/game/game.d`) holds one player's whole session and `Game.step(FrameInput, dt)` advances it. `app/main.d`, `web/main.d` and the scripts all drive that one function; the front ends add input, rendering, saving and the HUD around it.

The game names no plugin above it. What pharmacology adds to the player goes through the game's extension points: `Extension` (hooks on attach, step, feel, break, place, use, aim and more, with the plugin's own state in a guest slot of `Game`), `Work` (queued work that is not a recipe; the plugin that queues it writes it into its own save section and puts it back with `Game.requeue`, which keeps the queue in the order things were queued), `Display` (what the HUD asks a plugin to draw), the sheet and machine-screen lists in `screens.d`, `Section` (a named part of the save) and `addAction` (a key binding with what to do when its key goes down and comes up). Bindings are built at run time, after the plugins have registered, by `Controls.make()` and `ClientConfig.make()`.

A script is a D function `void name(ref Script world)` listed by name in a table in `app/scripts/`. `Script` (`app/script.d`) is its API: pick a worldgen, hold keys, `wait`, `look`, then `world.check(condition, format, ...)`. Tests, screenshot views and films are all scripts; `caapi --record <file>` writes a played session out as a script body. A view that should show a tooltip names the control the cursor rests on with `world.hover(kind, index)`. To add a behavior test, write the function in `tests.d` and add a `NamedScript("group/name", &fn)` row to `TESTS`. A script that needs a place the world rolled asks the engine for it and goes there with `game.placeAt`: `walk.ensurePort`, `walk.ensureLastFlat`, `walk.ensureNearest` (a block of a material: it searches the cells around a place, then rings of places around it, because the cell visitor it uses never looks past the 64 nodes nearest its origin), `firstOf` in `views.d`.

`ui/fits` measures every screen. A new screen goes in it.

A check that states what the game does is written as a claim: `world.claim(Topic.x, "The law, as one full sentence.", condition, Measure.of("label", value), ...)`, or `world.link(Topic.from, Topic.onto, ...)` when one system acts on another. A claim fails its test the way `check` does, and every check is also kept with its measures, pass or fail. Nothing else is registered anywhere: `claims` prints the checks of a run, and `wiki` writes them as one Markdown page that is a graph. The topics are its nodes, each a section, and every `link` is an edge, listed in both sections with a link to the other. The page opens with a map (a Mermaid flowchart and a table), puts the measures of each law in a table with one row per check, and ends with the topics and tests that state nothing. All of it is computed from the run. An argument that is neither a topic nor the start of a test name is refused with the list of topics, and naming a topic runs every test, because only a run shows which tests state laws about it. A new `Topic` needs a title in `titleOf` or the build fails; the title may hold only letters and spaces, because the section link is made from it. A law may say no more than its condition checks, because the page presents it as verified.

A sense reaches the shaders only through the `Common` block and the post pass, so an effect's numbers belong in `ViewEffects`, not in a shader constant.

Lens blocks act only on the rays through them. The `Common` block carries the nearest `LENS_CELLS` placed lens cells: each cell's six faces as planes in the nearby frame (in the Klein chart a cell is convex and flat-faced and a ray from the eye is a straight segment, so the test is exact), the element it belongs to (touching cells of one cut act once), its map and what it reveals. `lens.h` is the one place the shaders test this: the voxel shader carries the light's five bands through each element the eye's ray crosses, farthest first, before the eye's `body_seeing`, and draws a hidden material it would not draw only where a crossing lens reveals it; the marker shader draws a `lensed` marker only there. `uniforms.d` and `common.h` must agree on the block's layout, and the web glue sizes the buffer from what the renderer passes.

The Vulkan and WebGL renderers share the GLSL in `source/shaders/`. The application build compiles it to SPIR-V with glslc (one `preBuildCommands` line per shader in `dub.sdl`); `web/renderer.d` rewrites the same sources at compile time, swapping the `#version` line and expanding `#include` from its `SHADER_HEADERS` list.

## Style

These conventions apply to new and changed code. Do not use unrelated discrepancies to justify unsolicited rewrites.

### Language and layout

- betterC: no GC, classes, exceptions or Phobos. The C library comes through `core.stdc`, containers from `source/base/`, and whatever owns memory has a `release()` that its owner calls.

- The D sources carry no comments. Names and messages do that work.

- The first line is `module path.matching.file;`. Imports are selective, one line per module, with the names in ASCII order (capitals first). The `core.*` lines come first, then the rest in order of module path.

- 4 spaces, K&R braces, every `if` braced, one statement per line. A statement is not wrapped to fit a line length; only table literals span lines.

- No ternaries, no `continue`, no `auto`, no `++` or `--` (`x += 1`).

- Every local states its type. Only `foreach` variables are inferred.

### Control flow

- A loop ends through its condition, or by returning the function's answer. `break` only closes a `final switch` case.

- A search is `while (index < n && !matches(index)) { index += 1; }` followed by a comparison of `index` with `n`.

- A function that returns a value is an `if / else if / else` chain in which every arm returns.

- An enum is consumed by `final switch`.

- A guard is written negated, as in `!(dt.value > 0)`, so that NaN lands on the refusing side. That only works on the float: `Quantity.opCmp` answers 0 for NaN, so on a typed quantity `<=` and `>=` are true for NaN and `<` and `>` are false.

### Types

- State is typed. A two-way choice is a `: ubyte` enum (`Footing`, `SkinRule`, `Readiness`), never a bool parameter or a bool field; `Maybe.exists` is the one stored bool. A set of marks is `Flags!E`, `Bits` or `IdSet`. `Maybe!T` and `MaybeIndex!T` stand where sentinels would. An id is a one-field struct (`Station`, `Material`, `HorosphereId`), not a bare integer.

- A quantity with a dimension is a `base/units.d` type (`Length`, `Time`, `Speed`, `Rate`, `Ratio`, `Angle`) when it is a constant, a field or a parameter in character, biology, crafting or game code, and `.value` appears only where the number enters plain math. Vectors are `Vec3!float`. Worldgen geometry (`climate.d`, `horospheres.d`, `plane.d`) and the test scripts compute in bare floats.

- A small bounded set is a fixed array with a count, and its capacity is a named constant (`Body`, `Genome`, `PlaneSet`, `Grounds`).

- Constructors are `static make`, `of`, `ofX` or `fromX`, and "none" is `T.init`. Struct literals are positional, so adding or moving a field means checking every literal of that struct. Sparse structs (`Note`, `UiAction`) are filled with `{field: value}`.

- Large values are passed `ref const`, and a method that does not change its struct is `const`.

### Names

- `PascalCase` types, `camelCase` functions and fields, `UPPER_SNAKE` constants. Words are written out wherever a name is visible outside a function. Locals may be short (`dt`, `rng`, `k`).

- A tunable number is a named `enum` constant that states its type. It sits near the top of its module or, in the test scripts, just above the test that uses it. Tables are `immutable`.

- A bound is named `MOST_` or `LEAST_`, and the helpers are `lowerOf`, `higherOf` and `clamped`. The words max and min are not used.

- A hash salt is a hex constant named `*_SALT`.

- Function names follow a grammar:

  - `xOf`, `xAt`, `xNamed` and `xFor` are lookups.

  - A past participle (`rotated`, `clamped`, `crossed`, `leveled`) returns a changed copy, and `withX` returns a copy with one part set.

  - `isX`, `hasX` and `canX` are predicates that change nothing.

  - `ensureX` may create nodes or compute and store state on demand. A plain lookup such as `stateAt` asserts that the thing already exists.

  - `probeX` is a yes or no question that is allowed to compute or create state to answer.

  - `declareX` loads a schema, `buildX` turns content into runtime tables, and `release` frees.

### Numbers

- Stepping is exact in the step size. `advance(step)` uses the closed form (`Body.advance`, `Signaling.advance`, `groundMove`), so one long step and many short ones agree, and a test checks that (`flat/timestep`).

- What can be computed at compile time is (`rotationTable`, `halfPoints`, `channelNames`), and a `static assert` ties together tables that must agree.

- A count of things a player holds or needs (a recipe's inputs, a yield, what a fall costs) leans to a power of three where the number is otherwise arbitrary: three wood, not four. It is a lean and not a law, and it is about items, never the world's sizes.

### Errors

- What a user or a mod can get wrong is reported as a value with a full-sentence message (`StartupError`, `StructureProblem`, content problems through `graph.report`, `Script.check`). The message is written where it is reported.

- A player action that can be refused returns bool and posts a `Note`.

- Asserts are for invariants, and they halt.

- Text is formatted printf-style. A slice goes in as `%.*s` with `cast(int) s.length, s.ptr`.

### Tests

- Test code stays out of the engine and the plugins: behavior tests are in `app/scripts/`.

- `world.check(condition, format, ...)` prints its message only when the check fails, after `script error: `, and a passing run prints nothing about it. The newer checks say what went wrong and give the measured numbers; a good number of older ones state the expectation instead ("spawned walking").

- Collision only sees solid cells that have an exposed face, so a body put inside uniform rock falls through it. A script that needs to know whether a place is rock asks `SolidProbe`, as thrown blocks do (`solidCellsAt` in `tests.d`), and does not judge by whether the body stays still.

- Where the model predicts a number, the test derives the prediction and checks against it instead of a recorded value: `flat/curve` (`v^2 tanh(h)`), `demo/holonomy` (a quarter turn).
