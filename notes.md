# To do

Simplest things first, before any grand plan. MODEL.md is the plan for light.

## Code structure

- Looks are deleted, together with `base:sky` and the look calls of the boundary. Blocked on a design: void layers and areas (`under: worlds:upper`) and far land seeding use a look as the layer's identity.
- One boundary version bump: role tables, one type for a kind, units in names, slices for strings.

## Interface

- The map's side panel is redesigned.
- Creative teleport works again.
- The creative inventory and the body screen (opened with X) are redesigned.
- The cheats menu looks good and the settings menu holds no controls.
- UI and in-game text use no semicolons. Every screen, guide page and item page is checked by `ui/fits` (`Overruns.semicolons`). Notes and messages posted in play are not all shown there, so a few may remain.

## Burn marks

- No flashing squares or pixels that stay burnt in the running game. Done when the user plays without seeing them. If they remain, look at water's paired absorption faces across fine and coarse chunks.

## Connectors

- Straight connectors keep their shape: no gravity zone, and the floor follows the sheet with its crest at sinh D = 2 coth(a).
- Every node the tube's strokes reach plans the tile that draws them. Done when `structure/straightreachworlds` drops none (26 of 433 dropped, by nodes 4.2 to 5.3 from the foot line at the lower landing) and load time holds.
- A flight that opens under water is walked (`penSurface` cannot see water).
- The fallback spiral's walk back passes stop 28.
- Every connector near the start listed by kind and walked both ways.
- Pictures of a whole flight from outside and at the crest, judged smooth by the user. `straightflight` and `connectorstraight` now stand beside the route's middle stop and show the whole arc (`screenshot/straightflight.png`, `connectorstraight.png`), and `sweep` shows a sweeping one from beside its crest (`sweep.png`).
- The cost of the tube's strokes measured.
- All twelve sweeping connectors near the start walk (a very short one, and one that sticks below its middle, did not). All twenty-four doors open clear (eight opened onto steps, a bank or water). A picture of a whole curve from the side.

## Horizon and far land

- The bottom rock goes on past the load radius, judged by the user in play. Within 7 units of the rock it is drawn past the loaded rock as the surface rising around the body, in one colour for the world (`settleRock`, checked by `far/rock`, and `templefar` shows the hole filled a shade darker than the loaded rock). It appears all at once at 7 units, and its level follows the rock under the camera, with no relief.
- The underside seen from below is judged by the user in play. It now has one colour per ground (`roofOf`), not the mean of whichever nearby samples were last scanned. No picture of it has been looked at.
- Temples are seen when flying over the bottom rock (about one stands within sight at a time: 12 among 606 ground corners, load radius 2.89, lamp points to 3.74). Set aside by the user.
- Far land without coarse wedges and without a colour step where voxels end, seen in pictures.
- Moons get far land.
- Built grounds are drawn from their roofs and streets.
- The user's spot in picture 20 reproduced and fixed.
- No black slivers in the hollow seen from far below.
- Far-view update worst frame under the frame budget (was 47 ms).
- The browser version shows the far land.
- Far land independent of what is loaded (planes gathered from loaded nodes and drawn chunks by `settlePlanes`, starting at the load radius, `land_map_time`).
- Far land shows the mean picture of what it hides, not one surface at the mean height (`landTexelOf`).

## Light

- Lighting and ambient occlusion work. Done when the user judges them in play.
- No black in the debug hollow world while moving and loading, and no chunk-shaped tint on lawns.
- A narrow cave skylight lights the cave bottom, and ground under trees is not too bright.
- The plan itself: MODEL.md, its decisions and order of work.

## Water

- Water is less clear and no longer ugly. Done when the user judges it in play.
- Looking through water into air is not too bright.
- Far land's water matches near water.

## Under the world

- The ruin, 5 edges down, looks as bright and full as the old pictures in /home/shaws/code/caapi-v8 at the same spot under the same rules.
- Upper storeys are lit when seen from above (lamps under the crossings).
- Construction faults in the ruin recounted and reduced.
- Temples still appear deeper than 5 edges.
- The sinkholes stay.
- The user judges in play whether the void's ways are varied enough. Each place rolls how rich in ways it is (`way-least` 0.5 to 1) and they fade outward (`way-fade` 0.7 a step). 60 in 100 vertices are touched in a core, 41 beyond every place.

## Places

- The deep works levels of the backrooms seen whole, not only dirt.

## Speed

- Pipelined tile mode runs without races. Done when on beats off. In one `--bench-load` run each, pipelined had 29 late flight frames against joined's 435, but loaded in 27.4 s against 23.1 s and never settled within 3600 frames. The scan is not stuck but slow, about 80 nodes a frame: in pipelined mode it returns at every node not yet painted and waits for the background tile job. A run also ended with 3 stale meshes.
- Load at or under 12 s (was 13.8 to 14.1 s).
- Fast flight at or under 263 to 405 late frames of 1,800 (was 722 to 748).
- No churn of nodes made and evicted unused, and work strictly nearest first.
- The bench ends after the flight leg (it settles in `TileWork.finishAhead`).
- 4K: more than about 117 frames a second standing still.

## The body

- The user judges in play whether walking across a slope still pushes sideways, and whether the 70 degree slope limit (`foot-friction` 2.75) feels right. The body keeps the heading pressed at full walking speed along the ground.

## Failing and untraced

- `areas/city-buildings` fails in some full suite runs (265 or 266 of 267 rooms named by a building's use, four runs of ten) and passes alone. It failed again in a run where the slow tests took a quarter longer, so what it reads seems to depend on how much time the world got, not only on node identity.
- `live/far` and `live/fly` hit their 120 s limit when the machine is busy. A full run now holds itself to 8 cores (4 tests of 2 threads), and there they take 73 s and 84 s. Done when a full run finishes while other work loads the machine.

## Not checked

- The browser version opened and played.
- Windows and macOS keys.
- content-check passes. It runs (its item walk and reach set no longer overrun, a crash fixed today) and reports 6 problems: rockglow, manyhead, manyhead-bud and the three regoliths are never in hand. Sampling 24 open-void spots in Worlds (and in garden, terraces, trellis, abyss, canopy, copyroom) generated none of them, so the void's voxel generation does not lay them: they come from a later layer content-check does not run, likely the wild life layer (`plant/void-growth` and the manyhead tests find them in play). Finishing each sampled node's structure first (`ensureStructureAt`, which runs the lattice tiles that name these six in `lattice:materials`) found none either. Blocked on whether content-check should count what the life layer lays.

## Housekeeping

- issues.md: the entries still in it checked against the code and fixed, and fixed entries removed as they are done. The renames are out of it, and every `plugins/api` reference now names `contract/` with its current lines.
