# What caapi does

Written by `caapi-headless wiki` (caapi 0.0.1) from a run of the behavior tests. Each statement in bold is a law that a test checked in that run, and the table under it holds what the run measured. Lengths are in units of the curvature radius of the space, and times are in seconds.

All 282 laws held, in 379 checks.

## Map

```mermaid
flowchart LR
    space[Space]
    gravity[Ground and gravity]
    movement[Movement]
    world[The loaded world]
    structures[Built worlds]
    climate[Climate and terrain]
    air[Air]
    blocks[Mining and placing]
    crafting[Crafting]
    learning[Learning]
    plants[Plants]
    breeding[Breeding]
    chemistry[Compounds]
    body[The body]
    perception[Perception]
    navigation[Finding the way]
    saves[Saves]
    screens[Screens]
    mods[Mods]
    falls[Falling and the deep]
    clones[Clones]
    space --> movement
    gravity --> blocks
    gravity --> plants
    gravity --> clones
    movement --> structures
    structures --> crafting
    structures --> plants
    structures --> chemistry
    climate --> plants
    air --> body
    plants --> chemistry
    plants --> body
    plants --> clones
    breeding --> body
    chemistry --> body
    body --> perception
    perception --> movement
    saves --> blocks
    saves --> crafting
    saves --> navigation
    saves --> clones
    clones --> gravity
    clones --> blocks
```

| System | Laws | Acts on | Acted on by |
| --- | --- | --- | --- |
| [Space](#space) | 4 | [Movement](#movement) |  |
| [Ground and gravity](#ground-and-gravity) | 12 | [Mining and placing](#mining-and-placing), [Plants](#plants), [Clones](#clones) | [Clones](#clones) |
| [Movement](#movement) | 16 | [Built worlds](#built-worlds) | [Space](#space), [Perception](#perception) |
| [The loaded world](#the-loaded-world) | 2 |  |  |
| [Built worlds](#built-worlds) | 98 | [Crafting](#crafting), [Plants](#plants), [Compounds](#compounds) | [Movement](#movement) |
| [Climate and terrain](#climate-and-terrain) | 1 | [Plants](#plants) |  |
| [Air](#air) | 2 | [The body](#the-body) |  |
| [Mining and placing](#mining-and-placing) | 13 |  | [Ground and gravity](#ground-and-gravity), [Saves](#saves), [Clones](#clones) |
| [Crafting](#crafting) | 14 |  | [Built worlds](#built-worlds), [Saves](#saves) |
| [Learning](#learning) | 6 |  |  |
| [Plants](#plants) | 9 | [Compounds](#compounds), [The body](#the-body), [Clones](#clones) | [Ground and gravity](#ground-and-gravity), [Built worlds](#built-worlds), [Climate and terrain](#climate-and-terrain) |
| [Breeding](#breeding) | 2 | [The body](#the-body) |  |
| [Compounds](#compounds) | 7 | [The body](#the-body) | [Built worlds](#built-worlds), [Plants](#plants) |
| [The body](#the-body) | 21 | [Perception](#perception) | [Air](#air), [Plants](#plants), [Breeding](#breeding), [Compounds](#compounds) |
| [Perception](#perception) | 15 | [Movement](#movement) | [The body](#the-body) |
| [Finding the way](#finding-the-way) | 12 |  | [Saves](#saves) |
| [Saves](#saves) | 14 | [Mining and placing](#mining-and-placing), [Crafting](#crafting), [Finding the way](#finding-the-way), [Clones](#clones) |  |
| [Screens](#screens) | 13 |  |  |
| [Mods](#mods) | 1 |  |  |
| [Falling and the deep](#falling-and-the-deep) | 3 |  |  |
| [Clones](#clones) | 17 | [Ground and gravity](#ground-and-gravity), [Mining and placing](#mining-and-placing) | [Ground and gravity](#ground-and-gravity), [Plants](#plants), [Saves](#saves) |

## Places

Which places lead to which, as far as this run proves it. An arrow is a trip that a test made: a body walked or fell from one place to the other. A solid arrow was made in Worlds itself. A dotted arrow was made only in a test scene, so it shows that the parts connect, not that they do so in Worlds. A place with no arrow has nothing proven about how to get there.

```mermaid
flowchart LR
    worldStart[where Worlds starts]
    sinkholeRim[the rim of the sinkhole]
    caves[the caves]
    underRock[where the rock ends]
    trunkFoot[the ground at the trunk door]
    trunk[up the trunk]
    shipPivot[a pivot of the Ship]
    otherTrunk[the top of another trunk]
    otherGround[the ground under another trunk]
    flatGround[flat ground under a risen one]
    risenCity[a risen city]
    risenWilds[risen wild ground]
    risenBackrooms[risen backrooms]
    risenVaults[risen vaults]
    flatGround -.->|walked in stair| risenCity
    risenCity -.->|walked in stair| flatGround
    flatGround -.->|walked in stair| risenWilds
    risenWilds -.->|walked in stair| flatGround
    flatGround -.->|walked in stair| risenBackrooms
    risenBackrooms -.->|walked in stair| flatGround
    sinkholeRim -->|fell| caves
    caves -->|fell| underRock
    flatGround -.->|walked in risenvaults| risenVaults
    trunkFoot -.->|walked in ship| trunk
    trunk -.->|walked in ship| shipPivot
    otherTrunk -.->|walked in ship| otherGround
    trunkFoot -->|walked| trunk
    worldStart -->|walked| trunkFoot
```

| From | To | How | World or scene | Test |
| --- | --- | --- | --- | --- |
| flat ground under a risen one | a risen city | walked | stair | `structure/tripcity` |
| a risen city | flat ground under a risen one | walked | stair | `structure/tripcity` |
| flat ground under a risen one | risen wild ground | walked | stair | `structure/tripwild` |
| risen wild ground | flat ground under a risen one | walked | stair | `structure/tripwild` |
| flat ground under a risen one | risen backrooms | walked | stair | `structure/triprooms` |
| risen backrooms | flat ground under a risen one | walked | stair | `structure/triprooms` |
| the rim of the sinkhole | the caves | fell | worlds | `structure/sinkhole` |
| the caves | where the rock ends | fell | worlds | `structure/forcedroute` |
| flat ground under a risen one | risen vaults | walked | risenvaults | `structure/hiddenvaultsclimb` |
| the ground at the trunk door | up the trunk | walked | ship | `ship/connected` |
| up the trunk | a pivot of the Ship | walked | ship | `ship/connected` |
| the top of another trunk | the ground under another trunk | walked | ship | `ship/other-trunk` |
| the ground at the trunk door | up the trunk | walked | worlds | `ship/default-climb` |
| where Worlds starts | the ground at the trunk door | walked | worlds | `ship/hike` |

Reached from where Worlds starts by trips made in Worlds: where Worlds starts, the ground at the trunk door, up the trunk.

Not reached that way: the rim of the sinkhole, the caves, where the rock ends, a pivot of the Ship, the top of another trunk, the ground under another trunk, flat ground under a risen one, a risen city, risen wild ground, risen backrooms, risen vaults.

Of those, reached once trips made in test scenes count too: a pivot of the Ship.

## Space

**Each further step through the honeycomb more than doubles the number of cells within reach.**

| Test | steps | cells within them | cells within one step fewer | growth |
| --- | --- | --- | --- | --- |
| `demo/growth` | 2 | 115 | 13 | 8.846 |
| `demo/growth` | 3 | 927 | 115 | 8.061 |
| `demo/growth` | 4 | 5128 | 927 | 5.532 |
| `demo/growth` | 5 | 15237 | 5128 | 2.971 |

**A walk of five equal legs with a right turn after each ends where it began. In flat space it would take four.**

| Test | leg length | ended this far from its start |
| --- | --- | --- |
| `demo/holonomy` | 1.061 | 0.01038 |

**After those five legs and five right turns, a turn and a quarter in all, the walker faces the way it first faced.**

| Test | facing off its first direction (degrees) |
| --- | --- |
| `demo/holonomy` | 0.7504 |

### Space: acts on

[Movement](#movement): **A body launched level at speed v at height h over flat ground falls slower than one dropped from rest: after a time t its downward speed is less by v^2 tanh(h) t.**

| Test | speed | height | seconds | fell slower by | predicted |
| --- | --- | --- | --- | --- | --- |
| `flat/curve` | 0.4 | 0.998 | 0.25 | 0.03341 | 0.03043 |

## Ground and gravity

**A thrown block falls and comes to rest where it hits something solid.** Checked by `demo/throw`.

**On the way up to a risen ground and back down, the pull of gravity changes gradually and never jumps.**

| Test | largest change in one step | rose |
| --- | --- | --- |
| `structure/tripcity` | 0.08258 | 1.999 |
| `structure/tripwild` | 0.07794 | 2.056 |
| `structure/triprooms` | 0.08258 | 2.114 |
| `structure/tripstacked` | 0.08221 | 2.174 |
| `structure/tripcities` | 0.08221 | 1.94 |
| `structure/tripwildwild` | 0.07794 | 2.056 |
| `structure/tripspiral` | 0.07794 | 2.056 |
| `structure/tripdrift` | 0.08258 | 2.114 |
| `structure/triplantern` | 0.08221 | 1.94 |
| `structure/trippaired` | 0.08258 | 2.114 |
| `structure/trippairedwild` | 0.07794 | 2.056 |

**The Ship's weight never cuts: all the way from the ground to a pivot it changes by less than a fiftieth of a gravity from one step to the next.**

| Test | largest change in one step |
| --- | --- |
| `ship/connected` | 0.01992 |

**Up a trunk from a ground, weight changes by no more than a tenth between two painted bands, from 1.0 at the foot to 1.4 at the keel.**

| Test | weight at the foot | weight at the keel | largest change between bands |
| --- | --- | --- | --- |
| `trunk/weight` | 1 | 1.4 | 0.1 |

**In a zone that declares its weight, a jump clears the ordinary jump height divided by the weight.**

| Test | weight | rose | jump height over weight |
| --- | --- | --- | --- |
| `zones/jump` | 0.5 | 0.1701 | 0.17 |
| `zones/jump` | 1.4 | 0.06064 | 0.06071 |
| `zones/jump` | 2 | 0.04247 | 0.0425 |

**A zone's declared down holds the body: where it points sideways, a body stands on a wall, upright to it and well above the ground below.**

| Test | above the ground | floor tilt in degrees |
| --- | --- | --- |
| `zones/wall` | 0.3792 | 1.569 |

**The assembly deck's track builds that sooner than a bare deck does.**

| Test | share of what was left gained on bare floor | on the track |
| --- | --- | --- |
| `zones/conditioning` | 0.1175 | 0.3127 |

**A zone's weight can change evenly along it, from one end to the other.**

| Test | farthest from an even change | places measured |
| --- | --- | --- |
| `zones/ramp` | 4.661e-05 | 8 |

### Ground and gravity: acts on

[Plants](#plants): **A strain bred at 1.8 yields nothing extra at 2.0: ripe, it gives back only itself, still bred for 1.8, where the same genes bred within a tenth of the weight give more.**

| Test | weight where planted | bred for 2.0 | bred for 1.9 | bred for 1.8 |
| --- | --- | --- | --- | --- |
| `plant/weight` | 2 | 3 | 3 | 1 |

[Mining and placing](#mining-and-placing): **In a spun place heavier than a ground, mining is slow until the body is used to the weight.**

| Test | seconds for granite at first | ten minutes on |
| --- | --- | --- |
| `zones/conditioning` | 3.747 | 3.212 |

[Clones](#clones): **A spool says what weight its recording was made at.**

| Test | weight kept | name |
| --- | --- | --- |
| `zones/spool` | 1.4 | `spool with a recording made at 1.4 g` |

[Clones](#clones): **A clone replays under the weight where it plays: a jump recorded where weight is heavy goes higher where it is light.**

| Test | rose while recording at 1.4 | rose replayed at 0.5 |
| --- | --- | --- |
| `zones/clone` | 0.06064 | 0.1701 |

### Ground and gravity: acted on by

- [Clones](#clones): A spool copied from a spool keeps the walk and loses the conditions: the copy has the same steps, jumps and placing, and no longer says what weight it was made at.

## Movement

**Pushing into a corner does not move the body.**

| Test | moved | seconds pushing |
| --- | --- | --- |
| `flat/corner` | 2.611e-05 | 2 |

**A standing jump rises to the body's jump height.**

| Test | rose | expected | jump height setting |
| --- | --- | --- | --- |
| `flat/jump` | 0.08497 | 0.085 | 0.085 |

**A standing jump does not drift sideways.**

| Test | fastest sideways speed |
| --- | --- |
| `flat/jump` | 3.068e-07 |

**How far away a place is, and which way, comes out right however close it is: from a millionth of a unit to a thousandth, in every direction, a route's waypoint and a mark's sighting each give a heading and the true distance.**

| Test | places asked about | waypoints right | sightings right |
| --- | --- | --- | --- |
| `flat/near` | 256 | 256 | 256 |

**The body walks up a step one block high without leaving the ground.**

| Test | steps spent off the ground |
| --- | --- |
| `flat/stair` | 0 |

**Walking covers the same distance whether time advances in long steps or in short ones.**

| Test | walked in long steps | long step (seconds) | walked in short steps | short step (seconds) |
| --- | --- | --- | --- | --- |
| `flat/timestep` | 0.4321 | 0.5 | 0.432 | 0.016 |

**On level ground the body walks at its walk speed whichever way it faces.**

| Test | heading (degrees) | walked | expected | walk speed setting |
| --- | --- | --- | --- | --- |
| `flat/walk` | 0 | 0.6742 | 0.675 | 0.225 |
| `flat/walk` | 90 | 0.6741 | 0.675 | 0.225 |
| `flat/walk` | 180 | 0.6742 | 0.675 | 0.225 |
| `flat/walk` | 270 | 0.6742 | 0.675 | 0.225 |

**On the ground the body never moves faster than its walk speed, or than the speed it landed with.**

| Test | largest excess | at second |
| --- | --- | --- |
| `flat/walk` | 2.98e-08 | 17.41 |
| `flat/wall` | 0 | 0 |
| `slope/across` | 0 | 0 |
| `slope/downhill` | 0 | 0 |
| `slope/hopping` | 0 | 0 |
| `slope/steep` | 0 | 0 |
| `slope/turning` | 0 | 0 |
| `slope/uphill` | 0 | 0 |
| `slope/wall` | 0 | 0 |
| `slope/wall` | 0 | 0 |
| `slope/wall` | 0 | 0 |
| `slope/wall` | 0 | 0 |

9 more checks of this law held. `caapi-headless claims` lists every check.

**The body cannot walk up a wall two blocks high.**

| Test | climbed |
| --- | --- |
| `flat/wall` | 5.141e-07 |

**A bypass handle stays at its detent only while use is held on it, and falls back the moment it is let go; closing the pivot feed while the handle is down counts for nothing on the card.**

| Test | steps counted after lifting alone | after closing the feed with the handle down |
| --- | --- | --- |
| `ship/two-hands` | 2 | 2 |

**A closed door stops a body, and using it opens the whole door, which a body then walks through.**

| Test | short of the far side with it shut | with it open |
| --- | --- | --- |
| `ship/doors` | 0.1982 | 0.08354 |

**Without the glide, which only the ending of these worlds gives, holding the zoom does nothing in survival.**

| Test | zoom |
| --- | --- |
| `move/dolly` | 1 |

**With the glide, zooming in and letting go with a lens carries the body forward while the view widens, so what was zoomed on keeps its size: the sinh of the distance to it times the zoom is the same before and after, the zoom ends at one, and the lens is spent.**

| Test | distance before | zoom | distance after | size before | size after | seconds gliding |
| --- | --- | --- | --- | --- | --- | --- |
| `move/dolly` | 0.1094 | 0.2313 | 0.02517 | 0.02534 | 0.02518 | 0.048 |

**Where weight is under a tenth of a ground's, a body next to a surface moves at walking pace and stops when it lets go of the keys.**

| Test | weight | speed holding forward | speed after letting go |
| --- | --- | --- | --- |
| `zones/float` | 0.02 | 0.2193 | 0.0005428 |

**Where weight is under a tenth of a ground's, pushing up from a surface sends a body drifting: out of reach of everything it keeps going the way it left and the keys change nothing.**

| Test | height when the key was let go | height after steering | speed up when let go | speed across before steering | speed across after |
| --- | --- | --- | --- | --- | --- |
| `zones/float` | 0.03734 | 0.07117 | 0.1794 | 0.003727 | 0.005438 |

### Movement: acts on

[Built worlds](#built-worlds): **A clone replaying a held use is a second hand: while it keeps the bypass handle at its detent, closing the pivot feed counts, and the card runs on to lit lamps.**

| Test | steps counted with the clone holding | steps done at the end |
| --- | --- | --- |
| `ship/two-hands` | 3 | 5 |

### Movement: acted on by

- [Space](#space): A body launched level at speed v at height h over flat ground falls slower than one dropped from rest: after a time t its downward speed is less by v^2 tanh(h) t.
- [Perception](#perception): Blocks that a dose reveals are solid: the body can climb a stair made of them.
- [Perception](#perception): A stair of hidden blocks can be climbed while perception reveals them.
- [Perception](#perception): Hidden blocks that are revealed while the body is inside them stay passable.
- [Perception](#perception): Revealed hidden blocks turn solid once the body is no longer inside them.
- [Perception](#perception): Hidden blocks that are not revealed do not hold the body up.
- [Perception](#perception): Perception that lowers the jump height lowers the jump by as much.
- [Perception](#perception): Perception that lowers the walk speed slows the walk by as much.

## The loaded world

**However far the player flies, cells are drawn where they are.**

| Test | flown | largest offset |
| --- | --- | --- |
| `live/drift` | 1 | 8.464e-05 |
| `live/drift` | 2 | 0.0001692 |
| `live/drift` | 3 | 0.0002331 |
| `live/drift` | 4 | 0.0001195 |
| `live/drift` | 5 | 0.0001627 |
| `live/drift` | 6 | 0.0001618 |

**A block the player placed is still there after its cell was dropped and made again.**

| Test | placed | found afterwards |
| --- | --- | --- |
| `live/edit-kept` | `base:wood-planks` | `base:wood-planks` |

## Built worlds

**Each moon has ground of its own: on top, wherever it was sounded, an Ochre has sand, red sandstone or water and a Monu basalt, gabbro or peroxide, with no grass or tree of the starting ground on either.**

| Test | places sounded on the Ochre | with its own ground on top | places sounded on the Monu | with its own ground on top there |
| --- | --- | --- | --- | --- |
| `moon/ground` | 23 | 23 | 24 | 24 |

**The void under the default world changes going sideways, not only going down: in its first layer some places are filled almost wholly by the hanging lattice's steel and concrete and others almost wholly by the marble limbs of the branching void, which fills that layer in half the regions.**

| Test | places where the first layer holds either | ninefold more lattice than limb | ninefold more limb than lattice | lattice cells | limb cells |
| --- | --- | --- | --- | --- | --- |
| `structure/regions` | 58 | 20 | 6 | 10894 | 16060 |

**Below the void there is something to find: on the rock at the bottom, under some of the ground vertices near spawn, stand ruins of concrete with crystal at their heart.**

| Test | ground vertices searched | ruins found on the bottom rock | crystal cells in them |
| --- | --- | --- | --- |
| `structure/ruins` | 160 | 9 | 36 |

**The default world's ground has plains, mountains and valleys: away from where it starts much of it lies nearly level, and some stands high above that or drops deep below it.**

| Test | places sampled | nearly level | high | deep | highest relief | lowest relief |
| --- | --- | --- | --- | --- | --- | --- |
| `terrain/shape` | 2000 | 1073 | 120 | 94 | 3.115 | -2.857 |

**Every world and every scene the menu offers, with every choice a scene takes, starts and generates the chunks around the body.**

| Test | started | offered |
| --- | --- | --- |
| `worlds/every-start` | 180 | 180 |

**The stair route through the structure can be walked on foot from its first stop to its last.**

| Test | stops reached | climbed |
| --- | --- | --- |
| `structure/arbor` | 97 | 4.294 |
| `structure/arch` | 100 | 2.122 |
| `structure/babel` | 33 | 1.424 |
| `structure/backroomsbasement` | 13 | 0.2962 |
| `structure/backroomsstairs` | 14 | 0.4322 |
| `structure/palace` | 14 | 0.5155 |
| `structure/stairs` | 126 | 3.183 |
| `structure/grove` | 16 | 0.6673 |
| `structure/vaults` | 17 | 0.5391 |

**The arbor's decks hold a breeding bench: the nearest one to a deck stands high over the ground and opens where it stands.**

| Test | searched from this far up the axis | bench this far over the ground | mutation odds at the bench | at the foot of the tree |
| --- | --- | --- | --- | --- |
| `structure/arborbench` | 3.2 | 3.417 | 0.07494 | 0.09001 |

**Flying over the city there is always city below, and never bare ground.**

| Test | flown | below |
| --- | --- | --- |
| `structure/endless` | 0.5 | `base:white-brick` |
| `structure/endless` | 1 | `base:basalt` |
| `structure/endless` | 1.5 | `base:basalt` |
| `structure/endless` | 2 | `base:basalt` |
| `structure/endless` | 2.5 | `base:basalt` |
| `structure/endless` | 3 | `base:concrete` |
| `structure/endless` | 3.5 | `base:concrete` |
| `structure/endless` | 4 | `base:concrete` |
| `structure/endless` | 4.5 | `base:concrete` |
| `structure/endless` | 5 | `base:concrete` |

**A structure can paint only into what is solid: of a box that straddles flat ground, the cells under the ground take the material and the cells above it stay open.**

| Test | cells that took the material | cells of the box under the ground | highest of them above the ground |
| --- | --- | --- | --- |
| `structure/inlay` | 48 | 48 | -0.02811 |

**A ground's own rule decides where its ports are: under a rule that takes every vertex, the vertex next to the world's start is a port, and the start itself never is.**

| Test | nearest port from the start | one edge |
| --- | --- | --- |
| `structure/portrule` | 1.061 | 1.061 |

**A port rule that rolls is refused: once it is asked, the world stops with a message.** Checked by `structure/portroll`.

**A ground's rule is handed a site that lies in the ground, whichever way the asker stands: a rule that reads the four ground faces around a vertex answers an upright asker as it answers one lying in the ground.**

| Test | vertices asked both ways | answered the same | ports among them |
| --- | --- | --- | --- |
| `structure/portfaces` | 81 | 81 | 24 |

**In the city a port is dressed as a pit under a steel frame: steel stands within the pit's width of the port's vertex.**

| Test | nearest steel to the port's vertex | the pit's width |
| --- | --- | --- |
| `structure/cityport` | 0.04968 | 0.36 |

**A tile that paints farther from its ground than the reach its world gave it is refused: once it runs, the world stops with a message.** Checked by `structure/overreach`.

**A structure that grows when someone comes near is refused if it paints back toward the world's start from its own corner: once it runs, the world stops with a message.**

| Test | refused |
| --- | --- |
| `structure/backgrowth` | 1 |

**Where a structure that grows when someone comes near and one placed ahead of time paint and weigh the same cells, they come out the same whichever way the player went first.**

| Test | blocks read | painted | blocks differing | weights differing |
| --- | --- | --- | --- | --- |
| `structure/cousins` | 4 | 4 | 0 | 0 |

**Each cabin of the Ship has a bus room whose panel has breakers, some closed and one open.**

| Test | cabins with such a panel |
| --- | --- |
| `ship/bus-rooms` | 3 |

**Following the switching card in a bus room in order lights its dead lamps, which stay dark until the last step; a later step's breaker turned first counts for nothing.**

| Test | steps done | counted from a turn out of order |
| --- | --- | --- |
| `ship/bus-card` | 5 | 0 |

**A card step that names a missing breaker can be completed at the breaker in that position: with A-1's plate renumbered to A-3, the card still works through at that breaker.**

| Test | steps done | lamps lit |
| --- | --- | --- |
| `ship/bus-card` | 5 | 1 |

**A logbook row keeps the value the gauge showed when it was written, however the gauge reads afterwards, and writing one takes a pencil.**

| Test | shown when written | in the row later | on the gauge later |
| --- | --- | --- | --- |
| `records/logbook` | 54.4 | 54.4 | 54.3 |

**What is written in a logbook, margin note and all, is in the save and comes back with it.**

| Test | rows after loading |
| --- | --- |
| `records/logbook` | 1 |

**A logbook keeps apart what was read at the gauge, what was filled in afterwards and what was worked out from other rows, and only readings can have a gap between them filled.**

| Test | rows | filled at | worked out |
| --- | --- | --- | --- |
| `records/series` | 4 | 60.53 | 54.5 |

**A summary gauge stays green while one part is over its limit: on some gauges one part always reads over, and the average on the front never does.**

| Test | sound gauges | with a part over | readings with a part over | of them green in front |
| --- | --- | --- | --- | --- |
| `records/summary` | 536 | 264 | 1320 | 1320 |

**A meter with no reference in reach cannot be trimmed, and still shows readings of its own that look in order.**

| Test | refused the trim | reads | limit |
| --- | --- | --- | --- |
| `records/trim` | 1 | 12.81 | 15 |

**A meter trimmed against a reference agrees with it. An untrimmed meter drifts.**

| Test | off the reference untrimmed | just trimmed | twenty minutes on | drift with no reference |
| --- | --- | --- | --- | --- |
| `records/trim` | 0.8559 | 0 | 0.8555 | 0.8555 |

**Every one of a trunk's 43 landings has its number on the wall in digit blocks, counting up from the foot, and each of the ground trunk's weight bands has its weight written over it.**

| Test | landings numbered | bands with their weight |
| --- | --- | --- |
| `trunk/numbers` | 43 | 4 |

**Each of the three arms of the pivot over the trunk is furnished differently, as a reactor deck, a catch station and a bearing housing: at one and the same spot the first has the glass of its conversion bay, the second a wooden rack and the third nothing.**

| Test | arms with glass there | with a rack | with nothing |
| --- | --- | --- | --- |
| `ship/pivot-rooms` | 1 | 1 | 1 |

**In the pivot's reactor deck a logbook hangs within reach of a gauge, and neither other arm has one there.**

| Test | arms searched | with a book beside a gauge |
| --- | --- | --- |
| `ship/pivot-rooms` | 3 | 1 |

**A world may give the engine more than one edge tile, and each of them runs: on a rig with two, each marks the start of the edges near spawn with its own stone.**

| Test | edge tiles | marks found near spawn |
| --- | --- | --- |
| `structure/twoedges` | 2 | 2 |

**Within 2.5 units of the caves world's root, most of the cave air in a band of rock under the ground is one connected space.**

| Test | separate spaces | cells of cave air | in the largest space | its share |
| --- | --- | --- | --- | --- |
| `structure/cavenetwork` | 12 | 31948 | 28849 | 0.903 |

**A connector's route leads on foot from the lower ground up onto the risen one.**

| Test | ended this high |
| --- | --- |
| `structure/risen` | 2.048 |
| `structure/spiral` | 2.048 |
| `structure/drift` | 2.048 |
| `structure/lantern` | 2.048 |
| `structure/paired` | 2.048 |
| `structure/stacked` | 2.048 |
| `structure/stackedrooms` | 2.162 |
| `structure/wild` | 2.105 |

**The default world raises a grove of treehouses among its landmarks, and its route climbs the grove's spiral stair: at least as many of its stops stand on spruce treads as the stair has treads below the deck.**

| Test | route stops | stops on a spruce tread | treads below the deck |
| --- | --- | --- | --- |
| `structure/spawngrove` | 357 | 15 | 15 |

**A body dropped into the default world's sinkhole falls most of an edge below the ground before it lands.**

| Test | fell | least expected |
| --- | --- | --- |
| `structure/sinkhole` | 1.642 | 0.9 |

**Under a port in the city's streets a stair well runs down through the rock: a body let go in it most of an edge below the street drops less than one turn of the stair and lands on a steel tread, the city's own.**

| Test | let go this far below the street | dropped | one turn of the stair | landed on |
| --- | --- | --- | --- | --- |
| `structure/well` | 0.9984 | 0.2903 | 0.36 | `base:steel` |

**A well's stair is made of its ground's own stone: under the vaults a body let go in a port's well lands on a marble tread.**

| Test | let go this far below the floor | dropped | landed on |
| --- | --- | --- | --- |
| `structure/vaultwell` | 0.9984 | 0.1432 | `base:marble` |

**Under a city the caves three edges down are a cistern: water lies on the floor of the chamber a well passes there, and none of the loam an open cave has at that depth.**

| Test | edges down the well | its own material | found within reach | the open caves' material | found within reach of it |
| --- | --- | --- | --- | --- | --- |
| `structure/citycaves` | 2.85 | `base:water` | 1 | `base:silty-loam` | 0 |

**Under the backrooms the caves four edges down are a boiler room: lava lies in the chamber a well passes there, and none of the glass beams an open cave has at that depth.**

| Test | edges down the well | its own material | found within reach | the open caves' material | found within reach of it |
| --- | --- | --- | --- | --- | --- |
| `structure/backroomscaves` | 3.85 | `base:lava` | 1 | `base:glass` | 0 |

**Under the vaults the caves three edges down are a reliquary: red sandstone is laid in the floor of the chamber a well passes there, and none of the loam an open cave has at that depth.**

| Test | edges down the well | its own material | found within reach | the open caves' material | found within reach of it |
| --- | --- | --- | --- | --- | --- |
| `structure/vaultscaves` | 2.85 | `base:red-sandstone` | 1 | `base:silty-loam` | 0 |

**A well's stair can be walked down past the joints between its edges: a body follows it on foot from the mouth to its last tread three edges down.**

| Test | stops reached | edges descended | standing on |
| --- | --- | --- | --- |
| `structure/wellstair` | 72 | 2.954 | `base:limestone` |

**A well's stair is one flight: going down its shaft a cell at a time through the rock, the tread moves on round the shaft by one step, the same way round every time, across the joints between the edges it is painted in.**

| Test | stair | cells down the shaft read | steps that broke the flight | first broken this many cells down | tread cells there | also there |
| --- | --- | --- | --- | --- | --- | --- |
| `structure/wellflight` | `base:concrete` | 72 | 0 | 0 | 0 | `nothing` |
| `structure/vaultwellflight` | `base:marble` | 72 | 0 | 0 | 0 | `nothing` |
| `structure/citywellflight` | `base:steel` | 72 | 0 | 0 | 0 | `nothing` |
| `structure/wildwellflight` | `base:spruce-wood` | 48 | 0 | 0 | 0 | `nothing` |

**A pole stair in the lattice is one flight over the joint between two edges: read a cell at a time along the pole on both sides of the landing at the joint, each tread lies as many steps further round the pole, the same way round, as it lies cells further on.**

| Test | ground vertex searched | first edge of the stair, counted along the line from the ground | cells read | cells off the flight | first off this many cells from the stair's foot | joint this many cells from the stair's foot |
| --- | --- | --- | --- | --- | --- | --- |
| `structure/latticeflight` | 8 | 1 | 32 | 0 | 0 | 24 |
| `structure/latticeflight` | 29 | 1 | 32 | 0 | 0 | 24 |
| `structure/latticeflight` | 35 | 1 | 32 | 0 | 0 | 24 |
| `structure/voidflight` | 20 | -6 | 32 | 0 | 0 | 24 |

**The default world's ground has a bottom: a body let go far enough under it is in the open and falls.**

| Test | let go this far below the ground | fell in a second |
| --- | --- | --- |
| `structure/void` | 6.491 | 1.382 |

**The void under the default world's ground comes in layers, a lattice near the underside and floating islands below it: a body let go under spawn lands on one of them.**

| Test | landed this far below the ground | landed on |
| --- | --- | --- |
| `structure/void` | 8.105 | `base:marble` |

**The hanging maze holds a body up: set down on a walkway, it stands on the deck just over the maze's plane.**

| Test | standing this far over the plane |
| --- | --- |
| `structure/maze` | 0.04553 |

**The hanging maze's walkways run on along the honeycomb's lines: a body walks along one from beside a vertex to beside the vertex two edges on and never leaves the deck.**

| Test | stops reached | stops | edges walked | steps off the ground | over the plane at the end |
| --- | --- | --- | --- | --- | --- |
| `structure/maze` | 8 | 8 | 1.957 | 0 | 0.04553 |

**The hanging maze has no walls or rails: a body that walks off the side of a walkway falls below the maze's plane.**

| Test | over the plane a second after stepping off |
| --- | --- |
| `structure/maze` | -1.244 |

**Near spawn the default world's crust is thin in places: a body let go three and a half edges under the ground there is in the open and falls.**

| Test | let go this far below the ground | rock ends there this many edges down | solid cells where it was let go | fell in a second |
| --- | --- | --- | --- | --- |
| `structure/window` | 4.195 | 2.007 | 0 | 0.7873 |

**Near spawn the default world's crust is thick in places: three and a half edges under the ground there, a body is inside solid rock.**

| Test | placed this far below the ground | rock ends there this many edges down | solid cells where the body is |
| --- | --- | --- | --- |
| `structure/shield` | 4.196 | 5.454 | 1 |

**Under the default world a way down from the caves, a drain or a well, comes out where the rock ends: under one of the ground vertices nearest spawn, the first vertex past the rock's underside carries a deck of their wood.**

| Test | ground vertices searched | deck cells of the wood found | rock ends this many edges down there |
| --- | --- | --- | --- |
| `structure/waydown` | 56 | 80 | 2.005 |

**Under the default world a line of edges that rolls a gallery is a tunnel through the rock: on every such edge deep inside the rock near spawn, the cell at the middle of the edge is air.**

| Test | gallery edges found | hollow at the middle |
| --- | --- | --- |
| `structure/gallery` | 20 | 20 |

**Near spawn the default world lays a route from a sinkhole's chamber down through its cave tree to a drain: a body let go at the top of that drain's chute falls through it and stands where the rock ends, within half an edge of the underside.**

| Test | stops under the ground | standing on | depth in edges | underside there in edges |
| --- | --- | --- | --- | --- |
| `structure/forcedroute` | 89 | `base:basalt` | 5.455 | 5.577 |

**A world's vertex tile runs at the ground's vertices: a rig whose vertex tile stands a four cell column of limestone on each leaves limestone near spawn in whole columns, where the bare ground has none.**

| Test | limestone cells on bare ground | limestone cells under the rig | columns |
| --- | --- | --- | --- |
| `structure/vertexmarks` | 0 | 20 | 5 |

**Every brush a tile paints near where a world starts lies on a line through one of that tile's own vertices: an edge tile's two ends within the span of edges the brush covers, a face tile's five corners within eight edges beyond that span, a ground's foot tile its foot within the edges that ground rose.**

| Test | world | brushes counted | brushes on no line through the tile's vertices |
| --- | --- | --- | --- |
| `structure/footprint` | `` | 13545 | 0 |
| `structure/footprintcity` | `city` | 7529 | 0 |
| `structure/footprintbackrooms` | `backrooms` | 16936 | 0 |
| `structure/footprintlibrary` | `library` | 11141 | 0 |
| `structure/footprintvaults` | `vaults` | 25551 | 0 |
| `structure/footprintcaves` | `caves` | 2621 | 0 |
| `structure/footprintlattice` | `lattice` | 748 | 0 |
| `structure/footprintterraces` | `terraces` | 1275 | 0 |
| `structure/footprintgarden` | `garden` | 506 | 0 |
| `structure/footprinttrellis` | `trellis` | 1830 | 0 |

**Nothing plain is laid at the foot of a hidden stair: the body stands on its own ground or on mist stone.**

| Test | under the lower door |
| --- | --- |
| `structure/hiddenvaults` | `base:dirt` |

**Without mist sight a body following the hidden stair to the vaults does not leave the ground it started on.**

| Test | height gained |
| --- | --- |
| `structure/hiddenvaults` | -6.453e-05 |

**Subway lines run under the city's streets: a body let go over a track lands on its ballast or a rail, below the street.**

| Test | standing on | this far under the ground |
| --- | --- | --- |
| `structure/citytunnel` | `base:gravel` | 0.3171 |

**A subway station has platforms above its track: a body set down on a platform's edge stands on it below the street, and the edge lies higher than the ballast of the track beside it.**

| Test | standing this far under the street | platform's edge this far under it | ballast this far under it |
| --- | --- | --- | --- |
| `structure/subwaystation` | 0.2326 | 0.3018 | 0.3885 |

**A deep subway station has a mezzanine between its platforms and the street: a body set down on a mezzanine floor stands on it below the street and above the nearest platform.**

| Test | mezzanine this far under the street | platform this far under the street |
| --- | --- | --- |
| `structure/subwaymezzanine` | 0.2434 | 0.4567 |

**A deep subway station is reached on foot from the street: from the sidewalk a body walks down the street entrance's stair to the mezzanine, across it and down the mezzanine's stair onto a platform.**

| Test | stops reached | stops | cells walked down | standing on |
| --- | --- | --- | --- | --- |
| `structure/subwaywalk` | 13 | 13 | 12.82 | `base:concrete` |

**A transfer joins a shallow subway line to the deep line it crosses: a body walks from the shallow line's track down the passage's stair and onto the deep line's track.**

| Test | stops reached | stops | cells walked down | standing on |
| --- | --- | --- | --- | --- |
| `structure/subwaytransfer` | 8 | 8 | 4.138 | `base:gravel` |

**A shallow subway platform stands two cells over the ballast with at least four cells clear over it under the street, and a body set on it stands and walks its length.**

| Test | cells clear over the platform | platform over the ballast (cells) | walked | standing on |
| --- | --- | --- | --- | --- |
| `structure/shallowplatform` | 4 | 2 | 0.3611 | `base:concrete` |

**Where a subway line ends short of a port, a doorway leads from its track into the well's shaft, level with a tread of the well's stair: a body walks from the track through the doorway onto the stair without falling.**

| Test | doorway's floor (cells under the road) | stops reached | stops | cells dropped past the doorway | standing on |
| --- | --- | --- | --- | --- | --- |
| `structure/subwaywell` | 11 | 5 | 5 | -0.1118 | `base:steel` |

**A station that continues across a vertex is whole through the joint: for ten cells either side of it nothing but the line's own two rails stands in the four cells over the ballast, both platform edges run unbroken for the four cells either side of it, short of the entrances' stairs, and a body walks the track bed from one edge into the next.**

| Test | cells blocked over the track | platform edge cells missing | ballast (cells under the road) | stops reached | stops | walked | standing on |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `structure/subwaythrough` | 0 | 0 | 8 | 2 | 2 | 1.028 | `base:gravel` |

**Where a deep subway line passes under a shallow one its bore stays walkable: under the shallow line's ballast a body walks the deep track bed through the crossing from one edge into the next.**

| Test | cells clear over the deep ballast at the crossing | stops reached | stops | walked | standing on |
| --- | --- | --- | --- | --- | --- |
| `structure/subwayunder` | 3 | 2 | 2 | 1.084 | `base:gravel` |

**A station on an abandoned subway line is dark and shut: no lamp hangs in its hall and no stair comes down to it from the street.**

| Test | cells of the hall seen | cells of the hall | lamps | entrances at its end |
| --- | --- | --- | --- | --- |
| `structure/subwayabandoned` | 1584 | 1584 | 0 | 0 |

**Wherever a city risen over the default world's ground is paved, there is ground under the paving.**

| Test | city | columns surveyed | paved | paved over open air | first at vertex | x | y | open cells down |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `structure/streets` | 0 | 376 | 376 | 0 | 0 | 0 | 0 | 0 |
| `structure/streets` | 1 | 376 | 376 | 0 | 0 | 0 | 0 | 0 |
| `structure/streets` | 2 | 376 | 376 | 0 | 0 | 0 | 0 | 0 |
| `structure/streets` | 3 | 376 | 376 | 0 | 0 | 0 | 0 | 0 |
| `structure/streets` | 4 | 376 | 376 | 0 | 0 | 0 | 0 | 0 |

**A city that rose from another city has whole streets: no building of the city below stands up through its paving.**

| Test | city | edges above the one below | columns surveyed | paved | paved over open air |
| --- | --- | --- | --- | --- | --- |
| `structure/stackedstreets` | 0 | 4 | 376 | 376 | 0 |
| `structure/stackedstreets` | 1 | 4 | 376 | 376 | 0 |
| `structure/stackedstreets` | 2 | 4 | 376 | 376 | 0 |
| `structure/stackedstreets` | 3 | 4 | 376 | 376 | 0 |
| `structure/stackedstreets` | 4 | 4 | 376 | 376 | 0 |
| `structure/stackedstreets` | 5 | 2 | 376 | 376 | 0 |

**Watchtowers stand on raised ground in the default world: a watch fire burns at the foot of one within a few hops of spawn, on the surface and not in a cave.**

| Test | hops searched | fire this far above the ground plane |
| --- | --- | --- |
| `structure/watchtower` | 8 | 0.08982 |

**The library's atriums hold a catalog: the nearest one opens its desk where it stands.**

| Test | hops searched |
| --- | --- |
| `structure/librarycatalog` | 12 |

**With mist sight a body follows the hidden stair up and stands on the vaults.**

| Test | height gained | standing on |
| --- | --- | --- |
| `structure/hiddenvaultsclimb` | 2.059 | `base:mist-stone` |

**Under the default world there are things to dig into near spawn: around the ground vertices nearest spawn lie crystal geodes, bunkers holding a sieve and a spool to tape onto, and labs.**

| Test | ground vertices searched | crystal cells | sieves | spools | labs |
| --- | --- | --- | --- | --- | --- |
| `structure/finds` | 400 | 1029 | 8 | 8 | 15 |

**Every pivot of the Ship within four links of the one over the trunk holds one light, one middle and one heavy cabin, at weights 1.0, 1.4 and 1.8, or each of those times (43/45) squared in a cabin that turns in 45 seconds.**

| Test | pivots visited | holding one of each |
| --- | --- | --- |
| `ship/lattice` | 40 | 40 |

**Every cabin of the Ship hangs between two pivots, a link of 28 edges apart, and a pivot weighs a fiftieth of the ground's weight.**

| Test | links followed | ending in a pivot |
| --- | --- | --- |
| `ship/lattice` | 81 | 81 |

**In a 45 s ship every painted band overstates the weight.**

| Test | kind of cabin | bands on its trunk | read | saying more than the weight there | by at least |
| --- | --- | --- | --- | --- | --- |
| `ship/slow-bands` | 0 | 7 | 7 | 7 | 0.003915 |
| `ship/slow-bands` | 1 | 4 | 4 | 4 | 0.03017 |
| `ship/slow-bands` | 2 | 1 | 1 | 1 | 0.07855 |

**Each catch weighs less than the one before it.**

| Test | catches before any time has passed | catches after a long play | lighter than the one before | waits longer than the one before | first, in kilograms | last, in kilograms |
| --- | --- | --- | --- | --- | --- | --- |
| `ship/catches` | 0 | 14 | 13 | 12 | 81 | 6.307 |

**A Monu trunk's foot, the Mast, has no windows below landing 5, and has dark stone buttresses and four rails set in its paving.**

| Test | windowed landings under 5 on the Mast | windowed landings from 5 up | rails found | windowed landings under 5 on an Ochre trunk |
| --- | --- | --- | --- | --- |
| `ship/mast` | 0 | 3 | 4 | 4 |

**A stack of aligned frames shows what no single frame shows.**

| Test | exposures stacked | share of the shape among the brightest, best single frame | aligned stack | best stack on a wrong reference |
| --- | --- | --- | --- | --- |
| `ship/stacking` | 81 | 0.3871 | 0.9032 | 0.129 |

**From the ground a body can walk up the trunk into the keel of a middle cabin, up through its decks and along its tether to a pivot of the Ship, without ever leaving the world.**

| Test | stops reached | started this high | ended this high | weight where it ended | minutes the test walker took |
| --- | --- | --- | --- | --- | --- |
| `ship/connected` | 426 | 0.04553 | 59.55 | 0.02 | 13.57 |

**The trunk and the Ship are in Worlds itself: a trunk stands twelve edges from where the world starts, the same block for block as the one the test walker climbs, and a middle cabin and its pivot hang 43 edges over it.**

| Test | cells compared | cells differing | weight at the pivot |
| --- | --- | --- | --- |
| `ship/default-world` | 12000 | 0 | 0.02 |

**In Worlds the trunk's foot stands in a granite plaza, with three sandstone legs outside its wall.**

| Test | legs found |
| --- | --- |
| `ship/foot` | 3 |

**The Ship goes on as far as it is followed: twelve links out from the pivot over the trunk, every pivot passed still holds one cabin of each kind, and twice the way has laid less than three times as many blocks' worth of brushes, though the Ship branches at every pivot.**

| Test | pivots holding one of each | brushes laid in six links | brushes laid in twelve |
| --- | --- | --- | --- |
| `ship/endless` | 12 | 11101 | 21261 |

**The Ship comes out the same in whatever order it is explored: two cabins four links out along different branches are the same block for block whichever is visited first.**

| Test | cells compared | cells that are not air | cells differing |
| --- | --- | --- | --- |
| `ship/order` | 6912 | 2435 | 0 |

**The trunk under a cabin that is not over the starting ground comes down on a ground of its own: a body walks from the top of a heavy cabin's trunk to its bottom and out of the door, and stands there on a moon that pulls twice as hard as the starting ground.**

| Test | stairs walked down | stairs | weight inside at the bottom | pull outside | standing on |
| --- | --- | --- | --- | --- | --- |
| `ship/other-trunk` | 339 | 339 | 2 | 2 | `base:basalt` |

**A ground at the bottom of a trunk comes out the same whether it is the first thing looked at or is reached by way of the trunk.**

| Test | cells compared | solid | air | cells differing |
| --- | --- | --- | --- | --- |
| `ship/other-order` | 18432 | 15687 | 2745 | 0 |

**Down the middle of every deck of a light, a middle and a heavy cabin a body can walk from one end to the other, through whatever rooms are on it. A keel deck is walked on each side of the hatch into its trunk.**

| Test | stretches walked | stretches |
| --- | --- | --- |
| `ship/aisles` | 18 | 18 |

**Each tether of the Ship has a side room a body can walk into from its stair, on the stretch that passes 0.7 of a ground's weight toward a light cabin, 0.85 toward a middle one and 1.2 toward a heavy one.**

| Test | rooms walked into | at their stated weight |
| --- | --- | --- |
| `ship/side-rooms` | 3 | 3 |

**In Worlds a body standing outside the trunk's door walks in and climbs its stair.**

| Test | corner treads climbed | height gained |
| --- | --- | --- |
| `ship/default-climb` | 32 | 4.152 |

**A light cabin of the Ship has a press, a lab, a breeding bench and a catalog desk, and a middle cabin a workbench, a furnace and an anvil.**

| Test | found in the light cabin | found in the middle cabin |
| --- | --- | --- |
| `ship/shops` | 4 | 3 |

### Built worlds: acts on

[Compounds](#compounds): **Monu's sea comes away by hand: a body that has no tools breaks a block of it and holds it.**

| Test | seconds to break it | blocks of it held |
| --- | --- | --- |
| `moon/sea` | 0.7 | 1 |

[Compounds](#compounds): **At a lab, one block of Monu's sea makes three oxidizer, and one of those, in the lab's oxidize reaction, makes a dose of a compound into a dose of a different one.**

| Test | oxidizer from one block | oxidizer after one reaction | compound changed |
| --- | --- | --- | --- |
| `moon/oxidant` | 3 | 2 | 1 |

[Crafting](#crafting): **With an iron bar, one block of Monu's sea makes a cleaver at a lab.**

| Test | cleavers made |
| --- | --- |
| `moon/oxidant` | 1 |

[Crafting](#crafting): **On a Monu the height sets how fast a furnace works: five times the usual pace deep under the ground, four times in the valleys, the usual pace on the mid slopes, a quarter on the high slopes, and on the high flats it does not light.**

| Test | seconds to smelt on the ground | deep under | in a valley | on a mid slope | on a high slope | made on the high flats |
| --- | --- | --- | --- | --- | --- | --- |
| `air/monu-bands` | 2 | 0.432 | 0.528 | 2.016 | 8.016 | 0 |

[Crafting](#crafting): **In a Monu's trunk a furnace works at its usual pace, whatever the air outside.**

| Test | seconds to smelt on the ground | seconds to smelt in the trunk |
| --- | --- | --- |
| `air/trunk` | 2 | 2.016 |

[Compounds](#compounds): **A Monu board reports nitrogen where an air cell finds none: at the foot of a Monu's trunk the board splits into helium and nitrogen what the cell counts only as residual.**

| Test | oxygen | the cell's residual | the board's helium | the board's nitrogen |
| --- | --- | --- | --- | --- |
| `air/board` | 0.68 | 0.32 | 0.27 | 0.05 |

[Compounds](#compounds): **A press that stands in one of the library's study rooms works where it stands: opened there, it presses a living block into extract.**

| Test | press found this far from the entrance | compounds held after pressing | extract expected |
| --- | --- | --- | --- |
| `structure/librarypress` | 0.8241 | 1 | 1 |

[Plants](#plants): **A bench that stands at a table in one of the library's reading halls opens where it stands.**

| Test | bench found this far from the entrance | looking down at |
| --- | --- | --- |
| `structure/librarybench` | 1.019 | `pharmacology:bench` |

[Crafting](#crafting): **A workbench that stands in one of the library's staff rooms opens where it stands, and steel lockers stand within the room's width of it.**

| Test | looking down at | nearest steel to the workbench | a room's width |
| --- | --- | --- | --- |
| `structure/librarystaff` | `game:workbench` | 0.277 | 0.55 |

[Plants](#plants): **Each tether of the Ship passes through farm bays with plants in them, along the stretch where its weight passes a half.**

| Test | tethers with plants | whose bay spans weight one half |
| --- | --- | --- |
| `ship/bays` | 3 | 3 |

### Built worlds: acted on by

- [Movement](#movement): A clone replaying a held use is a second hand: while it keeps the bypass handle at its detent, closing the pivot feed counts, and the card runs on to lit lamps.

## Climate and terrain

### Climate and terrain: acts on

[Plants](#plants): **A ripe plant yields one of itself and up to two more, in proportion to how well the climate suits it.**

| Test | how well the climate suits it (0 to 1) | yielded | predicted |
| --- | --- | --- | --- |
| `gene/ripening` | 0.8617 | 3 | 3 |

## Air

**Sealed means kept: under a built ground, below where its sealed caves begin, a collector gathers the air at the sealed gain, and on the street above it at none.**

| Test | gain on the street | gain this far down | gain there | the sealed gain |
| --- | --- | --- | --- | --- |
| `structure/sealedair` | 1 | 2.6 | 3 | 3 |

### Air: acts on

[The body](#the-body): **A collector gathers a gas at its level in the local air times the collection rate, and breathing it in puts that much into the body.**

| Test | seconds collecting | first gas breathed in | predicted |
| --- | --- | --- | --- |
| `plant/collector` | 30 | 0.1865 | 0.1865 |

## Mining and placing

**Breaking a block puts one of it in the inventory.**

| Test | held before | held after |
| --- | --- | --- |
| `flat/items` | 0 | 1 |

**Placing a block takes one of it out of the inventory.**

| Test | held before | held after |
| --- | --- | --- |
| `flat/items` | 999 | 998 |

**Half way through its break time a block is still whole and shows mining progress.**

| Test | break time (seconds) | progress shown |
| --- | --- | --- |
| `flat/mining` | 0.7 | 0.48 |

**Holding mine on a block for its break time breaks it and puts it in the inventory.**

| Test | break time (seconds) | held after |
| --- | --- | --- |
| `flat/mining` | 0.7 | 1 |

**A block that needs a pickaxe cannot be mined by hand, however long the key is held.**

| Test | block | seconds held |
| --- | --- | --- |
| `flat/tiers` | `base:sandstone` | 3.2 |

**A pickaxe shortens a block's break time.**

| Test | block | by hand (seconds) | with a wooden pickaxe (seconds) |
| --- | --- | --- | --- |
| `flat/tiers` | `base:sandstone` | 3 | 2.143 |

**With the pickaxe it needs, a block is mined in its shortened break time.**

| Test | block | seconds held |
| --- | --- | --- |
| `flat/tiers` | `base:sandstone` | 2.343 |

**A block cannot be placed where the body stands.** Checked by `flat/place`.

**Using a closed breaker opens it, so its flag turns from red to white, and using it again closes it.**

| Test | opened | closed again |
| --- | --- | --- |
| `use/turns` | 1 | 1 |

**With a tag reader, using a block with an empty hand tells who set it down and when, and says of the ground that it was there as the place was made; without one it tells nothing.**

| Test | read without the reader | set down at | the tag says |
| --- | --- | --- | --- |
| `tags/reader` | 0 | 0.496 | 0.496 |

**A broken logbook takes its pages with it.**

| Test | rows after breaking it |
| --- | --- |
| `records/logbook` | 0 |

**A lettered block's face carries its letters: each one's ink fits inside the face, and different letters draw differently.**

| Test | lettered blocks | with ink inside the face | pairs drawn alike |
| --- | --- | --- | --- |
| `signs/lettering` | 39 | 39 | 0 |

**A ship's hull cannot be broken with any tool.**

| Test | mining tier held | seconds spent mining it |
| --- | --- | --- |
| `trunk/hull` | 4 | 12 |

### Mining and placing: acted on by

- [Clones](#clones): A clone repeats a use: a recording in which a breaker was used once turns it once each time the clone goes through it.
- [Clones](#clones): A block a clone set down is tagged as that clone's.
- [Saves](#saves): Who set each block down is in the save.
- [Ground and gravity](#ground-and-gravity): In a spun place heavier than a ground, mining is slow until the body is used to the weight.

## Crafting

**Queuing a recipe also queues, ahead of it, the recipes that make its missing ingredients.**

| Test | wood held | planks a workbench takes | steps queued for a workbench |
| --- | --- | --- | --- |
| `flat/crafting` | 3 | 9 | 4 |

**Cancelling a craft that has started gives back exactly the ingredients it took.**

| Test | spruce wood back | oak wood back |
| --- | --- | --- |
| `flat/crafting` | 1 | 0 |

**Work for a station waits while the player has used no station of that kind nearby.**

| Test | crafts still waiting |
| --- | --- |
| `flat/crafting` | 1 |

**Once the player has placed and used the station, the work that waited for it is done.**

| Test | crafts still waiting |
| --- | --- |
| `flat/crafting` | 0 |

**Queuing a craft takes its ingredients out of the inventory at once.**

| Test | batches queued | wood left in the inventory |
| --- | --- | --- |
| `flat/queue` | 27 | 0 |

**A craft whose ingredients are missing is not queued.**

| Test | crafts queued |
| --- | --- |
| `flat/queue` | 27 |

**The crafting queue has no size: every batch queued is made.**

| Test | batches queued | planks made | predicted |
| --- | --- | --- | --- |
| `flat/queue` | 27 | 81 | 81 |

**Cancelling work whose ingredients no longer fit in the inventory says what was lost.**

| Test | steps left queued | wood held after |
| --- | --- | --- |
| `flat/refund` | 0 | 0 |

**A secondary click on a recipe queues three of it.**

| Test | crafts queued | wood left in the inventory |
| --- | --- | --- |
| `flat/several` | 3 | 24 |

**A quick click on a recipe queues as many of it as the inventory can pay for.**

| Test | wood held at first | crafts queued | wood left in the inventory |
| --- | --- | --- | --- |
| `flat/several` | 27 | 27 | 0 |

**Asking for more of a recipe when none can be paid for queues nothing and says what is missing.**

| Test | crafts queued |
| --- | --- |
| `flat/several` | 27 |

**A queued craft is cancelled one at a click, three at a right click and every one like it at a crouch click, and what the cancelled crafts took comes back.**

| Test | queued | left after a click | after a right click | after a crouch click | wood before | wood after |
| --- | --- | --- | --- | --- | --- | --- |
| `flat/cancel` | 9 | 8 | 5 | 0 | 999 | 999 |

**Ore comes from the stone around the player: a sieve turns nine of an ore's host rock into one of that ore, and nine of the deepest rocks into two iron.**

| Test | marble sieved | copper ore | gabbro sieved | iron ore |
| --- | --- | --- | --- | --- |
| `flat/sieve` | 9 | 1 | 9 | 2 |

**A recorded spool is never used up as an ingredient: with only a recorded spool, the recipe that takes a spool cannot be made.**

| Test | recorded spools held | recipe |
| --- | --- | --- |
| `clone/spool` | 1 | `game:unwind-spool` |

### Crafting: acted on by

- [Built worlds](#built-worlds): With an iron bar, one block of Monu's sea makes a cleaver at a lab.
- [Built worlds](#built-worlds): On a Monu the height sets how fast a furnace works: five times the usual pace deep under the ground, four times in the valleys, the usual pace on the mid slopes, a quarter on the high slopes, and on the high flats it does not light.
- [Built worlds](#built-worlds): In a Monu's trunk a furnace works at its usual pace, whatever the air outside.
- [Saves](#saves): A save keeps the crafting queue: every step in its order, with what it has taken, what its job still holds and the time it has left.
- [Saves](#saves): Cancelling a step that was loaded from a save gives back what it had taken.
- [Saves](#saves): Work that was loaded from a save is done as it would have been.
- [Saves](#saves): A queued step whose recipe the loaded content does not define is dropped when the save is loaded, and what its job held and had taken goes back to the inventory.
- [Built worlds](#built-worlds): A workbench that stands in one of the library's staff rooms opens where it stands, and steel lockers stand within the room's width of it.

## Learning

**Seeing a hidden family for the first time puts it in the journal: the dose that shows tide adds the entry about the tide.**

| Test | insight |
| --- | --- |
| `biology/tide` | `pharmacology:seen-tide` |

**No recipe waits on an insight: what an insight describes can be made before it is noticed.**

| Test | insight not yet noticed | recipe |
| --- | --- | --- |
| `flat/learning` | `game:sifting` | `game:sift-sand` |

**Breaking the right block is noticed, and the journal keeps what was noticed.**

| Test | block broken | insight |
| --- | --- | --- |
| `flat/learning` | `base:dirt` | `game:sifting` |

**Finishing work at a station can teach an insight.**

| Test | recipe worked | insight |
| --- | --- | --- |
| `flat/learning` | `game:smelt-glass` | `game:charring` |

**A pamphlet in the library holds a rumor: reading it puts one new entry in the journal, reading it again adds none, and it opens no screen.**

| Test | hops searched | noticed before | after one reading | after two |
| --- | --- | --- | --- | --- |
| `structure/libraryrumor` | 12 | 0 | 1 | 1 |

**A pamphlet lies in Babel and holds a rumor: reading it puts one new entry in the journal, reading it again adds none, and it opens no screen.**

| Test | hops searched | noticed before | after one reading | after two |
| --- | --- | --- | --- | --- |
| `structure/babelrumor` | 12 | 0 | 1 | 1 |

## Plants

**A planted plant reads as growing at first, and as ripe once its growing time has passed.**

| Test | growing time (seconds) |
| --- | --- |
| `gene/grow` | 60 |

**A living block that is placed and broken again comes back with the genes it had.** Checked by `gene/kept`.

**Breaking a plant before it is ripe gives back the one plant with its genes, and nothing more.**

| Test | given back |
| --- | --- |
| `gene/ripening` | 1 |

**Breaking a plant that nobody planted gives one of itself.**

| Test | yielded | a ripe planted one would yield here |
| --- | --- | --- |
| `gene/wild` | 1 | 3 |

**Plants of one kind share a stack, identified or not, and each strain keeps its own genes inside it.**

| Test | stacks held | of the first strain | of the second strain |
| --- | --- | --- | --- |
| `gene/unsorted` | 1 | 2 | 3 |

**A bundle is picked from by turning it and then lifting what is on top: turned once and right-clicked, it gives up the whole second strain and keeps the first.**

| Test | lifted out | left in the bundle |
| --- | --- | --- |
| `gene/unsorted` | 3 | 2 |

### Plants: acts on

[Compounds](#compounds): **Pressing a living block yields extract of the compound that its genes make.**

| Test | compounds held | extract expected |
| --- | --- | --- |
| `gene/harvest` | 1 | 1 |

[The body](#the-body): **Eating a living block puts one dose of the compound its genes make into the body.**

| Test | amount in the body | one dose |
| --- | --- | --- |
| `plant/eat` | 1 | 1 |

[Clones](#clones): **A clone places living blocks with their genes: what it set down comes back the same strain.**

| Test | left with the clone | of that strain taken back |
| --- | --- | --- |
| `clone/living` | 0 | 1 |

### Plants: acted on by

- [Ground and gravity](#ground-and-gravity): A strain bred at 1.8 yields nothing extra at 2.0: ripe, it gives back only itself, still bred for 1.8, where the same genes bred within a tenth of the weight give more.
- [Climate and terrain](#climate-and-terrain): A ripe plant yields one of itself and up to two more, in proportion to how well the climate suits it.
- [Built worlds](#built-worlds): A bench that stands at a table in one of the library's reading halls opens where it stands.
- [Built worlds](#built-worlds): Each tether of the Ship passes through farm bays with plants in them, along the stretch where its weight passes a half.

## Breeding

**A cross takes each of its genes from one of its two parents, apart from the occasional mutation.**

| Test | genes taken from a parent | genes in all |
| --- | --- | --- |
| `gene/breed-splice` | 4 | 4 |

### Breeding: acts on

[The body](#the-body): **Splicing uses up the plant and adds one gene to the player's genome.**

| Test | genes before | genes after |
| --- | --- | --- |
| `gene/breed-splice` | 11 | 12 |

## Compounds

**A press turns extract into doses.**

| Test | extract before | doses after | extract after |
| --- | --- | --- | --- |
| `gene/synthesis` | 6 | 2 | 0 |

**A lab reaction whose reagent is missing is not queued, and takes nothing.**

| Test | crafts queued | doses still held |
| --- | --- | --- |
| `gene/synthesis` | 0 | 2 |

**Queuing a lab reaction takes its reagent and its dose at once.**

| Test | reagent left | doses left |
| --- | --- | --- |
| `gene/synthesis` | 0 | 1 |

**A dose cannot be taken by a route whose device the player lacks.**

| Test | route |
| --- | --- |
| `gene/synthesis` | `injected` |

**Every compound the player comes to hold is kept, however many there are.**

| Test | distinct compounds kept | still held with their extract |
| --- | --- | --- |
| `gene/compounds` | 27 | 27 |

**A compound's shelf in the catalog does not depend on how it is turned: all 24 turnings of a shape read the same call number.**

| Test | turnings with the same call number | turnings |
| --- | --- | --- |
| `gene/catalog` | 24 | 24 |

### Compounds: acts on

[The body](#the-body): **Taking a dose puts its compound into the body.**

| Test | compounds in the body |
| --- | --- |
| `gene/synthesis` | 1 |

### Compounds: acted on by

- [Built worlds](#built-worlds): Monu's sea comes away by hand: a body that has no tools breaks a block of it and holds it.
- [Built worlds](#built-worlds): At a lab, one block of Monu's sea makes three oxidizer, and one of those, in the lab's oxidize reaction, makes a dose of a compound into a dose of a different one.
- [Built worlds](#built-worlds): A Monu board reports nitrogen where an air cell finds none: at the foot of a Monu's trunk the board splits into helium and nitrogen what the cell counts only as residual.
- [Plants](#plants): Pressing a living block yields extract of the compound that its genes make.
- [Built worlds](#built-worlds): A press that stands in one of the library's study rooms works where it stands: opened there, it presses a living block into extract.

## The body

**With nothing in the body, its signals stay at rest.**

| Test | signal | level |
| --- | --- | --- |
| `biology/sober` | 0 | 0 |
| `biology/sober` | 1 | 0 |
| `biology/sober` | 2 | 0 |

**The route matters to what reaches you: the body's enzymes rework a compound in the gut and the blood but not in the lungs, so the same dose swallowed comes out more reworked than breathed in.**

| Test | seconds watched | reworked when swallowed | reworked when breathed in |
| --- | --- | --- | --- |
| `biology/route` | 6 | 0.7694 | 0.1694 |

**The body's enzymes can be filled: a compound swallowed with three doses of another that the same enzyme reworks comes through less reworked than swallowed alone, because the enzyme is busy with the other.**

| Test | seconds watched | the other compound reworked alone | first compound left unreworked alone | with the other |
| --- | --- | --- | --- | --- |
| `biology/shield` | 6 | 0.7288 | 0.1826 | 0.483 |

**Every effect the engine reads has a receptor of its own in the starter body: each perception channel is driven by at least one receptor type, and no receptor type drives two.**

| Test | channels | driven by a receptor | receptor types in the body | receptors driving more than one |
| --- | --- | --- | --- | --- |
| `biology/every-effect` | 39 | 39 | 45 | 0 |

**Everything a receptor does is what its pair of halves and the compound in it do when joined into one tape and run as a program whose code and data are the same bytes: it drives each signal's transducer by its amount times how full it is times the share of that transducer's trigger cells the run rewrote, less the brakes it rewrote, and its own answer is how full it is times those drives together, less what wear has taken.**

| Test | receptors answering | pairs whose run rewrote the pocket | largest gap in the answers from the runs | largest gap in the signals' drive from the runs |
| --- | --- | --- | --- | --- |
| `biology/tape` | 38 | 269 | 0 | 0 |

**The same run rewrites the compound: the half of the tape that held it comes out as a new compound, and the body turns some of what a receptor holds into it, so compounds are made from compounds by the receptors they sit in, until products fill all but the room the body keeps for doses.**

| Test | held pairs whose run wrote a new compound | of those products in the blood | compounds in the body | room kept for doses |
| --- | --- | --- | --- | --- |
| `biology/tape` | 104 | 21 | 12 | 4 |

**The starter doses are keys found by the machine: run against the receptors, each drives some receptor's transducer at least half way, by what its run rewrites in the trigger or brake cells.**

| Test | starter dose | strongest drive of a transducer | starter dose | strongest drive of a transducer | starter dose | strongest drive of a transducer |
| --- | --- | --- | --- | --- | --- | --- |
| `biology/keys` | 0 | 1 | 1 | 1 | 2 | 1 |

**Wild compounds differ in how much they touch: some change one thing the body feels, and some change more than three.**

| Test | meals | changing one thing | changing two or three | changing more | changing nothing |
| --- | --- | --- | --- | --- | --- |
| `biology/wild-meals` | 290 | 30 | 38 | 40 | 182 |

**Some compounds do nothing as eaten and act only once the body has changed them.**

| Test | meals that act | only once changed |
| --- | --- | --- |
| `biology/wild-meals` | 108 | 5 |

**Some compounds wear the body out, so that a second meal does less than half as much, and most that act do not.**

| Test | meals that act | much weaker the second time |
| --- | --- | --- |
| `biology/wild-meals` | 108 | 26 |

**Some compounds do harm, and most that act do not.**

| Test | meals that act | harmful |
| --- | --- | --- |
| `biology/wild-meals` | 108 | 11 |

### The body: acts on

[Perception](#perception): **A swallowed dose of the first starter compound raises the mist signal until the hidden mist blocks are revealed.**

| Test | seconds until revealed | mist signal then |
| --- | --- | --- |
| `biology/dosed-climb` | 1 | 0.4142 |

[Perception](#perception): **Tide shows to a body whose mist signal is held below rest: a dose that opens sway pushes mist down, and the tide family's level passes the line where a family is revealed while the mist family's stays under it.**

| Test | tide level sober | seconds after the dose | tide level | mist level | revealed above |
| --- | --- | --- | --- | --- | --- |
| `biology/tide` | 0 | 4 | 0.773 | -0.7028 | 0.6 |

[Perception](#perception): **Withdrawal shows tide: while doses that open mist are kept up the tide family stays under the line where a family is revealed, and after they stop the mist signal falls below rest and tide passes it.**

| Test | doses | seconds apart | highest tide level while dosing | highest after | seconds after the last gap | revealed above |
| --- | --- | --- | --- | --- | --- | --- |
| `biology/rebound` | 9 | 20 | -0.1233 | 0.8012 | 94 | 0.6 |

[Perception](#perception): **Ember does not show to a body that only has mist: the dose that reveals the mist family leaves the ember family under the line where a family is revealed.**

| Test | mist level | ember level | ember level with sway opened too | revealed above |
| --- | --- | --- | --- | --- |
| `biology/ember` | 1.133 | 0.5116 | 0.5448 | 0.6 |

[Perception](#perception): **Ember asks more of a compound than mist does: with the first trigger driven part way the mist family passes the line where a family is revealed and ember does not, and with it driven fully ember passes too.**

| Test | first trigger driven at | mist level | ember level | ember level driven fully | revealed above |
| --- | --- | --- | --- | --- | --- |
| `biology/ember` | 0.4 | 0.741 | 0.2833 | 0.8012 | 0.6 |

[Perception](#perception): **A receptor made of two different halves can do what neither half's own pair does, and a parametric effect has receptors that push it each way: the field of view is widened by one heteromer and narrowed by another, each by its drive's gain times how far its answer passes the least the body notices, on top of what the three signals do.**

| Test | receptors that widen the view | that narrow it | predicted from the receptors | view changed by |
| --- | --- | --- | --- | --- |
| `biology/heteromer` | 1 | 1 | 0.1065 | 0.1065 |

[Perception](#perception): **Some wild strains of mushroom cap show tide when one is eaten, and no wild strain of thornbush, moss or fern does.**

| Test | wild strains tried of each | mushroom caps that showed tide | thornbush | its highest tide level | moss | fern |
| --- | --- | --- | --- | --- | --- | --- |
| `biology/wild-tide` | 27 | 25 | 0 | 0.002045 | 0 | 0 |

[Perception](#perception): **Some wild strains of fern and of flower show mist when one is eaten.**

| Test | wild strains tried of each | ferns that showed mist | flowers | highest mist level |
| --- | --- | --- | --- | --- |
| `biology/wild-mist` | 27 | 1 | 24 | 1.656 |

[Perception](#perception): **Some wild strains of fern show ember when one is eaten, and no wild flower eaten alone does.**

| Test | wild strains tried of each | ferns that showed ember | highest ember level from a flower | revealed above |
| --- | --- | --- | --- | --- |
| `biology/wild-ember` | 27 | 1 | 0.4309 | 0.6 |

[Perception](#perception): **A motion strip put on stops turnsick and takes a fifth off the height of a jump, uses the strip up, and wears off after ten minutes.**

| Test | sliding without | sliding with it | jump before | jump with it | jump once worn off |
| --- | --- | --- | --- | --- | --- |
| `zones/strip` | 0.1191 | 0 | 0.06064 | 0.04855 | 0.06064 |

### The body: acted on by

- [Breeding](#breeding): Splicing uses up the plant and adds one gene to the player's genome.
- [Compounds](#compounds): Taking a dose puts its compound into the body.
- [Air](#air): A collector gathers a gas at its level in the local air times the collection rate, and breathing it in puts that much into the body.
- [Plants](#plants): Eating a living block puts one dose of the compound its genes make into the body.

## Perception

**What the eye sees of a color is the color's dot product with each of the eye's three directions in five dimensions.**

| Test | red seen by the plain eye | with the first direction halfway to green | and then toward the fourth part too |
| --- | --- | --- | --- |
| `perception/eye` | 1 | 0.7071 | 0.7698 |

**Every sense that reaches the picture or the body can be dialed by itself, and dialing it back leaves what is felt as it was.**

| Test | senses dialed | senses there are |
| --- | --- | --- |
| `perception/dials` | 39 | 39 |

**Fractal and texture sharpening are separate: either one moves without the other.**

| Test | fractal gain | sharpening with it | sharpening | fractal with it |
| --- | --- | --- | --- | --- |
| `perception/dials` | 0.5 | 0 | 0.25 | 0 |

**Opening the detail of a gauge with a part over its limit teaches that a front panel can read green over it; the detail of a sound gauge teaches nothing.**

| Test | sound gauges opened first | of them teaching it | taught by a failing one |
| --- | --- | --- | --- |
| `records/detail` | 2 | 0 | 1 |

**Ore sight finds ore through rock: with it, the ore cells within reach are sought, every one of them is ore, and without it none are.**

| Test | sought without it | sought with it | of them ore |
| --- | --- | --- | --- |
| `perception/ore-sight` | 0 | 110 | 110 |

**Turnsick is at its worst in the first minutes at a weight and fades as the body gets used to it; another weight is still new.**

| Test | sliding at first | sliding ten minutes on | used to 1.4 | used to 1.8 |
| --- | --- | --- | --- | --- |
| `zones/conditioning` | 0.1195 | 0.034 | 0.7166 | 0 |

**Turning the view fast in a place with a declared weight leaves it sliding and warped for a moment, and then it settles.**

| Test | trail after a fast turn | warp | trail seconds later |
| --- | --- | --- | --- |
| `zones/turnsick` | 0.1195 | 0.05973 | 0 |

**A slow turn does not, nor does a fast one with the comfort setting at nothing, nor one on open ground.**

| Test | after a slow turn | with no comfort effects | on open ground |
| --- | --- | --- | --- |
| `zones/turnsick` | 0 | 0 | 0 |

### Perception: acts on

[Movement](#movement): **Blocks that a dose reveals are solid: the body can climb a stair made of them.**

| Test | climbed to | stops reached |
| --- | --- | --- |
| `biology/dosed-climb` | 2.049 | 44 |

[Movement](#movement): **A stair of hidden blocks can be climbed while perception reveals them.**

| Test | climbed to |
| --- | --- |
| `hidden/climb` | 2.048 |

[Movement](#movement): **Hidden blocks that are revealed while the body is inside them stay passable.** Checked by `hidden/reveal-inside`.

[Movement](#movement): **Revealed hidden blocks turn solid once the body is no longer inside them.** Checked by `hidden/reveal-inside`.

[Movement](#movement): **Hidden blocks that are not revealed do not hold the body up.**

| Test | rose to |
| --- | --- |
| `hidden/unrevealed` | 0.05194 |

[Movement](#movement): **Perception that lowers the jump height lowers the jump by as much.**

| Test | rose | felt jump height | jump height without it |
| --- | --- | --- | --- |
| `perception/body` | 0.0422 | 0.04221 | 0.085 |

[Movement](#movement): **Perception that lowers the walk speed slows the walk by as much.**

| Test | walked | felt walk speed times the time | walk speed without it |
| --- | --- | --- | --- |
| `perception/body` | 0.4394 | 0.4525 | 0.225 |

### Perception: acted on by

- [The body](#the-body): A swallowed dose of the first starter compound raises the mist signal until the hidden mist blocks are revealed.
- [The body](#the-body): Tide shows to a body whose mist signal is held below rest: a dose that opens sway pushes mist down, and the tide family's level passes the line where a family is revealed while the mist family's stays under it.
- [The body](#the-body): Withdrawal shows tide: while doses that open mist are kept up the tide family stays under the line where a family is revealed, and after they stop the mist signal falls below rest and tide passes it.
- [The body](#the-body): Ember does not show to a body that only has mist: the dose that reveals the mist family leaves the ember family under the line where a family is revealed.
- [The body](#the-body): Ember asks more of a compound than mist does: with the first trigger driven part way the mist family passes the line where a family is revealed and ember does not, and with it driven fully ember passes too.
- [The body](#the-body): A receptor made of two different halves can do what neither half's own pair does, and a parametric effect has receptors that push it each way: the field of view is widened by one heteromer and narrowed by another, each by its drive's gain times how far its answer passes the least the body notices, on top of what the three signals do.
- [The body](#the-body): Some wild strains of mushroom cap show tide when one is eaten, and no wild strain of thornbush, moss or fern does.
- [The body](#the-body): Some wild strains of fern and of flower show mist when one is eaten.
- [The body](#the-body): Some wild strains of fern show ember when one is eaten, and no wild flower eaten alone does.
- [The body](#the-body): A motion strip put on stops turnsick and takes a fifth off the height of a jump, uses the strip up, and wears off after ten minutes.

## Finding the way

**Going straight ahead does not turn the compass.**

| Test | compass turned by (degrees) |
| --- | --- |
| `demo/holonomy` | 5.075e-08 |

**The compass holds the direction it was set to while the player turns: after five right turns it reads a quarter turn off.**

| Test | compass turned by (degrees) |
| --- | --- |
| `demo/holonomy` | 90 |

**Backing straight away from a beacon, its distance grows by the distance travelled.**

| Test | distance at first | backed away by | distance then |
| --- | --- | --- | --- |
| `beacon/home` | 0.1403 | 6 | 6.135 |

**A beacon the player backed away from still lies ahead.**

| Test | direction off straight ahead (degrees) |
| --- | --- |
| `beacon/home` | -0.004312 |

**A place however far off still has a true distance and a direction: one 150 edges straight ahead reads as 150 edges away.**

| Test | shown | true |
| --- | --- | --- |
| `lost/far` | 159.2 | 159.2 |

**In Worlds a body can walk from where it starts to the foot of the ship's trunk, steering straight at it, jumping what blocks it and stepping aside when stuck.**

| Test | distance at the start | distance left | times it stepped aside | seconds |
| --- | --- | --- | --- | --- |
| `ship/hike` | 13.1 | 0.1984 | 0 | 61.87 |

**There is no route until the player asks for one.** Checked by `lost/route`.

**Asked once, the map leads to where the player started, and the distance it shows is the true distance there.**

| Test | away | shown |
| --- | --- | --- |
| `lost/route` | 2.944 | 2.944 |

**The route is worked out from where things are, not from where the player walked: a body two legs out at a right angle that walks only where the route points goes straight back to where it started, in about the time a straight line takes.**

| Test | out this far | seconds following | seconds a straight line takes | ended this far from the start |
| --- | --- | --- | --- | --- |
| `lost/route` | 2.944 | 12.5 | 13.08 | 0.09703 |

**A place the player marks can be led to: with the mark chosen, a body that walks only where the route points arrives at it.**

| Test | out this far | seconds following | ended this far from the mark |
| --- | --- | --- | --- |
| `lost/marks` | 1.774 | 7.25 | 0.1392 |

**Stepping past the last place turns the route off.** Checked by `lost/marks`.

**Marking again while standing on a mark takes it away.**

| Test | marks left |
| --- | --- |
| `lost/marks` | 0 |

### Finding the way: acted on by

- [Saves](#saves): A save keeps the player's marks, their names and which one the map leads to.

## Saves

**A save keeps every block the player changed.**

| Test | blocks changed | loaded back |
| --- | --- | --- |
| `save/round-trip` | 1 | 1 |

**A save keeps the inventory.** Checked by `save/round-trip`.

**A save keeps the shape set on the catalog desk.** Checked by `save/round-trip`.

**A save keeps what is in the body.**

| Test | compounds in the body |
| --- | --- |
| `save/round-trip` | 12 |

**A save keeps where the player stands.**

| Test | came back this far away |
| --- | --- |
| `save/round-trip` | 0 |

**A save made in one world does not load into another.** Checked by `save/round-trip`.

**A stack that was being carried between slots when the game was saved is in the inventory when the save is loaded.**

| Test | carried | in the inventory after loading |
| --- | --- | --- |
| `save/queue` | 3 | 3 |

### Saves: acts on

[Clones](#clones): **A save keeps every clone: its name, what it holds, where it starts and every frame of its recording.**

| Test | clones loaded back | frames | blocks it holds | start came back this far |
| --- | --- | --- | --- | --- |
| `save/round-trip` | 1 | 62 | 3 | 0.0004883 |

[Finding the way](#finding-the-way): **A save keeps the player's marks, their names and which one the map leads to.**

| Test | marks loaded back | mark came back this far from where it was | leading to mark |
| --- | --- | --- | --- |
| `save/round-trip` | 1 | 0 | 1 |

[Crafting](#crafting): **A save keeps the crafting queue: every step in its order, with what it has taken, what its job still holds and the time it has left.**

| Test | steps queued | steps loaded back the same | wood still held by a job |
| --- | --- | --- | --- |
| `save/queue` | 3 | 3 | 1 |

[Crafting](#crafting): **Cancelling a step that was loaded from a save gives back what it had taken.**

| Test | steps left queued | wood back in the inventory |
| --- | --- | --- |
| `save/queue` | 2 | 1 |

[Crafting](#crafting): **Work that was loaded from a save is done as it would have been.**

| Test | steps left queued | planks made | predicted |
| --- | --- | --- | --- |
| `save/queue` | 0 | 3 | 3 |

[Crafting](#crafting): **A queued step whose recipe the loaded content does not define is dropped when the save is loaded, and what its job held and had taken goes back to the inventory.**

| Test | steps saved | steps loaded | wood saved in the queue | wood in the inventory after loading |
| --- | --- | --- | --- | --- |
| `save/lost-recipe` | 2 | 0 | 2 | 2 |

[Mining and placing](#mining-and-placing): **Who set each block down is in the save.**

| Test | tags before | tags after |
| --- | --- | --- |
| `tags/reader` | 3 | 3 |

## Screens

**The menu lists every saved world, each as one row to pick.**

| Test | saves | rows to pick |
| --- | --- | --- |
| `save/list` | 2 | 2 |

**A new world in survival may be any world and no scene.**

| Test | worlds listed | worlds registered | scenes listed |
| --- | --- | --- | --- |
| `ui/scenes` | 10 | 10 | 0 |

**A new world in creative may also be any debug structure, as a scene.**

| Test | worlds listed | scenes listed | debug structures registered |
| --- | --- | --- | --- |
| `ui/scenes` | 10 | 27 | 27 |

**Picking a scene offers to start it, and starting it puts the player in that structure alone.**

| Test | buttons that start the scene |
| --- | --- |
| `ui/scenes` | 1 |

**A scene that takes choices offers every one of them on the new world screen, and the scene starts with the ones picked.**

| Test | choices offered | choices the scene has | picks the scene started with |
| --- | --- | --- | --- |
| `ui/scenes` | 15 | 15 | 4 |

**Nothing on the screens runs out of its place: at every size no text is cut off, nothing is drawn outside the window and no two controls overlap.**

| Test | screens measured | sizes each | that overran |
| --- | --- | --- | --- |
| `ui/fits` | 61 | 3 | 0 |

**The cheats screen offers every movement mode, every perception preset and every cheat.**

| Test | offered | expected |
| --- | --- | --- |
| `ui/cheats` | 23 | 23 |

**Two ways of seeing chosen on the cheats screen act together, and plain drops them all.**

| Test | field of view, both chosen | gravity, both chosen | field of view after plain |
| --- | --- | --- | --- |
| `ui/cheats` | 0.9 | -0.9 | 0 |

**In creative the map offers to go to home and to each mark, and in survival it does not.**

| Test | buttons in creative | buttons in survival | places listed |
| --- | --- | --- | --- |
| `ui/cheats` | 7 | 5 | 2 |

**Going home from the map puts the body back at home, where the world started it.**

| Test | frame off by |
| --- | --- |
| `ui/cheats` | 0 |

**A plate reads verified only when the file a test run wrote says its law held; with no file, or one that says the law failed, it reads not verified.**

| Test | plates | unverified with no file | verified when it held | unverified when it failed |
| --- | --- | --- | --- | --- |
| `plaques/standing` | 2 | 2 | 2 | 2 |

**A filled point is never drawn as measured: on the logbook's plot a reading is a solid square, a filled one an outline and a worked out one a bar.**

| Test | corners drawn for a reading | for a filled point |
| --- | --- | --- |
| `records/series` | 6 | 24 |

**A clone can be named: what is typed after choosing to rename it becomes its name.**

| Test | name |
| --- | --- |
| `clone/open` | `dig` |

## Mods

**A mod can hear a block break and give the player an item in answer.**

| Test | given | item |
| --- | --- | --- |
| `content/hooks` | 1 | `game:charcoal` |

## Falling and the deep

**A world's ground does not hang over nothing: a body let go in the open under the crust falls, lands on rock where the world's bottom is, and keeps everything it held.**

| Test | let go this far under the ground | landed this far under it | the bottom | seconds falling | landed this far from spawn |
| --- | --- | --- | --- | --- | --- |
| `falls/bottom` | 1.548 | 11.19 | 11.22 | 3.104 | 11.24 |

**The open under the default world's crust is bounded below: past its deepest bottom the world is solid rock again.**

| Test | bottom (edges down) | placed this many edges below the ground | solid cells where the body is |
| --- | --- | --- | --- |
| `falls/default` | 12 | 25.08 | 1 |

**The abstract worlds' floors are not sheets over nothing: an edge under the floor there is rock.**

| Test | world | solid cells an edge under the floor |
| --- | --- | --- |
| `falls/terraces` | `terraces` | 1 |
| `falls/garden` | `garden` | 1 |
| `falls/trellis` | `trellis` | 1 |

## Clones

**A copy of a copy places nothing, and a copy of that no longer walks, though it still jumps.**

| Test | second copy places | third copy walks | third copy jumps |
| --- | --- | --- | --- |
| `clone/copies` | 0 | 0 | 12 |

**Recording starts on the voxel grid: the body is set on the center of the cell it stood in, so every clone begins on a cell.**

| Test | start this far from its cell's center |
| --- | --- |
| `clone/walk` | 0 |

**A clone does what was recorded, through the same physics: at the end of its loop it stands where the player stood when the recording stopped, and then it starts over where the recording began, its first frame taking it where the player's first frame took the player.**

| Test | frames recorded | clone this far from where the player ended | after starting over, this far from the player's first frame |
| --- | --- | --- | --- |
| `clone/walk` | 95 | 0.0004883 | 0.0004883 |

**A recording is as long as the player makes it: it goes on until the record key is pressed again, and the clone's loop is that long.**

| Test | seconds recorded | seconds the clone loops over |
| --- | --- | --- |
| `clone/unlimited` | 300 | 300 |

**There is no limit on how many clones there are.**

| Test | recordings made | clones |
| --- | --- | --- |
| `clone/unlimited` | 27 | 27 |

**A clone mines as it was recorded, and keeps what it mines: the block goes into the clone's own inventory and not the player's.**

| Test | held by the player after recording | held by the player after one loop | held by the clone |
| --- | --- | --- | --- |
| `clone/mine` | 1 | 1 | 1 |

**Deleting a clone hands the player what it held.**

| Test | clones left | held by the player |
| --- | --- | --- |
| `clone/mine` | 0 | 2 |

**A clone uses nothing of the player's: with nothing of its own to place, it places nothing, however much the player holds.**

| Test | held by the player before | after two loops |
| --- | --- | --- |
| `clone/place` | 5 | 5 |

**A clone places from its own inventory.**

| Test | given to the clone | left with it |
| --- | --- | --- |
| `clone/place` | 3 | 2 |

**Aiming at a clone and using it opens it.** Checked by `clone/open`.

**Standing by a clone, the player can hand it things.**

| Test | handed over |
| --- | --- |
| `clone/open` | 999 |

**A recording can be kept on a spool: recording while holding a blank spool writes it onto the spool and starts no clone, and setting that spool down starts a clone there.**

| Test | recordings written | clones before the spool was set down | after |
| --- | --- | --- | --- |
| `clone/spool` | 1 | 0 | 1 |

**Picking a recorded spool up again stops its clone and keeps the recording: breaking one that was set down ends the clone it started and gives back the recorded spool, not a blank one.**

| Test | recorded spools in hand before | after breaking it | clones after |
| --- | --- | --- | --- |
| `clone/spool` | 1 | 2 | 0 |

**A clone that breaks a recorded spool keeps it with its recording, and the clone that spool had started stops, as when the player breaks it.**

| Test | recorded spools the clone holds | clones left |
| --- | --- | --- |
| `clone/breaks-spool` | 1 | 1 |

### Clones: acts on

[Mining and placing](#mining-and-placing): **A clone repeats a use: a recording in which a breaker was used once turns it once each time the clone goes through it.**

| Test | times through the recording | turns seen | open when recording ended | clones | uses in the recording |
| --- | --- | --- | --- | --- | --- |
| `use/clone` | 4 | 4 | 1 | 1 | 1 |

[Ground and gravity](#ground-and-gravity): **A spool copied from a spool keeps the walk and loses the conditions: the copy has the same steps, jumps and placing, and no longer says what weight it was made at.**

| Test | frames walking | frames jumping | blocks placed |
| --- | --- | --- | --- |
| `clone/copies` | 12 | 12 | 1 |

[Mining and placing](#mining-and-placing): **A block a clone set down is tagged as that clone's.**

| Test | blocks tagged to the clone | the tag |
| --- | --- | --- |
| `tags/reader` | 1 | `tag: set down by clone 1 at 0:02` |

### Clones: acted on by

- [Saves](#saves): A save keeps every clone: its name, what it holds, where it starts and every frame of its recording.
- [Ground and gravity](#ground-and-gravity): A spool says what weight its recording was made at.
- [Ground and gravity](#ground-and-gravity): A clone replays under the weight where it plays: a jump recorded where weight is heavy goes higher where it is light.
- [Plants](#plants): A clone places living blocks with their genes: what it set down comes back the same strain.

## Gaps

These tests state no law: `api`, `flat/hole`, `flat/stepover`, `live/far`, `live/fly`, `save/outrun`, `ui/keys`, `ui/screen-holds`, `ui/catalog`, `structure/arborendless`, `structure/axis`, `structure/backrooms`, `structure/backroomsworld`, `structure/chain`, `structure/city`, `structure/crown`, `structure/hamlet`, `structure/lattice`, `structure/library`, `structure/libraryendless`, `structure/librarylive`, `structure/libraryflight`, `structure/librarynohole`, `structure/road`, `structure/tower`, `structure/trail`, `structure/treetrunk`, `structure/caves`.
