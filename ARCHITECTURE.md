# ARCHITECTURE.md

caapi is a voxel game in hyperbolic 3-space, written in D with `-betterC`,
built with dub and LDC. One engine has three front ends: `caapi` (Vulkan
window), `check` (behavior checks without a window) and the browser build
(wasm and WebGL in one page). Worlds and content come from `plugins/`. Each
program is one executable with every plugin compiled in.

## Folders

- `source/caapi/`: the game's program: its content, session, files and options.
- `check/`: the checks, a program of their own.
- `plugins/`: gameplay, worlds and shared building code.
- `source/`: the engine. Outside `source/caapi/` it imports no plugin.
- `tool/`: the builder. `web/`: the browser front end.
- `build/`: everything generated: executables, `obj/`, `tool/build`, `web/`,
  `caapi.html`.
- `wiki.md` lists the laws the tests state. `check --tool wiki` writes such a
  page, and the one in the root is older.
- `caapi.cfg` in the root holds the client's settings.
- Saves, F12 pictures and a player's circuits are in the user's data folder
  (`dataPathOf` in `source/client/system.d`), under `saves/`, `screenshots/`
  and `circuits/`.

## Commands

Run from the repository root. `dub.sdl` has flags for dmd and LDC. Use
`--compiler=ldc2`: a dmd build loads a world about three times slower.

```
dub build -q -b release --compiler=ldc2              # build/caapi, shaders included
dub run -q -b release --compiler=ldc2 :check         # build and run the checks
dub build -q -b release --compiler=ldc2 :web         # build/caapi.html, build/web/check.html

build/caapi                                          # play, from the menu
build/caapi --worldgen world worlds [--creative]     # play one world
build/caapi --worldgen scene tower --screenshot <png> # render the start and quit
build/caapi --save <file> --set round_map=on         # play one save, with a setting
build/caapi --capture <file>                         # play and record the session
build/caapi --replay <file> --film <folder>          # render a recorded session
build/caapi --drive walk|fly|turn|menus [--out <file>] # a scripted drive, frame by frame
build/caapi --help

build/check [<prefix> ...]                           # only scripts whose names start so
build/check --list                                   # every test, view, film and place
build/check --screenshot <png> view/<name>           # render one view
build/check --film <folder> film/<name>              # render films to numbered pictures
build/check --bench-load [load/<name>]               # time loading, walking and flying
build/check --tool <name> [--worldgen ...]           # a census, check or benchmark
build/check --help                                   # every option and tool
```

- `source/caapi/options.d` and `check/options.d` read the options and say what is
  wrong with them. A choice among names is an enum (`enumNamed`).
  `--worldgen` takes `world <name>`, `scene <name> [choices]` or
  `plane <degrees>`. A wrong name prints the list of names.
- `-i` compiles every imported module as one unit, so any change to the engine
  or a plugin compiles all of it again.
- `check` leaves out the window but renders offscreen, so it links Vulkan. It
  reads the shaders the game's build compiles, so build the game first. Only
  `:web` compiles `web/`. A rename is checked once all three build.
- The game uses at most 16 cores (`MOST_CORES`).
- `pages.yml` builds `:web` on every branch, then publishes the newest page of
  each branch that still exists: `play.html` for the default branch,
  `<branch>.html` for the others.
- A page lasts 90 days without a push. The default branch is rebuilt monthly.
- `build.yml` builds the game and `check` on Linux, Windows and macOS. On Linux
  it writes the wiki, which runs every test, then the views, the films, and the
  repaint and forget checks. The others run the content check and some tests.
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
- The root land's climate, covers, rocks, plants and trees are in
  `plugins/earth/terrain.d`, laid into the `Palette` (`palette.d`).
- A dropped ground's `GroundDress` shapes its relief and chooses its cover,
  plants and great trees. Its crust, thin crust and abyss bound the rock under it. A
  bare ground has no rock of its own, but an abyss gives it a bottom too.
- A dress with `LandFrom.foot` reads the land once for each place of the plane,
  at the foot of the line down to it (`ensureFootOf`, `FootClimate`), so nothing
  of it hangs over or floats. Its `terrace` makes levels with cliffs between
  them, and the share of its `Ramps` leaves some of the cliffs as slopes.
- A dropped ground is known, and pulls, to `GROUND_CLEARANCE` over its highest
  land (`knownTo`), so what stands on a high plateau is laid and holds a body.
- Gravity comes from the nearest ground, except inside zones, which declare
  their own down and weight (`zones.d`). Close to an upright ground's trunk it
  points along the trunk, except where the kind has a crown: a tree has no pull
  of its own, and down in it is the land's (`canopy/down`). Beside the line a
  ground was dropped down, that ground pulls all the way up (`drawnToDropped`),
  so a body that falls beside a moon's trunk lands on the moon. Where zones
  overlap, the one
  declared last wins (`isZoneOver`). A finished node whose zones went with a
  dropped tile gets them back when its pull is asked for (`isUnzoned`).
- A zone's `PullRule` says when it acts. An `inside` zone gives its down to
  whatever is in it. In a `keeping` zone a body keeps the down it came with,
  held to the nearest side of the cells (`keptGravity`). A `standing` zone lies
  on a stair and turns only a body that walks on it. So in the Escher halls down
  changes by walking a stair and never by being at a place. A body that leaves
  is turned back slowly to the down of where it is (`upEaseRate`).
- `burial.d` proves nodes buried or clear, so streaming can skip them.

## Structures and tiles

- A world plugin has functions that return a `World`, a rising kind or room
  rules (`common/worldgen/world.d`, `grounds.d`). `Places` in
  `source/caapi/content.d` calls them and lists the results in `Worlds`.
- A `World` holds its `enter` function, a pointer to its own typed state and the
  choices a scene takes. `Places` owns every such state.
- A world is one call with a `Declare` and a `Site`. `Declare`
  says what the world is: ground kinds, tiles, sights, sowings, crusts, looks.
  It holds an `Api`, which paints and probes. Tiles, tree forms and structures
  placed later get the `Api` alone, so they cannot declare anything.
- `paint` takes a `Cover`: `over` overwrites, `intoAir` takes open cells,
  `intoSolid` takes solid ones.
- A ground kind is known by its `KindTag`, made at compile time from a D type
  (`kindTag!T` in `common/worldgen/tags.d`); a room by its `RoomTag`. Declaring a
  tag twice or giving one no kind carries is refused. `probeKind` asks first.
- `Entered` hands a world its state back, with the choices of a scene.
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
  `penKnown` asks. A foot tile may be given a spread along its foot line. An
  upright ground, such as a tree's trunk, may have a foot tile too
  (`TileSpan.foot`), whose spread is a corridor over the ground it stands on.
- An upright kind may have a crown (`crownEdges`): all of space over a round of
  the ground about its foot. Verticals spread apart with height, so a crown has
  no greatest width. Every node in it knows the ground (`isWithinCrown`), and
  `declare.crown` gives it a tile for each vertex of the honeycomb inside. A
  vertex that is not a node's own lies at least an edge from that node, so a
  crown tile is kept to the nodes that share its vertex, which are the ones that
  ask for it, and what it draws should stay within an edge. Most vertices of a
  crown or an edge hold nothing. A node remembers which (`isBlank`), so they are
  painted once and take no record. Neighbouring nodes mirror each other, so two vertices agree on
  nothing that is told by left or right.
- A pen draws strokes: `limb` in the rock, `limbBuilt` over structures,
  `limbFilled` in open cells, `limbBoxed` with a box section. `overgrown`
  leaves fill the air over structures. What grows is drawn under what is built,
  whichever tile draws it, so a floor or a cut step always stays clear. A
  stroke's
  `Profile` is round, or cut flat: `dome` stands on a flat side and `disc` has
  two. They lie anywhere, off the grid of the chunks.
- What rises at a vertex is remembered by vertex, so `probeRising` answers only
  for a vertex on the ground it is asked over, and none anywhere else.
- A port is a ground vertex tiles keep clear, where a cave well may open.
- `declare.clearings` is a rule that names vertices where the land's plants
  stay away (`isCleared`), so nothing grows through what stands there. The tile
  of a risen ground asks `probeLowerTaken` whether anything stands at a vertex
  of the ground under it: a rising, a port, something sown or a clearing.
  `probeLowerRising` says which kind rises there.
- Lamps have tiles of their own (`lampEdges`, `lampKind`, `emitVoid`), which
  must emit exactly the lamp cells their painter lays (`--tool farLamps`). One
  function does both, given a `Pass`: `layLamp` in `turtle` paints a lamp in the
  one and emits it in the other. A
  node asks only its own edges' tiles, so a lamp belongs to the tile of an edge
  its cell's node has: the lamp under a landing to the edge below it.
- `api.room` and room rules say which named place a position is in.
- A room rule or a void's edge rule may ask for a memo, which the engine keeps
  for it between calls (`Memos` in `hosting.d`, `rooms.d`). It is emptied when
  the climates change, a view blocked or the world is left (`Areas.leave`).
  `MemoKind.of` gives its size and, for one that owns memory, how to empty it. A
  void's edge rule is also given the seed of the ground it runs for, to key
  what depends on that ground. A tile asks for both itself (`api.memo`,
  `api.groundSeed`), as the caves do to judge a vertex once for all the edges
  that meet there (`Bed.ofTile`). What is kept so must not depend on the frame
  that asked first, so a tie between directions is settled by a hash
  (`isLowerWay`).
- Before using a glowing material, check that no hidden family holds it.

## Light

- A `Look` is an air: the light it gives, a pressure, and what its vapor takes
  out of what is seen (`common/look.d`). It is written as a `Sky`. A ground's
  look is its sky, and the layer under it may have a deep air of its own. The
  light an air sends down on things comes from the band between `glowsFrom` and
  `glowsTo`.
- A sky thins with height over a scale of its pressure over its ground's
  gravity (`scaleUnder`), so it ends sooner over a thin or heavy ground. Red
  reaches higher than blue by `redOverBlue`, which puts a sunset between the
  sky's colour and the stars. The vapor lies lower than the glow
  (`vaporShare`) and reddens the horizon.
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
  place and not on the eye's. Every ground that can light something loaded is in
  the scene table (`litReachOf`, `SceneTable`), and each chunk has a list of
  those that reach it, nearest first, from `cull.comp` or, in the browser,
  `litRunAt`. The sky and the sea read only the eight nearest to the eye
  (`near`).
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
- Colour has five channels, and the eye is three directions in that space
  (`common/color.d`). A substance has the part a plain eye sees and the part
  `beyond` it (`Beyond`), which shows once the eye is turned.
- `lightAround(place)` is the one rule for a colour by its place from 0 to 4
  among the five channels. The bands of a rainbow and every dye come from it.
- A ground that declares no look has the world's, and a world that declares none
  has the palette's `sky` (`placeWorldStructure`).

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
  On a `writable` material the words are kept for each block (`SignStore`). Each
  different text has a layer in a texture array of the signs' own, which grows
  with them (`SignPainter`).
- What a block was made from and what it was dyed with are its `Finish`, kept
  for each placed block (`graph.finishes`) and in each stack. `Materials.addMake`
  and `addDye` give their light, which the shader multiplies in. A dye is a place
  among the channels and what it is made from, and has no name of its own. There
  is one ware, "dye", whose finish says which place it holds.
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
  (`over_water`). A top face reflects level with the gravity of the nearest
  ground (`level_normal`), and its ripples are waves of the place in the chunk
  that agree across every border (`ripple_slope`).
- The `through` attachment sums the water each ray crosses: a face it enters by
  takes its distance away, a face it leaves by or a solid under water adds it.
  The order of the faces does not matter. `veil.frag` dims what was drawn by
  that sum, `compose.frag` adds the sky dimmed by it, and then the water's glow
  and reflection are laid on top (`SHEEN` in `voxels.frag`, `water.h`).
- Nothing stands in for what is not loaded: far land (`farview.d`,
  `farlands.d`, `land.h`) and far lamps (`farlamps.d`) are off (`STAND_INS`).
- Lens blocks act on the rays through them (`lens.h`), in every shader that
  draws the world.
- The scene table (`scenetable.d`, `table.h`) is sent each frame: the grounds
  that light what is loaded, then the lens blocks in view, those that touch and
  are of one cut in a row, each with the materials it reveals.
- `shaderchecks.d` reads the GLSL at compile time. The build fails when the
  `Common` block, `face.h`'s layout or a shared constant differs from the D code.
- The browser rewrites the same GLSL at compile time, from the
  `SHADER_HEADERS` list in `web/renderer.d`. The page starts every program
  before it asks whether any is done (`finishProgram` in `web/glue.js`), so the
  browser can compile them side by side.

## Content

- Content is D code. A plugin adds its blocks, wares, stations, recipes, quests
  and areas through functions that return structs of typed ids: `BaseBlocks`,
  `GameWares`, `GameStations`. Other code takes those structs and names a field,
  as in `base.oakLog`. Nothing is looked up by a string.
- `Content.make` in `source/caapi/content.d` is the one place that runs them, in
  order: blocks, terrain, goods, places, areas, then the tables. The order fixes
  every id, so changing it changes what a save means.
- `Facts` (`plugins/crafting/facts.d`) gathers what is true of each block and ware
  while content is added. `buildGame` turns it into `GameTables`.
- `Linkage` hands a `Game` its tables, systems, extensions and save sections.
- A material is 16 bits, and an item is a block's number or, past those, a
  ware's. What is known of each item is kept in a `PerItem`, which holds blocks
  and wares apart. A title is only for showing.
- What the shaders need of each material is a table sent as a texture or buffer
  (`materialtable.d`, `materials.h`), read by the material's number. The dyes'
  and makes' light follows it in rows of its own (`TintRow`).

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
  whose events `window.d` names. `source/caapi/session.d` drives all three alike.
  Before each frame it gives the spare time to loading (`spendSpare`), then
  paces the world by how long it waited for the display.
- `source/client/graphics/`: the Vulkan renderer.
- `source/shaders/`: GLSL for both renderers. `spv/` is written by the build.

The game's program, in `source/caapi/`:

- `main.d`, `options.d`, `session.d`: the options, then the window and its loop.
- `content.d`: all content, in order (see Content). `files.d`: saves on disk.
- `capture.d` records what the window fed the game and `replay.d` plays it back
  to numbered pictures. `pictures.d` draws a settled frame offscreen and writes
  it, for the game and for `check`.
- `drive.d`: scripted drives in the window. A drive is a list of typed steps, and
  the report tells how each frame went. `menus` starts at the menu and plays with
  keys and clicks: two new worlds, a snapshot, and back into the first save. It
  writes real saves, so give it a data folder of its own (`XDG_DATA_HOME`).

## Gameplay plugins

Joined in `Content.link`. The features listed from `session` to `circuits` are
parts of the session, and import `session` as it imports them. `pharmacology`
and `tilt` come after all of these, and neither knows the other.

- `session`: a world being played, and its saves. `Game.step(FrameInput, dt)` in
  `game.d` is the one function every front end and script drives. Its own parts
  register a `System` (what runs each step, when a block breaks, when one is
  placed) in `SYSTEMS`. A field of `Game` marked `@(Lasts.world)` or
  `@(Lasts.run)` is emptied with the world or the run. Later plugins add to it
  through `Extension`, `Work`, `Display`, `Section`, `addScreen` and
  `addAction`. An extension is asked first when a held item is used on a block
  (`offer`), used on the body (`consume`) or dropped on another in the inventory
  (`combine`). `plugin.d` holds `GameContent`, `save.d` the format of a save,
  `restart.d` starts a world again, and `session.d` says which save is played
  and when it is written. A snapshot is a save of its own beside a picture.
  Opening one goes on under a new name, so the snapshot stays as it was.
- `controls`: the keys and what they do (`bindings.d`, `keys.d`, `input.d`),
  clicks on a screen and the settings file (`config.d`).
- `crafting`: items, inventories, stations and recipes. `blocks.d` and `goods.d`
  are the things a body makes, `facts.d` and `properties.d` what is known of
  each block and ware. `crafts.d` queues what is being made and `craftable.d`
  says what can be. `slots.d` moves stacks, `equipment.d` is what is worn, and
  `dropping.d` and `thrown.d` what lies on the ground.
- `using`: what using a block does (`usables.d`), and the blocks that turn into
  another when used, as a door does (`turning.d`).
- `tilt`: blocks and an item that turn a body's own down.
- `journal`: quests and the guide (`guide.d`, whose text is in `guidebook.d`),
  the insights noticed, what is earned by reaching a place (`landing.d`), the
  rumors pamphlets hold, and the messages told to the player (`notes.d`, kept
  by `chat.d`).
- `mining`: how long blocks take, and which tool they need. `chipping.d` holds
  the tools that take pieces off a block and leave it standing: a chisel for
  rock, shears for cloth. `around.d` finds a block at a spot and the blocks
  joined to it.
- `air`: what a body breathes at a place, whether fire burns there, and the
  tides. `surroundings.d` puts it in words.
- `weight`: scales, and a body growing used to being heavy (`conditioning.d`).
- `lenses`: zooming and gliding to what is seen, measuring how far it is, and
  seeing ore through rock. `senses.d` turns the channels of what is seen.
- `finishes`: dyes, and what a block was made from. `signs`: the words on signs.
  `tags`: who placed a block and when, for the tag reader.
- `cheats`: moving, taking, tuning and going to places, each list sorted.
  `destinations.d` has the places a body can go to or start at. The list is made
  from the areas: each `listed` one is a place, under the group (`PlaceGroups`)
  it or an area around it is listed in. An area without a sight of its own is
  searched for round the nearest sight that has one (`arriveInArea`, `near`). A
  `scene` area is only in a debug world. The tests `creative/areas-*` go to every
  place.
- `map`: the places a body has been. `areas.d` says which named place a body is
  in and remembers what it found and crossed. `visited.d`, `mapgraph.d` and
  `maplayout.d` draw the graph of areas and the ways walked between them. Every
  card lists all its rooms. The wheel zooms about the pointer
  (`Panning.zoomAbout`), which draws everything on the map, text included, at
  another scale (`Hud.zoomTo`). `mapabout.d` is the panel beside it and `disk.d`
  the round map in the corner. In `marks.d` the first mark is where the world
  starts, and is always there. `beacons.d` finds the direction and distance of a
  place. `finding.d` puts a body at a sight, a mark or home and settles what is
  around it (`arriveAt`). A body that would arrive or start inside something is
  lifted out of it (`liftClear`).
- There is one way of showing the way: a place is chosen on the map, and the way
  to it is drawn on the round map and as markers in the world. `walked.d` keeps
  a crumb wherever a body has stood, climbed, floated or flown, none in a leap
  (`isInLeap`), and which crumbs were walked between, so the way is one that was
  walked (`findWay`). A crumb is found across the faces of nodes (`crumbNear`). Where none was, it points at the
  place. None is shown until one is asked for. A crumb, like a beacon, holds its
  node in the graph, so its direction is known from anywhere. The chunks there
  still unload.
- `altars`: what a votive does. `altarscreen.d` lists the marks it can take the
  body to, a click on each. At an altar that is any mark, and with the votive in
  the hand only the start (`Offering`). If none is picked it is the start.
- `chests`: what a chest holds, what is found in one the first time it is opened
  (`Find`), and its screen.
- `pipes`: parcels carried from inlets to outlets (`PipeWork`).
- `clockworks`: a clockwork set on a station works its recipe from the chests
  beside it.
- `clones`: spools, the clones that play them and their screens. `clones.d` plays
  each recording by the time that has passed, so its pace does not follow the
  frame rate (`clone/pace`). `found.d` makes the recordings found in the world,
  and `figure.d` is the body a clone is drawn with.
- `circuits`: signals, the blocks that carry them and the circuits built of them.
  A logic block's rule has three fields: the signal it sends, its worth and the
  condition it waits for (`RulePart` in `signals.d`). `signalscreen.d` writes
  them by typing or by clicking words, and lists each kind of wire with what it
  carries, grayed where none touches. The blocks of a circuit a place was made
  with join in when one of them is used or a block is set beside them
  (`adoptCircuit`). A material's `program` (`facts.d`) is the rules such a block
  starts with.
- A circuit can be written as text and built out of blocks from the cheats
  screen. `circuitlang.d` reads the source and can run it by itself
  (`CircuitRun`), which the tests hold the built machine against.
  `circuitwiring.d` turns it into rules on one shared wire: a value that is too
  long for a rule becomes a signal of its own, a table or a memory is read by
  rules of which one holds, and everything kept changes together when a counter
  of ticks comes round (`phase`). `circuits.d` folds the blocks into one chunk
  ahead of the body (`Plan`, `Stand`). The sources are in `sources/`, and
  a player's own `.circuit` files are read from `circuits/` in the data folder.
- `standing.d` turns a source into blocks that generation can lay: a material for
  each part with rules, whose `program` is those rules, stood on end so that it
  reads the same from either hand. The machine at the end of a trail is one
  (`layCounter` in `trails.d`). Its parts join in once its lever is used.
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

Screens, in `plugins/screens/`:

- `hud.d` is the toolkit and `widgets.d` what screens share: titled windows,
  headings with a rule, sections that fold, grids of choices, slots. Text is
  sized from the window's height, or from its width where that is narrower
  (`LEAST_TALL_SHARE`). An open screen takes the place of the hotbar and the
  round map, unless it lies over the world (`isWorldInView`).
- The journal lists what can be done now. What was noticed and the quests done
  are folded to a line each, and quests not open yet are only counted.
- `overlays.d` is what lies over the world while playing, and `markers.d` what is
  drawn in it: the way, marks, clones, parcels and dropped things.
- `menuscreen.d`: saves, new world, settings and controls. Mouse sensitivity is
  on the controls screen. The round map, the quest and the list of what
  compounds do are each switched on or off in the settings (`Showing`).
- `crafting/itemscreen.d`: the inventory, stations and the catalog. Recipes that
  were never possible yet are folded away (`neverMade`), except while a carried
  item filters the list. The catalog is grouped by kind of thing and
  scrolls beside the player's slots.

## World plugins

In every plugin `plugin.d` holds what the plugin gives to `Content`, and the
world is in the files beside it. A new one needs a field in `Places` and a line
in `Places.fill` and `Places.list`.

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
  `Lifter` finds the place over a spot. `seat.d` builds on no grid at all: a
  `Seat` is a level place anywhere, and `spot` finds what is a turn, a distance
  and a height from it by the land's own up. Level floors there curve
  (`levelDisc`). A floor on a lattice that lies aslant has holes unless it is
  `WHOLE_THICK`.
- `tree`: bounded trees for plugins. Each is a `GreatTree`: a trunk, then each
  order of limbs (`Limbs`) that grows from the one before, with roots.
  `common/worldgen/greattree.d` grows them (`bough`, `rootsOf`) with whatever pen
  it is given: the engine's for trees that root on the land (`grown.d`), and
  `Painter` here for tiles.
- `carve`: cells chosen one by one from a rule (`emit`), and `geometry.d`, the
  exact corner columns the backrooms and the vaults are built on.
- `branching`: the body of a branching plant, for the void and for growth in
  play.
- `grounds`: the kinds of ground that rise in more than one world (Earth, city
  and backrooms), with their heights, looks, ports and the connector at their
  foot (`addKinds`).
- `arbor`: the great tree, which ends neither upward nor outward. `crown.d` is
  its skeleton: each vertex in the crown picks one of those below it to grow from
  (`lowerOf`) and is alive if that one is and its own hash allows it (`lifeOf`).
  Limbs fork less far from the trunk (`oddsAt`), which bounds what a crown costs
  to load. A fork is moved off its vertex toward a neighbour (`leanOf`), so limbs do not
  follow the honeycomb. `boughs.d` lays a limb between two forks, each fork its
  own half: steps where it is gentle (`stairs`), a vine along it where it is
  steep (`vine`), and bridges between near forks that no limb joins (`bridge`).
  `arbor.d` puts a fork together (`Fork`): the floor, what grows, the ways cut
  through that, then what stands on the floor. A stair winds up the trunk past a
  deck wherever limbs leave, and arrives 72 degrees further round at each storey.
  Limbs keep off the side it comes up by (`hasRoomAt`). Some trees put out a
  rainbow down to the Earth or the garden.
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
  ground (`probeTakenAlong`). Tracing a way down to the land is the slow part, so
  a way is first turned down for what stands up to its crest (`leastEdgesPast`). Its doors open on dry land. Where no way is free
  and dry, a spiral stands instead. The sky grounds leave the corners a
  walkway may land on empty (`probeUnderFlight`). A rainbow bridge takes the same
  way. It is six bands of mist lying one over the other, each as thick as the
  next, with no walls (`bandsBetween`). Their colours go round all five channels
  (`rainbow.d`). `leap` lays one from the side of a trunk down to the ground.
- `caves`: a graph of kept vertices and the tubes between them. A cave is
  entered by a sinkhole in the ground or a tunnel in a hillside (`routes.d`), and
  a well goes down from a port. On wild ground wells are the rare way in
  (`structure/ways-in`). Passages bow away from the straight line between two
  vertices, so they do not follow the grid. Galleries have a level floor and
  stay under roofed ground (`isRoofed`), clear of the water. What a cave is made of is in `themes.d`: a
  theme (`Rules`) lists what grows in it (`Growth`), and one `grow` lays them
  all. A `Stack` orders themes by depth under one kind of ground, and those that
  begin at one depth take turns between caves.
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
  `streets.d` says which edges are streets. Every shaft has ladders in its
  corners, and the ones in the pit down to Escher's first room join them
  (`cornerLadders` in `plugins/worlds/underground.d`), so there is a way out.
  The pit lies aside of the connector (`PIT_ASIDE`), not under it.
- `escher`: halls whose floor, wall and ceiling are each walked, with their own
  down, joined by passages and shafts, over a void of beams and floating halls.
  `halls.d` chooses from hashes the stones of a hall and what stands on its
  floor and hangs from its ceiling: a court, stage, pool, grove or balcony.
  Half the balconies hold a chest at their far corner. A hall is painted by the
  edge over its vertex and the edge under it, so all of it is laid from boxes,
  which clip exactly where the two meet. The lowest hall of a column
  (`isLowest`) has a rainbow up through its floor from the floor of the void, so
  a body that falls off a passage can walk back in (`escher/way-out`).
- `staircases`: three impossible staircases, sown in Escher halls.
- `ship`: a lattice of modules (`cabin` in the code) on cables, with trunks
  down to moons. A module is a place named for what is under its trunk
  (`moduleAreaOf`). `trunk.d` is the climb, `LANDINGS` flights long, and
  `tether.d` the stair, car and side rooms along a cable.
  `outside.d` gives the air round modules and cables the weight of the moon
  under them, with the module's own down, easing off to the pull beyond.
  `rooms.d` holds the modules' rooms: some have a set place (`ROOMS`), and every
  other one is picked by what its deck is for (`DeckUse`): meeting, housing,
  working or storing. `roomOn` says which room an edge of a deck holds. Beside
  every door a sign names the room behind it (`doorSign`), and the signs at a
  stair name the deck and where the stairs lead. Housing decks are lined with
  small cabins, each of a layout picked by hash (`quarters.d`). The doors between
  rooms open left and right of the middle in turn (`doorOf`), so no aisle runs
  straight through. The decks are lit by a bar over each window of the hull.
  Power rooms are ordinary circuits. `spinning.d` is the control that sets how
  fast the Ship turns, and `riding.d` carries a body on a car. `moons.d` lays what stands on the moons,
  and `clouds.d` and `auroras.d` what hangs over them. An aurora is a
  curtain of rows, each aimed at its own height, with the gas that glows there
  (`gasAt`). Monu is settled by height: `towns.d` lays the short houses and
  paths of the valley floor, and `settlements.d` the city on the cliffs, the
  run-down houses, the slum and the masts of the top (`settledAt`). A mast is a
  circuit that counts, and stands where no ravine (`ravines.d`) runs. `arches.d`
  grows Ochre's groves: great limbs that rise from the ground, arch over and go
  back into it.
- `library`, `vaults`, `palace`, `skies`: places.
  `skies` holds the terraces (`terraces.d`, stepped along the contours of a
  noise), the sculpture garden (`garden.d`, winding paths between beds that each
  grow their biome's plants) and the trellis. Shelves in the library keep to
  the middle of a face (`STACK_OUT`), and a room whose corner is taken becomes a
  gallery (`fitted`). The round stair down the library's wells is in
  `flights.d`, and the void of shelves and round rocks under it in `bookvoid.d`,
  which `worlds` is given as a `VoidWorld`. Faces of the library near each other
  tend to be of one kind (`kindAt`), and a wooden sill lies where two floors meet
  (`sill`). Its small rooms are listed in `rooms.d`, among them stock rooms with
  racks of one biome's blocks.
- `canopy`: what a fork of a great tree holds (`Perch`): nothing but its floor, an
  open platform, a hut or a garden, chosen by hash (`useAt`). `perches.d` lays
  the floors, gardens, rails and furniture, and `huts.d` the round huts. A hut
  stands on the side away from every way, and a fork with no such side is a camp
  instead (`fittedUse`). Hanging fruit lights them.
- `hollow`: a debug world inside a shell with a maze on it.
- `earth`: the land the Earth is made of: its climate, covers, soils, rocks,
  plants and trees (`terrain.d`) and the shapes of the small trees (`forms.d`).
  `blocks.d` has the stones, soils, woods and other natural and plain blocks
  that places are built from (`BaseBlocks`), the patterns of their grain and the
  dyes got from them.
- `worlds`: the default world, which puts the rest in one space. It adds
  homesteads, trails, finds, temples and what the cheats can go to
  (`sights.d`). Nothing is laid at a fixed place by the start: `start.d` walks
  to the first open, dry corner. Temples and ruins
  stand on the bottom rock of every ground that has one (`underground.d`,
  `structure/bottoms`). A temple is upright on the slope it is on, and what is
  offered in one lies in an ordinary chest before its altar. `templesites.d`
  finds where they stand, `templedesign.d` shapes them and `temples.d` lays
  them. `relay.d` is a turtle that remembers its frame against where it began.
  `ruins.d` stands broken halls, towers and rings of columns on the bottom rock,
  clear of the temples, each round a crystal. `finds.d` buries geodes, bunkers
  and labs in the column of a vertical edge between two cave-free vertices. A
  bunker's ladder goes up to a hatch in the land (`shaftOver`). `towers.d` lays
  the watchtowers and the rings of towers, whose gates are cut to the height of
  the land outside (`gateGround`). `trails.d` lays trodden ways over the land,
  each from one place a body can enter to another nearby (`trailFrom`), sometimes
  with a counting machine by the end. `homesteads.d` says where the towers and
  the palace stand, away from where a cave opens or its tunnel comes out
  (`hasAditBeside`). A palace covers a face and the five around it
  (`palaceOver`).
  `finds.d` and `towers.d` choose the part of each cell from a rule, and the same rule answers which
  room a body is in.
- `babel`, `tower`, `bastion`, `road`, `footpath`, `fixtures`: debug structures.
  None of them stands in the default world.

## Checks

- A test is `void name(ref Script world)` in a module of its subject, listed in
  `TESTS` in `check/tests.d`. `running.d` runs them in several processes, each
  test in a new `Game` without a window, with chunks made on demand.
- `Script` (`script.d`) is what a test drives: keys, looking, waiting, scenes.
  `world.check` fails a test with a message. `world.claim` and `world.link` also
  state a law, which `claims.d` keeps with what was measured. A law says no
  more than its condition checks.
- A test names its blocks and items by field: `world.base`, `world.blocks`,
  `world.wares`, and `world.content` for the rest. `recipes.d` finds a recipe by
  what it makes and uses. Nothing is looked up by a string.
- `scenes.d` has the scenes only tests need. `Stairs` is one connector between
  two grounds, by style and routing. `weightWorld` is five zones in a row,
  `abyssWorld` a ground with a thin crust and a bottom, `twoEdgesWorld` two edge
  tiles, and `wayInWorld` is Worlds with a route laid into a cave. `drains.d`
  has the one whose route goes on through the caves to a chute (`drainWorld`).
- `walk.d`, `climb.d`, `walls.d` and `bench.d` hold what tests share: walking,
  following a route, building walls, and a bench of blocks for circuits.
- `shippaths.d` finds ways about the Ship by its frame, `moon.d` walks a moon
  over its land (`MoonWalker`), and `grounds.d` finds ports, valleys and risen
  grounds. `cavewalks.d` measures caves: which cells are one space, and which
  floors a body gets to on foot. `crowns.d` finds the forks of a great tree and
  what joins them. `limbs.d` looks for wood that hangs loose from its tree, and `trails.d` for a trail that ends at nothing. `moonaltars.d` finds
  a moon's altar and votive and walks the way out.
- `mapkeys.d` presses keys and clicks on screens, and `savecopies.d` loads a save
  back into the game that wrote it.
- `voidsites.d` finds places in the void and tells which region each is in.
  `aiming.d` turns the eye to a spot, and `going.d` finds where a start leads.
- A place a test needs is searched for, since where things stand follows from
  hashes and changes when a generator does.
- Independent groups of tests can run at once in separate processes, picked by
  prefix.
- `main.d` runs the tables in turn, then with no prefix `runChecks`, which plays
  one game of the main world through crafting, signs, votives and a save.
- `ui/fits` measures every screen at every size in `SCREEN_SIZES` for cut text,
  overlaps and semicolons. A new screen goes in it.
- Any test also fails when a note it posted holds a semicolon (`checkNotes`).
- Collision sees only cells with an exposed face, so a body put inside uniform
  rock falls. Ask `SolidProbe` whether a place is rock.
- Scripts that call `live()` stream by counted work, not by the clock.

Pictures:

- A view is a script listed under `view/` in `views.d`, in the module of its
  subject (`skyviews.d`, `cityviews.d`, `moonviews.d` and so on). It ends where
  the picture is taken from. Run without `--screenshot` it draws nothing, and
  fails when the eye ends in a block or right against one (`Eye.clear`).
- `looking.d` holds the ways of looking views share. A view of one kind of bridge
  or room finds it by a cell only that kind has (`citysides.d`).
- A film is a script under `film/` in `films.d`. `filming.d` draws it frame by
  frame. One that aims at a spot measures its light and writes only the frames
  where that jumps.
- `pictures.d` sets up the offscreen renderer and the game for both. The world is
  settled before the HUD is built, so the round map and markers are in the
  picture.

Loading:

- A place under `load/` in `loadplaces.d` is where `--bench-load` starts.
  `loading.d` times loading, standing, walking and flying there. `loadreport.d`
  sums it up and names the kinds of ground whose tiles take longest,
  `loadmeshes.d` looks for stale and unwoken meshes, and `loadmemory.d` tells
  where the memory went.

Tools, run by `tools.d` and named by `Tool` in `options.d`:

- `worldhash.d` hashes the chunks of a world, `orders.d` visits it in other
  orders, and `repaints.d` drops or evicts parts and compares what comes back.
- `censuses.d`, `heights.d`, `voids.d`, `boulders.d` and `wildcensus.d` count
  what a world, the void and wild life are made of.
- `placed.d` places every world and `reach.d` checks that every item can be had
  and is used for something.
- `coarse.d`, `farmaps.d`, `farmix.d`, `shells.d` and `lamps.d` hold what is
  drawn far away against what is generated there. The shell tools need a world
  with a shell, as `--worldgen scene hollow`.
- `lightmodel.d` solves the light around three places and checks its invariants.
- `virtualchunks.d` compares chunks made ahead on a view with real ones.
- `worldbench.d` and `stress.d` are benchmarks, and `images.d` measures and
  compares pictures. `shimmer.d` turns the eye slowly from where a view ends and
  measures how much the pixels flicker.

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
- What content adds to has no capacity: it is an `Array`, or an `Own` where it
  is copied as a value (`base/own.d`). A fixed array is for what geometry or the
  shader's layout bounds.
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
- `layX` adds materials, `addX` adds other content, `buildX` makes tables and
  `release` frees.

### Numbers

- Stepping is exact in the step size: one long step and many short ones agree
  (`flat/timestep`).
- What can be computed at compile time is, and a `static assert` ties tables
  that must agree.
- A count of things a player holds leans to a power of three where it is
  otherwise arbitrary.

### Errors

- What a user or a plugin can get wrong is a value with a full-sentence message,
  written where it is reported.
- A player action that can be refused returns bool and posts a `Note`.
- Asserts are for invariants, and they halt.
- Text is formatted printf-style. A slice goes in as `%.*s`.
