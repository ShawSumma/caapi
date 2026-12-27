# ARCHITECTURE.md

caapi is a voxel game in hyperbolic 3-space, written in D with `-betterC`,
built with dub and LDC. One engine has three front ends: `caapi` (Vulkan
window), `caapi-headless` (tests, benchmarks, dumps) and the browser build
(wasm and WebGL in one page). Worlds and content come from `plugins/`.

## Folders

- `app/`: the programs, the checks and the scripts (tests, views, films).
- `contract/`: the boundary between engine and plugins.
- `plugins/`: gameplay, worlds and shared building code.
- `source/`: the engine. It imports `contract/` and no plugin.
- `tool/`: the parallel builder. `web/`: the browser front end.
- `build/`: everything generated: executables, `lib/` (plugin libraries),
  `obj/`, `tool/build`, `web/`, `caapi.html`, `screenshots/`.
- `wiki.md` is generated from the laws the tests check, and the README links to it.
  Correct a sentence in the test that states it, then write the page again.
- `caapi.cfg` in the root holds the client's settings.
- Saves, F12 pictures and a player's circuits are in the user's data folder
  (`dataPathOf` in `source/client/system.d`), under `saves/`, `screenshots/`
  and `circuits/`.

## Commands

Run from the repository root. The dflags are LDC's, so dub always takes
`--compiler=ldc2`.

```
dub build -q --compiler=ldc2 :build                  # the parallel builder, once
build/tool/build headless                            # build/caapi-headless
build/tool/build application                         # build/caapi, shaders included
dub build -q -b release --compiler=ldc2 :web         # build/caapi.html, build/web/check.html

build/caapi-headless --brief tests [prefix ...]      # behavior tests
build/caapi-headless --brief views [prefix ...]      # run the view scripts, no rendering
build/caapi-headless --brief films                   # the same for the films
build/caapi-headless claims [prefix|topic ...]       # each check of a law, with its numbers
build/caapi-headless --out wiki.md wiki              # rewrite wiki.md from a run of every test
build/caapi-headless content-check                   # every item reachable and useful
build/caapi-headless world-digest                    # hash of the generated world
build/caapi-headless check-order                     # same places in any visiting order
build/caapi-headless --worldgen world city check-repaint
build/caapi-headless --out <file> save-view <view>   # a save standing where a view does
build/caapi-headless --help                          # the other checks, censuses, dumps, benches

build/caapi --screenshot <png> <view>                # render a view
build/caapi --screenshot <png> --save <file>         # render where a save stands
                                                     # both name what lies straight ahead
                                                     # and take --set <name>=<value>
build/caapi --film <directory> <film>                # render a film
build/caapi --bench-load --brief [--legs N]          # load, flight and frame times
build/caapi --help
```

- `--worldgen` takes `world <name>`, `scene <name> [choices]` or
  `plane <degrees>`. Without it the default world starts. `build/caapi --list`
  prints every name.
- The builder compiles in 8 batches at once and does nothing when the
  executable is newer than its sources. It builds the world plugins first.
- A change to shared plugin code needs every library that compiles it rebuilt,
  so build a root executable, never one library.
- Headless leaves out `source/client/graphics/`, and only `:web` compiles
  `web/`. A rename is checked once all three build.
- A change meant to leave generation alone leaves `world-digest` alone.
- Bench times drift within a day. Compare against a build measured the same
  hour, over a few runs.
- A full test run starts one process for every two cores (`app/running.d`), and
  the game uses at most 16 (`MOST_CORES`). Each process runs many tests in turn,
  each in a `Game` of its own.
- `pages.yml` builds `:web` on every branch, then publishes the newest page of
  each branch that still exists: `play.html` for the default branch,
  `<branch>.html` for the others.
- A page lasts 90 days without a push. The default branch is rebuilt monthly.
- `build.yml` builds every platform and runs the checks. Its Linux job runs the
  tests through `wiki`, so the same run makes `wiki.md`.
- `release.yml` is started by hand, on a commit whose `build.yml` run passed. It
  builds nothing: it packs that run's downloads with its `wiki.md` into a draft
  release, whose tag is made when the draft is published. The version is
  `VERSION` in `source/client/arguments.d`.

## Space

- Right-angled dodecahedra tile space. Each is a node of `Graph`, cut into 20
  chunks, one per corner, of `CHUNK_DIMENSION` cells a side. A `Position` is a
  `NodeId` and a `Motion` in that node.
- The graph is endless and built lazily. A `NodeId` is a hash chained from the
  parent and the face crossed, the same however the node is reached. Slots are
  reused after eviction, so only ids are kept.
- Lengths are in units of the curvature radius. The model is the hyperboloid:
  signature (+,+,+,-), points at -1, normals at +1.
- `cosh d = -<p,q>` between points and `sinh d = <n,p>` from a plane. `tanh d`
  is a radius in the Klein chart, where the controller's displacements live.
- A `Motion` is a Lorentz matrix by columns. `inverse()` is the Minkowski
  transpose, so a moved frame is `orthonormalized()`. Crossing a face mirrors.
- There are no global coordinates. What is remembered across nodes is carried
  through the faces between them. Carrying round a loop turns it.
- What the code calls a horosphere is a geodesic plane with a height.
- `cosh` overflows far from a plane, so `PlaneMeasure` keeps a logarithm.
- Precision fades far along a line: move to the nearest edge first.
- A chunk's cells are spaced geometrically. Convert with `gridToCube` and
  `cubeToGrid`, and step off a chunk with `hopCell`, `acrossBorder` or
  `materialNear`.
- `BlockShape` picks the spacing: even volume, or less squeezed so that edges
  are nearer in length. It is part of the `Worldgen`, since the land is laid on
  it. New worlds take it from the settings and a save keeps its own.

## Generation and threads

- Everything generated is a function of node identity, worldgen and content.
  Randomness is `SplitMix` seeded by a node's `spice()`. Player changes live
  apart, in `graph.edits`, each with the material it replaced.
- Only the main thread changes the `Graph`. Workers read through
  `graph.threadViews`, invent virtual nodes for what is missing, and
  `ThreadViews.finish` merges what they found. A view that blocked is
  forgotten and its work tried again. The main thread searches for risen
  grounds the same way (`settleRising`), so the search leaves no nodes behind.
- A chunk is made in two parts: `ChunkParams.make` gathers what it depends on,
  then `generateVoxels` computes from that alone. The chunks of one node are
  planned by one worker (`NodeRun`), so its climate ring and trees are made
  once. A view remembers the planes it carried to a node (`planes`).
- `ChunkSupply.streamed` generates in the background under a frame budget.
  `ChunkSupply.onDemand` generates synchronously, as tests do until `live()`.
- `LocalWorld.update` runs in order: join the work left open across the frame,
  paint tiles, advance the nearby set, stream, evict, settle light.
- Painting tiles and meshing stay open across the end of a frame. Whatever
  changes the graph outside `Game.step` calls `joinAhead` first.
- Whenever something is left to load, the time left in a frame goes to it
  (`client/spare.d`): the main thread streams, settles light, or helps a
  worker's job.
- `TileWork` plans a batch of tiles, then paints it, in the background. Two
  batches can be open at once (`PaintLane` in `tilelane.d`), so one is painted
  while the other is merged and the next is planned, each through its own
  views. Batches are merged in the order they were started, in slices of a
  frame. A node whose tile is still in the older batch waits for it
  (`Covering.leans`). Tiles that hold a connector go first, being the slowest,
  and edge tiles are painted several to a task. Dropped tiles are restored in
  the background too.
- The blueprint's tables are held in blocks that never move, and its maps are
  rebuilt a few entries at a time, so growing one never stops a frame.
- Terrain is laid by blocks of cells. Bounds on a block's climate and planes
  settle whole rock and clear air without looking at each cell.
- Modules compile separately, so a small function called per cell carries
  `pragma(inline, true)`, or LDC cannot inline it into another module.
- Requests wait in heaps keyed by distance from the camera. The scan stops at
  the first node whose tiles are not painted yet, so nothing farther loads
  before it (`scanOnceReady`). Tiles asked for are forgotten when the nearby
  set is replaced, and asked for again from where the camera now is
  (`forgetAsked`).
- Nodes near the camera are scanned first, by distance (`scanNearCamera`). Next
  come the nodes whose chunks keep a near chunk from being lit
  (`addMissingNear`), which joins them to the nearby set if they are not in it.
  The rest follow in the order they were found. The scan starts over when the
  nearby set is replaced or the range grows (`widenedFrom`).
- What is loaded ends at the load radius, which a layer or a world may set. A
  layer is counted from a ground's surface, from its crust or up from its
  bottom (`Below`). Near the bottom the radius is wide, since the rock curves
  up round a body and a short radius shows it in scraps.
  Past `FULL_RADIUS` only nodes that may hold something are followed: land, and
  the surface of the bottom rock (`isAtBottom`).
- Eviction sweeps a share of the slots a step and keeps a debt when behind.

## Land and grounds

- Seven drifts per node, each its parents' mean plus an innovation, give the
  land: relief, heat, wetness, strata, shield and swell (`climate.d`). The
  field is a smooth blend of leans over the nodes round each vertex
  (`nodesAround`), so it crosses node borders. A view keeps the climates
  around a few nodes (`KeptRing`) and the blends of recent chunks, whose bounds
  are worked out only when a chunk is generated (`ensureCubeClimate`).
- A ground is a plane with a kind. The root ground is the world's own; others
  rise from it, drop under it or hang under it (`horospheres.d`).
- A ground's `ground-dress` shapes its relief and chooses its cover, plants
  and great trees. Its crust, thin crust and abyss bound the rock under it. A
  bare ground has no rock of its own, but an abyss gives it a bottom too.
- A `footed` dress reads the land once for each place of the plane, at the foot
  of the line down to it (`ensureFootOf`, `FootClimate`), so nothing of it hangs
  over or floats. Its `terrace` makes levels with cliffs between them, and
  `ramp-share` leaves some of the cliffs as slopes.
- A dropped ground is known, and pulls, to `GROUND_CLEARANCE` over its highest
  land (`knownTo`), so what stands on a high plateau is laid and holds a body.
- Gravity comes from the nearest ground, except inside zones, which declare
  their own down and weight (`zones.d`). Close to an upright ground's trunk it
  points along the trunk. A kind's `crownEdges` widens that pull high up, so that
  what hangs round a crown is level. Where zones overlap, the one declared
  last wins (`isZoneOver`). A finished node whose zones went with a dropped tile
  gets them back when its pull is asked for (`isUnzoned`).
- `burial.d` proves nodes buried or clear, so streaming can skip them.

## Structures and tiles

- A plugin exports the entry named by `ENTRY` in `contract/api.d`. The number
  in it is the ABI version: raise it when `Api`, `Registry`, `Risen` or
  another shared struct changes. New members go at the end.
- The entry fills a `Registry`: its mod manifest, worlds, debug structures,
  rising kinds, tree forms, void worlds and room rules.
- A world is one call with a `Declare` and a `Site`. `Declare`
  says what the world is: ground kinds, tiles, sights, sowings, crusts, looks.
  It holds an `Api`, which paints and probes. Tiles, tree forms and structures
  placed later get the `Api` alone, so they cannot declare anything.
- `paint` takes a `Cover`: `over` overwrites, `intoAir` takes open cells,
  `intoSolid` takes solid ones.
- A ground kind is known by its `KindTag`, a hash of its name. Declaring a tag
  twice or naming one no kind carries is refused. `probeKind` asks first.
- A plugin's `resolve` fills its state from `Content`. Worlds, kinds and room
  rules get that state back, and `Entered` adds the choices of a debug world.
  `Define` is what a mod's `define` step writes with.
- A face tile belongs to a ground kind. Edge tiles run for every ground near an
  edge. `declare.edgeCeiling` bounds how high they paint.
- A ground kind declares how far its tiles paint, rounded up to whole edges
  (`declareTileReach`). A tile that paints further is refused with a message.
- Tiles run in any order, so two that could meet decide from hashes who paints.
  What they compare at a shared vertex allows for rounding, as each reaches it
  in its own frame.
- A cell a sown structure lays stays its own: no ground's tile can take it, with
  a box or a stroke. Every brush and stroke knows who laid it (`LaidBy`), and a
  structure's outrank all tiles (`PLACED_RANK`, `isKeptFrom`).
- Every node a tile's strokes reach must know the ground that owns the tile.
  `penKnown` asks. A foot tile may be given a spread along its foot line.
- A pen draws strokes: `limb` in the rock, `limbBuilt` over structures,
  `limbFilled` in open cells, `limbBoxed` with a box section. `overgrown`
  leaves fill the air over structures. A stroke's
  `Profile` is round, or cut flat: `dome` stands on a flat side and `disc` has
  two. They lie anywhere, off the grid of the chunks.
- What rises at a vertex is remembered by vertex, so `probeRising` answers only
  for a vertex on the ground it is asked over, and none anywhere else.
- A port is a ground vertex tiles keep clear, where a cave well may open.
- `declare.clearings` is a rule that names vertices where the land's plants
  stay away (`isCleared`), so nothing grows through what stands there. The tile
  of a risen ground asks `probeLowerTaken` whether anything stands at a vertex
  of the ground under it: a rising, a port, something sown or a clearing.
- Lamps have tiles of their own (`lampEdges`, `lampKind`, `emitVoid`), which
  must emit exactly the lamp cells their painter lays (`check-far-lamps`). One
  function does both, given a `Pass`: `layLamp` in `turtle` paints a lamp in the
  one and emits it in the other. A
  node asks only its own edges' tiles, so a lamp belongs to the tile of an edge
  its cell's node has: the lamp under a landing to the edge below it.
- `api.room` and room rules say which named place a position is in.
- A room rule or a void's edge rule may ask for a memo, which the engine keeps
  for it between calls (`Memos` in `hosting.d`, `rooms.d`). It is emptied when
  the climates change, a view blocked or the world is left (`Areas.leave`). A
  void's edge rule is also given the seed of the ground it runs for, to key
  what depends on that ground.
- A mod's hook hears what happens in play and answers through `Play`.
- Before using a glowing material, check that no hidden family holds it.

## Light

- A `look` is a named air: the light it gives, a pressure, and what its vapor
  takes out of a look (`common/look.d`). A ground's look is its sky, and the
  layer under it may have a deep air of its own. The light an air sends down on
  things comes from the band between `glows-from` and `glows-to`.
- A sky thins with height over a scale of its pressure over its ground's
  gravity (`scaleUnder`), so it ends sooner over a thin or heavy ground. Red
  reaches higher than blue by `red-over-blue`, which puts a sunset between the
  sky's colour and the stars. The vapor lies lower than the glow
  (`vapor-share`) and reddens the horizon.
- Where a sky is dark there are stars (`stars_toward` in `land.h`). They are
  fixed to nodes near the eye, each set fading in and out as the eye moves on
  (`stars.d`).
- `air.h` sums the light of each band on a surface by its height and facing,
  and the sky along a ray in steps (`air_seen`). The sky is the air
  of the ground the eye is nearest to, and another ground's air joins it as the
  eye comes as near to that one (`skyShare`). Below the void's air the sky fades
  to black, or that air would show overhead as a disc. A band also lights what
  hangs above it from beneath, less with height (`light_beneath`). No rays are
  cast through the cells.
- A surface is lit by the ground nearest to it, and others join as they come
  about as near (`day_on`, `GROUNDS_BLEND`), so its light depends on its own
  place and not on the eye's. Up to 64 grounds are kept (`LandPlanes`,
  `settleLit`), and each chunk is given the eight nearest to it, in `cull.comp`
  and in `groundsLighting` for the browser. The sky and the sea read only the
  eight nearest to the eye (`near`).
- The light field says how much of that reaches a cell
  (`common/lightfield.d`, `client/lightpass.d`). Each open cell keeps its room
  (distance to the nearest solid, up to `MOST_ROOM`), its share of the sky and
  three glow channels. Cells with full room see the whole sky.
- Sky and glow spread from cell to cell, losing `LIGHT_STEP` a cell. Daylight
  falls straight down without loss (`broughtTo`, `light/shaft`). The pass
  runs in stages (room, ring, light) on the workers. A chunk is remeshed when
  its light changes, and a neighbour when the change crosses their border.
- Light is worked out through all its stages for the player's own edits first,
  then for the chunks nearest the camera, then farther out (`LightRank`).
- A chunk is lit only when every chunk around it is known, so the result does
  not depend on the order of loading. Until then it is not drawn, so nothing
  shows dark for want of light (`isLightable`), but it still passes glow on.
- A chunk in a buried node counts as rock until it is generated. Past the
  underside of the crust the buried nodes are open instead, so a chunk there
  waits for them (`deepBeside`). A node found to be past it later has its
  chunks measured again (`opened`).
- Room is measured afresh only where it may have grown, and light only where it
  may have dimmed (`roomLapsed`, `lightLapsed`). Otherwise both only move on
  from what they were. Glow spreads through a chunk only in the channels a
  border brings more of (`channelsBrought`): a sweep forward, a sweep back, then
  only the cells that changed (`Spreading`).
- New chunks are judged on all threads as they arrive (`judgeArrival`). One in
  open air on every side, with no glow beside it, has full room without being
  measured. `light/rocks` checks the light beside the void's rocks, and
  `light/streamed` that streaming ends in the same light as loading at once.
- Meshes carry sky, glow and closed corners per face corner. `voxels.vert`
  combines them with the air's light.
- The eye does not adapt. Every face gets a small dark light, scaled by night
  sight, and loses colour where little else reaches it (`dark_light`,
  `drawn_in_dark`).
- The eye has three directions in five-dimensional colour (`common/color.d`).
- The `terrain` node names the look a ground has when it declares none.
- MODEL.md is the plan for light.

## Drawing

- `Mesher` turns a chunk into quads: `gather` copies the cells around it, then
  `meshGathered` builds. A mesh that lacks a neighbour waits for it
  (`meshpass.d`).
- Chunks are meshed in order of their `Cause`: the player's own edits, which do
  not wait for light, then loading by distance from the camera, then what
  clones and machines changed (`ranks.d`). `setVoxel` is told the cause. A chunk
  keeps its rank until the camera moves, so a pass ranks only what is new
  (`Ranking`). A chunk that cannot be meshed yet is put off (`putOff`) and
  comes back when what it lacks arrives.
- Whatever changes a chunk's cells queues it and its loaded neighbours to mesh
  again, and marks those not loaded to mesh when they return
  (`markAbsentBeside`). A dropped chunk comes back without its laid plants,
  which counts as such a change (`mesh/relaid`).
- Native passes, multisampled: voxels, far lamps and the depth of the water;
  the far field; the compose pass; the water's sheen, the outline and markers.
  Then glare and the post pass.
- Substances can alter the shape of the ground. `Bend` (`common/perception.d`)
  says how far each corner of a block moves, from the heights `DetailSampler`
  (`common/detail.d`) works out. What is drawn, the outline of the block aimed
  at, the body's collision (`character/features.d`) and aiming
  (`raycast/bent.d`) all use it. Where the altered shape leaves a body no room,
  the body stands on the plain blocks for that step (`freed`).
- A ray through plain blocks overlaps a little at the border of a chunk
  (`SEAM_OVERLAP`), so it cannot slip between two (`flat/seams`).
- Texture grain is one tone for each whole texture pixel, or smooth when they are
  off (`Subpixels`). `subpixels_on` in `voxels.vert` counts them along each side
  of a face: the same both ways, or fitted to the sides' lengths so that they
  come out nearly square. The default is 4 along a block, on blocks with even
  edges.
- A material's `noise` names the kind of its grain: a pattern and the share of
  each size of wave (`Pattern` in `material.d`, `grain_shade` in `voxels.frag`).
  `grain` is how strong it is. Grain darkens a colour without graying it
  (`surface_at`). Lined patterns are rolled from the place on the grid
  (`lined_shade`), so they run on from block to block. Layered, streaked and
  planked ones follow the up of the nearest ground. A barked one follows the log:
  the mesher finds the way its wood runs on farthest in the block's own chunk
  (`grownAxis`), so both chunks at a border agree. Planks are
  boards with a tone each (`board_shade`). The views `samplesstone` and
  `samplesgrown` show a row of each.
- The daylight on a face under a sea loses what the water over it absorbs
  (`depth_under_sea`), so deep water hides its bed. The light that wavers on it
  is a function of the place in the chunk that agrees across every border
  (`wavering`).
- A material's `lettering` is written into its texture with the game's font
  (`lettering.d`), so a sign is one block. The mesher turns it upright on the
  sides of the block (`letteringWindow`) and leaves the top and bottom blank.
  On a `writable` material the words are kept for each block (`SignStore`). Up
  to 64 different texts are drawn at once, each on a texture layer of its own
  behind those of the materials (`SignPainter`).
- What a block was made from and what it was dyed with are its `Finish`, kept
  for each placed block (`graph.finishes`) and in each stack. The content kinds
  `make` and `dye` give their light, which the shader multiplies in. A material
  a place lays in one finish of another names it with `laid-make` or `laid-dye`,
  and gives the other when broken.
- A `leafy` material has holes in its texture but hides nothing behind it, so a
  body can be inside one without seeing through the blocks beside it.
- A `faceted` material is drawn as crystal faces inside the block, taking the
  colour of the crystal around them.
- Water is a `clear` material: absorption along the path in water, a Fresnel
  share of the sky, and its own glow. Its surface is drawn on the sea's own
  level, not on the grid's steps (`sea_plane`, `laid_on_sea`). Other water, such
  as a river, is drawn a little under the top of its cells. The mesher marks the
  corners of a face that lie on the open surface (`surfaceOf`). Every face that
  shares such a corner lowers it alike, so a body of water stays closed. A wall
  beside water uses the same marks to tell which part of it is wet
  (`over_water`).
- The `through` attachment sums the water each ray crosses: a face it enters by
  takes its distance away, a face it leaves by or a solid under water adds it.
  The order of the faces does not matter. `veil.frag` dims what was drawn by
  that sum, `compose.frag` adds the sky dimmed by it, and then the water's glow
  and reflection are laid on top (`SHEEN` in `voxels.frag`, `water.h`).
- Nothing stands in for what is not loaded: far land (`farview.d`,
  `farlands.d`, `land.h`) and far lamps (`farlamps.d`) are off (`STAND_INS`).
- Lens blocks act on the rays through them (`lens.h`), in every shader that
  draws the world.
- `shaderchecks.d` reads the GLSL at compile time. The build fails when the
  `Common` block, `face.h`'s layout or a shared constant differs from the D code.
- The browser rewrites the same GLSL at compile time, from the
  `SHADER_HEADERS` list in `web/renderer.d`.

## Content

- A mod is `<mod>.decl` (schema), `<mod>.content` (data) and `settings.conf`
  (numbers). All become one graph (`source/common/content/`).
- `loadContent` declares, adds each mod in dependency order, freezes, builds
  the engine's tables, then calls each mod's `resolve`. Problems go to stderr
  before the tables are built, and refuse the mod.
- Names are `mod:kebab-name`. `contract/binding.d` fills structs from content
  by reflection.
- A material is a byte. A plugin that needs one block names a role, which a mod
  fills with a `fills` edge.

## Engine modules

- `source/base/`: containers, units, hashing, random numbers, the worker pool,
  crash reports. It stands in for druntime and Phobos.
- `source/geometry/`: Lorentz math and the honeycomb's tables.
- `source/common/`: the graph, chunks, edits, eviction, materials, perception,
  colour, content, the controller (`character/`) and generation (`worldgen/`).
- `source/client/world.d`: `LocalWorld`, the loaded world around a camera.
- `streaming.d`, `tasks.d`, `arrivals.d`: background generation.
- `structures.d`, `declaring.d`: the host behind `Declare` and its calls.
- `tiles.d`, `tilepaint.d`, `hosting.d`: the hosts behind `Api` for tiles.
  `tilework.d` and `tilelane.d` run them in batches.
- `sights.d`, `rooms.d`, `sowing.d`: what a world declares can be found, which
  place a position is in, and structures sown over a ground.
- `x11.d`, `win32.d`, `cocoa.d`: a window of each platform with the same calls,
  whose events `window.d` names. `app/session.d` drives all three alike.
- `source/client/graphics/`: the Vulkan renderer.
- `source/shaders/`: GLSL for both renderers. `spv/` is written by the build.

## Gameplay plugins

Linked into every program (`app/linked.d`). `crafting` imports the engine alone
and `game` imports `crafting`. `pharmacology` and `tilt` import both, and neither
knows the other.

- `crafting`: items, inventories, stations and recipes.
- `tilt`: blocks and an item that turn a body's own down.
- `game`: the session. `Game.step(FrameInput, dt)` is the one function every
  front end and script drives. Its own parts register a `System` (what runs
  each step, when a block breaks, when one is placed) in `SYSTEMS`. A field of
  `Game` marked `@(Lasts.world)` or `@(Lasts.run)` is emptied with the world or
  the run. Later plugins add to it through `Extension`, `Work`, `Display`,
  `Section`, `addScreen` and `addAction`. An extension is asked first when a
  held item is used on a block (`offer`), used on the body (`consume`) or
  dropped on another in the inventory (`combine`). `clones.d` plays each
  recording by the time that has passed, so its pace does not follow the frame
  rate (`clone/pace`). `chipping.d` holds the tools that take pieces off a block
  and leave it standing: a chisel for rock, shears for cloth.
- A logic block's rule has three fields: the signal it sends, its worth and the
  condition it waits for (`RulePart` in `signals.d`). `signalscreen.d` writes
  them by typing or by clicking words, and lists each kind of wire with what it
  carries, grayed where none touches. The blocks of a circuit a place was made
  with join in when one of them is used or a block is set beside them
  (`adoptCircuit`). A material's `programmed` edges are the rules such a block
  starts with.
- A circuit can be written as text and built out of blocks from the cheats
  screen. `circuitlang.d` reads the source and can run it by itself
  (`CircuitRun`), which the tests hold the built machine against.
  `circuitwiring.d` turns it into rules on one shared wire: a value that is too
  long for a rule becomes a signal of its own, a table or a memory is read by
  rules of which one holds, and everything kept changes together when a counter
  of ticks comes round (`phase`). `circuits.d` folds the blocks into one chunk
  ahead of the body (`Plan`, `Stand`). The sources are in `circuits/`, and
  a player's own `.circuit` files are read from `circuits/` in the data folder.
- The language has one statement a line, and `#` starts a comment. `in` names
  a lever, `reg` a number that is kept, `ram` a row of them, `rom` a table and
  `let` a value worked out. `name <- value when condition` says what a `reg` or a
  `ram` cell is next, the last one that holds counting. `show value wide n` and
  `lamp condition` put it on blocks, and `pace n` gives each step at least n
  ticks. Values are written as in a logic block.
- `pharmacology`: compounds, receptors, genomes, breeding and wild life. Wild
  plants live as a layer over generated cells, not as edits. Extracts and doses
  are items whose stack names the compound (`Stack.compound`, `doses.d`). A
  press gives drops, 27 of them make a dose, and a tap on a tree that grew
  collects them slowly (`taps.d`). A body holds any number of compounds
  (`Body`), and each is gone once almost nothing of it is left.

Screens in `plugins/game/`:

- `hud.d` is the toolkit and `widgets.d` what screens share: titled windows,
  headings with a rule, sections that fold, grids of choices, slots.
- `itemscreen.d`: the inventory, stations and the catalog. The catalog is
  grouped by kind of thing and scrolls beside the player's slots.
- `visited.d`, `mapgraph.d`, `maplayout.d`: the map, a graph of the areas found
  and the ways walked between them. Every card lists all its rooms. The wheel
  zooms about the pointer (`Panning.zoomAbout`), which draws everything on the
  map, text included, at another scale (`Hud.zoomTo`). `mapabout.d` is the panel
  beside it.
- `marks.d`: the first mark is where the world starts, and is always there.
  `game.leading` is the mark the compass leads to.
- `altarscreen.d`: the marks a votive can take the body to, a click on each. At
  an altar that is any mark, and with the votive in the hand only the start
  (`Offering` in `altars.d`). If none is picked it is the start.
- `session.d`: which save is played and when it is written. A snapshot is a
  save of its own beside a picture. Opening one goes on under a new name, so
  the snapshot stays as it was.
- `menuscreen.d`: saves, new world, settings and controls. Mouse sensitivity is
  on the controls screen. The compass, the round map, the quest and the list of
  what compounds do are each switched on or off in the settings (`Showing`).
- `cheats.d`: moving, taking, tuning and going to places, each list sorted.
- `destinations.d`: the places a body can go to or start at. The list is made
  from the areas: each `listed` one is a place, under the `place-group` it or an
  area around it names. An area without a sight of its own is searched for
  round the nearest sight that has one (`arriveInArea`, `near`). A `scene` area
  is only in a debug world. The tests `creative/areas-*` go to every place.
- `finding.d`: `arriveAt` puts a body at a sight, a mark or home and settles
  what is around it. A body that would arrive or start inside something is
  lifted out of it (`liftClear`).

## World plugins

Each world is a library in `build/lib/`. Shared code is a source library
compiled into every plugin that uses it, beside a `-mod` library with its
content. In every plugin `plugin.d` holds the registration alone, and the
world is in the files beside it. A new one needs a subpackage and a
`preGenerateCommands` line in `dub.sdl`, and an entry in `WORLD_PLUGINS` in
`web/main.d`.

- `turtle`: a frame on the honeycomb with a pen, spans and moves by name (`at`,
  `centered`, `reversed`, `laidFlat`), and what tiles of different plugins agree
  on: ports, wells, flights, doorsteps, the six ways from a
  vertex (`Way`) and the four sides of a box (`Side`). A doorstep runs out from
  a door until it meets the ground, or the surface of the sea where that is
  higher (`doorstepRun`, `overLand`). `vectors.d` has the 3-vector and the value
  noise, `lorentz.d` the matrices. `patch.d` is a noise over a whole ground: each
  quarter of a face blends the values of its vertex, two edges and face, so it
  joins across every border. Paths, clouds and auroras follow its lines
  (`linesAway`, `eachContour`), `Chart` measures from a face's middle, and
  `Lifter` finds the place over a spot.
- `tree`: great trees for plugins. Every great tree is a `great-tree` node in the
  content: a trunk, then each order of limbs that grows from the one before, with
  roots. `contract/trees.d` grows them (`bough`, `rootsOf`, `grownTree`) with
  whatever pen it is given: the engine's for trees that root on the land
  (`grown.d`), `Painter` here for tiles, and `Tracer`, which only remembers where
  limbs are. `segment` cuts a trunk without end into tiles.
- `carve`: cells chosen one by one from a rule (`emit`), and `geometry.d`, the
  exact corner columns the backrooms and the vaults are built on.
- `branching`: the body of a branching plant, for the void and for growth in
  play.
- `grounds`: the kinds of ground that rise in more than one world (wild land,
  city, backrooms and great trees), with their heights, looks, ports and the
  connector at their foot (`addKinds`).
- `box`: square towers and huts of plain rooms, with footings, doors and stairs,
  which the debug structures are built from.
- `city`: a world of streets alone, made from `blocks`.
- `connector`: what joins two grounds. The tower, spiral, hall, hidden and
  paired styles are stairs round one upright line, fitted to the land at both
  ends. `course.d` holds the order of their treads. A spiral has a column or an
  open middle (`centerOf`). Of its four quarter turns, each also tried raised to
  the land before its doors, a stair takes the one whose doors are least buried
  (`seatedOn`). Raising it keeps its doors on the same walls (`isOnSameWalls`),
  and its footing reaches down as far as it was raised. A spiral is open on every
  side and has no floor, footing or doorstep. It is raised clear of the land all
  round it, and its treads wind on until they meet the ground (`windOn`, `Reach`).
  The straight
  style (`flight.d`) is an open walkway with low walls that leaves each ground
  through a cave mouth in an outcrop, under the grounds' own gravity. It tries
  the four ways from its foot in turn and keeps off whatever stands on either
  ground (`probeTakenAlong`). Its doors open on dry land. Where no way is free
  and dry, a spiral stands instead. The sky grounds leave the corners a
  walkway may land on empty (`probeUnderFlight`).
- `caves`: a graph of kept vertices and the tubes between them. A cave is
  entered by a sinkhole in the ground or a tunnel in a hillside (`routes.d`), and
  a well goes down from a port. On wild ground wells are the rare way in
  (`structure/ways-in`). Galleries stay under roofed ground
  (`isRoofed`), clear of the water. What grows in a cave is content: a theme
  lists `caves-formation` nodes, and one `grow` lays them all. A stack orders
  themes by depth, and those that begin at one depth take turns between caves.
- `lattice`: what hangs in the void. `regions.d` divides it into places, each
  a kind with its own weave, rocks and plants. `boulders.d` shapes the rocks and
  what grows on them, and `crust.d` hangs vines from the rock overhead.
  `storeys.d` and `ways.d` are the walkways nearer the ground. `tendrils.d` lays them as winding tongues of land
  with a trodden path, plants on top and vines hanging under. Their crossings
  lie off the vertices, and where several meet they share one surface that
  eases from each to the next (`weight`), so a body walks between them. They
  keep clear of the wells of stairs and of climbing vines (`Kept`).
  `maze.d` is a hedge maze on a round of earth just under the crust, a ground
  with its own gravity (`HANGING_HOLD`). Each of its rooms opens to one of those
  nearer the middle, picked by hash (`lead`), so all of it joins. Its foot tile
  hangs it by roots that follow the vertical of the world's ground (`Overhead`),
  and `worlds` digs the ladder down to it (`mazeShaft`) and keeps the void's
  other places away from it (`isByHangingGround`).
- `blocks`: the city. A building stands at each vertex, centred on the vertical
  line there, so its floors stay flat however tall it is. Roads run between
  them. `lots.d` decides what each vertex holds: a building, or one of the
  parks, squares and car parks, by the shares of its district. `river.d` is a
  channel with quays, bridges and landings. A bridge between two parks carries a
  plank path, any other a paved street (`crossedBy`). The trees of streets, lots
  and parks are great trees of a small kind (`streetTree`), and a tile grows them
  last, over what it has built. `subway.d` is one level of track
  under the streets. A line runs beside the edges round a chosen vertex. A
  station has its platforms by the track, a concourse over them and stairs to
  the street, and doors open into the wells. `parks.d` lays a park district as
  one place: a field of paths, trees and hills, often a little below the streets,
  with something of its own at each inner corner (`Feature`) and buildings on
  terraces around it. `service.d` is what lies behind the track: rooms under
  corners, walkways between them, and rarely a hollow of crystals below one.
- `buildings`: the kinds of building a city lays, one file each, and their
  shops.
- `backrooms`: levels of rooms on exact corner columns. Its tree court is a
  lawn that steps down into the floor, and a chapel on the top level has a low
  ceiling, so the roof over them stays flat.
  `streets.d` says which edges are streets.
- `escher`: halls whose floor, wall and ceiling are each walked, with their own
  down, joined by passages and shafts, over a void of beams and floating halls.
  `halls.d` chooses from hashes the stones of a hall and what stands on its
  floor and hangs from its ceiling: a court, stage, pool, grove or balcony. A
  hall is painted by the edge over its vertex and the edge under it, so all of
  it is laid from boxes, which clip exactly where the two meet.
- `staircases`: three impossible staircases, sown in Escher halls.
- `ship`: a lattice of cabins on cables, with trunks down to moons. `trunk.d` is
  the climb, and `tether.d` the stair, car and side rooms along a cable.
  `rooms.d` holds the cabins' rooms: some have a set place (`ROOMS`), and every
  other one is picked by what its deck is for (`DECK_USES`): meeting, housing,
  working or storing. Housing decks are rows of compartments (`lattice.d`).
  Power rooms are ordinary circuits. `moons.d` lays what stands on the moons,
  and `clouds.d` and `auroras.d` what hangs over them. An aurora is a
  curtain of rows, each aimed at its own height, with the gas that glows there
  (`gasAt`). Monu is settled by height: `towns.d` lays the short houses and
  paths of the valley floor, and `settlements.d` the city on the cliffs, the
  run-down houses, the slum and the masts of the top (`settledAt`). A mast is a
  circuit that counts, and stands where no ravine (`ravines.d`) runs. `arches.d`
  grows Ochre's groves: great limbs that rise from the ground, arch over and go
  back into it.
- `library`, `vaults`, `arbor`, `palace`, `skies`: places.
  `skies` holds the terraces (`terraces.d`, stepped along the contours of a
  noise), the sculpture garden (`garden.d`, winding paths between beds that each
  grow their biome's plants) and the trellis. Shelves in the library keep to
  the middle of a face (`STACK_OUT`), and a room whose corner is taken becomes a
  gallery (`fitted`). The round stair down the library's wells is in
  `flights.d`, and the void of shelves and round rocks under it in `bookvoid.d`,
  which `worlds` calls by name. Faces of the library near each other tend to be
  of one kind (`kindAt`), and a wooden sill lies where two floors meet (`sill`). Its small rooms are content, among them
  stock rooms with racks of one biome's blocks. The arbor's
  vines are climbed by a ladder of pads, and its stair stops at the highest deck
  (`isLeadingToDeck`).
- `canopy`: a kind of great tree of its own (`canopy:tree`), found by chance as
  the others are (`canopy-odds` in `worlds`). High up, each segment of its trunk
  is a tier (`isTier`): a deck round the trunk, and islands at the ends of limbs
  one edge out and in the middles of the faces between. `plan.d` says from hashes
  what each island is for and how far it hangs above or below its deck. The tile
  of a segment lays its whole tier (`growTier`), in the level plane at that
  height. `islets.d` lays the islands, `houses.d` their buildings, `ways.d` the
  four kinds of way between them and `limbs.d` the limbs. Pens measured against
  each other share a node, so a face is laid from within one (`withinOneNode`). A
  vine beside the trunk climbs from the ground to the last deck (`BesideTrunk`),
  and the air over each deck is kept clear of leaves (`openedOver`).
- `hollow`: a debug world inside a shell with a maze on it.
- `base`: materials, terrain and tree forms.
- `worlds`: the default world, which puts the rest in one space. It adds
  homesteads, trails, finds, temples and what the cheats can go to
  (`sights.d`). Nothing is laid at a fixed place by the start: `start.d` walks
  to the first open, dry corner. The debug scene `descent` is the same world with a route laid from
  the start down into its caves. Temples and ruins
  stand on the bottom rock of every ground that has one (`underground.d`,
  `structure/bottoms`). A temple is upright on the slope it is on, and what is
  offered in one lies in an ordinary chest before its altar. `templesites.d`
  finds where they stand, `templedesign.d` shapes them and `temples.d` lays
  them. `relay.d` is a turtle that remembers its frame against where it began.
  `ruins.d` stands broken halls, towers and rings of columns on the bottom rock,
  clear of the temples, each round a crystal. `finds.d` buries geodes, bunkers and labs in
  the column of a vertical edge between two cave-free vertices. `towers.d` lays
  the watchtowers and the rings of towers, whose gates are cut to the height of
  the land outside (`gateGround`), and `homesteads.d` says where they stand,
  away from where a cave opens or its tunnel comes out (`hasAditBeside`).
  Both choose the part of each cell from a rule, and the same rule answers which
  room a body is in.
- `babel`, `tower`, `bastion`, `road`, `footpath`, `fixtures`: debug structures.
  None of them stands in the default world.

## Scripts and tests

- A script is `void name(ref Script world)` listed in a table in
  `app/scripts/`: `TESTS`, `VIEWS`, `FILMS`, `DRIVES`. `Script` is its API.
- `world.check` fails a test with a message. `world.claim` also states a law
  for `claims` and `wiki`. A law says no more than its condition checks.
- A view of one kind of bridge or room finds it by a cell that only that kind
  has (`closeups.d`, `citysides.d`).
- `ui/fits` measures every screen at every size in `SCREEN_SIZES` for cut text,
  overlaps and semicolons. A new screen goes in it.
- Any test also fails when a note it posted holds a semicolon (`checkNotes`).
- Collision sees only cells with an exposed face, so a body put inside uniform
  rock falls. Ask `SolidProbe` whether a place is rock.
- Scripts that call `live()` stream by counted work, not by the clock.
- A capture (`--capture`) records what the window fed the game, and `--replay`
  with `--film` renders it.

## Style

### Language and layout

- betterC: structs in place of classes, values in place of exceptions, explicit
  ownership in place of the GC, `source/base/` in place of Phobos. Whatever
  owns memory has a `release()` that its owner calls.
- The D sources are code alone, free of comments.
- The first line is `module path.matching.file;`. Imports are selective, one
  line per module, names in ASCII order (capitals first), `core.*` first, then
  by module path.
- 4 spaces, K&R braces, every `if` braced, one statement per line. A statement
  stays on one line whatever its length; only table literals span lines.
- Branch with `if`/`else`, nest in place of `continue`, count with `x += 1`.
- Every local states its type. Only `foreach` variables are inferred.

### Control flow

- A loop ends through its condition or by returning. `break` only closes a
  `final switch` case.
- A search is `while (index < n && !matches(index)) { index += 1; }` and then a
  comparison of `index` with `n`. `MaybeIndex.within(index, n)` returns one that
  may have found nothing.
- When one branch of an `if` returns, the others are `else` and return too.
- An enum is consumed by `final switch`.
- A guard is written negated, as in `!(dt.value > 0)`, so NaN lands on the
  refusing side. That works on the float only: `Quantity.opCmp` answers 0 for
  NaN.

### Types

- State is typed. A two-way choice is a `: ubyte` enum wherever it is a
  parameter or a field. A set of marks is `Flags!E`, `Bits` or `IdSet`.
  `Maybe!T` and `MaybeIndex!T` stand where sentinels would. An id is a
  one-field struct.
- A quantity with a dimension is a `base/units.d` type in character, biology,
  crafting and game code. Worldgen geometry and tests compute in bare floats.
- A small bounded set is a fixed array with a count and a named capacity.
- Constructors are `static make`, `of`, `ofX` or `fromX`; "none" is `T.init`.
  Struct literals are positional, so moving a field means checking them all.
- Large values are passed `ref const`; a method that changes nothing is `const`.

### Names

- `PascalCase` types, `camelCase` functions and fields, `UPPER_SNAKE`
  constants. Words are written out wherever a name is visible outside a
  function.
- A tunable number is a named `enum` constant with its type, at the top of its
  module or right above the first thing that uses it. Tables are `immutable`.
- A bound is `MOST_` or `LEAST_`. The helpers are `lowerOf`, `higherOf` and
  `clamped`. A hash salt is `*_SALT`.
- `xOf`, `xAt`, `xNamed` and `xFor` are lookups.
- A past participle (`rotated`, `clamped`) returns a changed copy, and `withX`
  a copy with one part set.
- `isX`, `hasX` and `canX` are pure. `probeX` may compute state to answer.
  `ensureX` may create it. A plain lookup asserts that it exists.
- `declareX` loads a schema, `buildX` makes tables, `release` frees.

### Numbers

- Stepping is exact in the step size: one long step and many short ones agree
  (`flat/timestep`).
- What can be computed at compile time is, and a `static assert` ties tables
  that must agree.
- A count of things a player holds leans to a power of three where it is
  otherwise arbitrary.

### Errors

- What a user or a mod can get wrong is a value with a full-sentence message,
  written where it is reported.
- A player action that can be refused returns bool and posts a `Note`.
- Asserts are for invariants, and they halt.
- Text is formatted printf-style. A slice goes in as `%.*s`.
