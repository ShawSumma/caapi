# What caapi does

Written by `caapi-headless wiki` (caapi 0.0.3) from a run of the behavior tests. Each statement in bold is a law that a test checked in that run, and the table under it holds what the run measured. Lengths are in units of the curvature radius of the space, and times are in seconds.

All 771 laws held, in 905 checks.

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
    falls[Falling and the void]
    clones[Clones]
    signals[Signals]
    pipes[Pipes]
    space --> movement
    gravity --> blocks
    gravity --> plants
    gravity --> body
    gravity --> clones
    movement --> world
    world --> signals
    structures --> gravity
    structures --> crafting
    structures --> plants
    structures --> chemistry
    structures --> body
    structures --> clones
    structures --> signals
    climate --> plants
    air --> movement
    air --> plants
    air --> chemistry
    air --> body
    crafting --> saves
    plants --> chemistry
    plants --> body
    plants --> clones
    breeding --> body
    chemistry --> body
    body --> plants
    body --> perception
    body --> clones
    perception --> movement
    navigation --> learning
    navigation --> saves
    saves --> world
    saves --> blocks
    saves --> crafting
    saves --> learning
    saves --> navigation
    saves --> screens
    saves --> clones
    saves --> signals
    saves --> pipes
    clones --> gravity
    clones --> blocks
    clones --> plants
    signals --> body
    signals --> clones
    signals --> pipes
```

| System | Laws | Acts on | Acted on by |
| --- | --- | --- | --- |
| [Space](#space) | 6 | [Movement](#movement) |  |
| [Ground and gravity](#ground-and-gravity) | 31 | [Mining and placing](#mining-and-placing), [Plants](#plants), [The body](#the-body), [Clones](#clones) | [Built worlds](#built-worlds), [Clones](#clones) |
| [Movement](#movement) | 27 | [The loaded world](#the-loaded-world) | [Space](#space), [Air](#air), [Perception](#perception) |
| [The loaded world](#the-loaded-world) | 15 | [Signals](#signals) | [Movement](#movement), [Saves](#saves) |
| [Built worlds](#built-worlds) | 228 | [Ground and gravity](#ground-and-gravity), [Crafting](#crafting), [Plants](#plants), [Compounds](#compounds), [The body](#the-body), [Clones](#clones), [Signals](#signals) |  |
| [Climate and terrain](#climate-and-terrain) | 8 | [Plants](#plants) |  |
| [Air](#air) | 16 | [Movement](#movement), [Plants](#plants), [Compounds](#compounds), [The body](#the-body) |  |
| [Mining and placing](#mining-and-placing) | 15 |  | [Ground and gravity](#ground-and-gravity), [Saves](#saves), [Clones](#clones) |
| [Crafting](#crafting) | 43 | [Saves](#saves) | [Built worlds](#built-worlds), [Saves](#saves) |
| [Learning](#learning) | 14 |  | [Finding the way](#finding-the-way), [Saves](#saves) |
| [Plants](#plants) | 38 | [Compounds](#compounds), [The body](#the-body), [Clones](#clones) | [Ground and gravity](#ground-and-gravity), [Built worlds](#built-worlds), [Climate and terrain](#climate-and-terrain), [Air](#air), [The body](#the-body), [Clones](#clones) |
| [Breeding](#breeding) | 4 | [The body](#the-body) |  |
| [Compounds](#compounds) | 15 | [The body](#the-body) | [Built worlds](#built-worlds), [Air](#air), [Plants](#plants) |
| [The body](#the-body) | 35 | [Plants](#plants), [Perception](#perception), [Clones](#clones) | [Ground and gravity](#ground-and-gravity), [Built worlds](#built-worlds), [Air](#air), [Plants](#plants), [Breeding](#breeding), [Compounds](#compounds), [Signals](#signals) |
| [Perception](#perception) | 23 | [Movement](#movement) | [The body](#the-body) |
| [Finding the way](#finding-the-way) | 66 | [Learning](#learning), [Saves](#saves) | [Saves](#saves) |
| [Saves](#saves) | 38 | [The loaded world](#the-loaded-world), [Mining and placing](#mining-and-placing), [Crafting](#crafting), [Learning](#learning), [Finding the way](#finding-the-way), [Screens](#screens), [Clones](#clones), [Signals](#signals), [Pipes](#pipes) | [Crafting](#crafting), [Finding the way](#finding-the-way) |
| [Screens](#screens) | 69 |  | [Saves](#saves) |
| [Mods](#mods) | 4 |  |  |
| [Falling and the void](#falling-and-the-void) | 5 |  |  |
| [Clones](#clones) | 31 | [Ground and gravity](#ground-and-gravity), [Mining and placing](#mining-and-placing), [Plants](#plants) | [Ground and gravity](#ground-and-gravity), [Built worlds](#built-worlds), [Plants](#plants), [The body](#the-body), [Saves](#saves), [Signals](#signals) |
| [Signals](#signals) | 32 | [The body](#the-body), [Clones](#clones), [Pipes](#pipes) | [The loaded world](#the-loaded-world), [Built worlds](#built-worlds), [Saves](#saves) |
| [Pipes](#pipes) | 8 |  | [Saves](#saves), [Signals](#signals) |

## Places

Which places lead to which, as far as this run proves it. An arrow is a trip that a test made: a body walked, fell or glided from one place to the other, or laid a votive on an altar there and was put at a mark in the other. A solid arrow was made in Worlds itself. A dotted arrow was made only in a test scene, so it shows that the parts connect, not that they do so in Worlds. A place with no arrow has nothing proven about how to get there.

```mermaid
flowchart LR
    worldStart[where Worlds starts]
    sinkholeRim[the rim of the sinkhole]
    caves[the caves]
    underRock[where the rock ends]
    trunkFoot[the ground at the trunk door]
    trunk[up the trunk]
    shipPivot[a hinge of the Ship]
    otherTrunk[the top of another trunk]
    otherGround[the ground under another trunk]
    flatGround[flat ground under a risen one]
    risenCity[a risen city]
    risenWilds[risen wild ground]
    risenBackrooms[risen backrooms]
    risenVaults[risen vaults]
    wellMouth[a well's mouth near where Worlds starts]
    voidLattice[the foot of a well's trunk in the void]
    bottomTemple[a temple on the bottom rock]
    flatGround -.->|walked in stair| risenCity
    risenCity -.->|walked in stair| flatGround
    flatGround -.->|walked in stair| risenWilds
    risenWilds -.->|walked in stair| flatGround
    flatGround -.->|walked in stair| risenBackrooms
    risenBackrooms -.->|walked in stair| flatGround
    sinkholeRim -.->|walked in descent| caves
    wellMouth -->|walked| voidLattice
    voidLattice -->|walked| wellMouth
    caves -.->|fell in descent| underRock
    flatGround -.->|walked in risenvaults| risenVaults
    trunkFoot -.->|walked in ship| trunk
    trunk -.->|walked in ship| shipPivot
    otherTrunk -.->|walked in ship| otherGround
    trunkFoot -->|walked| trunk
    worldStart -->|walked| trunkFoot
    bottomTemple -->|laid a votive| worldStart
```

| From | To | How | World or scene | Test |
| --- | --- | --- | --- | --- |
| flat ground under a risen one | a risen city | walked | stair | `structure/tripcity` |
| a risen city | flat ground under a risen one | walked | stair | `structure/tripcity` |
| flat ground under a risen one | risen wild ground | walked | stair | `structure/tripwild` |
| risen wild ground | flat ground under a risen one | walked | stair | `structure/tripwild` |
| flat ground under a risen one | risen backrooms | walked | stair | `structure/triprooms` |
| risen backrooms | flat ground under a risen one | walked | stair | `structure/triprooms` |
| the rim of the sinkhole | the caves | walked | descent | `structure/sinkhole` |
| a well's mouth near where Worlds starts | the foot of a well's trunk in the void | walked | worlds | `worlds/void-way` |
| the foot of a well's trunk in the void | a well's mouth near where Worlds starts | walked | worlds | `worlds/void-way` |
| the caves | where the rock ends | fell | descent | `structure/forcedroute` |
| flat ground under a risen one | risen vaults | walked | risenvaults | `structure/hiddenvaultsclimb` |
| the ground at the trunk door | up the trunk | walked | ship | `ship/connected` |
| up the trunk | a hinge of the Ship | walked | ship | `ship/connected` |
| the top of another trunk | the ground under another trunk | walked | ship | `ship/other-trunk` |
| the ground at the trunk door | up the trunk | walked | worlds | `ship/default-climb` |
| where Worlds starts | the ground at the trunk door | walked | worlds | `ship/hike` |
| a temple on the bottom rock | where Worlds starts | laid a votive | worlds | `votive/earned` |

Reached from where Worlds starts by trips made in Worlds: where Worlds starts, the ground at the trunk door, up the trunk.

Not reached that way: the rim of the sinkhole, the caves, where the rock ends, a hinge of the Ship, the top of another trunk, the ground under another trunk, flat ground under a risen one, a risen city, risen wild ground, risen backrooms, risen vaults, a well's mouth near where Worlds starts, the foot of a well's trunk in the void, a temple on the bottom rock.

Of those, reached once trips made in test scenes count too: a hinge of the Ship.

## Space

**Each further step through the honeycomb more than doubles the number of cells within reach.**

| Test | steps | cells within them | cells within one step fewer | growth |
| --- | --- | --- | --- | --- |
| `demo/growth` | 2 | 115 | 13 | 8.846 |
| `demo/growth` | 3 | 927 | 115 | 8.061 |
| `demo/growth` | 4 | 5146 | 927 | 5.551 |
| `demo/growth` | 5 | 14842 | 5146 | 2.884 |

**A walk of five equal legs with a right turn after each ends where it began. In flat space it would take four.**

| Test | leg length | ended this far from its start |
| --- | --- | --- |
| `demo/holonomy` | 1.061 | 0.01038 |

**After those five legs and five right turns, a turn and a quarter in all, the walker faces the way it first faced.**

| Test | facing off its first direction (degrees) |
| --- | --- |
| `demo/holonomy` | 0.7504 |

**A rangefinder that sights from two eyes and reckons as on flat ground reads the eyes' distance apart times tanh of the true distance over sinh of how far apart they are.**

| Test | farthest thing ranged | what it read there | largest miss against the prediction |
| --- | --- | --- | --- |
| `systems/sky` | 0.08532 | 0.08497 | 0 |

**Its reading has an end: things twelve and twenty-four units off read the same, just under one, however far they are.**

| Test | read at 12 | read at 24 | the end of its scale |
| --- | --- | --- | --- |
| `systems/sky` | 0.9983 | 0.9983 | 0.9983 |

### Space: acts on

[Movement](#movement): **A body launched level at speed v at height h over flat ground falls slower than one dropped from rest: after a time t its downward speed is less by v^2 tanh(h) t.**

| Test | speed | height | seconds | fell slower by | predicted |
| --- | --- | --- | --- | --- | --- |
| `flat/curve` | 0.4 | 0.998 | 0.25 | 0.03341 | 0.03043 |

## Ground and gravity

**Through a straight flight the pull of gravity changes gradually, never jumps and never lets go.**

| Test | largest change in one step | weakest pull | rose |
| --- | --- | --- | --- |
| `structure/straight` | 0.003458 | 0.8152 | 5.088 |
| `structure/tripstraight` | 0.005207 | 0.8181 | 4.021 |
| `structure/tripstraightcity` | 0.003458 | 0.8153 | 4.932 |

**On the way up to a risen ground and back down, the pull of gravity changes gradually and never jumps.**

| Test | largest change in one step | rose |
| --- | --- | --- |
| `structure/tripcity` | 0.0933 | 1.999 |
| `structure/tripwild` | 0.07285 | 2.219 |
| `structure/triprooms` | 0.0933 | 2.114 |
| `structure/tripstacked` | 0.09296 | 2.174 |
| `structure/tripcities` | 0.09296 | 1.939 |
| `structure/tripwildwild` | 0.0933 | 2.219 |
| `structure/tripspiral` | 0.1276 | 2.18 |
| `structure/triphall` | 0.08845 | 2.039 |
| `structure/triphallwild` | 0.08859 | 2.273 |
| `structure/triphallcity` | 0.09424 | 2.104 |
| `structure/trippaired` | 0.06787 | 2.114 |
| `structure/trippairedwild` | 0.0933 | 2.219 |

16 more checks of this law held. `caapi-headless claims` lists every check.

**The pull in the hanging maze is straight down onto its paths everywhere, at the feet and over the head.**

| Test | least cosine of the pull with straight down |
| --- | --- |
| `structure/maze` | 0.9965 |

**The Ship's weight never cuts: all the way from the ground to a hinge it changes by less than a fiftieth of a gravity from one step to the next.**

| Test | largest change in one step |
| --- | --- |
| `ship/connected` | 0.001361 |

**Down in the Ship never swings: all the way from the ground to a hinge its direction turns by less than two degrees from one step to the next.**

| Test | largest turn in one step, in degrees | steps watched |
| --- | --- | --- |
| `ship/connected` | 1.341 | 20615 |

**Between a cable and the rooms off it down does not swing and weight does not cut: walking from the stair into a side room or a farm bay and back, down turns by less than two degrees and weight changes by less than a fiftieth of a gravity from one step to the next.**

| Test | farm bays walked into | largest turn in one step, in degrees | largest change of weight in one step |
| --- | --- | --- | --- |
| `ship/side-rooms` | 3 | 0.02798 | 1.681e-05 |

**Both of a cabin's doors onto its cables keep down where it is: walking from the top deck through either end of a light, a middle or a heavy cabin and on up the stair, down turns by less than two degrees and weight changes by less than a fiftieth of a gravity from one step to the next.**

| Test | doors walked through | largest turn in one step, in degrees | largest change of weight in one step |
| --- | --- | --- | --- |
| `ship/down` | 6 | 0.3226 | 0.004319 |

**Up the cable at a cabin's far end, as up the near one, down never swings: all the way from the top deck into the next hinge it turns by less than two degrees from one step to the next.**

| Test | stops | weight where it ended | largest turn in one step, in degrees | largest change of weight in one step |
| --- | --- | --- | --- | --- |
| `ship/down` | 61 | 0.02 | 0.3856 | 0.001361 |

**Up a trunk from a ground, weight changes by no more than a tenth between two painted bands, from 1.0 at the foot to 1.4 at the keel.**

| Test | weight at the foot | weight at the keel | largest change between bands |
| --- | --- | --- | --- |
| `trunk/weight` | 1 | 1.4 | 0.1 |

**In a zone that declares its weight, a jump clears the ordinary jump height divided by the weight.**

| Test | weight | rose | jump height over weight |
| --- | --- | --- | --- |
| `zones/jump` | 0.5 | 0.17 | 0.17 |
| `zones/jump` | 1.4 | 0.06066 | 0.06071 |
| `zones/jump` | 2 | 0.04249 | 0.0425 |

**A zone's declared down holds the body: where it points sideways, a body stands on a wall, upright to it and well above the ground below.**

| Test | above the ground | floor tilt in degrees |
| --- | --- | --- |
| `zones/wall` | 0.3386 | 1.143 |

**A body gets used to the weight it stands under, and another weight is still new to it.**

| Test | used to 1.4 after ten minutes | used to 1.8 |
| --- | --- | --- |
| `zones/conditioning` | 0.7147 | 0 |

**The assembly deck's track builds that sooner than a bare deck does.**

| Test | share of what was left gained on bare floor | on the track |
| --- | --- | --- |
| `zones/conditioning` | 0.1175 | 0.3127 |

**A zone's weight can change evenly along it, from one end to the other.**

| Test | farthest from an even change | places measured |
| --- | --- | --- |
| `zones/ramp` | 4.661e-05 | 8 |

**A body standing on a block that becomes a flip plate has its down turned over and falls away from the plate.**

| Test | up after against up before | risen off the plate |
| --- | --- | --- |
| `tilt/flip` | -1 | 0.1814 |

**A grounding plate gives a body that walks onto it the world's own down again.**

| Test | shift left |
| --- | --- |
| `tilt/ground` | 0 |

**A lodestone a body has stepped onto keeps pulling it toward itself from wherever it goes: four blocks to one side, down points back at the stone.**

| Test | up along the way out |
| --- | --- |
| `tilt/lodestone` | 0.8931 |

**A repeller a body has stepped onto keeps pushing it away from itself from wherever it goes: four blocks to one side, down points away from the stone.**

| Test | up along the way out |
| --- | --- |
| `tilt/repeller` | -0.1996 |

**Using a plumb on a block points the body's down at that block.**

| Test | kind of shift |
| --- | --- |
| `tilt/plumb` | 2 |

**A lodestone keeps pulling a body that has gone far from it: once the world has unloaded the stone's place, down still points where it pointed before, at the stone and not along the world's own down.**

| Test | units from the stone | pull after the unloading against before | world's own up there against the pull | stone's node kept |
| --- | --- | --- | --- | --- |
| `tilt/unloaded-stone` | 16.3 | 1 | 0.2913 | 1 |

**Every zone of the Ship spins: its cabins, hinges, cables and trunk declare their down as spinning.**

| Test | spinning zones | still zones |
| --- | --- | --- |
| `zones/ship-spins` | 6 | 0 |

**Gravity in the Escher world is its own ground's away from the first room too: at a sown staircase's room, where the backrooms' up has turned away from the Escher ground's, a standing body is pulled along the Escher ground's up, and the staircase stands upright in it.**

| Test | staircase | body's up along the Escher ground's up | along the backrooms' up | blocks the Escher ground's up rises per cell of the staircase's up |
| --- | --- | --- | --- | --- |
| `escher/staircase-door` | `an always-up loop` | 1 | 0.1572 | 1.221 |
| `escher/staircase-door` | `a Mobius walkway` | 1 | 0.8408 | 1.221 |
| `escher/staircase-door` | `a hall of three downs` | 1 | 0.1676 | 1.221 |

**A cabin's spin control sets the seconds it turns once in, and its weight follows as the square of how much faster it turns.**

| Test | weight as built | seconds a turn set | weight then | predicted |
| --- | --- | --- | --- | --- |
| `moons/spin` | 1.4 | 36.9 | 1.901 | 1.901 |

### Ground and gravity: acts on

[Plants](#plants): **A strain bred at 1.8 yields nothing extra at 2.0: ripe, it gives back only itself, still bred for 1.8, where the same genes bred within a tenth of the weight give more.**

| Test | weight where planted | bred for 2.0 | bred for 1.9 | bred for 1.8 |
| --- | --- | --- | --- | --- |
| `plant/weight` | 2 | 3 | 3 | 1 |

[Plants](#plants): **On an Ochre too a strain yields extra only where it was bred for the weight: bred for the Ochre's own weight it gives more than itself, and bred for two tenths more it gives back only itself.**

| Test | weight where planted | bred for that weight | bred for two tenths more |
| --- | --- | --- | --- |
| `plant/ochre-weight` | 0.26 | 3 | 1 |

[Mining and placing](#mining-and-placing): **In a spun place heavier than a ground, mining is slow until the body is used to the weight.**

| Test | seconds for granite at first | ten minutes on |
| --- | --- | --- |
| `zones/conditioning` | 3.747 | 3.214 |

[Clones](#clones): **A spool says what weight its recording was made at.**

| Test | weight kept | name |
| --- | --- | --- |
| `zones/spool` | 1.4 | `Recorded spool, made at 1.4 g` |

[Clones](#clones): **A clone replays under the weight where it plays: a jump recorded where weight is heavy goes higher where it is light.**

| Test | rose while recording at 1.4 | rose replayed at 0.5 |
| --- | --- | --- |
| `zones/clone` | 0.06066 | 0.17 |

[The body](#the-body): **The blood clears a compound in proportion to the body's weight: at half the weight a dose has fallen as far in twice the time.**

| Test | share of a dose left at full weight | share left at half weight | predicted at half weight |
| --- | --- | --- | --- |
| `systems/place-dose` | 0.1653 | 0.4066 | 0.4066 |

[Clones](#clones): **A found spool wound at another weight starts no clone where the weight is not within a tenth of it.**

| Test | weight it was wound at | weight where it was set down |
| --- | --- | --- |
| `systems/found-spools` | 2 | 1 |

[Plants](#plants): **No cabin as built is within a tenth of Monu's weight, so nothing bred in one sets seed there; a cabin spun up to 1.9 is, and a strain bred in it does.**

| Test | weight of the heaviest cabin as built | weight the control was set to | Monu's weight |
| --- | --- | --- | --- |
| `moons/spin` | 1.8 | 1.901 | 2 |

### Ground and gravity: acted on by

- [Clones](#clones): A spool copied from a spool keeps the walk and loses the conditions: the copy has the same steps, jumps and placing, and no longer says what weight it was made at.
- [Built worlds](#built-worlds): Inside a temple's court on the bottom rock down is the down of the block grid it is built on: a body standing in the far corner of its colonnade has its up within five degrees of the grid's up, while beyond the corner of its court the bottom rock's own gravity stands more than fifteen degrees off that grid.

## Movement

**The glider never pushes a body off a wall it is walking into: with a movement key held, jumping again beside the wall leaves it at the wall to climb.**

| Test | speed away from the wall with a movement key held | with none held |
| --- | --- | --- |
| `movement/wall-kick` | -0.2252 | 0.161 |

**A carried glider turns a jump in the air beside a wall into a push off it: jumping again next to a wall sends the body away from it about as fast as a jump leaves the ground, and without the glider the same jump does nothing.**

| Test | speed away from the wall with the glider | without it | speed of a jump | level speed after the kick |
| --- | --- | --- | --- | --- |
| `movement/wall-kick` | 0.161 | 8.469e-09 | 0.5215 | 0.5211 |

**A body wedged in rock is never thrown out of it: where nearly level faces and a wall overlap it, getting clear moves it no farther than it was going and its own radius.**

| Test | moved | clear of every face at | the body's radius |
| --- | --- | --- | --- |
| `movement/wedged` | 0.01321 | 1.25 | 0.0125 |

**Pushing into a corner does not move the body.**

| Test | moved | seconds pushing |
| --- | --- | --- |
| `flat/corner` | 2.42e-05 | 2 |

**A body fits through a hole one block wide and two high in a wall: walking at it and feeling left and right takes it through, standing, and it walks on freely beyond.**

| Test | walked beyond it |
| --- | --- |
| `flat/hole` | 0.2235 |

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

**Walking into a one-block step climbs it without leaving the ground, and no step carries the body faster than the stated multiple of walking speed.**

| Test | on the step | steps off the ground | fastest while stepping up | walking speed | most allowed, times walking speed |
| --- | --- | --- | --- | --- | --- |
| `flat/stepover` | 1 | 0 | 0.3102 | 0.225 | 1.5 |

**Walking covers the same distance whether time advances in long steps or in short ones.**

| Test | walked in long steps | long step (seconds) | walked in short steps | short step (seconds) |
| --- | --- | --- | --- | --- |
| `flat/timestep` | 0.4321 | 0.5 | 0.432 | 0.016 |

**On level ground the body walks at its walk speed whichever way it faces.**

| Test | heading (degrees) | walked | expected | walk speed setting |
| --- | --- | --- | --- | --- |
| `flat/walk` | 0 | 0.6742 | 0.675 | 0.225 |
| `flat/walk` | 90 | 0.6742 | 0.675 | 0.225 |
| `flat/walk` | 180 | 0.6742 | 0.675 | 0.225 |
| `flat/walk` | 270 | 0.6742 | 0.675 | 0.225 |

**On the ground the body never moves faster than its walk speed, or than the speed it landed with.**

| Test | largest excess | at second |
| --- | --- | --- |
| `flat/walk` | 2.533e-07 | 6.896 |
| `flat/wall` | 0 | 0 |
| `slope/across` | 1.043e-07 | 8.224 |
| `slope/downhill` | 2.98e-08 | 7.248 |
| `slope/hopping` | 0.0008327 | 7.536 |
| `slope/steep` | 1.192e-07 | 4.72 |
| `slope/turning` | 0 | 0 |
| `slope/uphill` | 0.001126 | 6.672 |
| `slope/wall` | 0 | 0 |
| `slope/wall` | 0 | 0 |
| `slope/wall` | 0 | 0 |
| `slope/wall` | 0 | 0 |

8 more checks of this law held. `caapi-headless claims` lists every check.

**The body cannot walk up a wall two blocks high.**

| Test | climbed |
| --- | --- |
| `flat/wall` | 3.427e-07 |

**A body walking over the blocks of a slope keeps its pace: from one step of time to the next it never loses more than a tenth of its walk speed, up the slope or down it.**

| Test | most lost at once going up | down |
| --- | --- | --- |
| `slope/even` | 3.974e-07 | 0.002602 |

**A kick-frame by itself, equipped, gives the push off walls and not the glide.** Checked by `flat/equipment`.

**A closed door stops a body, and using it opens the whole door, which a body then walks through.**

| Test | short of the far side with it shut | with it open |
| --- | --- | --- |
| `ship/doors` | 0.1982 | 0.09107 |

**Without a glider carried, holding the zoom does nothing in survival.**

| Test | zoom |
| --- | --- |
| `move/dolly` | 1 |

**With a glider carried, zooming in and letting go with a lens carries the body forward while the view widens, so what was zoomed on keeps its size: the sinh of the distance to it times the zoom is the same before and after, the zoom ends at one, and the lens is spent.**

| Test | distance before | zoom | distance after | size before | size after | seconds gliding |
| --- | --- | --- | --- | --- | --- | --- |
| `move/dolly` | 0.1094 | 0.2313 | 0.0253 | 0.02534 | 0.0253 | 0.048 |

**Where weight is under a tenth of a ground's, a body next to a surface moves at walking pace and stops when it lets go of the keys.**

| Test | weight | speed holding forward | speed after letting go |
| --- | --- | --- | --- |
| `zones/float` | 0.02 | 0.2193 | 0.0005428 |

**Where weight is under a tenth of a ground's, pushing up from a surface sends a body drifting: out of reach of everything it keeps going the way it left and the keys change nothing.**

| Test | height when the key was let go | height after steering | speed up when let go | speed across with a key held | speed across with none |
| --- | --- | --- | --- | --- | --- |
| `zones/float` | 0.03733 | 0.07115 | 0.1793 | 0.006666 | 0.006666 |

**A glider is the reward for walking out onto both moons: one landfall alone does not give it, the second puts one in the inventory, and carrying it lets the body glide.**

| Test | Ochre walked | gliders after one moon | gliders after both |
| --- | --- | --- | --- |
| `move/glide-ending` | 1 | 0 | 1 |

**A car carries the body that stands on it along its rail toward where the body looks, only while use is held, and stops in the rail's last cell.**

| Test | cells of rail | blocks the body was carried |
| --- | --- | --- |
| `moons/car` | 12 | 53 |

**Where the rail ends the body goes on at the speed the car had.**

| Test | fastest the body went after the car stopped | walking speed |
| --- | --- | --- |
| `moons/car` | 3.694 | 0.225 |

**Meteoric iron set down to one side turns the compass needle toward it, and once the compass has been trimmed against a beacon it reads as it did before the iron.**

| Test | needle turned by the iron, in radians | off its first reading once trimmed |
| --- | --- | --- |
| `moons/needle` | 0.03716 | 0 |

### Movement: acts on

[The loaded world](#the-loaded-world): **Flying far and fast over Worlds, there is always ground loaded below the body, and it holds its height wherever nothing it passes bends the pull.**

| Test | legs flown | of them with the pull straight down | each this long |
| --- | --- | --- | --- |
| `live/far` | 8 | 6 | 4 |

[The loaded world](#the-loaded-world): **Flying, and then noclipping, the world keeps up: every second the body covers nearly its full speed, and the chunks right around it are never missing.**

| Test | seconds flown | seconds noclipped |
| --- | --- | --- |
| `live/fly` | 40 | 30 |

### Movement: acted on by

- [Space](#space): A body launched level at speed v at height h over flat ground falls slower than one dropped from rest: after a time t its downward speed is less by v^2 tanh(h) t.
- [Perception](#perception): Blocks that a dose reveals are solid: the body can climb a stair made of them.
- [Perception](#perception): A stair of hidden blocks can be climbed while perception reveals them.
- [Perception](#perception): Hidden blocks that are revealed while the body is inside them stay passable.
- [Perception](#perception): Revealed hidden blocks turn solid once the body is no longer inside them.
- [Perception](#perception): Hidden blocks that are not revealed do not hold the body up.
- [Perception](#perception): Perception that lowers the jump height lowers the jump by as much.
- [Perception](#perception): Perception that lowers the walk speed slows the walk by as much.
- [Air](#air): A glide reaches as much further as the air is denser: further over Ochre than at home, and less far over Monu.

## The loaded world

**Water is murky and blue-green: across as much water as a body is tall every color loses more than a fifth of its light and keeps more than a third, and half the red light is gone over a shorter path than half the green, and the green before the blue.**

| Test | block length, units | body height, blocks | blocks to half the red light | green | blue | red kept across a body's height | green | blue | share reflected looking straight at its surface |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `light/water-clear` | 0.04422 | 2.035 | 1.411 | 2.975 | 3.402 | 0.3678 | 0.6224 | 0.6606 | 0.02037 |

**Under the open sky at the rim of the caves world's sinkhole the world is loaded as far around the body as on the open ground at Worlds' start; down the route in the caves under it, it is loaded within the caves' own, smaller load radius.**

| Test | load radius on the ground at Worlds' start | at the sinkhole's rim | in the caves, at the route's stop | load radius there |
| --- | --- | --- | --- | --- |
| `light/caves-rim` | 5.926 | 5.926 | 13 | 3.313 |

**How a cell is lit follows from the blocks around it alone: light worked out as chunks arrived is cell for cell the light worked out again from nothing over the same chunks taken in the other order.**

| Test | chunks | cells in open light | in shade | with no daylight | lit by glowing blocks | cells lit otherwise |
| --- | --- | --- | --- | --- | --- | --- |
| `light/order` | 551 | 30711 | 3159 | 918258 | 121875 | 0 |

**A glowing block lights the air around it, a step less a block away, and breaking it takes the light away again; an empty cell walled in on every side has no daylight, and opening it lets the same daylight back.**

| Test | brightest light level | glow in the cell before | with a lamp there | beside it | cells lit otherwise once it is broken | daylight in the open | walled in | cells lit otherwise once opened |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `light/edits` | 31 | 0 | 31 | 30 | 0 | 19 | 0 | 0 |

**Light spread while the world streams in is the light the same chunks get when all of it is worked out again at once.**

| Test | chunks | cells in open light | in shade | with no daylight | lit by glowing blocks | chunks with all around them known | found again | cells lit otherwise |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `light/streamed` | 13099 | 2126131 | 17280 | 20491661 | 1744010 | 1758 | 1758 | 0 |

**A rock afloat in the open void is lit on every side: few of its faces have less than half the daylight level of open air beside them.**

| Test | faces of rock beside open air | daylight level in open air | mean level beside a face | faces under half of open | faces whose surroundings are not loaded |
| --- | --- | --- | --- | --- | --- |
| `light/rocks` | 3822 | 19 | 16.75 | 7 | 13453 |

**Daylight falls straight down: the floor of a shaft one block wide has the daylight of open ground, and a block laid over its mouth shuts the light out.**

| Test | blocks deep | daylight on open ground | at the bottom before the shaft is dug | at the bottom of the open shaft | with its mouth shut |
| --- | --- | --- | --- | --- | --- |
| `light/shaft` | 12 | 19 | 0 | 19 | 0 |

**A block the player breaks is gone from the picture in the next frame, however much around it still waits to be lit and drawn.**

| Test | chunks waiting | chunks drawn in that frame |
| --- | --- | --- |
| `mesh/edited` | 185 | 5 |

**In a world of even edges the longest edge of a block and the shortest are nearer in length than in a world of even volume.**

| Test | longest over shortest with even volume | with even edges |
| --- | --- | --- |
| `mesh/shapes` | 2.274 | 1.941 |

**A body stands and walks in a world of even edges as in any other.**

| Test | walked |
| --- | --- |
| `mesh/shapes` | 0.2673 |

**However far the player flies, cells are drawn where they are.**

| Test | flown | largest offset |
| --- | --- | --- |
| `live/drift` | 1 | 0.0001516 |
| `live/drift` | 2 | 0.0003667 |
| `live/drift` | 3 | 0 |
| `live/drift` | 4 | 5.331e-05 |
| `live/drift` | 5 | 0.0001466 |
| `live/drift` | 6 | 0 |

**A block the player placed is still there after its cell was dropped and made again.**

| Test | placed | found afterwards |
| --- | --- | --- |
| `live/edit-kept` | `base:wood-planks` | `base:wood-planks` |

**A world with nothing to paint finishes loading: around a body standing in the hollow everything in reach is made.**

| Test | seconds of play waited | nodes in reach | scanned | waiting on a building | being made | light worked out | reach cut by |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `live/hollow` | 31.5 | 3696 | 3696 | 0 | 0 | 1 | 0 |

**Ground left far behind is dropped, and made again the same when the body comes back: on a flat world, every cell sampled in a column through the ground twelve units from the start is what it was.**

| Test | not loaded again | dropped while away | cells compared | solid among them | differing |
| --- | --- | --- | --- | --- | --- |
| `live/remade` | 0 | 1 | 24 | 11 | 0 |

### The loaded world: acts on

[Signals](#signals): **A machine whose place is not loaded stands still and forgets nothing: a counter left far behind has not counted, and goes on from where it was when its place is loaded again.**

| Test | when its place unloaded | after waiting away from it | half a second after coming back |
| --- | --- | --- | --- |
| `signals/asleep` | 252 | 252 | 282 |

### The loaded world: acted on by

- [Movement](#movement): Flying far and fast over Worlds, there is always ground loaded below the body, and it holds its height wherever nothing it passes bends the pull.
- [Movement](#movement): Flying, and then noclipping, the world keeps up: every second the body covers nearly its full speed, and the chunks right around it are never missing.
- [Saves](#saves): A game saved while the body outruns the loading of the world comes back with the body where it was: in the same node, its frame the same.

## Built worlds

**Each moon has ground of its own: on top, wherever it was sounded, an Ochre has turf, clay, sand or sandstone, water, its plants and great plants, its haze, its clouds or the stuff of its towers, and a Monu, but for the stone of the trunk's foot, its paths and what its towns are made of, andesite, basalt, slate, gravel, rusty sand, dark sand, meteoric iron or peroxide, with aurora over either and none of the starting ground's grass on them.**

| Test | places sounded on the Ochre | with its own ground on top | places sounded on the Monu | with its own ground on top there | a top of neither |
| --- | --- | --- | --- | --- | --- |
| `moon/ground` | 24 | 24 | 23 | 23 | `nothing` |

**A Monu's ground is stepped and holds a body: dropped over places a long walk apart, a body comes to rest at all but the few that lie over an open shaft, at most places on one of its levels, a whole number of five-block terraces over the plane, and at some on mesas more than a unit high.**

| Test | places | where the body came to rest | on a level | on a mesa | lowest ground | highest ground | most fallen in the last half second |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `moon/steps` | 81 | 81 | 51 | 23 | -0.004925 | 2.291 | 9.537e-07 |

**A Monu is settled by height: a peroxide sea lies over its lowest land, short houses stand on its valley floor, a city climbs the cliffs, run-down houses stand over that, a slum over those, and on top lies a barren plateau, each in thinner air than the one under it.**

| Test | looked for | cells over the plane | things it should have | found | pressure of the air |
| --- | --- | --- | --- | --- | --- |
| `moon/bands` | `the peroxide sea` | -12.44 | 1 | 1 | 0.29 |
| `moon/bands` | `the short houses on the valley floor` | 0 | 2 | 2 | 0.29 |
| `moon/bands` | `the city` | 12.2 | 2 | 2 | 0.2 |
| `moon/bands` | `the run-down houses` | 49.75 | 2 | 2 | 0.09 |
| `moon/bands` | `the near-space slum` | 62.19 | 1 | 1 | 0.09 |
| `moon/bands` | `the barren plateau` | 99.5 | 1 | 1 | 0.004 |

**Nothing of a Monu's land floats: over the ground at every place looked at, up past its highest plateau, there is none of the stuff its land is made of.**

| Test | columns | cells looked at over their ground | of land | the highest, in cells over its ground | made of |
| --- | --- | --- | --- | --- | --- |
| `moon/adrift` | 160 | 8999 | 0 | 0 | `nothing` |

**A Monu can be climbed on foot from its sea to its highest plateau: from each of its levels to the next there is a slope that never rises more than a block in a stride.**

| Test | levels | with a slope to the next | places searched from |
| --- | --- | --- | --- |
| `moon/climbable` | 8 | 8 | 63 |

**An Ochre grows great trees: searched from three quarters of an edge up, an oak's leaves are found more than nine cells over the ground under them, higher than the crown of any oak of the starting ground.**

| Test | hops searched | oak leaves found | cells over their ground |
| --- | --- | --- | --- |
| `moon/trees` | 6 | 1 | 13.29 |

**Towns of short metal houses stand on a Monu's valley floors: walked out from the Mast, a steel wall is found standing low on the floor, no more than three stories up, with a concrete roof beside it.**

| Test | hops searched | steel found | cells over its ground | roof by it |
| --- | --- | --- | --- | --- |
| `moon/towns` | 8 | 1 | 0.6534 | 1 |

**A Monu town has courts and squares open to the sky: near its houses a basin of water lies in the floor, a courtyard's or a square's well, with nothing over it for a story and more.**

| Test | hops searched | water found | open blocks over it | of |
| --- | --- | --- | --- | --- |
| `moon/towns` | 2 | 1 | 6 | 6 |

**The middle cabin over the trunk has a promenade two decks tall: along both of its edges the deck over it is open, skylights of sunlight hang under the ceiling and beds of soil lie in its floor, with trees standing in them.**

| Test | edges looked at | with a tree | lit | with a bed | open above |
| --- | --- | --- | --- | --- | --- |
| `ship/gardens` | 2 | 2 | 2 | 2 | 2 |

**An Ochre's clouds are ground: a body let go just over one, far above the moon, comes to rest on it and does not fall through.**

| Test | hops searched | cloud found this far over the moon | body rested this far over it |
| --- | --- | --- | --- |
| `moon/clouds` | 6 | 1.544 | 1.884 |

**A Monu is a metal world: under its basalt lies meteoric iron, which no ground of the starting world lays.**

| Test | hops searched | meteoric iron found |
| --- | --- | --- |
| `moon/metal` | 6 | 1 |

**A Monu has caves of its own: searched from under its ground, they hold their lamps and the gravel floors of Monu's hollows, and none of the ice slush the starting ground's upper caves lay.**

| Test | hops searched | a cave lamp found | gravel floor found | ice slush found |
| --- | --- | --- | --- | --- |
| `moon/caves` | 8 | 1 | 1 | 0 |

**A plant ripens as many times faster as the air it grows in is denser than plain air, so in Ochre's heavy air it is ripe well before it would be on the starting ground.**

| Test | air pressure where it grew | seconds to ripen there | seconds in plain air |
| --- | --- | --- | --- |
| `plant/ochre` | 2.7 | 88.89 | 240 |

**A boulder in the void wears pale regolith on its tops and bare dark gabbro on its steep sides and undersides: in the eight chunks around a grown boulder's vertex, more than one in seven of the boulder cells with no boulder above them along the world's down are regolith, and of those with no boulder below them, under a quarter of that share.**

| Test | boulder cells open above | regolith among them | share | boulder cells open below | regolith among them | share |
| --- | --- | --- | --- | --- | --- | --- |
| `plant/void-growth` | 19 | 4 | 0.2105 | 26 | 0 | 0 |

**The hanging ways are land that can be walked: from a crossing near spawn a body gets on foot along every way between two crossings, however it winds, to the crossing at its other end.**

| Test | crossings reached | ways looked at from their ends | not joined | cells walked |
| --- | --- | --- | --- | --- |
| `ways/trodden` | 30 | 68 | 0 | 4815 |

**A body walks along the hanging ways from a crossing to a place more than an edge away without falling off.**

| Test | this far away | waypoints | slips | ended this far from it |
| --- | --- | --- | --- | --- |
| `ways/trodden` | 2.199 | 82 | 0 | 0.1067 |

**A body goes from one storey of the void's ways to the next near spawn: it climbs a stair from under a crossing tread by tread onto the land round its well, and climbs a vine from one landing to the landing above, stepping off it there.**

| Test | vertices searched | stair stops | stair stops reached | cells the stair rose | vine stops | vine stops reached | cells the vine rose |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `ways/walk` | 118 | 9 | 9 | 0.3915 | 8 | 8 | 1.063 |

**A vine holds a body that has taken hold of it and lets one fall that has not: a body that climbs a vine in the void and lets go of every key stays where it is on the vine, and a body put beside the same vine with no key held falls past it.**

| Test | stops reached before letting go | blocks slipped with no key held | still holding | blocks fallen when put beside it |
| --- | --- | --- | --- | --- |
| `ways/walk` | 3 | -0.0006686 | 1 | 4.451 |

**The ways of the void's structured section keep to its storeys and branch on within a place while most of the void's height stays empty: among the vertices of the open void between the crust and the abyss nearest spawn, those a walkway, stair or vine touches are fewer than one in two; among those of the structured section above the broken void they are more than one in a hundred; in the core of a place a way reached along a way goes on, on average, by more than one way; and the ways thin out away from the places of the void: a larger share of the vertices in the core of a place is touched by a way than of those beyond every place's reach, and a touched vertex there has more ways on from it.**

| Test | vertices in the core of a place | share of them touched | ways on from each touched | vertices beyond every place's reach | share of them touched | ways on from each touched | vertices of the whole void read | of those touched by a way | share of the whole void touched | vertices read | in the upper storey | in the lower storey | with a level edge | level edges on from a level edge | touched by a way | share | ways on from a way | within the load radius of the first | of those touched | separate pieces among them |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `ways/endless` | 356 | 0.7584 | 2.256 | 874 | 0.6201 | 2.094 | 2000 | 26 | 0.013 | 2000 | 91 | 1589 | 1558 | 2.025 | 1305 | 0.6525 | 1.544 | 1539 | 1083 | 502 |

**A climbing vine of the void's ways is kept whole: tied at its top to what no vine grows on, no cell of it dies back through a whole life cycle of the hanging vines, and a cell cut from it is gone at once and grows back one growing time later at the place's pace.**

| Test | vine cells | seconds watched | seconds it stood whole | cells standing just after the cut | growing time at the place's pace (seconds) | seconds until whole again |
| --- | --- | --- | --- | --- | --- | --- |
| `ways/vine-kept` | 26 | 2880 | 2880 | 25 | 240 | 240 |

**Under a middle cabin's trunk hangs the toxic moon: its ground is sulfur crust, salt pan, ash, basalt and lava, and its air carries a vapor that settles in the body and harms it the longer it is breathed.**

| Test | standing on | vapor breathed in a second | harm on landing | harm a minute later |
| --- | --- | --- | --- | --- |
| `moon/toxic` | `ship:sulfur-crust` | 0.003 | 0.1497 | 0.9638 |

**The toxic moon has sulfur caves of its own: under its ground they hold their lamps and floors of sulfur crust, and none of the ice slush of the starting ground's upper caves.**

| Test | hops searched | a cave lamp found half an edge down | sulfur crust found an edge and a half down | ice slush found |
| --- | --- | --- | --- | --- |
| `moon/toxic-caves` | 8 | 1 | 1 | 0 |

**Aurora hangs in a Monu's sky: searched from an edge up, aurora is found more than an edge over the ground plane.**

| Test | hops searched | aurora found | its height in edges |
| --- | --- | --- | --- |
| `moon/aurora` | 6 | 1 | 1.877 |

**Kick-frames lie in chests on the roofs of Ochre's towers: over the nearest tower, one is found more than an edge over the ground plane.**

| Test | searched for a tower this far | kick-frames in the chest | its height in edges |
| --- | --- | --- | --- |
| `moon/kick-frame` | 4 | 1 | 2.38 |

**On the rock at the bottom, more than five edges under some of the ground vertices near spawn, stand temples, each keeping an altar on a plinth of old iron at the back of its room.**

| Test | temples found | edges under the ground of the shallowest | altars where their plan puts them | iron plinths |
| --- | --- | --- | --- | --- |
| `structure/temples` | 3 | 23.98 | 3 | 3 |

**The void under the default world changes going sideways: within five edges under the top of its broken section, under some of the ground vertices nearest spawn what hangs is almost wholly a lattice of steel and concrete, under others almost wholly white marble limbs.**

| Test | ground vertices under which the upper void holds either | ninefold more lattice than limb | ninefold more limb than lattice | lattice cells | limb cells |
| --- | --- | --- | --- | --- | --- |
| `structure/regions` | 14 | 8 | 6 | 1433 | 275 |

**Buildings stand close together on the bottom rock: around most places on it under spawn, a ruin stands well within what is loaded around a body, and around half of them a temple does.**

| Test | places on the rock | with a ruin | with a temple | reach searched |
| --- | --- | --- | --- | --- |
| `structure/ruins` | 6 | 5 | 3 | 3.5 |

**Every bottom has its temples: under each kind of ground that rises over the start and has rock at its bottom, a library among them, a temple with its altar stands on that rock, so no bottom is without a way back.**

| Test | kinds of ground with a bottom | with a temple | most corners of a ground looked under for its first temple |
| --- | --- | --- | --- |
| `structure/bottoms` | 7 | 7 | 10 |

**The hollow's Cantor terraces are a devil's staircase a body can climb: walking from the gravel beside one toward its middle, and jumping where a step stalls it, a body climbs onto the top plateau, four or more blocks above where it started.**

| Test | blocks above the floor at the start | blocks risen | on the ground at the start | loaded around at the start | blocks walked |
| --- | --- | --- | --- | --- | --- |
| `hollow/terraces` | 1.073 | 5.689 | 1 | 1 | 92.18 |

**The deepest of the hollow's gardens each keep a chest at their heart: a generated chest there holds what was left in it the first time it is opened, and holds it still when opened again.**

| Test | stacks found | stacks on opening again |
| --- | --- | --- |
| `hollow/chest` | 3 | 3 |

**Every node a straight flight's strokes reach out of its column waits for the tile that draws them: whichever way such a node is come to, it plans that tile before it is built.**

| Test | nodes and tiles the strokes reach | where the node plans that tile | that do not know the ground | of the root's tiles | farthest of the others from the foot line | highest over the ground | edges the ground rose |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `structure/straightreachworlds` | 1115 | 1115 | 0 | 0 | 0 | 0 | 0 |
| `structure/straightreach` | 40 | 40 | 0 | 0 | 0 | 0 | 0 |

**Inside a walled cloud high over an Ochre stands a marble temple that cannot be seen from the ground under it: searched for over the moon, its stone is found with a flame of sunlight by it under a roof of marble, and straight under it lies cloud.**

| Test | flame found | roofed over | hops searched | places searched from, two units apart | marble found | this far over the moon's plane | cloud under it |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `moon/temple` | 1 | 1 | 8 | 7 | 1 | 1.89 | 1 |

**The toxic moon's vapor is strongest at its live vents: two blocks over a vent's molten throat the air carries several times the vapor of the moon's air away from any vent.**

| Test | given by vents there | hops searched | places searched from, two units apart | throat found | vapor two blocks over it | of the air away from vents | reach of a vent in blocks |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `moon/vapor` | 0.04387 | 2 | 5 | 1 | 0.04687 | 0.003 | 8 |

**Haze lies in banks low over an Ochre's ground, a mist a body walks through and sees through: found near the ground, it is passable and see-through.**

| Test | hops searched | haze found | cells over its ground |
| --- | --- | --- | --- |
| `moon/haze` | 6 | 1 | 5.415 |

**A Monu's ground is cut by ravines: sounded along a walk, at some places the ground lies twelve blocks or more down a cut that runs on four blocks both ways while the ground eight blocks to either side of it is at full height.**

| Test | places sounded | in a long narrow cut |
| --- | --- | --- |
| `moon/ravines` | 600 | 5 |

**Every straight flight near the start of Worlds is walked from its lower door to its upper one and back, and each door lets the body out onto dry ground.**

| Test | flights | walked up | walked down | doors walked out of | doors under water | short door | short by | stuck flight | stuck before stop | of stops | blocks away | blocks up |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `structure/straightworlds` | 16 | 16 | 16 | 32 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

**No straight flight near the start of Worlds runs through a building: nothing but the flight itself is built where a body walks along it, and where another place opens there the flight's floor is whole.**

| Test | flights | flights cut | stops inside a building | first at stop | of stops | in a placed structure | or in a tile of this ground | with this look | made of | across | aside | along | this high over the ground |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `structure/straightclear` | 16 | 0 | 0 | 0 | 0 | 0 | `none` | `none` | `nothing` | 0 | 0 | 0 | 0 |

**An Ochre has caves of its own: under its ground its hollows are lit by sunlight, deeper down its grottos are walled in limestone, and none of the ice slush of the starting ground's upper caves lies in them.**

| Test | hops searched | sunlight found half an edge down | limestone found two edges down | ice slush found |
| --- | --- | --- | --- | --- |
| `moon/ochre-caves` | 8 | 1 | 1 | 0 |

**Groves of great limbs grow on Ochre: a limb comes out of the ground there and arches high over it.**

| Test | wood at the grove's middle | blocks up with wood near |
| --- | --- | --- |
| `moon/ochre-arches` | 1 | 23 |

**An Ochre tower's stair joins up: from the ground floor a way leads to the roof by cells a body can stand in, each a step sideways, one cell up or a short drop from the last.**

| Test | places searched from | blocks from ground floor to roof | blocks the way rises | cells a body can reach |
| --- | --- | --- | --- | --- |
| `moon/tower-stair` | 2 | 34 | 36.48 | 11388 |

**A body in survival walks that way up an Ochre tower, from the ground floor to the roof.**

| Test | cells on the way | blocks climbed | hops | standing on |
| --- | --- | --- | --- | --- |
| `moon/tower-stair` | 58 | 36.32 | 0 | `base:dolomite` |

**A Monu town is walked on foot: from the basin of a court or square a body in survival walks out along the ground between the houses, more than twelve blocks in at least two directions, without climbing off the town's floor.**

| Test | directions tried | that led out along the floor | farthest walked, in blocks |
| --- | --- | --- | --- |
| `moon/town-walk` | 8 | 6 | 25.05 |

**Every world and every scene the menu offers, with every choice a scene takes, starts and generates the chunks around the body.**

| Test | started | offered |
| --- | --- | --- |
| `worlds/every-start` | 190 | 190 |

**The stair route through the structure can be walked on foot from its first stop to its last.**

| Test | stops reached | climbed |
| --- | --- | --- |
| `structure/arbor` | 97 | 4.294 |
| `structure/arch` | 100 | 2.122 |
| `structure/babel` | 33 | 1.424 |
| `structure/backroomsbasement` | 13 | 0.2961 |
| `structure/backroomsstairs` | 14 | 0.4322 |
| `structure/palace` | 14 | 0.5155 |
| `structure/stairs` | 126 | 3.183 |
| `structure/vaults` | 13 | 0.4931 |

**The arbor's tree either goes on without end or ends: looking down the line of its trunk from heights up to forty units, there is trunk or leaves at every height below where it ends and none above.**

| Test | heights tried | heights with trunk or leaves | ends |
| --- | --- | --- | --- |
| `structure/arbortop` | 6 | 6 | 0 |

**The arbor's decks hold a breeding bench: the nearest one to a deck stands high over the ground and opens where it stands.**

| Test | searched from this far up the axis | bench this far over the ground | mutation odds at the bench | at the foot of the tree |
| --- | --- | --- | --- | --- |
| `structure/arborbench` | 3.2 | 3.417 | 0.07494 | 0.09001 |

**Up a tower's axis there is always a floor within reach below.**

| Test | heights tried |
| --- | --- |
| `structure/axis` | 4 |

**Backrooms risen over the land are reached by the stair tower: a body that climbs it from the ground ends standing in the backrooms, well above the ground.**

| Test | waypoints followed | ended this far over the ground |
| --- | --- | --- |
| `structure/backrooms` | 47 | 2.163 |

**The backrooms world starts the body standing in the backrooms.** Checked by `structure/backroomsworld`.

**Worlds started at the backrooms starts the body inside them, as the backrooms world does: standing on a backrooms floor under a backrooms ceiling, not on their roof.** Checked by `structure/backroomsworlds`.

**A city can rise from a risen city: a body walks from the first up the connector and ends standing on its concrete landing in the second.**

| Test | started this far over the ground | ended this far over it | standing on |
| --- | --- | --- | --- |
| `structure/chain` | 5.701 | 7.059 | `base:concrete` |

**The lower door of a connector near the start of Worlds opens onto the land: nowhere in the nine blocks before it does the ground stand, on both sides of the way out, over a block higher than steps that rise one block in two.**

| Test | doors | open | facing the lowest land there is | blocks the land stands over such steps at the worst | on that one's lowest side |
| --- | --- | --- | --- | --- | --- |
| `structure/doors` | 32 | 32 | 27 | 0.2255 | 0.2255 |

**A city world starts the body on its street, and a building's stairs can be walked up two stories.**

| Test | started on | stops walked | climbed |
| --- | --- | --- | --- |
| `structure/city` | `base:basalt` | 18 | 0.4981 |

**The bastion's hall is walked into from where the body starts: over its threshold and onto its floor.**

| Test | walked | standing on |
| --- | --- | --- |
| `structure/bastion` | 1.353 | `base:concrete` |

**Flying over the city there is always city below, and never bare ground.**

| Test | flown | below |
| --- | --- | --- |
| `structure/endless` | 0.5 | `base:wood-planks` |
| `structure/endless` | 1 | `base:basalt` |
| `structure/endless` | 1.5 | `base:concrete` |
| `structure/endless` | 2 | `base:concrete` |
| `structure/endless` | 2.5 | `base:fired-brick` |
| `structure/endless` | 3 | `base:fired-brick` |
| `structure/endless` | 3.5 | `base:sandy-loam` |
| `structure/endless` | 4 | `base:sandy-loam` |
| `structure/endless` | 4.5 | `base:lime-brick` |
| `structure/endless` | 5 | `base:lime-brick` |

**A great park of the city can lie lower than the streets around it, and is walked into: from the road through a gate between two buildings a body goes down the path to where the paths meet, without a jump.**

| Test | stops reached | stops | blocks down from the street |
| --- | --- | --- | --- |
| `structure/park-gate` | 10 | 10 | 3.287 |

**Near a city's start there are great parks, and what stands in them differs: woods, meadows, lakes, rocks, fountains, pavilions and gardens.**

| Test | quarters of park | kinds found |
| --- | --- | --- |
| `structure/park-kinds` | 111 | 7 |

**Some niches beside the subway track are doors: a body walks from the track through one into a room of the people who keep the trains running.**

| Test | stops reached | stops |
| --- | --- | --- |
| `structure/service-door` | 3 | 3 |

**Walkways lead on from the rooms beside the track, and to break rooms.** Checked by `structure/service-rooms`.

**Very rarely a service room under the city has broken through into a crystal hollow, and its ladder is climbed from the hollow back up into the room.**

| Test | began at | ended at |
| --- | --- | --- |
| `structure/service-hollow` | -1.405 | -0.4936 |

**A hamlet has a stair route for each of its huts and nothing else, and its first hut is walked into from the start.**

| Test | huts | standing on |
| --- | --- | --- |
| `structure/hamlet` | 5 | `base:wood-planks` |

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
| `structure/portfaces` | 81 | 81 | 34 |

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

**Each cabin of the Ship has a power room with a lever, a wire and signal lamps on its wall.**

| Test | cabins with such a wall |
| --- | --- |
| `ship/power-rooms` | 3 |

**Over each of the ground trunk's weight bands is the one weight band block that reads the weight where it stands.**

| Test | bands with a weight band block |
| --- | --- |
| `trunk/weight-bands` | 4 |

**Each of the three arms of the hinge over the trunk is furnished differently, as a reactor deck, a catch station and a bearing housing: at one and the same spot the first has the glass of its conversion bay, the second a wooden rack and the third nothing.**

| Test | arms with glass there | with a rack | with nothing |
| --- | --- | --- | --- |
| `ship/pivot-rooms` | 1 | 1 | 1 |

**A world may give the engine more than one edge tile, and each of them runs: on a rig with two, each marks the start of the edges near spawn with its own stone.**

| Test | edge tiles | marks found near spawn |
| --- | --- | --- |
| `structure/twoedges` | 2 | 2 |

**Most ways down from the wild ground are cave entrances a body walks into, a slot in the ground or a tunnel in a slope, and stair wells are rare.**

| Test | ground vertices looked at | slots | tunnels | stair wells |
| --- | --- | --- | --- | --- |
| `structure/ways-in` | 800 | 29 | 9 | 4 |

**Within 2.5 units of the caves world's root, most of the cave air in a band of rock under the ground is one connected space.**

| Test | separate spaces | cells of cave air | in the largest space | its share |
| --- | --- | --- | --- | --- |
| `structure/cavenetwork` | 6 | 187030 | 184782 | 0.988 |

**By the walk measure, which steps and drops up to two cells within the jump height with two cells of headroom, the floor joined to the passage at the foot of the entrance is more than half of the roofed cave floor within 1.6 units of the caves world's root, and runs more than two and a half edges down.**

| Test | separate walkable floors | roofed cave floor cells | reached on foot from the entrance | its share | edges down it reaches |
| --- | --- | --- | --- | --- | --- |
| `structure/cavewalk` | 1 | 9633 | 22740 | 1 | 3.037 |

**By the same walk measure, one connected floor under the default world's ground holds more than half of all the roofed cave floor within 1.6 units of spawn.**

| Test | separate walkable floors | roofed cave floor cells | in the largest | its share | edges down it reaches |
| --- | --- | --- | --- | --- | --- |
| `structure/cavefloor` | 3 | 8598 | 8349 | 0.971 | 3.037 |

**A sinkhole entrance is a slot cut into the ground whose floor slopes down one side and back down the other: a body walks down it from the open into a passage of the network and comes back up.**

| Test | stops reached | stops | edges gone down | came back this far off in height |
| --- | --- | --- | --- | --- |
| `structure/mouthsinkhole` | 29 | 29 | 1.301 | 5.96e-08 |

**A tunnel entrance is a level way into a slope: from the low ground a body walks into the hill, down the ramp inside into a passage of the network, and comes back out.**

| Test | stops reached | stops | edges gone down | came back this far off in height |
| --- | --- | --- | --- | --- |
| `structure/mouthtunnel` | 31 | 31 | 1.3 | 7.935e-07 |

**The lattice is connected where it starts: on foot from spawn a body gets to nearly every vertex near spawn on the level it starts on, goes by the pole stairs to more than a quarter of those a level above or below, and walks on to more than two edges away.**

| Test | vertices with footing on the starting level within 1.6 units | reached on foot | a level away | of those reached | vertices reached at any level | vertices with footing at any level |
| --- | --- | --- | --- | --- | --- | --- |
| `structure/latticeconnected` | 29 | 29 | 84 | 68 | 103 | 187 |

**A body really walks it: the character gets from spawn to a floor two edges away along the girders and decks, without noclip or flight.**

| Test | waypoints on the first path | slips | ended this far from the goal |
| --- | --- | --- | --- |
| `structure/latticeconnected` | 58 | 0 | 0.06481 |

**The lattice world starts the body on its root platform over the plane, and a jump from it lands back on it.**

| Test | standing this far over the plane | standing on |
| --- | --- | --- |
| `structure/lattice` | 0.1052 | `base:marble` |

**A library's shaft is walked down its stair to the end of its route, more than twenty units down, onto a floor that lies level with gravity.**

| Test | waypoints | went down | floor tilt in degrees |
| --- | --- | --- | --- |
| `structure/library` | 481 | 21.29 | 0.87 |
| `structure/librarylive` | 481 | 21.29 | 0.87 |

**A library goes on without end below: at every depth tried, down to forty units, a glass floor lies over its well.**

| Test | depths tried |
| --- | --- |
| `structure/libraryendless` | 6 |

**Flying down a library's stair well, there is always a floor below.**

| Test | flown down |
| --- | --- |
| `structure/libraryflight` | 30.16 |

**A library's well has no hole: let go in it at any depth tried, a body lands on a floor before it has fallen half a unit.**

| Test | depths tried | most fall allowed |
| --- | --- | --- |
| `structure/librarynohole` | 6 | 0.5 |

**A well sunk from a library ground in the default world ends under the library's rock, in a copy room where a collating desk stands on a floor beside a spool editor.**

| Test | edges under the library ground | edges of rock under it |
| --- | --- | --- |
| `library/copy-room` | 3.921 | 1.551 |

**In the default world a walker goes down a library's well on foot, out under the rock, to the collating desk.**

| Test | stops reached | edges descended |
| --- | --- | --- |
| `library/copy-room` | 97 | 4.061 |

**The end of the library can be reached on foot: from the library floor the stair goes down its well and out under the rock to the collating desk.**

| Test | stops reached | edges descended |
| --- | --- | --- |
| `library/collate` | 74 | 3.013 |

**A connector's route leads on foot from the lower ground up onto the risen one.**

| Test | ended this high |
| --- | --- |
| `structure/risen` | 2.047 |
| `structure/hall` | 2.132 |
| `structure/paired` | 2.047 |
| `structure/stacked` | 2.047 |
| `structure/stackedrooms` | 2.163 |
| `structure/wild` | 2.268 |

**A road can be walked to its end along its route, standing on its paving.**

| Test | waypoints | standing on |
| --- | --- | --- |
| `structure/road` | 5 | `base:basalt` |

**A straight flight arches off the axis between two grounds, from the lower ground over a crest onto the risen one: walked from its lower door it ends on the doorstep at the top, and walked back it ends where it began.**

| Test | stops up | reached going up | rose | blocks from the next stop | blocks under it | facing | reached coming back |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `structure/straight` | 111 | 111 | 5.088 | 1.003 | -0.4375 | `base:andesite` | 111 |
| `structure/tripstraight` | 96 | 96 | 3.993 | 0.988 | 0.3849 | `base:concrete` | 96 |
| `structure/tripstraightcity` | 109 | 109 | 4.931 | 0.9893 | -0.06698 | `nothing` | 109 |

**A tower's door is walked through onto its ground floor, over a threshold no higher than a block, and its far wall stops the walk.**

| Test | walked | highest over the ground | standing on |
| --- | --- | --- | --- |
| `structure/tower` | 1.519 | 0.05915 | `base:concrete` |

**A footpath grows as it is walked, winds rather than running straight, and is gravel underfoot.**

| Test | stops walked | stops built at first | now | back to its start | walked |
| --- | --- | --- | --- | --- | --- |
| `structure/footpath` | 12 | 17 | 27 | 8.088 | 10.41 |

**An open spiral stair winds down until it meets the ground, and nothing is built under it: in its whole square the ground is the land itself.**

| Test | cells of ground looked at | built |
| --- | --- | --- |
| `structure/spiral-bare` | 648 | 0 |

**On uneven wild ground too an open spiral stair is walked up and off its head onto the risen ground, and down and off its foot onto the land.**

| Test | stops up | reached going up | stops down | reached going down | standing on |
| --- | --- | --- | --- | --- | --- |
| `structure/tripspiralwild` | 41 | 41 | 42 | 42 | `base:grass` |

**A great tree of Worlds holds its trunk all the way up: along its axis there is no gap for seventy blocks over the ground, and most of it is wood.**

| Test | blocks looked at | wood | gaps |
| --- | --- | --- | --- |
| `structure/treetrunk` | 72 | 72 | 0 |

**A sinkhole into the caves is walked down its route and back up out of it to where the walk began.**

| Test | waypoints | went down | ended this far from the start's height |
| --- | --- | --- | --- |
| `structure/caves` | 29 | 1.397 | 4.247e-07 |

**Caves keep their roof under the ground: around the lowest ground near the default world's start, no floor of the upper caves lies open to the sky except under the mouth of an entrance.**

| Test | relief of that ground | cave floors with air over them | open under a mouth | open elsewhere |
| --- | --- | --- | --- | --- |
| `structure/caveskin` | -1.568 | 201 | 0 | 0 |

**In a world laid as the default one is, a way into the caves is walked: from the open ground a body goes down it on foot, most of an edge below where it began.**

| Test | stops | stops reached | began this many edges up | edges gone down | stops on the whole route |
| --- | --- | --- | --- | --- | --- |
| `structure/sinkhole` | 12 | 12 | -0.01243 | 0.9487 | 46 |

**Under a port in the city's streets a stair well runs down through the rock: a body let go in it most of an edge below the street drops less than one turn of the stair and lands on a steel tread, the city's own.**

| Test | let go this far below the street | dropped | one turn of the stair | landed on |
| --- | --- | --- | --- | --- |
| `structure/well` | 0.9984 | 0.08768 | 0.36 | `base:steel` |

**A well's stair is made of its ground's own stone: under the vaults a body let go in a port's well lands on a marble tread.**

| Test | let go this far below the floor | dropped | landed on |
| --- | --- | --- | --- |
| `structure/vaultwell` | 0.9984 | 0.1432 | `base:marble` |

**Under a city the caves three edges down are crystal caves: glowing fluorite lights the chamber a well passes there, and none of the loam an open cave has at that depth lies in it.**

| Test | edges down the well | its own material | found within reach | the open caves' material | found within reach of it |
| --- | --- | --- | --- | --- | --- |
| `structure/citycaves` | 2.85 | `caves:fluorite` | 1 | `base:silty-loam` | 0 |

**Under the backrooms the caves four edges down are a boiler room: lava lies in the chamber a well passes there, and none of the glass beams an open cave has at that depth.**

| Test | edges down the well | its own material | found within reach | the open caves' material | found within reach of it |
| --- | --- | --- | --- | --- | --- |
| `structure/backroomscaves` | 3.85 | `base:lava` | 1 | `base:glass` | 0 |

**Under the vaults the caves three edges down are a reliquary: ferric sandstone is laid in the floor of the chamber a well passes there, and none of the loam an open cave has at that depth.**

| Test | edges down the well | its own material | found within reach | the open caves' material | found within reach of it |
| --- | --- | --- | --- | --- | --- |
| `structure/vaultscaves` | 2.85 | `base:ferric-sandstone` | 1 | `base:silty-loam` | 0 |

**A well's stair can be walked down past the joints between its edges: a body follows it on foot from the mouth to its last tread three edges down.**

| Test | stops reached | edges descended | standing on |
| --- | --- | --- | --- |
| `structure/wellstair` | 72 | 2.955 | `base:limestone` |

**A well's stair is one flight: going down its shaft a cell at a time through the rock, the tread moves on round the shaft by one step, the same way round every time, across the joints between the edges it is painted in.**

| Test | stair | cells down the shaft read | steps that broke the flight | first broken this many cells down | tread cells there | also there |
| --- | --- | --- | --- | --- | --- | --- |
| `structure/wellflight` | `base:concrete` | 72 | 0 | 0 | 0 | `nothing` |
| `structure/vaultwellflight` | `base:marble` | 72 | 0 | 0 | 0 | `nothing` |
| `structure/citywellflight` | `base:steel` | 72 | 0 | 0 | 0 | `nothing` |
| `structure/wildwellflight` | `base:spruce-planks` | 72 | 0 | 0 | 0 | `nothing` |

**A pole stair in the lattice is one flight over the joint between two edges: read a cell at a time along the pole on both sides of the landing at the joint, the treads go round the pole's wall one step a cell, always the same way round, and each lies over the one a whole turn under it.**

| Test | ground vertex searched | first edge of the stair, counted along the line from the ground | cells read | cells off the flight | first off this many cells from the stair's foot | joint this many cells from the stair's foot |
| --- | --- | --- | --- | --- | --- | --- |
| `structure/latticeflight` | 1 | 1 | 32 | 0 | 0 | 24 |
| `structure/latticeflight` | 5 | 0 | 32 | 0 | 0 | 24 |
| `structure/latticeflight` | 8 | 2 | 32 | 0 | 0 | 24 |
| `structure/voidflight` | 135 | -10 | 32 | 0 | 0 | 24 |

**Most pole stairs in the void under the default world can be climbed: where an upright pole runs through the thick of the girders and hanging gardens nearest spawn, a body set on a stair's lowest tread near a vertex and walked up it tread by tread steps off onto the floor at the vertex.**

| Test | upright edges looked at | stairs walked | reached the floor |
| --- | --- | --- | --- |
| `structure/voidstairs` | 60 | 2 | 2 |

**A floor laid at a vertex of the void's lattice is whole: fewer than one in ten has open cells between its floor cells.**

| Test | floors | floors with gaps | open cells between floor cells |
| --- | --- | --- | --- |
| `structure/voidstairs` | 11 | 0 | 0 |

**The void under the default world is made of places, each built of its own things: around the edge of the girders nearest spawn, what is built one edge apart is more alike than what is built three edges apart.**

| Test | share of materials held in common one edge apart | three edges apart | pairs one edge apart | pairs three edges apart |
| --- | --- | --- | --- | --- |
| `structure/voidstairs` | 0.5169 | 0.3624 | 61 | 205 |

**A well whose rock ends within five edges goes on down as a stair trunk through the void under the crust: a body set on the trunk's lowest landing, three edges under the well's foot, climbs it tread by tread, up through the well and out at the mouth onto the ground beside it.**

| Test | trunks climbed | came out on the ground | treads on the first | cells it rose | seconds | cells from the well's axis at the end |
| --- | --- | --- | --- | --- | --- | --- |
| `structure/voidclimb` | 2 | 2 | 143 | 141.9 | 115.4 | 13.27 |

**A body walks from beside a well's mouth near the start down the well and its trunk to the trunk's foot in the void, and climbs back up and out onto the ground.**

| Test | treads | treads walked down | cells descended | treads climbed | seconds climbing | cells over the ground plane at the end | cells from the well's axis at the end | stuck |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `worlds/void-way` | 144 | 144 | 143.2 | 143 | 115.4 | 1.03 | 13.27 | |

**The default world's ground has a bottom: a body let go far enough under it is in the open and falls.**

| Test | let go this far below the ground | fell in a second |
| --- | --- | --- |
| `structure/void` | 6.608 | 1.377 |

**Every path of the hanging maze leads on from its middle: a body can walk to all of them on foot, out to its rim, and chests stand in its dead ends.**

| Test | path cells | cells reached on foot | the farthest this far from the middle | chests |
| --- | --- | --- | --- | --- |
| `structure/maze` | 7444 | 8461 | 2.545 | 42 |

**A body walks from the middle of the hanging maze to the end of its farthest path.**

| Test | waypoints | slips | ended this far from the end | standing there | on |
| --- | --- | --- | --- | --- | --- |
| `structure/maze` | 68 | 0 | 0.06426 | 1 | `base:gravel` |

**A ladder runs unbroken from the ground of the wilds down to the middle of the hanging maze, and a body climbs it.**

| Test | rungs | edges down | climbed in four seconds |
| --- | --- | --- | --- |
| `structure/maze-ladder` | 168 | 7 | 0.8824 |

**Near spawn the default world's crust is thin in places: a body let go three and a half edges under the ground there is in the open and falls.**

| Test | let go this far below the ground | rock ends there this many edges down | solid cells where it was let go | fell in a second |
| --- | --- | --- | --- | --- |
| `structure/window` | 4.195 | 2.007 | 0 | 0.7873 |

**Near spawn the default world's crust is thick in places: three and a half edges under the ground there, a body is inside solid rock.**

| Test | placed this far below the ground | rock ends there this many edges down | solid cells where the body is |
| --- | --- | --- | --- |
| `structure/shield` | 4.195 | 5.387 | 2 |

**Under the default world a way down from the caves, a drain or a well, comes out where the rock ends: under one of the ground vertices nearest spawn, the first vertex past the rock's underside carries a deck of their wood.**

| Test | ground vertices searched | deck cells of the wood found | rock ends this many edges down there |
| --- | --- | --- | --- |
| `structure/waydown` | 98 | 144 | 1.969 |

**Under the default world a line of edges that rolls a gallery is a tunnel through the rock: on every such edge deep inside the rock near spawn, the cell at the middle of the edge is air.**

| Test | gallery edges found | hollow at the middle |
| --- | --- | --- |
| `structure/gallery` | 20 | 20 |

**The drain route can be walked: from the first passage under the sinkhole the character gets to every stop short of the chute by its own steps and jumps.**

| Test | stops to walk | stops reached |
| --- | --- | --- |
| `structure/forcedroute` | 37 | 37 |

**In a world laid as the default one is, a way leads from a sinkhole's chamber down through its caves to a drain: a body let go at the top of that drain's chute falls through it and stands where the rock ends, within half an edge of the underside.**

| Test | stops under the ground | standing on | depth in edges | underside there in edges |
| --- | --- | --- | --- | --- |
| `structure/forcedroute` | 39 | `base:spruce-planks` | 1.903 | 1.915 |

**A world's vertex tile runs at the ground's vertices: a rig whose vertex tile stands a four cell column of limestone on each leaves limestone near spawn in whole columns, where the bare ground has none.**

| Test | limestone cells on bare ground | limestone cells under the rig | columns |
| --- | --- | --- | --- |
| `structure/vertexmarks` | 0 | 20 | 5 |

**Every brush a tile paints near where a world starts lies on a line through one of that tile's own vertices: an edge tile's two ends within the span of edges the brush covers, a face tile's five corners within eight edges beyond that span, a ground's foot tile its foot within the edges that ground rose.**

| Test | world | brushes counted | brushes on no line through the tile's vertices |
| --- | --- | --- | --- |
| `structure/footprint` | | 5659 | 0 |
| `structure/footprintcity` | `city` | 8470 | 0 |
| `structure/footprintbackrooms` | `backrooms` | 66020 | 0 |
| `structure/footprintlibrary` | `library` | 13483 | 0 |
| `structure/footprintvaults` | `vaults` | 55459 | 0 |
| `structure/footprintcaves` | `caves` | 9805 | 0 |
| `structure/footprintlattice` | `lattice` | 1795 | 0 |
| `structure/footprintterraces` | `terraces` | 41034 | 0 |
| `structure/footprintgarden` | `garden` | 24549 | 0 |
| `structure/footprinttrellis` | `trellis` | 1458 | 0 |

**The vaults start a body inside a hall looking across it: from where the world starts, the line of sight ahead at eye height runs through open air for half the hall's width.**

| Test | blocks of open air wanted |
| --- | --- |
| `structure/vaultshall` | 12 |

**A hall of the vaults is open inside its outline: sampled on a grid of true points from a block over its floor to under its gallery, away from its walls, stair and spire, in all five quarters of its pentagon, every point is air.**

| Test | points sampled | in no loaded chunk | filled |
| --- | --- | --- | --- |
| `structure/vaultshall` | 420 | 0 | 0 |

**A hall of the vaults has a whole floor: under every sampled point of its open room, half a block below the floor's plane, the cell is solid.**

| Test | points sampled | in no loaded chunk | holes |
| --- | --- | --- | --- |
| `structure/vaultshall` | 5 | 0 | 0 |

**A hall of the vaults is closed above: rising from each sampled point of its open room, a solid vault is met before the hall's top.**

| Test | columns sampled | in no loaded chunk | open to the top |
| --- | --- | --- | --- |
| `structure/vaultshall` | 70 | 0 | 0 |

**A hall of the vaults is walled all round: the outer layer of its walls beside each corner is solid from the floor to above a body's reach.**

| Test | points sampled | in no loaded chunk | open |
| --- | --- | --- | --- |
| `structure/vaultshall` | 330 | 0 | 0 |

**A hall of the vaults is one room across its chunks: points mirrored across the plane from each wall's middle to the hall's centre, where the five corners' columns meet, hold the same material on both sides, from the floor to the vault, away from the one stair.**

| Test | pairs sampled | in no loaded chunk | pairs that differ |
| --- | --- | --- | --- |
| `structure/vaultshall` | 3000 | 0 | 0 |

**A hall of the vaults shows its parts: each of its five walls is laid in a different material from the border of floor at its foot.**

| Test | walls sampled | in no loaded chunk | walls in the border's material |
| --- | --- | --- | --- |
| `structure/vaultshall` | 5 | 0 | 0 |

**Nothing plain is laid at the foot of a hidden stair: the body stands on its own ground or on mist stone.**

| Test | under the lower door |
| --- | --- |
| `structure/hiddenvaults` | `base:dirt` |

**Without mist sight a body following the hidden stair to the vaults does not leave the ground it started on.**

| Test | height gained |
| --- | --- |
| `structure/hiddenvaults` | -4.396e-07 |

**Subway lines run under the city's streets: a body let go over a track lands on its ballast or a rail, below the street.**

| Test | standing on | this far under the ground |
| --- | --- | --- |
| `structure/citytunnel` | `base:steel` | 0.5198 |

**A subway station is reached on foot from the street: from the sidewalk a body walks down the entrance's stair into the concourse, down a second stair onto the platform, and down the platform's steps onto the track.**

| Test | stops reached | stops | cells walked down | standing on |
| --- | --- | --- | --- | --- |
| `structure/subwaywalk` | 17 | 17 | 15.73 | `base:steel` |

**Nobody is trapped on the track: from it a body climbs the platform's steps, the stair to the concourse and the entrance's stair back to the street.**

| Test | stops reached | stops | altitude at the end |
| --- | --- | --- | --- |
| `structure/subwayreturn` | 17 | 17 | 0.1085 |

**The subway is lines, not a web: a track that comes in under a crossing always goes on, at more than two crossings in three straight through to one other street and only at the rest to more.**

| Test | crossings | with no track | where a track ends | on a line | where three meet | where four meet | where five meet |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `structure/subwaylines` | 80 | 37 | 0 | 32 | 7 | 3 | 1 |

**At a port a passage leads from the subway's track into the well's shaft, level with a tread of the well's stair: a body walks from the track through the doorway onto the stair without falling.**

| Test | doorway's floor (cells under the road) | stops reached | stops | cells dropped past the doorway | standing on |
| --- | --- | --- | --- | --- | --- |
| `structure/subwaywell` | 15 | 5 | 5 | 0.5587 | `base:steel` |

**An abandoned subway station is dark and shut: no lamp hangs in its hall and no stair comes down to it from the street.**

| Test | cells of the hall seen | cells of the hall | lamps | entrances at its corner |
| --- | --- | --- | --- | --- |
| `structure/subwayabandoned` | 1872 | 1872 | 0 | 0 |

**Wherever a city risen over the default world's ground is paved, there is ground under the paving.**

| Test | city | columns surveyed | paved | paved over open air | first at vertex | x | y | open cells down |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `structure/streets` | 0 | 376 | 332 | 0 | 0 | 0 | 0 | 0 |
| `structure/streets` | 1 | 376 | 349 | 0 | 0 | 0 | 0 | 0 |
| `structure/streets` | 2 | 376 | 376 | 0 | 0 | 0 | 0 | 0 |
| `structure/streets` | 3 | 376 | 336 | 0 | 0 | 0 | 0 | 0 |
| `structure/streets` | 4 | 376 | 363 | 0 | 0 | 0 | 0 | 0 |

**A city that rose from another city has whole streets: no building of the city below stands up through its paving.**

| Test | city | edges above the one below | columns surveyed | paved | paved over open air |
| --- | --- | --- | --- | --- | --- |
| `structure/stackedstreets` | 0 | 4 | 376 | 344 | 0 |
| `structure/stackedstreets` | 1 | 4 | 376 | 344 | 0 |
| `structure/stackedstreets` | 2 | 2 | 376 | 376 | 0 |
| `structure/stackedstreets` | 3 | 2 | 376 | 368 | 0 |
| `structure/stackedstreets` | 4 | 4 | 376 | 366 | 0 |
| `structure/stackedstreets` | 5 | 4 | 376 | 376 | 0 |

**Watchtowers stand on raised ground in the default world: a watch lamp burns at one within a few hops of spawn, on the surface and not in a cave.**

| Test | hops searched | lamp this far above the ground plane |
| --- | --- | --- |
| `structure/watchtower` | 8 | 0.7396 |

**The library's atria hold a book finder: the nearest one opens where it stands.**

| Test | faces searched |
| --- | --- |
| `structure/librarycatalog` | 400 |

**With mist sight a body follows the hidden stair up and stands on the vaults.**

| Test | height gained | standing on |
| --- | --- | --- |
| `structure/hiddenvaultsclimb` | 2.059 | `base:slate` |

**Under the default world there are things to dig into near spawn: a geode lined with crystal, a bunker with a spool, a sieve, a chest and packed dirt in its way out, and a lab with a bench, a press, a chest and a crystal.**

| Test | looked at | things it should hold | found there | edges from the start |
| --- | --- | --- | --- | --- |
| `structure/finds` | `Geode` | 1 | 1 | 5.651 |
| `structure/finds` | `Buried bunker` | 4 | 4 | 4.281 |
| `structure/finds` | `Buried lab` | 4 | 4 | 5.968 |

**A buried bunker is a round hall with a wing on each of its four sides, and a body in the hall walks into all four.**

| Test | wings walked into | cells walked |
| --- | --- | --- |
| `structure/finds-walk` | 4 | 165 |

**A buried lab is a ring round a crystal behind glass: a body walks the whole way round the ring, and through a door in the glass to the crystal.**

| Test | places round the ring | walked to | places by the crystal walked to | cells walked |
| --- | --- | --- | --- | --- |
| `structure/finds-walk` | 12 | 12 | 12 | 177 |

**Every hinge of the Ship within four links of the one over the trunk holds one light, one middle and one heavy cabin, at weights 1.0, 1.4 and 1.8, or each of those times (43/45) squared in a cabin that turns in 45 seconds.**

| Test | hinges visited | holding one of each |
| --- | --- | --- |
| `ship/lattice` | 40 | 40 |

**Every cabin of the Ship hangs between two hinges, a link of 28 edges apart, and a hinge weighs a fiftieth of the ground's weight.**

| Test | links followed | ending in a hinge |
| --- | --- | --- |
| `ship/lattice` | 81 | 81 |

**A weight band reads the weight where it stands, so under a cabin that turns in 45 s it reads short of the tenth it was painted at, the most in the band nearest the cabin.**

| Test | kind of cabin | bands on its trunk | read | nearest the cabin short by | shortest by | farthest from the weight there |
| --- | --- | --- | --- | --- | --- | --- |
| `ship/slow-bands` | 0 | 7 | 7 | 0.06628 | 0.06628 | 1.192e-07 |
| `ship/slow-bands` | 1 | 4 | 4 | 0.1217 | 0.1217 | 0 |
| `ship/slow-bands` | 2 | 1 | 1 | 0.08194 | 0.08194 | 0 |

**A Monu trunk's foot, the Mast, has no windows below landing 5, and has dark stone buttresses and four rails set in its paving.**

| Test | windowed landings under 5 on the Mast | windowed landings from 5 up | rails found | windowed landings under 5 on an Ochre trunk |
| --- | --- | --- | --- | --- |
| `ship/mast` | 0 | 3 | 4 | 4 |

**What hangs in a moon's sky stops at the Ship: a trunk that goes up through clouds or aurora has none of it in its walls or in its shaft, though they touch it outside.**

| Test | kind of cabin over it | trunks looked along | blocks of sky inside the last | within four blocks outside it |
| --- | --- | --- | --- | --- |
| `ship/through-clouds` | 0 | 1 | 0 | 1190 |
| `ship/through-aurora` | 2 | 4 | 0 | 48 |

**From the ground a body can walk up the trunk into the keel of a middle cabin, up through its decks and along its cable to a hinge of the Ship, without ever leaving the world.**

| Test | stops reached | started this high | ended this high | weight where it ended | minutes the test walker took |
| --- | --- | --- | --- | --- | --- |
| `ship/connected` | 180 | 0.04553 | 25.68 | 0.02 | 5.505 |

**The trunk and the Ship are in Worlds itself: the trunk nearest where the world starts is the same block for block as the one the test walker climbs, and a middle cabin and its hinge hang over it.**

| Test | cells compared | cells differing | weight at the hinge |
| --- | --- | --- | --- |
| `ship/default-world` | 9600 | 0 | 0.02 |

**In Worlds the trunk's foot stands in a granite plaza, with three sandstone legs outside its wall.**

| Test | legs found |
| --- | --- |
| `ship/foot` | 3 |

**The Ship goes on as far as it is followed: twelve links out from the hinge over the trunk, every hinge passed still holds one cabin of each kind, and twice the way has laid less than three times as many blocks' worth of brushes, though the Ship branches at every hinge.**

| Test | hinges holding one of each | brushes laid in six links | brushes laid in twelve |
| --- | --- | --- | --- |
| `ship/endless` | 12 | 25056 | 46051 |

**The Ship comes out the same in whatever order it is explored: two cabins four links out along different branches are the same block for block whichever is visited first.**

| Test | cells compared | cells that are not air | cells differing |
| --- | --- | --- | --- |
| `ship/order` | 6912 | 2603 | 0 |

**The trunk under a cabin that is not over the starting ground comes down on a ground of its own: a body walks from the top of a heavy cabin's trunk to its bottom and out of the door, and stands there on a moon that pulls twice as hard as the starting ground.**

| Test | stairs walked down | stairs | weight inside at the bottom | pull outside | standing on |
| --- | --- | --- | --- | --- | --- |
| `ship/other-trunk` | 91 | 91 | 2 | 2 | `base:ferric-sand` |

**A ground at the bottom of a trunk comes out the same whether it is the first thing looked at or is reached by way of the trunk.**

| Test | cells compared | solid | air | cells differing |
| --- | --- | --- | --- | --- |
| `ship/other-order` | 18432 | 16166 | 2266 | 0 |

**Down the middle of every deck of a light, a middle and a heavy cabin a body can walk from one end to the other, through whatever rooms are on it. A keel deck is walked on each side of the hatch into its trunk.**

| Test | stretches walked | stretches |
| --- | --- | --- |
| `ship/aisles` | 18 | 18 |

**Each cable of the Ship has a side room a body can walk into from its stair, on the stretch that passes 0.7 of a ground's weight toward a light cabin, 0.85 toward a middle one and 1.2 toward a heavy one.**

| Test | rooms walked into | at their stated weight |
| --- | --- | --- |
| `ship/side-rooms` | 3 | 3 |

**In Worlds ships' trunks are found now and then: among the ground vertices nearest the start several are the foot of one, and most are not.**

| Test | ground vertices searched | trunk feet among them |
| --- | --- | --- |
| `ship/found` | 2187 | 5 |

**A ship's trunk stands only on ground of middle height: neither the ground at its foot nor at any vertex an edge from it is as high as a mountain or as deep as a valley.**

| Test | lowest of the five | highest |
| --- | --- | --- |
| `ship/found` | -0.07112 | 0.1473 |

**A trunk found in Worlds comes out the same whether its foot or the ship over it is looked at first.**

| Test | cells compared | solid | cells differing |
| --- | --- | --- | --- |
| `ship/found` | 9600 | 4300 | 0 |

**In Worlds a body standing outside the trunk's door walks in and climbs its stair.**

| Test | landing stops climbed | height gained |
| --- | --- | --- |
| `ship/default-climb` | 24 | 3.091 |

**A light cabin of the Ship has a press, a lab, a breeding bench and a book finder, and a middle cabin a workbench, a furnace and an anvil.**

| Test | found in the light cabin | found in the middle cabin |
| --- | --- | --- |
| `ship/shops` | 4 | 3 |

**What makes the library's end hard to come across is finding a library: few corners of the ground by the start hold one, while every library searched has a shaft down into its stacks.**

| Test | corners of ground | libraries | corners until the first | libraries searched | corners on them | shafts | libraries with a shaft |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `creative/library-rarity` | 2187 | 27 | 149 | 9 | 2187 | 126 | 9 |

**Round the always-up loop every flight is a climb: a body that walks one lap of the ring of four flights, each in the down its zone declares, climbs on each of them and is back where it began.**

| Test | blocks climbed on the first flight | on the second | on the third | on the fourth | blocks from the start after the lap | seconds a lap |
| --- | --- | --- | --- | --- | --- | --- |
| `staircases/always-up` | 5.845 | 5.312 | 3.082 | 6.941 | 1.061 | 14.94 |

**A log of the always-up loop never closes: the climbs from each landing to the next, added round to the first landing, give it a height over itself.**

| Test | blocks the first landing stands over itself | blocks risen | blocks sunk |
| --- | --- | --- | --- |
| `staircases/always-up` | 21.18 | 38.96 | 17.78 |

**A clone recorded on one lap of the always-up loop goes on climbing: over two more laps of its own it climbs as much again each time.**

| Test | blocks the clone climbed in two laps | blocks it rose | blocks it sank | blocks the body climbed in one |
| --- | --- | --- | --- | --- |
| `staircases/always-up` | 42.79 | 78.14 | 35.35 | 21.18 |

**In the hall of three downs each of the three stair sets is climbed in a down of its own, and the third sets the body down at the foot of the first: three climbs that end where they began.**

| Test | blocks climbed on the first set | on the second | on the third | blocks from the first foot at the end |
| --- | --- | --- | --- | --- |
| `staircases/three-downs` | 5.67 | 6.541 | 3.243 | 0.8748 |

**One lap of the Mobius walkway ends on its underside: a body that walks out along the plate, off its end and back comes to stand on the same plate from below, under where it began with the plate's wire by it, and a second lap brings it back on top.**

| Test | stood on | after a lap stood on | blocks lower | blocks from the start | wire in reach | blocks from the start after two laps |
| --- | --- | --- | --- | --- | --- | --- |
| `staircases/mobius` | `base:wood-planks` | `base:wood-planks` | 3.056 | 3.127 | 1 | 0.6588 |

**In the Escher world the shaft under the room the body starts in runs through a room on every level of the rock into the void beneath it, down to a floating box a body stands in.**

| Test | edges down |
| --- | --- |
| `escher/descend` | 7.139 |

**A body walks up an Escher shaft: from the floor of the room under the first room it goes over the corner steps onto the wall, along the wall through the shaft with the wall for its floor, and over the corner steps onto the first room's floor, a whole edge higher.**

| Test | stops | stops reached | edges down at the end |
| --- | --- | --- | --- |
| `escher/ascend` | 10 | 10 | 0.1186 |

**The shaft under the Escher world's first room is open from the first room's floor to the floor of the deepest box, and the wall a body walks along it is unbroken all that way.**

| Test | cells of height | with the wall | blocked | first blocked |
| --- | --- | --- | --- | --- |
| `escher/axis` | 168 | 168 | 0 | 0 |

**A stair in an Escher hall leads somewhere: a body walks up it onto a balcony, along two walls of the hall and over a doorway, and down the stair at its other end.**

| Test | stops | stops reached | blocks away from the next | blocks up to it |
| --- | --- | --- | --- | --- |
| `escher/balcony` | 8 | 8 | 0.6126 | 0.1474 |

**A canopy's first deck hangs round the tree's trunk: the body stands on it high over the land, and under it the trunk goes on down.**

| Test | cells of trunk under it | blocks over the land's plane |
| --- | --- | --- |
| `canopy/root-island` | 12 | 78.06 |

**A canopy hangs high in a great tree and goes up it: its lowest island is over two edges above the land, and islands hang tier over tier along the trunk.**

| Test | tiers | islands at the ends of limbs | with ground at their top | edges the lowest is over the land | edges from the lowest to the highest |
| --- | --- | --- | --- | --- | --- |
| `canopy/islands` | 5 | 10 | 10 | 3 | 4.292 |

**Canopies hang in some of the great trees of Worlds, and none by the start: arriving at the nearest, the body stands on an island high over the land, and the place is a great tree's canopy.**

| Test | blocks over the land's plane | stands on | place |
| --- | --- | --- | --- |
| `canopy/worlds` | 75.9 | `engine:air` | `Great tree, Canopy` |

**Worlds holds the Escher world as a ground dropped a little under the backrooms: arriving there, the body stands under the Escher ground's plane, pulled along its up.**

| Test | blocks over the Escher plane | pull along the Escher ground's up |
| --- | --- | --- |
| `escher/worlds` | -2.748 | 1 |

**The Escher world lies only under the backrooms: every Escher ground there is dropped from the foot of a backrooms ground.**

| Test | Escher grounds | dropped from a backrooms foot |
| --- | --- | --- |
| `escher/under-backrooms` | 127 | 127 |

**The pit at the backrooms' foot opens through the floor of their deepest level and on down through the rock, and a body that steps into it there falls into the Escher world's first room, where it stands under the Escher ground's plane.**

| Test | stands on | cell of the deepest floor beside the pit | filled cells in the pit from there to the first room's ceiling | blocks over the backrooms plane | blocks over the Escher plane | pull along the Escher ground's up |
| --- | --- | --- | --- | --- | --- | --- |
| `escher/drop` | `base:limestone` | -27 | 0 | -76.35 | -2.919 | 1 |

**Staircases are sown among the Escher world's rooms: around a place under the backrooms, some room vertices hold one, each declaring its own downs.**

| Test | staircases | still zones | edges generated around |
| --- | --- | --- | --- |
| `escher/staircases` | 10 | 54277 | 3 |

**Each kind of staircase sown in the Escher world opens onto the Escher passages at its vertex: a body walks from the room's floor (up the entry steps where the staircase's floor is higher) through the door onto the staircase's own floor.**

| Test | staircase | stops passed | stops on the way | blocks climbed | blocks of entry steps |
| --- | --- | --- | --- | --- | --- |
| `escher/staircase-door` | `an always-up loop` | 4 | 4 | 3.94 | 3 |
| `escher/staircase-door` | `a Mobius walkway` | 4 | 4 | 4.471 | 3 |
| `escher/staircase-door` | `a hall of three downs` | 1 | 1 | 0.04796 | 0 |

**A hall of three downs sown in the Escher world can be walked there: entered from the Escher passage, a body walks from the foot to the head of each of its three stair sets in turn and the last sets it down at the foot of the first.**

| Test | entry stops passed | hall stops passed | hall stops | blocks from the first foot at the end |
| --- | --- | --- | --- | --- |
| `escher/three-downs` | 1 | 7 | 7 | 1.193 |

**Buildings stand on a canopy's larger islands: in each a body stands on its floor under a roof, and it has a door.**

| Test | buildings | stood in | roofed | with a door |
| --- | --- | --- | --- | --- |
| `canopy/buildings` | 5 | 5 | 5 | 5 |

**A rope bridge leads from a deck round a canopy tree's trunk to an island: a body walks over it from one to the other.**

| Test | blocks from the far island's middle at first | at the end | steps | stands on at the end |
| --- | --- | --- | --- | --- |
| `canopy/ways` | 16.49 | 8.297 | 96 | `base:wood-planks` |

**Stepping stones lead from a deck round a canopy tree's trunk to an island: a body jumps from one to the next until it is across.**

| Test | blocks from the far island's middle at first | at the end | steps | stands on at the end |
| --- | --- | --- | --- | --- |
| `canopy/ways` | 17.73 | 8.209 | 155 | `base:lush-grass` |

**A timber bridge leads from a deck round a canopy tree's trunk to an island: a body walks over it from one to the other.**

| Test | blocks from the far island's middle at first | at the end | steps | stands on at the end |
| --- | --- | --- | --- | --- |
| `canopy/ways` | 16.52 | 4.377 | 147 | `base:wood-planks` |

**A vine hangs beside a canopy tree's trunk down to the ground: a body that holds it climbs up to the first deck and steps off onto it.**

| Test | blocks short of the deck | stands on |
| --- | --- | --- |
| `canopy/trunk-climb` | 2.623 | `base:wood-planks` |

**The vine goes on from a canopy's first deck to the one over it: a body climbs from the one to the other.**

| Test | blocks short of the second deck | stands on | faces | blocks from the vine's middle | holding |
| --- | --- | --- | --- | --- | --- |
| `canopy/trunk-climb` | 0.6953 | `base:lush-grass` | `nothing` | 3.815 | 0 |

**Some decks of a climbed tree have a balcony: a plank bridge leaves the deck, and a body walking out along it from its first planks comes off onto the grass of a small floating island.**

| Test | bridges walked | the last one's rise along it against the local up, 17 to 20 out | cells from its island to the ground below it | highest over the start | lowest under the start | first block below at the end | blocks walked | blocks from the trunk's axis at the end |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `arbor/balcony` | 2 | -0.1349 | 468.8 | 6.456 | 0 | `base:grass` | 19.61 | 30.7 |

**Vines hang from the outer rim of a climbed tree's deck.**

| Test | decks | directions round the first deck's rim with a vine under it | directions looked |
| --- | --- | --- | --- |
| `arbor/vines` | 6 | 4 | 96 |

**Some balcony islands of the climbed trees hang a vine to the ground: a body on it climbs it and stays on it when it lets go of every key.**

| Test | blocks climbed in half a second | still holding |
| --- | --- | --- |
| `arbor/ladder` | 2.128 | 1 |

**Some decks of a climbed tree carry a hut across the trunk from the stair: a body walks in at its door and stands under its roof.**

| Test | climbed trees looked at | standing outside the door | stands on outside the door | stops reached | over the body |
| --- | --- | --- | --- | --- | --- |
| `arbor/hut` | 1 | 1 | `base:wood-planks` | 2 | `base:ferric-sandstone` |

**Over the ground vertices a tree may stand on, about half the trees end and the rest go on; a segment below a tree's end splits rarely, about one in eight, and about three splits in ten put out two trunks besides the main one, the rest one.**

| Test | trees | ending | segments below an end | splits | splits into three | trees with a split in their first 12 segments |
| --- | --- | --- | --- | --- | --- | --- |
| `trees/census` | 600 | 324 | 4734 | 573 | 154 | 370 |

**A trunk's lift car carries a body up the outside of the trunk while use is held.**

| Test | blocks risen in two seconds |
| --- | --- |
| `moons/lift` | 15.8 |

**No tree grows through a house on Worlds' ground: over the quarters of the faces near the start that a watchtower, a ring of towers or a palace stands on, no cell the building covers, from the ground to sixteen cells up, holds leaves.**

| Test | quarters built on | with leaves | the last in a watchtower | its leaves | at x | y | z |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `areas/homesteads` | 397 | 0 | 0 | `none` | 0 | 0 | 0 |

**A palace on Worlds' ground has a stair from its door down to its lower hall that is walked both ways: ten steps, each two blocks deep, down and up again to the door.**

| Test | steps down | sunk by | steps up |
| --- | --- | --- | --- |
| `structure/palace-stair` | 10 | 0.478 | 10 |

**A watchtower is climbed on foot: from its floor a body walks out of the door onto the land, and up the stair along the wall onto the gallery round the beacon.**

| Test | on the gallery | sides of it walked to outside | cells walked |
| --- | --- | --- | --- |
| `structure/towers` | 1 | 4 | 11317 |

**A ring of towers is walked: from its court a body goes out through the gates in the wall, and up inside a tower onto the walk along the wall to both towers beside it.**

| Test | walks along the wall | gates | cells walked |
| --- | --- | --- | --- |
| `structure/towers` | 2 | 2 | 21568 |

**A temple on the bottom rock is walked as a Greek temple is, without a jump: from the bottom rock in front of it a body walks onto its court, up its three steps, between the two middle columns of its front, round the cella inside the colonnade, through the porch and the door to the chest before the altar, on two temples.**

| Test | columns across | stops reached of eleven on the first | blocks climbed onto its floor | stops reached on the second | blocks climbed onto its floor | tightest gap between front columns at knee height in blocks | body width in blocks | lowest doorway in blocks | body height in blocks |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `structure/temple` | 4 | 11 | 3.868 | 11 | 3.868 | 2.05 | 0.5654 | 4 | 2.035 |

**A temple's altar can be taken and set down elsewhere: a copper pickaxe does not break it, an iron pickaxe does and gives the altar, and the altar is set down on the temple's floor outside its colonnade.**

| Test | taken with a copper pickaxe | taken with an iron pickaxe | set down | altar where it was set |
| --- | --- | --- | --- | --- |
| `structure/temple-altar` | 0 | 1 | 1 | 1 |

**The temples on the bottom rock near spawn stand whole and square to the block grid: every column is one block thick from its base to its top with open air on its four sides, carries the entablature and the cornice, and its capital reaches out over each side that faces no neighboring column and leaves open air toward each neighbor; every step's edge is a tread with open air over it, every corner of the lowest step stands on stone, and flames hang between the columns of the front.**

| Test | temples | ground corners searched | columns sampled | under the entablature and cornice | one block thick and free on four sides | with a capital over each open side and air toward each neighbor | tread edges sampled | open above | corners of the lowest step | on stone | flames between front columns sampled | lit |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `structure/temple-census` | 12 | 46 | 72 | 72 | 72 | 72 | 144 | 144 | 48 | 48 | 72 | 72 |

**Each temple on the bottom rock keeps a votive: the chest before its altar holds one the first time it is opened.**

| Test | temples | chests where their plan puts them | votives in them |
| --- | --- | --- | --- |
| `structure/temple-votive` | 3 | 3 | 3 |

**Mining a temple's chest without opening it first gives the chest and the votive that lay in it.**

| Test | aimed at the chest | chests given | votives given |
| --- | --- | --- | --- |
| `votive/mined` | 1 | 1 | 1 |

### Built worlds: acts on

[Signals](#signals): **Now and then a mast stands on a Monu's highest plateau, too narrow to stand in, and its circuit works: its lever sets it counting seconds on its displays, and turning it off clears the count.**

| Test | counted in five and a half seconds | its display changed | count once turned off |
| --- | --- | --- | --- |
| `moon/mast-counts` | 5 | 1 | 0 |

[Compounds](#compounds): **The peroxide of a Monu, in its sea and in the pools of its hollows, comes away by hand: a body that has no tools breaks a block of it and holds it.**

| Test | seconds to break it | blocks of it held | found in a hollow | found this far over the moon's plane | ended this far over it |
| --- | --- | --- | --- | --- | --- |
| `moon/sea` | 0.7 | 1 | 0 | -0.03533 | 0.004571 |

[Compounds](#compounds): **At a lab, one block of Monu's sea makes three oxidizer, and one of those, in the lab's oxidize reaction, makes a dose of a compound into a dose of a different one.**

| Test | oxidizer from one block | oxidizer after one reaction | compound changed |
| --- | --- | --- | --- |
| `moon/oxidant` | 3 | 2 | 1 |

[Crafting](#crafting): **With an iron bar, one block of Monu's sea makes a cleaver at a lab.**

| Test | cleavers made |
| --- | --- |
| `moon/oxidant` | 1 |

[Crafting](#crafting): **Three meteoric iron beat into a steel at an anvil, with no charcoal.**

| Test | steel made |
| --- | --- |
| `moon/metal` | 1 |

[Plants](#plants): **On an Ochre the height sets how much crossing seeds mutates: little down in its dense air, more up its terraces, most on its heights.**

| Test | mutation near the ground | one and a half edges up | three edges up |
| --- | --- | --- | --- |
| `plant/ochre-heights` | 0.1079 | 0.2122 | 0.3731 |

[Compounds](#compounds): **The toxic moon's air stands in for a lab's reagent: there a compound is oxidized with no oxidizer in hand.**

| Test | catalysis of the air | oxidation started without oxidizer |
| --- | --- | --- |
| `moon/toxic` | 1 | 1 |

[Plants](#plants): **Under the toxic moon's sky wild genes do not hold: a plant that takes its genes from the place differs from one a cell away in at least three of its genes.**

| Test | radiation | genes differing between neighbors |
| --- | --- | --- |
| `moon/toxic` | 1 | 4 |

[Plants](#plants): **Blooms of its own grow on the toxic moon's vents, and what one makes is not what the bloom a cell away would make.**

| Test | hops searched | bloom found | its compound differs from a neighbor's |
| --- | --- | --- | --- |
| `moon/blooms` | 4 | 1 | 1 |

[Crafting](#crafting): **A lens is cut from plain glass at an anvil and only inside aurora: with the body in the light and an anvil beside it, three glass and an iron bar become a lens, and with an anvil beside it on the ground under the light the same work waits and makes none.**

| Test | lenses made in the aurora | made on the ground |
| --- | --- | --- |
| `moon/aurora` | 1 | 0 |

[Crafting](#crafting): **On a Monu the height sets how fast a furnace works: five times the usual pace deep under the ground, four times in the valleys, the usual pace on the mid slopes, a quarter on the high slopes, and on the high flats, among the peaks and on the barrens over them it does not light.**

| Test | seconds to smelt on the ground | deep under | in a valley | on a mid slope | on a high slope | made on the high flats | among the peaks | on the barrens |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `air/monu-bands` | 2 | 0.432 | 0.528 | 2.016 | 8.016 | 0 | 0 | 0 |

[Crafting](#crafting): **In a Monu's trunk a furnace works at its usual pace, whatever the air outside.**

| Test | seconds to smelt on the ground | seconds to smelt in the trunk |
| --- | --- | --- |
| `air/trunk` | 2 | 2.016 |

[Signals](#signals): **The circuit in a power room of the Ship is an ordinary one: its lever lights the lamps wired to it and puts them out again.**

| Test | dark at first | lit by the lever | dark again |
| --- | --- | --- | --- |
| `ship/power-lever` | 1 | 1 | 1 |

[Compounds](#compounds): **A press that stands in one of the library's study rooms works where it stands: opened there, it presses a living block into extract.**

| Test | press found this far from the entrance | compounds known after pressing | drops expected |
| --- | --- | --- | --- |
| `structure/librarypress` | 1.604 | 1 | 9 |

[Plants](#plants): **A bench that stands at a table in one of the library's reading halls opens where it stands.**

| Test | bench found this far from the entrance | looking down at |
| --- | --- | --- |
| `structure/librarybench` | 1.597 | `pharmacology:bench` |

[Crafting](#crafting): **A workbench that stands in one of the library's staff rooms opens where it stands, and steel lockers stand within the room's width of it.**

| Test | looking down at | nearest steel to the workbench | a room's width |
| --- | --- | --- | --- |
| `structure/librarystaff` | `game:workbench` | 0.2765 | 0.55 |

[Clones](#clones): **A spool collated at the desk at the end of the library loses nothing: the copy keeps the weight, the placed blocks, the walk and the count of earlier copies of the spool it was read from, for three blank spools.**

| Test | blank spools a collated copy took | frames kept | earlier copies on the worn spool and on its collated copy |
| --- | --- | --- | --- |
| `library/collate` | 3 | 63 | 1 |

[Plants](#plants): **Each cable of the Ship passes through farm bays with plants in them, along the stretch where its weight passes a half.**

| Test | cables with plants | whose bay spans weight one half |
| --- | --- | --- |
| `ship/bays` | 3 | 3 |

[The body](#the-body): **A piece of Ochre's ring ice waters the body as three drinks of water do.**

| Test | seconds watered by one drink of water | by one piece of ring ice | seconds a drink of water is worth |
| --- | --- | --- | --- |
| `moons/ring-ice` | 180 | 540 | 180 |

[Plants](#plants): **A cell walled on every side with Monu's iron lets no radiation in, so nothing bred or grown in it is mutated by the sky; the same cell in the open takes all of it.**

| Test | share of the sky's radiation in the open | walls of iron set | share inside them |
| --- | --- | --- | --- |
| `moons/vault` | 1 | 6 | 0 |

[Ground and gravity](#ground-and-gravity): **Inside a temple's court on the bottom rock down is the down of the block grid it is built on: a body standing in the far corner of its colonnade has its up within five degrees of the grid's up, while beyond the corner of its court the bottom rock's own gravity stands more than fifteen degrees off that grid.**

| Test | degrees off the grid in the colonnade | degrees off the grid beyond the court |
| --- | --- | --- |
| `structure/temple` | 1.256 | 83.55 |

## Climate and terrain

**The land bends no more where it crosses a node face than inside a chunk: along straight lines out from the start, the change of slope over one step of 0.01 is on average no larger across node faces than within chunks.**

| Test | steps across node faces | their mean change of slope | steps within chunks | their mean change of slope | excess in standard errors |
| --- | --- | --- | --- | --- | --- |
| `terrain/cover-faces` | 78 | 0.01346 | 3412 | 0.01113 | 1.855 |

**The land bends no more where it crosses the wall between two chunks of one node than inside a chunk: along the same lines, the change of slope over one step is on average no larger across chunk walls than within chunks.**

| Test | steps across chunk walls | their mean change of slope | steps within chunks | their mean change of slope | excess in standard errors |
| --- | --- | --- | --- | --- | --- |
| `terrain/cover-faces` | 86 | 0.01378 | 3412 | 0.01113 | 2.415 |

**Ground cover changes along the land, not along the nodes: over the exposed ground around the start and in the deepest valley near it, two cells side by side across a node face differ in material no more often than two side by side within a chunk.**

| Test | pairs across node faces | share of them differing | pairs within chunks | share of them differing | excess in standard errors |
| --- | --- | --- | --- | --- | --- |
| `terrain/cover-faces` | 1814 | 0.03638 | 1627 | 0.03442 | 0.3111 |

**Ground cover changes along the land, not along the chunks: two exposed ground cells side by side across the wall between two chunks of one node differ in material no more often than two side by side within a chunk.**

| Test | pairs across chunk walls | share of them differing | pairs within chunks | share of them differing | excess in standard errors |
| --- | --- | --- | --- | --- | --- |
| `terrain/cover-faces` | 1660 | 0.03494 | 1448 | 0.04282 | -1.137 |

**The default world's ground has plains, mountains and valleys: away from where it starts much of it lies nearly level, and some stands high above that or drops deep below it.**

| Test | places sampled | nearly level | high | deep | highest relief | lowest relief |
| --- | --- | --- | --- | --- | --- | --- |
| `terrain/shape` | 2000 | 1073 | 120 | 94 | 3.115 | -2.857 |

**It is colder on the heights: among sampled places, those standing high are colder on average than the plains.**

| Test | high places | their mean warmth | plains | their mean warmth |
| --- | --- | --- | --- | --- |
| `terrain/climate` | 120 | -0.4638 | 1073 | -0.02463 |

**Climate changes gradually: the heat and wetness of two cells side by side differ far less than those of two places chosen apart.**

| Test | places sampled | mean difference side by side | mean difference apart |
| --- | --- | --- | --- |
| `terrain/climate` | 2000 | 0.341 | 0.9043 |

### Climate and terrain: acts on

[Plants](#plants): **A ripe plant yields one of itself and up to two more, in proportion to how well the climate suits it.**

| Test | how well the climate suits it (0 to 1) | yielded | predicted |
| --- | --- | --- | --- |
| `gene/ripening` | 0.8617 | 3 | 3 |

## Air

**How high a sky reaches follows from its air's pressure over its ground's gravity: an Ochre is buried in its own, a Monu's is a wisp, and the starting ground's lies between them.**

| Test | over an Ochre | over the starting ground | over a Monu |
| --- | --- | --- | --- |
| `air/sky-heights` | 25.96 | 2.5 | 0.3625 |

**Going up through the starting ground's sky its blue ends first, then its green and its red last, so a sunset lies between the blue and the stars.**

| Test | the red falls by e in | the green | the blue |
| --- | --- | --- | --- |
| `air/sky-heights` | 4.33 | 2.007 | 1.443 |

**On the starting ground the air is plain: one atmosphere, about a fifth of it oxygen, no helium and no vapor, and a furnace works at its usual pace.**

| Test | pressure | oxygen | seconds to smelt | the recipe's seconds |
| --- | --- | --- | --- | --- |
| `air/plain` | 1 | 0.21 | 2.016 | 2 |

**Each moon has air of its own: at its ground an Ochre's is denser than the starting ground's and a Monu's thinner, and only the toxic moon's carries vapor.**

| Test | pressure on an Ochre | on a Monu | on the toxic moon | vapor on the toxic moon |
| --- | --- | --- | --- | --- |
| `air/moons` | 2.7 | 0.29 | 1.4 | 0.003 |

**Sealed means kept: under a built ground, below where its sealed caves begin, a collector gathers the air at the sealed gain, and on the street above it at none.**

| Test | gain on the street | gain this far down | gain there | the sealed gain |
| --- | --- | --- | --- | --- |
| `structure/sealedair` | 1 | 2.6 | 3 | 3 |

**Inside a trunk that stands on Ochre the air thins with height from the moon's pressure at the foot to plain air's.**

| Test | pressure on Ochre | in the trunk at its foot | four and a half edges up | at its top |
| --- | --- | --- | --- | --- |
| `moons/staged-ascent` | 2.7 | 2.7 | 1.638 | 1 |

**Monu's sea rises and falls: at high tide the valley floor is under it and nothing burns there, at low tide a furnace there burns faster than anywhere, and the slopes stay dry.**

| Test | seconds from one low tide to the next | edges the sea stands over the plane at high tide | burn on the valley floor at low tide | at high tide |
| --- | --- | --- | --- | --- |
| `moons/tide` | 1 | 0.3 | 4 | 0 |

### Air: acts on

[Plants](#plants): **On an Ochre wild plants live and die faster than in plain air by the ratio of the two airs' paces: a wild life watched there from coming up to dying is a plain-air life divided by the Ochre's pace.**

| Test | wild plants laid around the body | lives watched whole | pace on the Ochre | pace of plain air | mean life watched (seconds) | a plain-air life (seconds) | plain life over the Ochre's | shortest life times pace, against two growing times | longest |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `plant/wild-ochre` | 60 | 94 | 2.7 | 1 | 177.8 | 480 | 2.7 | 0.9956 | 1.001 |

[The body](#the-body): **A collector gathers a gas at its level in the local air times the collection rate, and breathing it in puts that much into the body.**

| Test | seconds collecting | first gas breathed in | predicted |
| --- | --- | --- | --- |
| `plant/collector` | 30 | 0.1865 | 0.1865 |

[The body](#the-body): **A breath of a dose in dense air puts in the body as many times the dose as the air's pressure is of plain air's.**

| Test | pressure of the densest air there is | doses a breath of one dose delivers there |
| --- | --- | --- |
| `systems/place-dose` | 2.7 | 2.7 |

[Compounds](#compounds): **Air that reacts oxidizes a compound as it is breathed in: what reaches the lungs is what a lab's oxidizer would make of it, and plain air leaves it as it was.**

| Test | catalysis of the most reactive air there is |
| --- | --- |
| `systems/place-dose` | 1 |

[The body](#the-body): **A body settled to Ochre's pressure that comes straight into plain air is harmed; one that has settled to under the safe ratio first is not.**

| Test | safe ratio of the body's pressure to the air's | harm after two seconds straight from Ochre | after settling on the way |
| --- | --- | --- | --- |
| `moons/staged-ascent` | 1.6 | 0.1066 | 0 |

[Movement](#movement): **A glide reaches as much further as the air is denser: further over Ochre than at home, and less far over Monu.**

| Test | reach at home | in Ochre's air | in Monu's valley air |
| --- | --- | --- | --- |
| `moons/glide` | 6 | 8 | 1.74 |

[Plants](#plants): **On Ochre a cross mutates more the higher its bench stands: least on the low ground, more on the terraces, most on the heights.**

| Test | mutation odds on the low ground | on the terraces | on the heights |
| --- | --- | --- | --- |
| `moons/terraces` | 0.05 | 0.17 | 0.37 |

[Plants](#plants): **Under the toxic moon's sky the vent blooms of one ground make more kinds of compound than the same blooms would without it.**

| Test | blooms read | kinds of compound without the radiation | kinds under it |
| --- | --- | --- | --- |
| `moons/blooms` | 27 | 4 | 27 |

[Compounds](#compounds): **The last step of the three-moon compound takes no reagent: in the toxic moon's air the lab works it with none in hand.**

| Test | reaction worked last | its reagent held | catalysis of the air |
| --- | --- | --- | --- |
| `moons/three-moon-journey` | `pharmacology:oxidize` | 0 | 1 |

## Mining and placing

**Breaking a block puts one of it in the inventory.**

| Test | held before | held after |
| --- | --- | --- |
| `flat/items` | 0 | 1 |

**Placing a block takes one of it out of the inventory.**

| Test | held before | held after |
| --- | --- | --- |
| `flat/items` | 81 | 80 |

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

**Looking exactly along the seam between blocks aims at the ground there, as near as looking a degree to the side of it.**

| Test | looks along a seam | aimed at the ground there |
| --- | --- | --- |
| `flat/seams` | 240 | 240 |

**A block cannot be placed where the body stands.** Checked by `flat/place`.

**When the last block in the hand is placed, more of the same comes up from the pack.**

| Test | in the hand after |
| --- | --- |
| `ui/screen-holds` | 3 |

**In creative the middle mouse button puts the block that is looked at in the hand, once however often it is pressed, and a block in a state gives the block it rests as.**

| Test | stacks after picking twice | a lever that is on gave a lever |
| --- | --- | --- |
| `creative/pick` | 1 | 1 |

**In survival the middle mouse button gives no block.**

| Test | blocks held |
| --- | --- |
| `creative/pick` | 0 |

**Using a lever turns it on, and using it again turns it off.**

| Test | turned on | off again |
| --- | --- | --- |
| `use/turns` | 1 | 1 |

**With a tag reader, using a block with an empty hand tells who set it down and when, and says of the ground that it was there as the place was made; without one it tells nothing.**

| Test | read without the reader | set down at | the tag says |
| --- | --- | --- | --- |
| `tags/reader` | 0 | 0.496 | 0.496 |

**A ship's hull cannot be broken with any tool.**

| Test | mining tier held | seconds spent mining it |
| --- | --- | --- |
| `trunk/hull` | 6 | 12 |

### Mining and placing: acted on by

- [Clones](#clones): A clone repeats a use: a recording in which a lever was used once turns it once each time the clone goes through it.
- [Clones](#clones): A block a clone set down is tagged as that clone's.
- [Saves](#saves): Who set each block down is in the save.
- [Ground and gravity](#ground-and-gravity): In a spun place heavier than a ground, mining is slow until the body is used to the weight.

## Crafting

**A lens block queued at an anvil outside an aurora says to stand inside an aurora.**

| Test | said |
| --- | --- |
| `lens/aurora` | `Stand inside an aurora to make 1 falling lens` |

**A glider can be made as often as its materials allow, with no moon walked on: at an anvil planks and iron bars make a kick-frame, and carpet makes that into a glider.**

| Test | gliders asked for and queued | gliders held |
| --- | --- | --- |
| `flat/gliders` | 2 | 2 |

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

**Once the player has placed and used the station, the work that waited for it is done, and a pickaxe made there is an item in the inventory.**

| Test | crafts still waiting |
| --- | --- |
| `flat/crafting` | 0 |

**Dropping puts what is held into the world: one at a time, or the whole stack, and what was dropped flies off and comes to rest out of reach.**

| Test | held after dropping | stacks in the world | resting |
| --- | --- | --- | --- |
| `flat/drop` | 0 | 2 | 1 |

**A dropped stack is picked up again by walking onto it.**

| Test | planks back | stacks left in the world |
| --- | --- | --- |
| `flat/drop` | 3 | 0 |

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

**What a queued craft makes too much of is used by the crafts queued after it: three spools, each of a plank and a lens, make planks and lenses once and not three times.**

| Test | steps queued | spools made | wood left | glass left |
| --- | --- | --- | --- | --- |
| `flat/spare` | 5 | 9 | 2 | 2 |

**Cancelling a craft whose spare parts later ones were waiting for queues those parts again, and the later crafts are made.**

| Test | steps after cancelling | spools made | wood left |
| --- | --- | --- | --- |
| `flat/spare` | 4 | 6 | 2 |

**A thing that can be worn is still an ingredient: a kick-frame in the pack is made into a glider.**

| Test | steps left |
| --- | --- |
| `flat/spare` | 0 |

**A queued craft is cancelled one at a click, three at a right click and every one like it at a crouch click, and what the cancelled crafts took comes back.**

| Test | queued | left after a click | after a right click | after a crouch click | wood before | wood after |
| --- | --- | --- | --- | --- | --- | --- |
| `flat/cancel` | 9 | 8 | 5 | 0 | 81 | 81 |

**Ore comes from the stone around the player: a sieve turns nine of an ore's host rock into one of that ore, and nine of the deepest rocks into two iron.**

| Test | marble sieved | copper ore | gabbro sieved | iron ore |
| --- | --- | --- | --- | --- |
| `flat/sieve` | 9 | 1 | 9 | 2 |

**A chest takes what is sent into it and keeps it, in as many stacks as an inventory holds.**

| Test | sent | in the chest |
| --- | --- | --- |
| `flat/chest` | 81 | 81 |

**What a chest holds is saved with the world and read back whole.**

| Test | before saving | read back |
| --- | --- | --- |
| `flat/chest` | 81 | 81 |

**Breaking a chest gives the breaker the chest and everything that was in it, and the chest is gone from the world.**

| Test | given back | chests | chests left in the world |
| --- | --- | --- | --- |
| `flat/chest` | 81 | 1 | 0 |

**Holding mine on bare rock with a chisel in hand chips a piece of that rock off now and then and leaves the rock in place: about one try in nine, a try a second, so a stone takes several times as long as a wooden pickaxe.**

| Test | seconds held | pieces | seconds a piece | seconds a stone by wooden pickaxe |
| --- | --- | --- | --- | --- |
| `flat/chipping` | 270 | 29 | 9.31 | 2.143 |

**A better pickaxe worn while chiseling makes the chisel faster, by half as much as it makes mining faster.**

| Test | times as fast to mine with an iron pickaxe | times as fast to chisel |
| --- | --- | --- |
| `flat/chipping` | 2.6 | 1.8 |

**A clone that carries a chisel chips rock as its recording holds mine on it, and one without a chisel does not.**

| Test | pieces without a chisel | pieces with one | seconds |
| --- | --- | --- | --- |
| `flat/chipping` | 0 | 12 | 120 |

**A pickaxe mines from the tool slot or from the hand, goes into an empty tool slot by itself, and does nothing in the pack.**

| Test | bare | equipped | in the pack | in the hand |
| --- | --- | --- | --- | --- |
| `flat/equipment` | 0 | 2 | 0 | 2 |

**A better pickaxe takes the place of a worse one in the tool slot by itself, and the worse one goes to the pack and not the hotbar.**

| Test | in the hotbar |
| --- | --- |
| `flat/equipment` | 0 |

**An equipment slot takes only what is worn there.** Checked by `flat/equipment`.

**What is equipped is never spent as an ingredient.** Checked by `flat/equipment`.

**A recorded spool is never used up as an ingredient: with only a recorded spool, the recipe that takes a spool cannot be made.**

| Test | recorded spools held | recipe |
| --- | --- | --- |
| `clone/spool` | 1 | `game:unwind-spool` |

**Carpet takes any dye: used on a block of it the dye is spent and the block keeps its color in a save and in the hand, and a dye dropped on it in the inventory dyes it again.**

| Test | dyed where it lay | the same after loading | dyed in the hand | dyed again in the inventory |
| --- | --- | --- | --- | --- |
| `systems/dye` | 1 | 1 | 1 | 1 |

**Planks take after the wood they are cut from.**

| Test | made from cherry wood |
| --- | --- |
| `systems/makes` | `cherry wood planks` |

**A sign holds any words written on it, keeps them in a save and gives them up when it is broken, which gives the sign back.**

| Test | written as typed | the same after loading | signs in hand |
| --- | --- | --- | --- |
| `systems/signs` | 1 | 1 | 1 |

**Shears cut pieces off carpet and leave the carpet in place, as a chisel does with rock.**

| Test | pieces | seconds held |
| --- | --- | --- |
| `systems/shears` | 8 | 90 |

**A votive is cast at a lab from three temple iron and three steel: queued with them carried and no lab beside the body nothing is made, beside a lab one is; no recipe makes temple iron, which lies only in the temples on the bottom rock, and steel is mined only with an iron pickaxe or a better one.**

| Test | made with no lab | lab set down | lab used | made beside a lab | recipes that make temple iron | tier steel needs | tier of an iron pickaxe |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `votive/cast` | 0 | 1 | 1 | 1 | 0 | 4 | 4 |

**A lab with a clockwork set to cast votives makes one by itself: three temple iron and three steel put in a chest go by inlet, pipe and outlet into the lab's store, and with the body away from the lab but its place loaded, a votive comes out through another inlet, pipe and outlet into a second chest, the ingredients spent.**

| Test | clockwork set to cast votives | body's distance from the lab | reach at which the body works a station | lab loaded | votives in the far chest | temple iron and steel left |
| --- | --- | --- | --- | --- | --- | --- |
| `clockwork/votive` | 1 | 1.604 | 0.6 | 1 | 1 | 0 |

**A clockwork comes late by what it needs: it is made from a logic block, either with steel at a lab or at a cutting wheel, which is itself made with steel, and steel is mined only with an iron pickaxe or a better one.**

| Test | recipes that make a clockwork | of them with steel at a lab | of them at a cutting wheel | recipes that make a cutting wheel | of them with steel | tier steel needs | tier of an iron pickaxe |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `clockwork/votive` | 2 | 1 | 1 | 2 | 2 | 4 | 4 |

**A clockwork that runs out stops and says so: after casting one votive from three temple iron and three steel, the lab's clockwork waits, its screen says it waits for temple iron, and a note says the same.**

| Test | votives made | its screen says | a note said so |
| --- | --- | --- | --- |
| `clockwork/waits` | 1 | `Needs 3 temple iron.` | 1 |

**A clockwork can be stopped: stopped and fed again, the lab's store fills but nothing is cast, and started again it casts the second votive.**

| Test | votives while stopped | ingredients in the store while stopped | votives once started again |
| --- | --- | --- | --- |
| `clockwork/waits` | 1 | 6 | 2 |

**A clockwork is set going by a signal: with a lever touching the lab, fed and left with the lever off it waits for its signal and casts nothing; turned on, the lever's signal sets it going and a votive comes out.**

| Test | votives with the lever off | waits for its signal | lever turned on | votives with the lever on |
| --- | --- | --- | --- | --- |
| `clockwork/signal` | 0 | 1 | 1 | 1 |

**A clockwork makes only what the body could make in its place: an anvil's clockwork set to cut a rising lens waits for aurora touching the anvil and cuts nothing, as the body beside the anvil, not in aurora, cuts nothing from the same recipe queued; with aurora laid against the anvil the clockwork cuts the lens and the body, still outside it, does not.**

| Test | body near the anvil | lenses the clockwork cut without aurora | lenses the body cut | clockwork waits for its place | lenses the clockwork cut with aurora touching | lenses the body cut then |
| --- | --- | --- | --- | --- | --- | --- |
| `clockwork/place` | 1 | 0 | 0 | 1 | 1 | 0 |

### Crafting: acts on

[Saves](#saves): **A clockwork's work is kept in the save: saved and loaded back halfway through casting a votive, the lab keeps its clockwork, what it is set to and how long is left, and casts the votive with nothing lost.**

| Test | seconds left when saved | seconds left when loaded | still set to cast votives | votives made after loading | temple iron and steel left |
| --- | --- | --- | --- | --- | --- |
| `clockwork/saved` | 3.4 | 3.4 | 1 | 1 | 0 |

### Crafting: acted on by

- [Built worlds](#built-worlds): With an iron bar, one block of Monu's sea makes a cleaver at a lab.
- [Built worlds](#built-worlds): Three meteoric iron beat into a steel at an anvil, with no charcoal.
- [Built worlds](#built-worlds): A lens is cut from plain glass at an anvil and only inside aurora: with the body in the light and an anvil beside it, three glass and an iron bar become a lens, and with an anvil beside it on the ground under the light the same work waits and makes none.
- [Built worlds](#built-worlds): On a Monu the height sets how fast a furnace works: five times the usual pace deep under the ground, four times in the valleys, the usual pace on the mid slopes, a quarter on the high slopes, and on the high flats, among the peaks and on the barrens over them it does not light.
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

**A player who starts is shown one thing to do, and doing it shows the next.**

| Test | quests |
| --- | --- |
| `ui/guide` | 38 |

**Having copper meets the quest that asks for it, however it was come by.** Checked by `ui/guide`.

**A finished topic of quests is one line of the journal, which a click unfolds into the quests done in it; the current quest stays open with what to do.**

| Test | topics finished | folded lines |
| --- | --- | --- |
| `ui/journal` | 2 | 2 |

**A place of the world is reached by standing on it in survival: the ground the body starts on counts at once, a city flown to in creative does not count, and standing on that city in survival does.**

| Test | reached at the start | reached by flying there | reached standing on it | places this world has |
| --- | --- | --- | --- | --- |
| `worlds/places` | 1 | 0 | 1 | 15 |

**Quests follow the systems of the wiki: setting a lever down meets the signals quest that asks for one.**

| Test | quest |
| --- | --- |
| `ui/quests` | `Signals` |

**A pamphlet in the library holds a rumor: reading it puts one new entry in the journal, reading it again adds none, and it opens no screen.**

| Test | hops searched | noticed before | after one reading | after two |
| --- | --- | --- | --- | --- |
| `structure/libraryrumor` | 12 | 0 | 1 | 1 |

**A pamphlet lies in Babel and holds a rumor: reading it puts one new entry in the journal, reading it again adds none, and it opens no screen.**

| Test | hops searched | noticed before | after one reading | after two |
| --- | --- | --- | --- | --- |
| `structure/babelrumor` | 12 | 0 | 1 | 1 |

**A block of a built place as it was made carries a tag: who set it down and how many years ago, within the years its builders worked.**

| Test | years ago | oldest its material was laid |
| --- | --- | --- |
| `systems/tags` | 174.9 | 240 |

**The reader dates a built place block by block: two blocks of one wall were set down in different years.**

| Test | blocks dated | years between two of them |
| --- | --- | --- |
| `systems/tags` | 3 | 1.08 |

**Some ground was set down by someone: the fill the bunkers and ruins stand on is tagged, and older than what the builders built.**

| Test | years ago the fill was laid |
| --- | --- |
| `systems/tags` | 410 |

### Learning: acted on by

- [Saves](#saves): Which of the first things to do are done is in the save.
- [Saves](#saves): The order in which things were noticed is in the save: read back, it is the order they were noticed in, newest last.
- [Saves](#saves): The places reached are in the save.
- [Finding the way](#finding-the-way): Reading the notice at a well's mouth puts into the journal that the stair ends at the copy room, the end of the library.

## Plants

**Rock growth grows on the tops of the boulders in the void and nowhere else: around a grown boulder every growth cell generated stands on the boulder's gabbro or regolith along the world's down, so the wild life takes each as a plant, and none is generated around Worlds' start.**

| Test | chunks read around Worlds' start | growth cells generated there | chunks read around the boulder | growth cells generated there | of them standing on gabbro or regolith, taken as wild plants |
| --- | --- | --- | --- | --- | --- |
| `plant/void-growth` | 38 | 0 | 39 | 49 | 49 |

**Rock growth lives by the wild plants' rules: over two life cycles in the void, growth that generation laid dies away and new growth comes up on the free rock beside it, every one standing on gabbro or regolith.**

| Test | growth generation laid | free cells beside it | seconds watched | laid growth seen dead | growth seen come up beside it | fewest standing at once | most at once | standing on other ground |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `plant/void-growth` | 49 | 19 | 1920 | 49 | 12 | 26 | 35 | 0 |

**Rock growth is a function of place and time like other wild life: a chunk of it dropped and generated again shows the same cells at the same time, whether the body stayed by the boulder or was away and came back.**

| Test | cells life had changed from what generation laid, body beside | cells differing after generating again | blocks away in between | cells life had changed, after coming back | differing after generating again |
| --- | --- | --- | --- | --- | --- |
| `plant/void-growth` | 15 | 0 | 45.23 | 5 | 0 |

**Rock growth is picked like any wild plant: broken, it goes into the inventory with genes of its own, and eaten it puts the compounds its genes make into the body.**

| Test | compounds its genes make | compounds in the body before eating | after |
| --- | --- | --- | --- |
| `plant/void-harvest` | 2 | 0 | 2 |

**Hanging vines grow down from what is overhead in the void, platforms and the crust's rock, and the climbing vines of the void's ways hang from the ties at their tops: from a fruit, the cells above along the world's up are vine and fruit up to a block the vine grows on or a way's tie, and the cells below end in open air.**

| Test | strand cells above the fruit | strand cells below it | overhead |
| --- | --- | --- | --- |
| `plant/void-fruit` | 1 | 0 | `base:andesite` |

**A hanging fruit is picked by the harvest rules: broken, it goes into the inventory with genes of its own, and eaten it puts the compounds its genes make into the body.**

| Test | compounds its genes make | compounds in the body before eating | after |
| --- | --- | --- | --- |
| `plant/void-fruit` | 2 | 0 | 44 |

**Strands hang from the crust's underside in patches: just under the rock, the life layer takes strands of hanging vine rooted on the rock above them along the world's up, some bearing fruit, hanging in some of the chunks the underside crosses and not in others, and no strand cell around hangs from open air.**

| Test | strands rooted at the underside | of them standing on rock | of them laid with fruit | chunks within the life layer's reach that the underside crosses | of them with crust strands | strand cells with open air above them | milliseconds of one life pass there |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `plant/void-crust` | 1 | 1 | 1 | 11 | 1 | 0 | 0.06405 |

**A picked fruit grows back: picked from a strand under the crust it goes into the inventory with genes, the cell stays vine with the strand below it whole, and the fruit is there again one growing time later at the place's pace, not before.**

| Test | strand cells | cells standing just after the pick | growing time at the place's pace (seconds) | seconds until the fruit was back | seconds the cell was neither vine nor fruit |
| --- | --- | --- | --- | --- | --- |
| `plant/void-picked` | 7 | 7 | 240 | 241 | 0 |

**A strand cut part-way grows back down to its old length: the cells below the cut fall at once, half a growing time later the stump has grown part of the way, and one growing time after the cut it is whole again with its fruit where it was.**

| Test | strand cells | cut at this many cells down | cells standing just after | half a growing time later | seconds until whole | growing time at the place's pace (seconds) | cells as they were before the cut |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `plant/void-cut` | 7 | 3 | 3 | 4 | 241 | 240 | 7 |

**A strand cut at the ceiling is gone: with no strand hanging beside it to spread back, nothing of it grows under the rock again through a whole life cycle.**

| Test | strand cells | cells standing just after the cut | seconds watched | seconds any of it stood |
| --- | --- | --- | --- | --- |
| `plant/void-ceiling` | 7 | 0 | 2880 | 0 |

**A vine planted under the crust grows down by the wild strands' rules: half a growing time after planting it hangs part of its length with no fruit, and a growing time after it hangs its whole length, ripe fruit at its tip, on down across the border into the next chunk.**

| Test | cells hanging half a growing time after planting | fruit then | cells a growing time after | of them in the next chunk | fewest cells a strand grows | most |
| --- | --- | --- | --- | --- | --- | --- |
| `plant/void-planted` | 5 | 0 | 12 | 9 | 4 | 14 |

**A block set in a strand's way is kept and stops it: planks laid two cells under where a strand was cut stay there a growing time later, the strand has grown back down to them, and nothing of it hangs past them.**

| Test | strand cells | cut at this many cells down | planks this many cells down | cells grown back above them | strand cells past them |
| --- | --- | --- | --- | --- | --- |
| `plant/void-blocked` | 7 | 1 | 3 | 3 | 0 |

**Hanging plants are a function of place and time: with a fruit picked, a strand cut and a vine planted across a chunk border, the chunks they hang in, dropped and generated again, show the same cells at the same time as the life the body watched, after it was away and came back, and after the game was saved and loaded.**

| Test | chunks watched | cells life had changed from generation, body beside | differing after generating again | cells life had changed, after coming back | differing after generating again | cells differing after saving and loading |
| --- | --- | --- | --- | --- | --- | --- |
| `plant/void-kept` | 3 | 43 | 0 | 35 | 0 | 0 |

**A manyhead's body plan forks to more tips than it is laid with, up to a bound set by its own lengths: its limbs shorten by the plan's share at every fork, and a fork whose two limbs would be under a cell and a half long is not made.**

| Test | plans | tips laid, least | mean | most | tips at the bound, least | mean | most | cells a plan at the bound, mean | highest cell over the root, mean | most | lowest | farthest across, mean | most | plans with limbs crossing | cells crossing the girth | a limb below it | a sibling | another |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `plant/void-manyhead-plans` | 4096 | 2 | 6.578 | 8 | 4 | 12.76 | 16 | 69.03 | 7.845 | 12 | 0 | 3.578 | 5 | 824 | 0 | 0 | 0 | 4120 |

**A manyhead's heads stand round its stalk: its forks turn each pair of limbs a quarter turn from the limb they grow from, so of the plans laid with four buds or more, as every one rooted on a boulder is, nine in ten leave no gap of half a turn between neighbouring buds around the stalk.**

| Test | plans laid with four buds or more | of them with every gap under half a turn | widest gap between neighbouring buds, mean (degrees) | most |
| --- | --- | --- | --- | --- |
| `plant/void-manyhead-plans` | 3826 | 3826 | 93.73 | 153.4 |

**A manyhead's cut bud is harvested and two shorter limbs grow where it was: the bud goes into the inventory with genes, and one growing time after the cut, not half a growing time, the limb has grown back and forked in two, each new limb shorter and ending in a bud.**

| Test | forks from the root to the cut bud | growing time at the place's pace (seconds) | buds at the new limbs' ends half a growing time after | seconds until both stood | cut limb's length (cells) | new limbs' lengths | and | milliseconds of one life pass beside it |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `plant/void-manyhead-cut` | 2 | 240 | 0 | 241 | 2 | 2 | 2 | 0.05474 |

**Cutting a manyhead's buds multiplies them only up to a bound its body sets: every limb shortens at each fork, so once the new limbs would be under a cell and a half long a cut bud grows back as one; after every bud is cut once the buds stand at that bound, and cutting them all again leaves them as many.**

| Test | buds laid | of them on limbs that may fork | buds a growing time after cutting every one | the bound its body plan sets (leaves of its plan) | buds that could still fork at the second cut | buds a growing time after cutting every one again | growing time at the place's pace (seconds) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `plant/void-manyhead-bound` | 5 | 4 | 9 | 9 | 0 | 9 | 240 |

**Cutting a manyhead at its root kills all of it: every cell of its body falls at once and none grows back through a growing time.**

| Test | cells of its body before | just after the root was cut | a growing time later |
| --- | --- | --- | --- |
| `plant/void-manyhead-root` | 34 | 0 | 0 |

**A manyhead's bud planted on the rock its kind grows on takes root and grows a new small one by the same rules: half a growing time after planting its stalk stands part of its length with no bud, and a growing time after it stands whole with one bud at its tip, its shape drawn from the bud's own genes.**

| Test | cells half a growing time after planting | buds then | cells a growing time after | buds then | its stalk's length from its genes (cells) | the bound its genes set (buds) |
| --- | --- | --- | --- | --- | --- | --- |
| `plant/void-manyhead-planted` | 10 | 0 | 13 | 1 | 4 | 16 |

**A manyhead is a function of place, time and its recorded cuts, and edits in its way are kept: with a bud cut and planks set where one new limb would start, its chunks dropped and generated again show the same cells at the same time as the life the body watched, after the body was away and came back and after the game was saved and loaded, and a growing time on the planks still stand, the barred limb has not grown past them and the other has its bud.**

| Test | chunks watched | cells life had changed from generation, body beside | differing after generating again | cells life had changed, after coming back | differing after generating again | cells differing after saving and loading |
| --- | --- | --- | --- | --- | --- | --- |
| `plant/void-manyhead-kept` | 8 | 1 | 0 | 2 | 0 | 0 |

**A planted plant reads as growing at first, and as ripe once its growing time has passed.**

| Test | growing time (seconds) |
| --- | --- |
| `gene/grow` | 240 |

**A planted plant lives two growing times, then dies and sows the ground beside it, so a planting spreads across the ground it stands on.**

| Test | seconds of a life in plain air | planted plants after one life | after three lives |
| --- | --- | --- | --- |
| `gene/spread` | 480 | 1 | 4 |

**A plant sows only the ground it grows on: a flower whose own ground and the ground beside it are granite dies at the end of its life and leaves no seedling.**

| Test | ground blocks turned to granite | planted plants left after its life |
| --- | --- | --- |
| `gene/seedbed` | 5 | 0 |

**Wild plants live and die where they stand: in a patch of them in Worlds' wilds, over six of their life cycles, plants that generation laid die away and new ones come up on the free ground beside them, the count standing, averaged over each cycle, staying near what generation laid, and every one standing on ground its kind grows on.**

| Test | plants generation laid | free cells beside them | seconds watched | laid plants seen dead | plants seen come up beside them | mean standing against laid | least cycle's mean | most cycle's mean | fewest standing at once | most at once | standing on other ground |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `plant/wild-patch` | 35 | 131 | 17280 | 35 | 71 | 1.016 | 0.9603 | 1.048 | 24 | 48 | 0 |

**A wild plant that stands on the ground lives as long as a planted one, two growing times at its place's pace: every life watched from coming up to dying, times the pace, is that long.**

| Test | lives watched whole | a life at plain pace (seconds) | pace there | mean life times pace, against that | shortest | longest |
| --- | --- | --- | --- | --- | --- | --- |
| `plant/wild-patch` | 527 | 480 | 1 | 1 | 1 | 1 |

**Wild life is a function of place and time: a chunk of wild plants dropped and generated again shows the same cells at the same time, whether the body stood beside it all along or was away and came back.**

| Test | cells life had changed from what generation laid, body beside | cells differing after generating again | blocks away in between | seconds away | cells life had changed, after coming back | differing after generating again |
| --- | --- | --- | --- | --- | --- | --- |
| `plant/wild-reload` | 9 | 0 | 45.23 | 500 | 3 | 0 |

**What the player does to a wild cell stays: a wild plant broken, planks laid where a wild plant had died and a plant set on free ground beside one keep as they were through two life cycles, while the wild cells around them come and go.**

| Test | edited cells watched, times seconds | kept as edited | changes of the wild cells around |
| --- | --- | --- | --- |
| `plant/wild-edits` | 17280 | 17280 | 795 |

**On Monu the pace of growth changes smoothly with height: between neighbouring heights a hundredth of an edge apart it moves by a small share of the step one air layer takes from the next.**

| Test | heights with no real pace | largest change between neighbouring heights | largest step between the layers' own air |
| --- | --- | --- | --- |
| `plant/pace-smooth` | 0 | 0.000875 | 0.09 |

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

**A plant makes one compound or a few related ones: among wild flowers most make one, some also leave a precursor behind, and a few leave two.**

| Test | flowers | making one | making two | making three |
| --- | --- | --- | --- | --- |
| `plant/mixtures` | 81 | 50 | 26 | 5 |

### Plants: acts on

[Compounds](#compounds): **Pressing a living block yields drops of what its genes make: the compound at the end of its pathway, and the related compounds its leaky enzymes leave behind, each by its share. The drops are items in the inventory.**

| Test | compounds known | compounds in its mixture | drops in all |
| --- | --- | --- | --- |
| `gene/harvest` | 2 | 2 | 9 |

[The body](#the-body): **Eating a living block puts one dose of what its genes make into the body: the compound at the end of its pathway and any related compounds its leaky enzymes leave, each by its share.**

| Test | compounds in its mixture | amount in the body | one dose |
| --- | --- | --- | --- |
| `plant/eat` | 3 | 1 | 1 |

[Clones](#clones): **A clone places living blocks with their genes: what it set down comes back the same strain.**

| Test | left with the clone | of that strain taken back |
| --- | --- | --- |
| `clone/living` | 0 | 1 |

[Compounds](#compounds): **A tap on the trunk of a tree that grew fills with drops of the tree's extract, one after another, and gives them when it is used.**

| Test | seconds waited | drops | expected |
| --- | --- | --- | --- |
| `systems/tap` | 90 | 9 | 10 |

### Plants: acted on by

- [Built worlds](#built-worlds): On an Ochre the height sets how much crossing seeds mutates: little down in its dense air, more up its terraces, most on its heights.
- [Clones](#clones): A clone's cut of a manyhead's bud counts as the player's: replaying a tape that holds the break key on a bud, the clone harvests it with genes into its own inventory, and a growing time later two limbs with buds stand where it was.
- [Built worlds](#built-worlds): Under the toxic moon's sky wild genes do not hold: a plant that takes its genes from the place differs from one a cell away in at least three of its genes.
- [Built worlds](#built-worlds): Blooms of its own grow on the toxic moon's vents, and what one makes is not what the bloom a cell away would make.
- [Ground and gravity](#ground-and-gravity): A strain bred at 1.8 yields nothing extra at 2.0: ripe, it gives back only itself, still bred for 1.8, where the same genes bred within a tenth of the weight give more.
- [The body](#the-body): A body whose a-d receptor is turned breathes out catalysis, and a plant planted beside it grows several times as fast while the drug is felt, as fast as the catalysis breathed out at it predicts, and back at the plain air's pace once it wears off: it ripens sooner than the plain air would let it.
- [Air](#air): On an Ochre wild plants live and die faster than in plain air by the ratio of the two airs' paces: a wild life watched there from coming up to dying is a plain-air life divided by the Ochre's pace.
- [The body](#the-body): A body breathing out catalysis quickens each wild plant around it as it quickens a planted one at the same distance: while the drug is felt every wild life near the dosed body ends sooner by the growth the catalysis breathed out at that plant added, so the nearest wild plant runs several times its place's pace.
- [Climate and terrain](#climate-and-terrain): A ripe plant yields one of itself and up to two more, in proportion to how well the climate suits it.
- [Ground and gravity](#ground-and-gravity): On an Ochre too a strain yields extra only where it was bred for the weight: bred for the Ochre's own weight it gives more than itself, and bred for two tenths more it gives back only itself.
- [Built worlds](#built-worlds): A bench that stands at a table in one of the library's reading halls opens where it stands.
- [Built worlds](#built-worlds): Each cable of the Ship passes through farm bays with plants in them, along the stretch where its weight passes a half.
- [Ground and gravity](#ground-and-gravity): No cabin as built is within a tenth of Monu's weight, so nothing bred in one sets seed there; a cabin spun up to 1.9 is, and a strain bred in it does.
- [Air](#air): On Ochre a cross mutates more the higher its bench stands: least on the low ground, more on the terraces, most on the heights.
- [Built worlds](#built-worlds): A cell walled on every side with Monu's iron lets no radiation in, so nothing bred or grown in it is mutated by the sky; the same cell in the open takes all of it.
- [Air](#air): Under the toxic moon's sky the vent blooms of one ground make more kinds of compound than the same blooms would without it.

## Breeding

**A cross takes each of its genes from one of its two parents, apart from the occasional mutation.**

| Test | genes taken from a parent | genes in all |
| --- | --- | --- |
| `gene/breed-splice` | 4 | 4 |

**Where nothing mutates, every gene of a cross is one parent's, and over many crosses each parent gives about half of them.**

| Test | crosses | genes | share from the first parent |
| --- | --- | --- | --- |
| `gene/crosses` | 400 | 1600 | 0.4856 |

**A gene of a cross mutates about as often as the place's mutation odds say.**

| Test | odds | share of genes that are neither parent's |
| --- | --- | --- |
| `gene/crosses` | 0.3 | 0.2894 |

### Breeding: acts on

[The body](#the-body): **Splicing uses up the plant and adds one gene to the player's genome.**

| Test | genes before | genes after |
| --- | --- | --- |
| `gene/breed-splice` | 12 | 13 |

## Compounds

**A press turns drops of extract into doses.**

| Test | drops before | doses after | drops after |
| --- | --- | --- | --- |
| `gene/synthesis` | 54 | 2 | 0 |

**A lab reaction whose reagent is missing is not queued, and takes nothing.**

| Test | crafts queued | doses still held |
| --- | --- | --- |
| `gene/synthesis` | 0 | 2 |

**Queuing a lab reaction takes its reagent and its dose at once.**

| Test | reagent left | doses left |
| --- | --- | --- |
| `gene/synthesis` | 0 | 1 |

**A dose clicked onto a syringe or an inhaler fills one of it, and the filled one names the compound in it.**

| Test | filled syringes | doses left of three |
| --- | --- | --- |
| `gene/synthesis` | 1 | 1 |

**Every compound the player comes to hold is kept, however many there are.**

| Test | distinct compounds kept | still held with their extract |
| --- | --- | --- |
| `gene/compounds` | 27 | 27 |

**The shelf a book finder names for a compound does not depend on how it is turned: all 24 turnings of a shape read the same call number.**

| Test | turnings with the same call number | turnings |
| --- | --- | --- |
| `gene/catalog` | 24 | 24 |

**A reagent turns on any compound with a piece of its kind, so one test alone calls a compound that does no harm suspect.**

| Test | harm of the compound at one dose |
| --- | --- |
| `systems/assay` | 0 |

**A second reagent that stays clear on the same compound clears it, and each test spends one reagent.**

| Test | reagents left of four |
| --- | --- |
| `systems/assay` | 2 |

**The compound shaped to the place where harm is done turns every reagent that bears on harm.**

| Test | harm of that compound at one dose |
| --- | --- |
| `systems/assay` | 0.85 |

**A column gives every compound of a plant's mixture whole, the scarce ones as much as the main one, where a press gives each its share.**

| Test | compounds in the plant | fewest drops of one from the column | that compound's share at a press |
| --- | --- | --- | --- |
| `systems/assay` | 2 | 9 | 0.3 |

**Beside Monu's sea every oxidation adds, so a compound climbs its ladder to the top; a lab's oxidizer moves it once and a second pass brings it back, so the rungs past the first are the sea's.**

| Test | rungs of the ladder | rungs that stand higher than the one before | polar pieces the compound starts with | at the top | after one pass at a lab | after two |
| --- | --- | --- | --- | --- | --- | --- |
| `moons/ladder` | 9 | 8 | 7 | 16 | 6 | 7 |

**A compound that carries the marks of two of the three grounds is not yet the three-moon compound; with the third it is, and it is noticed.**

| Test | marks before the last |
| --- | --- |
| `moons/three-moons` | 2 |

**The three-moon compound is made in play: a strain harvested ripe on an Ochre gives extract marked as grown there, oxidized at a lab beside a Monu's sea it is marked again, and worked once more at a lab in the toxic moon's air it carries all three marks; the insight is noticed with the last step and not before.**

| Test | seconds the strain took to ripen on the Ochre | marks after the Ochre | after the Monu's sea | after the toxic moon | catalysis of the toxic moon's air | noticed before the last step |
| --- | --- | --- | --- | --- | --- | --- |
| `moons/three-moon-journey` | 88.89 | 1 | 2 | 3 | 1 | 0 |

### Compounds: acts on

[The body](#the-body): **Using a dose in the hand swallows it: it is spent, and its compound is in the body.**

| Test | compounds in the body |
| --- | --- |
| `gene/synthesis` | 1 |

[The body](#the-body): **A filled syringe is used up and puts its dose straight into the blood, and an inhaler comes back empty.**

| Test | in the blood after the injection | inhalers |
| --- | --- | --- |
| `gene/synthesis` | 1 | 1 |

### Compounds: acted on by

- [Built worlds](#built-worlds): The peroxide of a Monu, in its sea and in the pools of its hollows, comes away by hand: a body that has no tools breaks a block of it and holds it.
- [Built worlds](#built-worlds): At a lab, one block of Monu's sea makes three oxidizer, and one of those, in the lab's oxidize reaction, makes a dose of a compound into a dose of a different one.
- [Built worlds](#built-worlds): The toxic moon's air stands in for a lab's reagent: there a compound is oxidized with no oxidizer in hand.
- [Plants](#plants): Pressing a living block yields drops of what its genes make: the compound at the end of its pathway, and the related compounds its leaky enzymes leave behind, each by its share. The drops are items in the inventory.
- [Built worlds](#built-worlds): A press that stands in one of the library's study rooms works where it stands: opened there, it presses a living block into extract.
- [Plants](#plants): A tap on the trunk of a tree that grew fills with drops of the tree's extract, one after another, and gives them when it is used.
- [Air](#air): Air that reacts oxidizes a compound as it is breathed in: what reaches the lungs is what a lab's oxidizer would make of it, and plain air leaves it as it was.
- [Air](#air): The last step of the three-moon compound takes no reagent: in the toxic moon's air the lab works it with none in hand.

## The body

**Standing on sulfur crust harms the body through the fumes it gives off, even in air that carries no vapor.**

| Test | vapor in the air | harm after a minute standing on it |
| --- | --- | --- |
| `biology/fumes` | 0 | 0.9645 |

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

**Every effect the engine reads can be reached through the starter body: each perception channel is driven by at least one receptor type, and a receptor type that drives more than one number drives numbers of one effect only.**

| Test | channels | driven by a receptor | receptor types in the body | receptors driving several numbers of one effect | receptors driving two effects |
| --- | --- | --- | --- | --- | --- |
| `biology/every-effect` | 54 | 54 | 45 | 10 | 0 |

**Everything a receptor does is what its pair of halves and the compound in it do when joined into one tape and run as a program whose code and data are the same bytes: it drives each signal's transducer by its amount times how full it is times the share of that transducer's trigger cells the run rewrote, less the brakes it rewrote, and its own answer is how full it is times those drives together, less what wear has taken.**

| Test | receptors answering | pairs whose run rewrote the pocket | largest gap in the answers from the runs | largest gap in the signals' drive from the runs |
| --- | --- | --- | --- | --- |
| `biology/tape` | 40 | 445 | 0 | 0 |

**The same run rewrites the compound: the half of the tape that held it comes out as a new compound, and the body turns some of what a receptor holds into it, so compounds are made from compounds by the receptors they sit in.**

| Test | held pairs whose run wrote a new compound | of those products in the blood | compounds in the body |
| --- | --- | --- | --- |
| `biology/tape` | 171 | 171 | 155 |

**The starter doses are keys found by the machine: run against the receptors, each drives some receptor's transducer at least half way, by what its run rewrites in the trigger or brake cells.**

| Test | starter dose | strongest drive of a transducer | starter dose | strongest drive of a transducer | starter dose | strongest drive of a transducer |
| --- | --- | --- | --- | --- | --- | --- |
| `biology/keys` | 0 | 1 | 1 | 1 | 2 | 1 |

**A body holds any number of compounds at once.**

| Test | distinct compounds taken | of them in the blood a second later | compounds in the body with what it made of them |
| --- | --- | --- | --- |
| `gene/compounds` | 27 | 27 | 70 |

**Wild compounds differ in how much they touch: some change one thing the body feels, and some change more than three.**

| Test | meals | changing one thing | changing two or three | changing more | changing nothing |
| --- | --- | --- | --- | --- | --- |
| `biology/wild-meals` | 380 | 27 | 24 | 87 | 242 |

**Some compounds do nothing as eaten and act only once the body has changed them.**

| Test | meals that act | only once changed |
| --- | --- | --- |
| `biology/wild-meals` | 138 | 11 |

**Some compounds wear the body out, so that a second meal does less than half as much, and most that act do not.**

| Test | meals that act | much weaker the second time |
| --- | --- | --- |
| `biology/wild-meals` | 138 | 15 |

**Some compounds do harm, and most that act do not.**

| Test | meals that act | harmful |
| --- | --- | --- |
| `biology/wild-meals` | 138 | 9 |

**Drinking water slows tolerance: a minute after the same dose, the most worn receptor of a body that drank first has lost less than half as much as that of one that did not.**

| Test | left dry | left after drinking |
| --- | --- | --- |
| `biology/water` | 0.5011 | 0.7893 |

**Eating sunlight clears the body of every compound in it.**

| Test | compounds before | after |
| --- | --- | --- |
| `biology/sunlight` | 155 | 0 |

**With the level held steady by a drip, the receptor it holds goes on wearing: tolerance is not stopped by a steady dose.**

| Test | least reserve after half a minute | least reserve after three minutes |
| --- | --- | --- |
| `systems/drip` | 0.661 | 0.246 |

**On home ground the body clears at its plain rate.**

| Test | clearing pace standing at home |
| --- | --- |
| `systems/place-dose` | 1 |

**Heavy use leaves a lasting offset in a receptor, and a single dose leaves none.**

| Test | lasting offset after twelve minutes of doses | after one dose |
| --- | --- | --- |
| `systems/lasting` | 0.4575 | 0 |

**The offset fades only with time off: five minutes with nothing in the body lower it, and five more minutes of use do not.**

| Test | after five minutes off | after five more minutes of use |
| --- | --- | --- |
| `systems/lasting` | 0.2775 | 0.486 |

**The vapor of the toxic moon does less harm as it is breathed than the compound the body makes of it.**

| Test | harm one dose of the vapor settles to | harm one dose of what the body makes of it settles to | harm twenty seconds after a breath |
| --- | --- | --- | --- |
| `moons/vapor` | 0.8482 | 0.85 | 0.9176 |

**A harmless compound that the same enzyme reworks, taken beside the vapor, buys time: the harm twenty seconds after the breath is less.**

| Test | harm after the breath alone | least with a competing compound in the blood |
| --- | --- | --- |
| `moons/vapor` | 0.9176 | 0.9059 |

### The body: acts on

[Perception](#perception): **A swallowed dose of the first starter compound raises the mist signal until the hidden mist blocks are revealed.**

| Test | seconds until revealed | mist signal then |
| --- | --- | --- |
| `biology/dosed-climb` | 1 | 0.3279 |

[Perception](#perception): **Tide shows to a body whose mist signal is held below rest: a dose that opens sway pushes mist down, and the tide family's level passes the line where a family is revealed while the mist family's stays under it.**

| Test | tide level sober | seconds after the dose | tide level | mist level | revealed above |
| --- | --- | --- | --- | --- | --- |
| `biology/tide` | 0 | 4 | 0.773 | -0.7028 | 0.6 |

[Perception](#perception): **Withdrawal shows tide: while doses that open mist are kept up the tide family stays under the line where a family is revealed, and after they stop the mist signal falls below rest and tide passes it.**

| Test | doses | seconds apart | highest tide level while dosing | highest after | seconds after the last gap | revealed above |
| --- | --- | --- | --- | --- | --- | --- |
| `biology/rebound` | 9 | 20 | -0.2191 | 0.8962 | 66 | 0.6 |

[Perception](#perception): **Ember does not show to a body that only has mist: the dose that reveals the mist family leaves the ember family under the line where a family is revealed.**

| Test | mist level | ember level | ember level with sway opened too | revealed above |
| --- | --- | --- | --- | --- |
| `biology/ember` | 1.311 | 0.5923 | 0.7327 | 0.6 |

[Perception](#perception): **Ember asks more of a compound than mist does: with the first trigger driven part way the mist family passes the line where a family is revealed and ember does not, and with it driven fully ember passes too.**

| Test | first trigger driven at | mist level | ember level | ember level driven fully | revealed above |
| --- | --- | --- | --- | --- | --- |
| `biology/ember` | 0.4 | 0.741 | 0.2833 | 0.8012 | 0.6 |

[Perception](#perception): **A receptor made of two different halves can do what neither half's own pair does, and a parametric effect has receptors that push it each way: the field of view is widened by one heteromer and narrowed by another, each by its drive's gain times how far its answer passes the least the body notices, on top of what the three signals do.**

| Test | receptors that widen the view | that narrow it | predicted from the receptors | view changed by |
| --- | --- | --- | --- | --- |
| `biology/heteromer` | 1 | 1 | 0.3943 | 0.3943 |

[Perception](#perception): **Some wild strains of mushroom cap show tide when one is eaten, and no wild strain of thornbush, moss or fern does.**

| Test | wild strains tried of each | mushroom caps that showed tide | thornbush | its highest tide level | moss | fern |
| --- | --- | --- | --- | --- | --- | --- |
| `biology/wild-tide` | 27 | 24 | 0 | 0.1267 | 0 | 0 |

[Perception](#perception): **Some wild strains of fern and of flower show mist when one is eaten.**

| Test | wild strains tried of each | ferns that showed mist | flowers | highest mist level |
| --- | --- | --- | --- | --- |
| `biology/wild-mist` | 27 | 2 | 21 | 1.696 |

[Perception](#perception): **Some wild strains of fern show ember when one is eaten, and no wild flower eaten alone does.**

| Test | wild strains tried of each | ferns that showed ember | highest ember level from a flower | revealed above |
| --- | --- | --- | --- | --- |
| `biology/wild-ember` | 27 | 2 | 0.5205 | 0.6 |

[Plants](#plants): **A body whose a-d receptor is turned breathes out catalysis, and a plant planted beside it grows several times as fast while the drug is felt, as fast as the catalysis breathed out at it predicts, and back at the plain air's pace once it wears off: it ripens sooner than the plain air would let it.**

| Test | blocks from the body | seconds the drug was felt | growth per second while felt, against the plain air's | predicted from the catalysis breathed out | fastest second | seconds to ripen beside the dosed body | seconds in the plain air alone | most catalysis breathed out | most response of the receptor |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `gene/quickened` | 2.412 | 23 | 2.925 | 2.949 | 3.725 | 195 | 240 | 3.963 | 0.9259 |

[Plants](#plants): **A body breathing out catalysis quickens each wild plant around it as it quickens a planted one at the same distance: while the drug is felt every wild life near the dosed body ends sooner by the growth the catalysis breathed out at that plant added, so the nearest wild plant runs several times its place's pace.**

| Test | wild plants laid in the chunks within its breath | pace of the place | lives ended near the dosed body | lives off their own plant's prediction by more than the allowance | seconds the drug was felt | nearest wild plant's blocks from the body | its pace while the drug was felt, against the place's | predicted from the catalysis at it | growth they were ahead of the place's pace (pace-seconds, summed) | growth the breathed catalysis gives (summed) | their pace while the drug was felt, against the place's | largest difference for one life (pace-seconds) | most catalysis breathed out |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `plant/wild-quickened` | 9 | 2.7 | 9 | 0 | 23 | 0.4542 | 3.717 | 3.629 | 324 | 324.3 | 1.764 | 5.213 | 3.963 |

[Perception](#perception): **With the body empty again the offset is still felt: what the worn receptor moves stands off from rest.**

| Test | largest offset of a sense with nothing in the body |
| --- | --- |
| `systems/lasting` | 0.2775 |

[Clones](#clones): **A spool records what was in the body when the recording began, beside the weight.**

| Test | compounds on the spool | level of the dose taken |
| --- | --- | --- |
| `systems/clone-body` | 1 | 1.768 |

[Clones](#clones): **A clone started from a spool stands on hidden blocks only if whoever sets it down hands it a dose of each compound the recording had taken: without one its body is plain, with one the dose goes to the clone.**

| Test | doses left after the dosed clone started |
| --- | --- |
| `systems/clone-body` | 0 |

### The body: acted on by

- [Breeding](#breeding): Splicing uses up the plant and adds one gene to the player's genome.
- [Compounds](#compounds): Using a dose in the hand swallows it: it is spent, and its compound is in the body.
- [Compounds](#compounds): A filled syringe is used up and puts its dose straight into the blood, and an inhaler comes back empty.
- [Air](#air): A collector gathers a gas at its level in the local air times the collection rate, and breathing it in puts that much into the body.
- [Plants](#plants): Eating a living block puts one dose of what its genes make into the body: the compound at the end of its pathway and any related compounds its leaky enzymes leave, each by its share.
- [Signals](#signals): A loaded drip feeds the blood of a body beside it only while its signal holds, and then keeps the level of its compound between the two ends of its band.
- [Signals](#signals): With the signal off the drip stops, and the level falls out of the band for as long as the break lasts.
- [Air](#air): A breath of a dose in dense air puts in the body as many times the dose as the air's pressure is of plain air's.
- [Ground and gravity](#ground-and-gravity): The blood clears a compound in proportion to the body's weight: at half the weight a dose has fallen as far in twice the time.
- [Built worlds](#built-worlds): A piece of Ochre's ring ice waters the body as three drinks of water do.
- [Air](#air): A body settled to Ochre's pressure that comes straight into plain air is harmed; one that has settled to under the safe ratio first is not.

## Perception

**Texture grain runs on across block edges: wherever two faces meet along an edge, in one plane or around a block's corner, across chunk and node borders, the grain along the edge is the same on both faces at every mip level, so no edge shows a step.**

| Test | shared edges | across chunk borders | across node borders | across chunk borders within a node | around a block's corner | edges whose grain differs |
| --- | --- | --- | --- | --- | --- | --- |
| `mesh/grain` | 15971 | 708 | 439 | 269 | 7175 | 0 |

**A face's grain is fixed by where the face lies and what it is made of: placing a block in an empty cell beside solid ones re-meshes the chunk and every face there before and after keeps its grain, and breaking the block again meshes the chunk back to the same faces with the same grain.**

| Test | faces before | faces kept beside the placed block | of them with another grain | faces after breaking it again | of them with another grain | faces not there before |
| --- | --- | --- | --- | --- | --- | --- |
| `mesh/grain` | 294 | 293 | 0 | 294 | 0 | 0 |

**Texture grain adds nothing to a material's mean colour: over all its tiles the grain's mean shade is 1 to within 0.002 of its amplitude, while one face's mean follows the grain it carries, which runs on across its edges.**

| Test | tiles | mean grain over the tiles | root mean square of a face's mean grain | grass: root mean square of a face's mean shade |
| --- | --- | --- | --- | --- |
| `mesh/grain` | 256 | 1.704e-08 | 0.03747 | 0.004872 |

**Night sight scales the faint light that lies on every face: undialed it is as the world has it, dialed up the dark shows more and dialed down it shows less.**

| Test | dark light undialed, times | dialed up | dialed down |
| --- | --- | --- | --- |
| `light/night-sight` | 1 | 2.718 | 0.3679 |

**On a face with only the faint light the colors draw toward one direction weighted to green and blue: a gray stays the same gray, red falls darker than blue, and color in the dark dialed up draws them less and dialed down draws them more, never past gray.**

| Test | share drawn undialed | dialed up | dialed down | weight of red | green | blue |
| --- | --- | --- | --- | --- | --- | --- |
| `light/dark-color` | 0.2 | 0.07358 | 0.5437 | 0.09763 | 0.4512 | 0.4512 |

**A lens block set into the world is one the eye looks through: every lens cell placed is gathered for the view, by where it is and what cut it is.**

| Test | lens cells placed | gathered for the view |
| --- | --- | --- |
| `lens/placed` | 12 | 12 |

**Lenses compose: green light through a rising cut moves up the five bands, through a second rising cut further up, and through a falling cut after the rising one comes back down.**

| Test | mean band of green | after one rising cut | after two | after rising then falling |
| --- | --- | --- | --- | --- |
| `lens/compose` | 1 | 2 | 2.75 | 1.25 |

**A grain filter centred on one cycle per block and one octave wide, with no gain and a shift of one octave, mutes the octave at its centre, moves it to two cycles per block and leaves the other three as they were.**

| Test | octaves left alone | gain at the centre | cycles per block it moved to |
| --- | --- | --- | --- |
| `perception/bands` | 3 | 0 | 2 |

**The world shape filter opens no crack: a corner of the surface that two chunks share is moved to the same place by both, at each of the three smoothing sizes it filters between.**

| Test | nodes | corners shared between chunks | corners moved more than a quarter block | farthest apart, in blocks |
| --- | --- | --- | --- | --- |
| `perception/shape-seams` | 8 | 2275 | 7582 | 7.149e-05 |

**A body at rest on altered ground stays where it is.**

| Test | farthest moved in a second at rest, in blocks |
| --- | --- |
| `perception/shape-body` | 0.0003626 |

**With the shape of the ground altered, a body stands on the ground as it is seen, and the block it aims at and mines is the one seen there.**

| Test | spots tried | stood on the altered surface | aimed at a block | mined it | aimed a tenth of a block nearer or farther than on plain blocks |
| --- | --- | --- | --- | --- | --- |
| `perception/shape-body` | 12 | 12 | 12 | 12 | 10 |

**What the eye sees of a color is the color's dot product with each of the eye's three directions in five dimensions.**

| Test | red seen by the plain eye | with the first direction halfway to green | and then toward the fourth part too |
| --- | --- | --- | --- |
| `perception/eye` | 1 | 0.7071 | 0.7698 |

**Every sense that reaches the picture or the body can be dialed by itself, and dialing it back leaves what is felt as it was.**

| Test | senses dialed | senses there are |
| --- | --- | --- |
| `perception/dials` | 54 | 54 |

**The filters of world shapes, surface color, the color spectrum and texture grain, and texture sharpening, are separate: the gain of each moves it and none of the others.**

| Test | gains that moved only their own filter | gains tried |
| --- | --- | --- |
| `perception/dials` | 5 | 5 |

**Ore sight finds ore through rock: with it, the ore cells within reach are sought, every one of them is ore, and without it none are.**

| Test | sought without it | sought with it | of them ore |
| --- | --- | --- | --- |
| `perception/ore-sight` | 0 | 47 | 47 |

**A hidden stone looked at through a lens that reveals it, with the assay kit carried, becomes a truth in the journal and earns the lens of the next hidden kind; looked at without the lens it does not.**

| Test | noticed with no lens | noticed through the lens | tide lenses earned |
| --- | --- | --- | --- |
| `systems/lens-truth` | 0 | 1 | 1 |

### Perception: acts on

[Movement](#movement): **Blocks that a dose reveals are solid: the body can climb a stair made of them.**

| Test | climbed to | stops reached |
| --- | --- | --- |
| `biology/dosed-climb` | 2.048 | 49 |

[Movement](#movement): **A stair of hidden blocks can be climbed while perception reveals them.**

| Test | climbed to |
| --- | --- |
| `hidden/climb` | 2.047 |

[Movement](#movement): **Hidden blocks that are revealed while the body is inside them stay passable.** Checked by `hidden/reveal-inside`.

[Movement](#movement): **Revealed hidden blocks turn solid once the body is no longer inside them.** Checked by `hidden/reveal-inside`.

[Movement](#movement): **Hidden blocks that are not revealed do not hold the body up.**

| Test | rose to |
| --- | --- |
| `hidden/unrevealed` | 0.09801 |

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
- [The body](#the-body): With the body empty again the offset is still felt: what the worn receptor moves stands off from rest.

## Finding the way

**Going straight ahead does not turn the compass.**

| Test | compass turned by (degrees) |
| --- | --- |
| `demo/holonomy` | 9.614e-08 |

**The compass holds the direction it was set to while the player turns: after five right turns it reads a quarter turn off.**

| Test | compass turned by (degrees) |
| --- | --- |
| `demo/holonomy` | 90 |

**The structured section's ways, as the rule lays them, keep finding a way on: from starts on separate pieces near spawn, a walk along walkways, stairs and vines that turns back only at dead ends reaches thirty vertices or more from at least one of them.**

| Test | starts | walks past thirty edges | most edges out | vertices reached by the largest walk |
| --- | --- | --- | --- | --- |
| `ways/endless` | 3 | 1 | 30 | 79 |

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

**A new world can start somewhere other than where the world itself starts: chosen on the new-world screen, a start at Ochre puts a survival body on the Ochre moon, and the mark of the start is there.**

| Test | starts offered | this far from home after settling |
| --- | --- | --- |
| `worlds/spawn-point` | 71 | 0.04288 |

**At the mouth of a well that ends in a copy room, four posts stand on the library floor, each with a sign on top.**

| Test | posts standing |
| --- | --- |
| `library/copy-room` | 4 |

**A guide line is laid in the floor of the library beside a well.**

| Test | searched this far from the well |
| --- | --- |
| `library/copy-room` | 0.6 |

**Wells down to the copy room are common on a library ground of the default world: among the vertices nearest where its stair arrives, more than one in thirty has one.**

| Test | vertices asked | wells |
| --- | --- | --- |
| `library/copy-room` | 729 | 38 |

**Near where Worlds starts there is a well that leads into the void under the crust: among the ground vertices nearest the start, one holds a port whose rock ends within five edges.**

| Test | ground vertices searched | well's landing this many edges down |
| --- | --- | --- |
| `worlds/void-way` | 730 | 3 |

**A well that leads into the void is marked on the ground: a watch lamp stands on a stone post beside its mouth.**

| Test | watch lamp cells over the mouth |
| --- | --- |
| `worlds/void-way` | 1 |

**In Worlds a body can walk from where it starts to the foot of the ship's trunk, steering at it and round the trunk to its door, jumping what blocks it and stepping aside when stuck.**

| Test | distance at the start | distance left | times it stepped aside | seconds |
| --- | --- | --- | --- | --- |
| `ship/hike` | 4.694 | 0.1989 | 0 | 25.6 |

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
| `lost/marks` | 1.775 | 7.25 | 0.1392 |

**Stepping past the last place turns the route off.** Checked by `lost/marks`.

**Marking again while standing on a mark takes it away, and the mark of the start stays.**

| Test | marks left |
| --- | --- |
| `lost/marks` | 1 |

**In creative every place, structure and kind of ground the default world declares can be gone to from the map, and the body arrives in the open.**

| Test | sights declared | ways to go | arrived |
| --- | --- | --- | --- |
| `creative/sights` | 37 | 37 | 37 |

**Every kind of place the map can name in Worlds is in the list of places to go to, and going to each leaves the body in the open there: where a sight leads to the place it leads there, and any other is looked for around the place it lies in until the body stands in it.**

| Test | kinds of place | listed | places in the list | gone to in this part | reached |
| --- | --- | --- | --- | --- | --- |
| `creative/areas-first` | 71 | 71 | 71 | 18 | 18 |
| `creative/areas-second` | 71 | 71 | 71 | 18 | 18 |
| `creative/areas-third` | 71 | 71 | 71 | 18 | 18 |
| `creative/areas-fourth` | 71 | 71 | 71 | 17 | 17 |

**In creative the cheats list and the map's buttons go from place to place while the world loads, close their screen, and leave the body in the open even where a mark was built over.**

| Test | visits | in the open | the mark was filled |
| --- | --- | --- | --- |
| `creative/visits` | 143 | 143 | 1 |

**Used in the hand, the rangefinder tells its reading and sets nothing down.**

| Test | notes it wrote |
| --- | --- |
| `systems/sky` | 1 |

**Where Worlds starts the body is on wild ground: a second after the start the area is that ground's, and one toast shows it as a place found for the first time.**

| Test | area | toasts | places found |
| --- | --- | --- | --- |
| `areas/spawn` | `Wilderness` | 1 | 1 |

**Walking from a library's floor in Worlds down its well into the copy room, the area goes from library to library, stacks to library, stacks, copy room: the area changes three times, with one toast each, each marked as a place found for the first time.**

| Test | stops reached | stops | area changes | toasts | toasts as expected | last toast |
| --- | --- | --- | --- | --- | --- | --- |
| `areas/copy-room` | 97 | 97 | 3 | 3 | 3 | `Library, Library stacks, Copy room` |

**Each place is kept with the place the body came from when it was first entered: the copy room came from the stacks, and the stacks from the library.**

| Test | places found |
| --- | --- |
| `areas/copy-room` | 3 |

**Each time the body walks from one place into another a crossing between them is kept: walking from a library's floor down its well into the copy room keeps two crossings, library to stacks and stacks to copy room, each walked once, and none for the floor the body was set down on.**

| Test | crossings kept | library to stacks | stacks to copy room |
| --- | --- | --- | --- |
| `areas/copy-room` | 2 | 1 | 1 |

**The way back from the copy room to the library's floor is the shortest chain of crossings walked: copy room, stacks, library, two crossings.**

| Test | crossings | way |
| --- | --- | --- |
| `areas/copy-room` | 2 | `Copy room, Library stacks, Library` |

**Going back to places found before shows a toast that is not marked as found: back on the library floor, then back in the copy room, more than ten seconds after leaving each.**

| Test | toasts | last toast |
| --- | --- | --- |
| `areas/copy-room` | 2 | `Library, Library stacks, Copy room` |

**Being put somewhere is not a crossing: set down on the library's floor and then in the copy room, the body changes place twice and the crossings stay the two it walked, each counted once.**

| Test | crossings kept |
| --- | --- |
| `areas/copy-room` | 2 |

**A body that keeps crossing a border between two places, faster than once a second, stays in the place it was in: no area change and no toast.**

| Test | crossings | seconds between crossings | area changes | toasts |
| --- | --- | --- | --- | --- |
| `areas/copy-room` | 15 | 0.4 | 0 | 0 |

**A crossing counts how often it is walked: set down on the stair in the stacks and walking down into the copy room again, the crossing between them counts two walks and stays one crossing, and the library's crossing to the stacks still counts one.**

| Test | stops reached | stops | stacks to copy room | library to stacks | crossings kept |
| --- | --- | --- | --- | --- | --- |
| `areas/copy-room` | 13 | 13 | 2 | 1 | 2 |

**Outside a way into the caves, in a world laid as the default one is, the body is on wild ground; walked down it, the area says it is in the caves under that ground.**

| Test | outside | walked in |
| --- | --- | --- |
| `areas/underground` | `Wilderness` | `Wilderness, Caves` |

**Walking into the caves from the open ground keeps one crossing, wild ground to caves.**

| Test | crossings kept |
| --- | --- |
| `areas/underground` | 1 |

**In the open void under the default world's crust the area names the ground above, the layer of the void the body is in and the kind of place it is in there.**

| Test | area |
| --- | --- |
| `areas/underground` | `Wilderness, Upper void, Floating islands` |

**A place reached only by being put there has no crossing and no way back on the map: set down in the open void from the caves, the void's layer has no crossing to wild ground.**

| Test | crossings kept |
| --- | --- |
| `areas/underground` | 1 |

**Inside a temple on the bottom rock the area is the bottom rock and then temple: the place is a temple because the body stands within the temple's plan, and a toast shows it.**

| Test | area | toasts |
| --- | --- | --- |
| `areas/temple` | `Wilderness, Deep void, Bottom rock, Temple` | 1 |

**Beside a temple, a few blocks past the foot of its steps, the body is on the bottom rock but not in the temple.**

| Test | area beside |
| --- | --- |
| `areas/temple` | `Wilderness, Deep void, Bottom rock` |

**In the void under Worlds' crust the area names the kind of place the body is in after the void's layer: set down at the seed of the nearest place of each of the six kinds under spawn, the area is wild ground, the layer, then that kind's place and no other.**

| Test | kinds found within the vertices searched | named as their kind | first named otherwise |
| --- | --- | --- | --- |
| `areas/void-places` | 6 | 6 | |

**Going along the border between two places of the void, stepping from one side to the other every 0.4 seconds for six seconds, the area stays the place the body came from with no toast; once the body stays across, the area changes once to the other place with one toast.**

| Test | before | area changes along the border | toasts along the border | after crossing | area changes in all |
| --- | --- | --- | --- | --- | --- |
| `areas/void-border` | `Wilderness, Upper void, Floating islands` | 0 | 0 | `Wilderness, Upper void, White trees` | 1 |

**Standing outside the door at the foot of the Ship's trunk is not being in the Ship: the area there names no part of it.**

| Test | area outside the door |
| --- | --- |
| `areas/ship-walk` | |

**Climbing the Ship's route from near the top of its trunk into the cabin over it, along the cabin, up its cable and into the hinge, the area is Ship then the part the body is in: trunk, cabin, cable, hinge, each toasted once as a place found for the first time.**

| Test | stops walked | toasts | toasts as expected | area changes | last toast |
| --- | --- | --- | --- | --- | --- |
| `areas/ship-walk` | 95 | 4 | 4 | 4 | `Ship, Ship hinge` |

**The city's subway is a place under its streets and a station a place in the subway: standing on a station's platform the area is city, subway, station; between the rails of a tunnel with no station it is city, subway; on the street over the station it is the city alone.**

| Test | on the street | on the platform | in the tunnel |
| --- | --- | --- | --- |
| `areas/city` | `City` | `City, Subway, Subway station` | `City, Subway` |

**The backrooms' levels are places in the backrooms: going down the column at the start a cell at a time, the places named within the backrooms are each level in turn and none twice, offices, houses, mazes, works.**

| Test | places met going down | in the levels' order | lowest |
| --- | --- | --- | --- |
| `areas/backrooms` | 4 | 4 | `Backrooms, Machine rooms` |

**The library's reading halls and atria are places in the library, told by the face its quarter belongs to: over the quarters of the faces nearest the library's start, where the area says reading hall the hall's long table stands at the quarter's middle a cell over the floor, where it says atrium the quarter is open through the floor between its stories, and everywhere else it says library alone over a floor with no such table.**

| Test | quarters | reading hall | of them with the table | atrium | of them open | library alone | of them floored, no table |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `areas/library` | 300 | 40 | 40 | 5 | 5 | 255 | 255 |

**Telling which place the body is in, from the rules that build the places, costs under a fiftieth of a 60 Hz frame a call at each place measured in Worlds: on the ground at the start, in a place of the void, in a temple on the bottom rock, on a library's floor at its well and on the last tread of the well; the least of five rounds of forty calls.**

| Test | at the start, microseconds | in the void | in a temple | on the library's floor | on the well's last tread | places deep in the void | in the temple | on the well's last tread | which is |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `areas/cost` | 41.88 | 19.15 | 71.2 | 52.98 | 1.483 | 3 | 4 | 3 | `Library, Library stacks, Copy room` |

**The finds under Worlds' ground are places of their own: going down the vertical line under each ground vertex near the start, where the area first names a geode its crystal lies on that line within twelve cells, where it names a bunker its steel floor does, and where it names a lab its plaster walls do.**

| Test | geodes named | with crystal | bunkers named | with steel | labs named | with plaster |
| --- | --- | --- | --- | --- | --- | --- |
| `areas/finds` | 5 | 5 | 10 | 10 | 3 | 3 |

**Watchtowers, rings of towers and palaces on Worlds' ground are places on it: over the quarters of the faces near the start, where the area names a watchtower the body stands in a walled room of it, where it names a ring of towers in the open court between its towers, and where it names a palace in a hall under its ceiling.**

| Test | quarters in a watchtower | walled | the last unwalled has in its room | and in its wall | in a ring of towers | walled | in a palace | under its ceiling |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `areas/homesteads` | 362 | 362 | `none` | `none` | 30 | 30 | 5 | 5 |

**Arriving in Escher under the backrooms, the body stands in its first hall, and the area says so: Escher, Escher hall.**

| Test | area |
| --- | --- |
| `areas/escher` | `Escher, Escher hall` |

**On an impossible staircase the area names the staircase as a place in Escher: standing at its route's second stop, the area ends in the staircase's own name.**

| Test | scene | area |
| --- | --- | --- |
| `areas/rising-loop` | `alwaysup` | `Escher, Endless stairs` |
| `areas/three-downs` | `threedowns` | `Escher, Hall with 3 gravities` |
| `areas/mobius` | `mobius` | `Escher, Mobius walkway` |

**Enter on a chosen mark leads to it: the compass needle points at the mark and the way to its place is the one the map shows, both from one key.**

| Test | keys pressed to choose it | chosen | led there |
| --- | --- | --- | --- |
| `areas/marks` | 1 | 1 | 1 |

**A great tree of Worlds is a place of its own: on the bark of one of its limbs the area is great tree, or great tree, treetop among its crown; on the ground beside its trunk and forty cells off its axis the area names no great tree.**

| Test | on a limb | beside the trunk | forty cells off its axis | where the sight leads |
| --- | --- | --- | --- | --- |
| `areas/great-tree` | `Great tree` | `Wilderness` | `Wilderness` | `Wilderness` |

**Telling that the body is in the great tree costs a few microseconds a call once the tree's plan is known: on a limb of a great tree of Worlds, the least of five rounds of forty calls.**

| Test | microseconds a call | places deep |
| --- | --- | --- |
| `areas/great-tree` | 1.644 | 1 |

**The arbor's climbed tree is a place: at every stop of its route up the stair round its trunk the area is great tree, tree stairs, or great tree, tree deck where the stair comes out on a deck; at the route's first stop, on the ground beside the trunk, it names no great tree.**

| Test | at the foot | stops on the stair | stops on a deck | stops named otherwise | first named otherwise |
| --- | --- | --- | --- | --- | --- |
| `areas/arbor` | | 91 | 5 | 0 | |

**The city's buildings are places in the city named by their use: over the quarters of the faces nearest the city's start, wherever the body stands in a room on a building's ground story, under the floor of the story above, the area is city, then house, apartments, shop, offices, hall or warehouse; wherever it stands with open sky over it the area is the city alone, or the city park it stands in.**

| Test | standing in a room | named by a building's use | first room named otherwise | as | standing under open sky | named the city alone | named a city park |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `areas/city-buildings` | 131 | 131 | 0 | | 401 | 396 | 5 |

**Telling which building the body is in costs a few microseconds a call once the plan of the lots around it is known: in the first building room found by the city's start, the least of five rounds of forty calls.**

| Test | microseconds a call | places deep |
| --- | --- | --- |
| `areas/city-buildings` | 1.153 | 2 |

**An altar says what it needs: used with no votive carried it says so and where temples keep them. With a votive it always offers the way back to where the world starts, though no place was marked.**

| Test | aimed at the altar | told it needs a votive | offered the start | votives kept |
| --- | --- | --- | --- | --- |
| `votive/rules` | 1 | 1 | 1 | 3 |

**Away from an altar a votive in the hand offers the start and nothing else: used on a temple's floor it asks before it is spent, the choice cannot be moved to a mark, a mark is refused, and Esc keeps the votive and leaves the body where it was.**

| Test | used on | offered the start | only the start | votives |
| --- | --- | --- | --- | --- |
| `votive/rules` | `base:limestone` | 1 | 1 | 3 |

**Used with a votive carried, an altar lists the marks with the first one chosen, and Esc closes it again with nothing spent and the body where it was.**

| Test | offered the marks | votives after Esc |
| --- | --- | --- |
| `votive/rules` | 1 | 3 |

**A mark whose spot blocks now fill is refused before anything is spent: chosen at the altar, the body stays where it is and keeps every votive.**

| Test | votives |
| --- | --- |
| `votive/rules` | 3 |

**Chosen with Enter at a temple's altar, a mark takes the body there and one votive is spent: the body stands in the mark's node at the mark's frame, the map is closed, the place there is the mark's own, and no crossing is added, since the body was put there.**

| Test | at the mark | votives left | in the mark's place | crossings added |
| --- | --- | --- | --- | --- |
| `votive/rules` | 1 | 2 | 1 | 0 |

**An altar set down away from any temple works as a temple's does: placed near the start of Worlds and used with a votive, one click on the temple's mark in its list takes the body back to the temple and spends one votive.**

| Test | altar set down | mark listed | at the temple's mark | votives left | last said |
| --- | --- | --- | --- | --- | --- |
| `votive/rules` | 1 | 1 | 1 | 1 | `The votive took you to Mark 2.` |

**In survival a votive is earned on the bottom rock and takes the body back to the start, though it marked nothing: a body walks from the bottom rock onto a temple's court, up its steps and through its door to the chest before the altar, opens it, takes the votive, lays it on the altar and stands where the world starts, the votive spent.**

| Test | stops reached of eleven | looked at first | chest opened | votives taken | looked at next | last said | at the mark | votives left |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `votive/earned` | 11 | `game:chest` | 1 | 1 | `worlds:altar` | `The votive took you to Where the world starts.` | 1 | 0 |

**A votive takes a body home from anywhere, with no altar near and no place ever marked: held and used while falling through the endless library, it offers the start, and Enter puts the body where the world starts and spends it.**

| Test | marks, the start among them | offered the start | at the start | votives left |
| --- | --- | --- | --- | --- |
| `votive/in-hand` | 1 | 1 | 1 | 0 |

### Finding the way: acts on

[Learning](#learning): **Reading the notice at a well's mouth puts into the journal that the stair ends at the copy room, the end of the library.**

| Test | insight |
| --- | --- |
| `library/copy-room` | `library:the-copy-room` |

[Saves](#saves): **Votives and marks are kept in the save: loaded back between visits to an altar, the votives carried and the marks are the same.**

| Test | votives | marks |
| --- | --- | --- |
| `votive/rules` | 3 | 3 |

### Finding the way: acted on by

- [Saves](#saves): A save keeps the player's marks, their names and which one the map leads to.

## Saves

**A save that cannot be read is refused with the reason, and no world is started in its place.**

| Test | refused | in a world |
| --- | --- | --- |
| `ui/start-menu` | 1 | 0 |

**A save keeps the block shape its world was made with.** Checked by `mesh/shapes`.

**A save keeps every block the player changed.**

| Test | blocks changed | loaded back |
| --- | --- | --- |
| `save/round-trip` | 1 | 1 |

**A save keeps the inventory.** Checked by `save/round-trip`.

**A save keeps the shape set on the catalog desk.** Checked by `save/round-trip`.

**A save keeps what is in the body.**

| Test | compounds in the body |
| --- | --- |
| `save/round-trip` | 120 |

**A save keeps where the player stands.**

| Test | came back this far away |
| --- | --- |
| `save/round-trip` | 0 |

**A save made in one world does not load into another.** Checked by `save/round-trip`.

**A stack that was being carried between slots when the game was saved is in the inventory when the save is loaded.**

| Test | carried | in the inventory after loading |
| --- | --- | --- |
| `save/queue` | 3 | 3 |

**A game comes back looking the way it looked when it was saved.**

| Test | one less the cosine between the views |
| --- | --- |
| `save/outrun` | 0 |

**Every choice on the settings screen is still chosen when the settings are read back.**

| Test | choices | read back |
| --- | --- | --- |
| `save/settings` | 17 | 17 |

**A save written by a build with an older plugin interface, in the same save format, lists as playable and loads: the body comes back where it was saved, away from the start.**

| Test | listed as playable | same node | largest difference in its frame | largest difference from the start |
| --- | --- | --- | --- | --- |
| `save/interface` | 1 | 1 | 1.49e-07 | 0.2943 |

**A save of another save format lists as from another version and is refused when it is loaded.**

| Test | listed as another version | refused |
| --- | --- | --- |
| `save/interface` | 1 | 1 |

**A body's turned down is in the save and comes back with it.**

| Test | up kept against up saved |
| --- | --- |
| `tilt/saved` | 1 |

**A clone's turned down is in the save as well and comes back with the clone.**

| Test | clones back |
| --- | --- |
| `tilt/saved` | 1 |

**A lodestone's pull is in the save: saved far from the stone while its place is unloaded, the game loads with down pointing at the stone as it did before the save.**

| Test | same stone | pull on loading against before | pull a step later against before |
| --- | --- | --- | --- |
| `tilt/unloaded-stone` | 1 | 1 | 1 |

**A clone's lodestone pull is kept while the body is far from the stone, and the save holds it twice: where the clone's down points now, and where it points each time its loop starts again, which still points at the stone from the loop's start.**

| Test | stone's node kept while far | down now kept | down at the loop's start kept | way to the stone from the loop's start against before |
| --- | --- | --- | --- | --- |
| `tilt/unloaded-clone-stone` | 1 | 1 | 1 | 1 |

**The places found with the place each was first found inside, the crossings walked between them with their counts and times, and the place each map mark lies in are in the save: loaded back, they are the same.**

| Test | places | crossings | marks | crossings loaded |
| --- | --- | --- | --- | --- |
| `areas/copy-room` | 3 | 2 | 2 | 2 |

**A save written without the crossings, as a build before them wrote it, loads with the places found and the marks but no crossings; its places stand on their own and its marks lie in no known place.**

| Test | crossings after loading | places after loading |
| --- | --- | --- |
| `areas/copy-room` | 0 | 3 |

**The places found are in the save: loaded back, the same places come back in the order they were found, each with when it was found and the place the body came from.**

| Test | places found | loaded back |
| --- | --- | --- |
| `areas/saved` | 2 | 2 |

**A save written without the places found, as a build before them wrote it, loads with no places found.**

| Test | places found after loading |
| --- | --- |
| `areas/saved` | 0 |

### Saves: acts on

[Clones](#clones): **A save keeps every clone: its name, what it holds, where it starts and every frame of its recording.**

| Test | clones loaded back | frames | blocks it holds | start came back this far |
| --- | --- | --- | --- | --- |
| `save/round-trip` | 1 | 63 | 3 | 0 |

[Finding the way](#finding-the-way): **A save keeps the player's marks, their names and which one the map leads to.**

| Test | marks loaded back | mark came back this far from where it was | leading to mark |
| --- | --- | --- | --- |
| `save/round-trip` | 2 | 0 | 1 |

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

[The loaded world](#the-loaded-world): **A game saved while the body outruns the loading of the world comes back with the body where it was: in the same node, its frame the same.**

| Test | seconds flown at full speed first | same node | largest difference in its frame |
| --- | --- | --- | --- |
| `save/outrun` | 4 | 1 | 3.576e-07 |

[Learning](#learning): **Which of the first things to do are done is in the save.** Checked by `ui/guide`.

[Screens](#screens): **What was ever possible to make is remembered, and it is in the save.** Checked by `ui/craftable`.

[Signals](#signals): **Signal blocks and what is written on them are in the save.** Checked by `signals/logic`.

[Screens](#screens): **The messages are in the save: read back, the first says what it said.**

| Test | read back |
| --- | --- |
| `ui/chat` | 10 |

[Learning](#learning): **The order in which things were noticed is in the save: read back, it is the order they were noticed in, newest last.**

| Test | noticed | read back |
| --- | --- | --- |
| `ui/journal` | 15 | 15 |

[Learning](#learning): **The places reached are in the save.**

| Test | places |
| --- | --- |
| `worlds/places` | 2 |

[Signals](#signals): **What a block reads out and the kinds of wire it hears and sends on are in the save.**

| Test | on the thin wire | on the thick wire |
| --- | --- | --- |
| `signals/settings` | 13 | 0 |

[Pipes](#pipes): **Items on their way through pipes are in the save.**

| Test | items in the pipes |
| --- | --- |
| `pipes/carry` | 3 |

[Mining and placing](#mining-and-placing): **Who set each block down is in the save.**

| Test | tags before | tags after |
| --- | --- | --- |
| `tags/reader` | 3 | 3 |

[Clones](#clones): **A game saved in the middle of a recording comes back with everything the player held, both what was set aside and what was gathered.**

| Test | held after loading | gathered, after loading |
| --- | --- | --- |
| `clone/inventory` | 5 | 1 |

### Saves: acted on by

- [Finding the way](#finding-the-way): Votives and marks are kept in the save: loaded back between visits to an altar, the votives carried and the marks are the same.
- [Crafting](#crafting): A clockwork's work is kept in the save: saved and loaded back halfway through casting a votive, the lab keeps its clockwork, what it is set to and how long is left, and casts the votive with nothing lost.

## Screens

**In creative the Body screen finds compounds by part of their name, among those held, the gases and what each living thing makes where you stand.**

| Test | candidates | made by living things here | matching the name | shown against the name |
| --- | --- | --- | --- | --- |
| `ui/compound-search` | 54 | 51 | 1 | 0 |

**Picking a found compound in creative gives doses of it.**

| Test | compounds held before | after |
| --- | --- | --- |
| `ui/compound-search` | 0 | 1 |

**Where the assay can tell, a living thing's compounds are each named with its share of what it makes.**

| Test | shares listed |
| --- | --- |
| `ui/compound-search` | 2 |

**A captured session replays to the same world and the same hands: the replay ends where the capture does with the same cells edited, the same inventory and carried stack, the same screen and the same time.**

| Test | frames replayed | replay ended cleanly | cells edited when played | when replayed | seconds played | replayed |
| --- | --- | --- | --- | --- | --- | --- |
| `capture/replay` | 286 | 1 | 4 | 4 | 4.576 | 4.576 |

**A game that has just started shows the start menu before any world has stepped: its controls are built and no markers are drawn, since no world is there to hold them.**

| Test | controls | markers | outside a world |
| --- | --- | --- | --- |
| `ui/start-menu` | 3 | 0 | 1 |

**Leaving a world for the menu after it has stepped shows the in-game menu: its controls are built and the game still counts itself in the world it left.**

| Test | controls | markers |
| --- | --- | --- |
| `ui/start-menu` | 4 | 0 |

**The menu lists every saved world, each as one row to pick.**

| Test | saves | rows to pick |
| --- | --- | --- |
| `save/list` | 3 | 3 |

**The inventory's key opens and closes the inventory, the body's key opens and closes the body screen, and while one of the two is open the other's key turns it into the other.** Checked by `ui/keys`.

**Escape closes an open screen, and pressed again with none open, it asks for the menu.** Checked by `ui/keys`.

**The opening menu, with no world behind it, does not close to nothing; the menu over a world closes with Escape.** Checked by `ui/keys`.

**The inventory has a button that opens the body screen, the body screen has one that turns back to the inventory, and its close button closes it.** Checked by `ui/body`.

**The body screen opens on how the body feels and what is in it, and its receptors, signals and enzymes unfold with a click.** Checked by `ui/body`.

**A dose tells what it does once one has been taken, and not before.**

| Test | told after |
| --- | --- |
| `ui/body` | `What it does: eye 2: more 4th color, faster, plants near you grow faster, heavier. Half of it leaves your blood in 8 s.` |

**The map's panel tells the climate, the air and what grows best about the place the body stands in, in eight lines or fewer of the panel, and tells them about no other place.**

| Test | rows about the surroundings | rows about the place with the body in it | with the body elsewhere |
| --- | --- | --- | --- |
| `ui/surroundings` | 8 | 15 | 6 |

**The body stands still while the inventory is open, though a movement key is held.**

| Test | walked while it was open |
| --- | --- |
| `ui/screen-holds` | 3.313e-05 |

**A click picks up a slot's stack, a right click puts one of what is carried into a slot, and closing the inventory puts back what is still carried.**

| Test | put by the right click | still carried | held after closing | held before |
| --- | --- | --- | --- | --- |
| `ui/screen-holds` | 1 | 80 | 81 | 81 |

**Holding the button after a crouch click and drawing the pointer over more slots sends each of their stacks across.**

| Test | left in the pack |
| --- | --- |
| `ui/screen-holds` | 0 |

**Sorting the pack joins stacks of one thing and lines what is left up from its first slot.**

| Test | stacks after |
| --- | --- |
| `ui/screen-holds` | 2 |

**Turning the wheel over a stack sends one of it across, and turning it back brings one back.**

| Test | sent across | in the stack after |
| --- | --- | --- |
| `ui/screen-holds` | 1 | 3 |

**In creative the catalog is a screen of its own: its key opens and closes it, and buttons on the inventory and the cheats screen open it. In survival the inventory has no such button.** Checked by `ui/catalog`.

**The creative catalog offers every block and every ware there is, fluids and hidden blocks among them, but no block that is only a state another block is in, such as a lever that is on, and no ware that exists only with a compound in it.**

| Test | items offered | items there are | states among them | water taken |
| --- | --- | --- | --- | --- |
| `ui/catalog` | 242 | 282 | 36 | 81 |

**Every block and every ware has an icon that tells its kind.**

| Test | items | without one |
| --- | --- | --- |
| `ui/catalog` | 282 | 0 |

**What is put in the trash can be taken back out while the inventory is open.**

| Test | put in | taken back |
| --- | --- | --- |
| `ui/trash` | 81 | 81 |

**What is in the trash is destroyed by the button beside it, and by closing the inventory.**

| Test | left after the button | left after closing |
| --- | --- | --- |
| `ui/trash` | 0 | 0 |

**Opened, the new-world screen already has the default world picked at its normal start, and offers to start it; other worlds are folded away.**

| Test | start buttons | worlds shown before unfolding |
| --- | --- | --- |
| `ui/scenes` | 1 | 0 |

**A new world in survival may be any world and no scene.**

| Test | worlds listed | worlds registered | scenes listed |
| --- | --- | --- | --- |
| `ui/scenes` | 11 | 11 | 0 |

**A new world in creative may also be any scene that has a title.**

| Test | worlds listed | scenes listed | scenes with a title |
| --- | --- | --- | --- |
| `ui/scenes` | 11 | 22 | 22 |

**Picking a scene offers to start it, and starting it puts the player in that structure alone.**

| Test | buttons that start the scene |
| --- | --- |
| `ui/scenes` | 1 |

**A scene that takes choices offers every one of them on the new world screen, and the scene starts with the ones picked.**

| Test | choices offered | choices the scene has | picks the scene started with |
| --- | --- | --- | --- |
| `ui/scenes` | 15 | 15 | 4 |

**Nothing on the screens runs out of its place: at every size no text is cut off, nothing is drawn outside the window and no two controls overlap.**

| Test | screens measured | sizes each | that overran | places on the map | links on the map |
| --- | --- | --- | --- | --- | --- |
| `ui/fits` | 567 | 5 | 0 | 99 | 143 |

**The cheats screen's list of everything in Worlds fits: at every size, scrolled through to its end, no text is cut off, nothing is drawn outside the window and no two controls overlap.**

| Test | things listed | pages scrolled at all sizes | that overran |
| --- | --- | --- | --- |
| `ui/fits-sights` | 37 | 16 | 0 |

**The journal of a long game in Worlds fits with the places reached in it: at every size, scrolled through to its ends, no text is cut off, nothing is drawn outside the window and no two controls overlap.**

| Test | places reached | pages scrolled at all sizes | that overran |
| --- | --- | --- | --- |
| `ui/fits-sights` | 3 | 88 | 0 |

**Every page and quest of the guide names keys that exist, and every page that lists laws names a topic that has them.**

| Test | pages | quests | with a name that is nothing |
| --- | --- | --- | --- |
| `ui/guide` | 28 | 38 | 0 |

**The guide key opens the guide and closes it.** Checked by `ui/guide`.

**What can be made is listed first, then what was once possible, then what never was, which is still listed.**

| Test | recipes listed |
| --- | --- |
| `ui/craftable` | 6 |

**The inventory names the pickaxe the body mines with by its article, a before a consonant and an before a vowel: holding an iron pickaxe it reads You mine with an iron pickaxe.**

| Test | tools | named with the right article | first named wrong |
| --- | --- | --- | --- |
| `ui/tool-names` | 6 | 6 | |

**Every message is kept, not only the few shown at once.**

| Test | posted | kept | shown at once |
| --- | --- | --- | --- |
| `ui/chat` | 10 | 10 | 4 |

**The journal is one view that fits at every size: quests, what was noticed, earned and reached, and the messages, scrolled through to their ends.**

| Test | messages | pages scrolled at all sizes | that overran |
| --- | --- | --- | --- |
| `ui/chat` | 41 | 88 | 0 |

**The journal marks what is new since it was last opened, and only that: opened again with nothing new it marks nothing; one more thing noticed is marked, and the HUD says the journal has news until it is opened.**

| Test | marks with nothing new | marks with one thing noticed | new among the noticed |
| --- | --- | --- | --- |
| `ui/journal` | 0 | 30 | 1 |

**On a narrow window the journal's two columns stack in one scroll, which reaches everything without cutting a line; on a wide one they stand side by side.**

| Test | narrow width | scrolls to the end | lines cut or off the window |
| --- | --- | --- | --- |
| `ui/journal` | 400 | 40 | 0 |

**A logic block's screen, its lines, the wires it hears and sends on and how to write a line, fits at every size.**

| Test | that overran |
| --- | --- |
| `signals/typed` | 0 |

**The rules of a logic block fit at every size while each part of them is written.**

| Test | that overran |
| --- | --- |
| `signals/typed` | 0 |

**The circuit settings of a chest and of a pipe fit at every size.**

| Test | that overran |
| --- | --- |
| `signals/settings` | 0 |
| `signals/settings` | 0 |

**The cheats screen opens as a short list of sections, and unfolded they offer every movement mode, every perception preset, every circuit and every cheat.**

| Test | offered | expected |
| --- | --- | --- |
| `ui/cheats` | 37 | 37 |

**Two ways of seeing chosen on the cheats screen act together, and plain drops them all.**

| Test | field of view, both chosen | gravity, both chosen | field of view after plain |
| --- | --- | --- | --- |
| `ui/cheats` | 0.9 | -0.9 | 0 |

**The start of the world is always a mark, one that cannot be deleted. In creative the map offers to go to the chosen mark, and in survival it does not.**

| Test | buttons in creative | buttons in survival |
| --- | --- | --- |
| `ui/cheats` | 5 | 4 |

**Going to the start from the map puts the body back where the world started it.**

| Test | frame off by |
| --- | --- |
| `ui/cheats` | 0 |

**Going to a mark from the map in creative puts the body at the mark.**

| Test | frame off by |
| --- | --- |
| `ui/cheats` | 2.384e-07 |

**A clone can be named: what is typed after choosing to rename it becomes its name.**

| Test | name |
| --- | --- |
| `clone/open` | `dig` |

**The map with everything in the default world listed, and the cheats that open it, fit at every size.**

| Test | sizes each | that overran |
| --- | --- | --- |
| `creative/sights` | 5 | 0 |

**A map that fits opens at its full size: the library alone on the map, at 1280x720, is drawn unshrunk, as wide as its longest row, within the pane, and shows its rooms.**

| Test | card width | its longest row | pane width | zoom |
| --- | --- | --- | --- | --- |
| `areas/layout` | 233 | 233 | 837 | 1 |

**The map is a graph whose cards stay put: each place that holds rooms is a card, its rooms rows inside it in the order found and indented by how deep they lie, and a place found later takes a free cell beside the card of the place it was reached from, while every card already drawn keeps its cell.**

| Test | cards before | cards after | kept their cell | new card beside the library |
| --- | --- | --- | --- | --- |
| `areas/layout` | 2 | 3 | 2 | 1 |

**The map key opens the map and clears the note of something new on the HUD; the place the body is in is the one chosen.** Checked by `areas/view`.

**The map draws each crossing walked: between two cards as a line between the rows of its two places, leaving and entering each card at its edge and running through no other card, and between rooms of one card inside that card, from row to row in their indent; the way from the copy room back to the first place found, copy room, stacks, library, wild ground, stands out with nothing pressed; and a mark stands on the row of the place it was made in.**

| Test | crossings walked | lines drawn | inside one card | ending on their rows | segments through a card | lines of the way | mark on the copy room's row |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `areas/view` | 4 | 4 | 3 | 4 | 0 | 3 | 1 |

**On the map the movement and look keys move the choice to the nearest thing that way: up and down go through the rows of a card, right from a row to its mark and left back; and from the place the body is in every place and mark on the map is reached by those keys.**

| Test | places and marks | reached by keys |
| --- | --- | --- |
| `areas/view` | 7 | 7 |

**Enter shows the way from the place the body is in to the chosen place: chosen the library from the copy room, the way shown leads there.** Checked by `areas/view`.

**Each card, row and mark of the map is a click target where it is drawn: a click in the middle of each chooses its own place or mark.**

| Test | places and marks | click targets | chose their own |
| --- | --- | --- | --- |
| `areas/view` | 7 | 7 | 7 |

**The map moves under the mouse: dragged from a bare spot, every card follows the pointer, and the wheel zooms: turned back it draws the cards larger, and turned ahead again it draws them as they were.**

| Test | dragged across | dragged down | row width | zoomed in | zoomed back |
| --- | --- | --- | --- | --- | --- |
| `areas/view` | 30 | 20 | 227 | 268.6 | 227 |

**The map key closes the map again, and nothing new waits unseen.** Checked by `areas/view`.

**With a long history on the map, at 1280x720 and 640x360, every line leaves and enters its cards at the edges of its rows and none runs through a card, and every place and mark is reached by the movement keys.**

| Test | crossings | lines drawn at both sizes | ending on their rows' edges | segments through a card | places and marks | reached by keys |
| --- | --- | --- | --- | --- | --- | --- |
| `areas/lines` | 143 | 286 | 286 | 0 | 99 | 99 |

**The map is where marks are made: the map key opens it, space marks where the body stands, and the new mark appears at once on the row of the place it was made in and is the one chosen; made again after walking on, a second mark does the same.**

| Test | marks |
| --- | --- |
| `areas/marks` | 3 |

**The rename key names the chosen mark: typed and kept with Enter, the map stays open and the mark's chip on its card shows the name.**

| Test | name | chip shows the name |
| --- | --- | --- |
| `areas/marks` | `the oak by the start` | 1 |

**The remove key takes the chosen mark away: after one press the chosen one is gone and the other keeps its name and lead.**

| Test | marks after the press |
| --- | --- |
| `areas/marks` | 2 |

**Marks are made by mouse on the map: a click on Mark where you stand puts a mark on the row of the place the body is in and chooses it, and the close button closes the map.**

| Test | marks |
| --- | --- |
| `areas/marks-mouse` | 3 |

**A mark is chosen, led to and renamed by mouse: a click on its chip chooses it, its Show the way button leads the needle and shows the way, and its Rename button takes a typed name that the chip then shows.**

| Test | chosen | led | named |
| --- | --- | --- | --- |
| `areas/marks-mouse` | 1 | 1 | 1 |

**A mark is deleted by mouse: a click on its delete button takes it away, and the other marks stay.**

| Test | marks |
| --- | --- |
| `areas/marks-mouse` | 2 |

**A key reaches the game with the character it types, the character first: on the map the map key, space and the rename key type nothing into a name; the rename key opens the chosen mark's name empty, the letters typed after it are the name, and Enter keeps it.**

| Test | name kept | characters in the name as it opened |
| --- | --- | --- |
| `areas/rename-typed` | `oak` | 0 |

**A marker gives way to the eye and keeps its size from afar: standing where a mark was just made, every corner of its drawn box lies within five degrees of its center as seen from the eye; two units away the mark is drawn whole.**

| Test | mark stood on, degrees from center to corner | mark two units away, degrees | drawn whole there |
| --- | --- | --- | --- |
| `areas/mark-gives-way` | 4.993 | 0.8238 | 1 |

**At an altar the marks are chosen with the movement keys as on the map: opened with the start of the world chosen, the keys move the choice to the temple's mark and back.**

| Test | keys pressed to the temple's mark | reached it | came back |
| --- | --- | --- | --- |
| `votive/rules` | 2 | 1 | 1 |

### Screens: acted on by

- [Saves](#saves): What was ever possible to make is remembered, and it is in the save.
- [Saves](#saves): The messages are in the save: read back, the first says what it said.

## Mods

**Content names its own things without the mod's name, and templates, tables, colors, ranges, flags and guarded choices become plain attributes and links.**

| Test | problems |
| --- | --- |
| `content/language` | 0 |

**A number of one thing written into another's text is the number that thing has, and += adds to a text.** Checked by `content/language`.

**Content that extends what is not there, defines a thing twice, sets a field again without saying so, quotes a choice, uses a field its choice does not have, leaves out one it needs or names a number that is not there is reported.**

| Test | clean | absent | twice | again | replaced | quoted | unguarded | unmet | unnamed |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `content/language` | 0 | 1 | 1 | 1 | 0 | 1 | 1 | 1 | 1 |

**A mod can hear a block break and give the player an item in answer.**

| Test | given | item |
| --- | --- | --- |
| `content/hooks` | 1 | `game:charcoal` |

## Falling and the void

**In Worlds a body let go in the open under the crust below where the world starts comes to rest, on something that hangs there or on the bottom rock, and keeps everything it held.**

| Test | let go this far under the ground | came to rest this far under it | seconds falling | standing on |
| --- | --- | --- | --- | --- |
| `falls/worlds` | 3.631 | 5.849 | 1.664 | `base:lime-brick` |

**A world's ground does not hang over nothing: a body let go in the open under the crust falls, lands on rock where the world's bottom is, and keeps everything it held.**

| Test | let go this far under the ground | landed this far under it | the bottom | seconds falling | landed this far from spawn |
| --- | --- | --- | --- | --- | --- |
| `falls/bottom` | 1.548 | 11.19 | 11.24 | 3.104 | 11.24 |

**The open under the default world's crust is bounded below: past its deepest bottom the world is solid rock again.**

| Test | bottom (edges down) | placed this many edges below the ground | solid cells where the body is |
| --- | --- | --- | --- |
| `falls/default` | 17 | 30.08 | 1 |

**The abstract worlds' floors are not sheets over nothing: an edge under the floor there is rock.**

| Test | world | solid cells an edge under the floor |
| --- | --- | --- |
| `falls/terraces` | `terraces` | 1 |
| `falls/garden` | `garden` | 1 |
| `falls/trellis` | `trellis` | 1 |

**A canopy hangs over the land: a body that falls past its first deck and steers against its drift lands on the land.**

| Test | blocks fallen | seconds falling | landed on |
| --- | --- | --- | --- |
| `canopy/fall` | 85.75 | 6.048 | `base:grass` |

## Clones

**A clone's loop lasts a whole number of seconds: a recording is stood out to the next whole second, so clones on loops of different lengths meet again.**

| Test | seconds recorded | loop |
| --- | --- | --- |
| `clone/loop-seconds` | 1.3 | 2 |

**Making a first clone is one of the first things to do: a quest right after the first pickaxe is met when a recording becomes a clone.**

| Test | quest met before | clones made |
| --- | --- | --- |
| `clone/quest` | 0 | 1 |

**A copy of a copy places nothing, and a copy of that no longer walks, though it still jumps.**

| Test | second copy places | third copy walks | third copy jumps |
| --- | --- | --- | --- |
| `clone/copies` | 0 | 0 | 12 |

**The collating desk does nothing for fewer than three blank spools, and takes none of them.**

| Test | blank spools held |
| --- | --- |
| `library/collate` | 2 |

**Starting a recording does not move the body or slow it: it goes on from where it is at the speed it had.**

| Test | moved | speed before | speed after |
| --- | --- | --- | --- |
| `clone/walk` | 0 | 0.2039 | 0.2039 |

**A clone does what was recorded, through the same physics: at the end of its loop, stood out to a whole second, it stands where the player came to stand after the recording stopped, and then it starts over where the recording began, its first frame taking it where the player's first frame took the player.**

| Test | frames recorded | clone this far from where the player ended | after starting over, this far from the player's first frame |
| --- | --- | --- | --- |
| `clone/walk` | 125 | 0.0004883 | 0 |

**A clone plays at the pace it was recorded at, however many frames a second the game runs at.**

| Test | seconds waited | seconds played at twice the frames | seconds played at half the frames |
| --- | --- | --- | --- |
| `clone/pace` | 0.5 | 0.496 | 0.512 |

**A recording is made with empty hands, as its clone will start: what the player held is set aside while it is made and comes back when it ends, with whatever was gathered meanwhile.**

| Test | held before | held while recording | held after | gathered while recording |
| --- | --- | --- | --- | --- |
| `clone/inventory` | 5 | 0 | 5 | 1 |

**A recording is as long as the player makes it: it goes on until the record key is pressed again, and the clone's loop is that long, stood out to the next whole second.**

| Test | seconds recorded | seconds the clone loops over |
| --- | --- | --- |
| `clone/unlimited` | 300 | 301 |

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
| `clone/open` | 81 |

**A recording can be kept on a spool: recording while holding a blank spool writes it onto the spool and starts no clone, and setting that spool down starts a clone there.**

| Test | recordings written | clones before the spool was set down | after |
| --- | --- | --- | --- |
| `clone/spool` | 1 | 0 | 1 |

**A clone started from a spool begins as far to the side of the spool's middle as the recording began from its cell's, so a path is replayed from where in the cell it was walked.**

| Test | recorded this far from a cell's middle | begun this far from the spool's |
| --- | --- | --- |
| `clone/spool` | 0.0254 | 0.02539 |

**Picking a recorded spool up again stops its clone and keeps the recording: breaking one that was set down ends the clone it started and gives back the recorded spool, not a blank one.**

| Test | recorded spools in hand before | after breaking it | clones after |
| --- | --- | --- | --- |
| `clone/spool` | 1 | 2 | 0 |

**A clone that breaks a recorded spool keeps it with its recording, and the clone that spool had started stops, as when the player breaks it.**

| Test | recorded spools the clone holds | clones left |
| --- | --- | --- |
| `clone/breaks-spool` | 1 | 1 |

**A recording is made with your tools and what you wear and nothing else you carry, and if none of them is used all of it is where it was afterwards and the clone has none of it.**

| Test | given to the clone |
| --- | --- |
| `clone/tools` | 0 |

**A pickaxe that broke a block in a recording goes from you to the clone that repeats it, and the tools that did nothing stay with you.**

| Test | pickaxes left with you | pickaxes the clone has |
| --- | --- | --- |
| `clone/tools` | 0 | 1 |

**A tool a clone was given comes back when the clone is deleted.**

| Test | pickaxes |
| --- | --- |
| `clone/tools` | 1 |

**A spool remembers which tools were used, through a save, and holds none itself: they go from whoever sets it down to the clone it starts.**

| Test | tools remembered | pickaxes left with you |
| --- | --- | --- |
| `clone/tools` | 1 | 0 |

**Starting the same recording again without the tool it used makes no second one: the clone starts without.**

| Test | pickaxes the second clone has |
| --- | --- |
| `clone/tools` | 0 |

**A spool that was part of a place as it was made is somebody's recording: broken, it comes away written, where one you set down blank comes back blank.**

| Test | written spools carried from three found |
| --- | --- |
| `systems/found-spools` | 3 |

**A found walk plays where it is set down, and a found copy of a copy of a copy only jumps on the spot.**

| Test | how far the walk carried its clone | how far the worn copy's clone strayed | fastest it rose |
| --- | --- | --- | --- |
| `systems/found-spools` | 0.3308 | 5.084e-08 | 0.4949 |

### Clones: acts on

[Plants](#plants): **A clone's cut of a manyhead's bud counts as the player's: replaying a tape that holds the break key on a bud, the clone harvests it with genes into its own inventory, and a growing time later two limbs with buds stand where it was.**

| Test | steps until the clone's cut | buds at the new limbs' ends a growing time later | seconds watched |
| --- | --- | --- | --- |
| `plant/void-manyhead-clone` | 20 | 2 | 242 |

[Mining and placing](#mining-and-placing): **A clone repeats a use: a recording in which a lever was used once turns it once each time the clone goes through it.**

| Test | times through the recording | turns seen | on when recording ended | clones | uses in the recording |
| --- | --- | --- | --- | --- | --- |
| `use/clone` | 4 | 4 | 1 | 1 | 1 |

[Ground and gravity](#ground-and-gravity): **A spool copied from a spool keeps the walk and loses the conditions: the copy has the same steps, jumps and placing, and no longer says what weight it was made at.**

| Test | frames walking | frames jumping | blocks placed |
| --- | --- | --- | --- |
| `clone/copies` | 12 | 12 | 1 |

[Mining and placing](#mining-and-placing): **A block a clone set down is tagged as that clone's.**

| Test | blocks tagged to the clone | the tag |
| --- | --- | --- |
| `tags/reader` | 1 | `Placed by clone 1, 2 s into this world.` |

### Clones: acted on by

- [Saves](#saves): A save keeps every clone: its name, what it holds, where it starts and every frame of its recording.
- [Built worlds](#built-worlds): A spool collated at the desk at the end of the library loses nothing: the copy keeps the weight, the placed blocks, the walk and the count of earlier copies of the spool it was read from, for three blank spools.
- [Ground and gravity](#ground-and-gravity): A spool says what weight its recording was made at.
- [Ground and gravity](#ground-and-gravity): A clone replays under the weight where it plays: a jump recorded where weight is heavy goes higher where it is light.
- [Saves](#saves): A game saved in the middle of a recording comes back with everything the player held, both what was set aside and what was gathered.
- [Plants](#plants): A clone places living blocks with their genes: what it set down comes back the same strain.
- [Signals](#signals): A spool set to play only while signaled stops its clone where it is when the signal drops, and goes on from there when it returns; one set to always loop needs no signal.
- [Signals](#signals): A spool set to need a signal for each loop finishes the loop it is in without one, waits at the start for the next signal, through a save, and then plays that loop to its end.
- [The body](#the-body): A spool records what was in the body when the recording began, beside the weight.
- [The body](#the-body): A clone started from a spool stands on hidden blocks only if whoever sets it down hands it a dose of each compound the recording had taken: without one its body is plain, with one the dose goes to the clone.
- [Ground and gravity](#ground-and-gravity): A found spool wound at another weight starts no clone where the weight is not within a tenth of it.

## Signals

**A logic block makes its signals out of those on the wires touching it and puts them on the wires touching it, a line seeing what the lines above it made, and several signals share one network.**

| Test | lever off | lever on | made from what a line made |
| --- | --- | --- | --- |
| `signals/logic` | 2 | 3 | 9 |

**A lamp lights and a door opens while the condition written on it holds.** Checked by `signals/logic`.

**When the condition no longer holds the lamp goes dark and the door closes.** Checked by `signals/logic`.

**What several blocks give a network is added up.**

| Test | two levers and 2 |
| --- | --- |
| `signals/logic` | 4 |

**Taking a block out of the line cuts it.** Checked by `signals/logic`.

**A name a logic block makes is its own and reads what it made the tick before, not the wire it also hears it on: adding one each time, it counts sixty a second.**

| Test | counted | seconds |
| --- | --- | --- |
| `signals/counter` | 120 | 2 |

**A line that is not understood makes nothing.** Checked by `signals/counter`.

**A display shows the digit it was told to of the number it was told to, blank before a number and a minus sign in front of one below zero.**

| Test | first | then |
| --- | --- | --- |
| `signals/display` | 42 | -57 |

**A display gives back a blank display whatever it shows.** Checked by `signals/display`.

**A counter written in the circuit language is built out of logic blocks, wires, displays and a lever, and step for step it holds what the source says.**

| Test | steps | values that differ | counted to |
| --- | --- | --- | --- |
| `circuits/counter` | 14 | 0 | 11 |

**A maker of random numbers written in the circuit language draws the numbers its source says.**

| Test | steps | values that differ | the largest |
| --- | --- | --- | --- |
| `circuits/random` | 14 | 0 | 78 |

**A clock written in the circuit language carries from its seconds into its minutes as its source says.**

| Test | steps | values compared | that differ |
| --- | --- | --- | --- |
| `circuits/clock` | 66 | 198 | 0 |

**A computer written in the circuit language, with a program, a memory and a sum, runs in the game: step for step its registers and its memory hold what the source says.**

| Test | the largest number it showed | steps | values compared | that differ |
| --- | --- | --- | --- | --- |
| `circuits/computer` | 987 | 212 | 1696 | 0 |

**Every part of the circuit language means the same built as written: inputs turned while it runs, sums too long for one rule, tables, a memory written in two places, conditions and signs.**

| Test | steps | values compared | that differ |
| --- | --- | --- | --- |
| `circuits/every-part` | 120 | 840 | 0 |

**A circuit with a memory of ninety words is built in one chunk and still holds what its source says.**

| Test | logic blocks | steps | values that differ |
| --- | --- | --- | --- |
| `circuits/big` | 63 | 12 | 0 |

**A mistake in the source of a circuit is told with the line it is on, and nothing is built.**

| Test | mistakes | told on their line |
| --- | --- | --- |
| `circuits/mistakes` | 9 | 9 |

**Wires with different lines on them that touch do not share signals.**

| Test | on the wire given a lever | on the other wire beside it |
| --- | --- | --- |
| `signals/colors` | 1 | 0 |

**A logic block hears and sends on every kind of wire touching it until it is told otherwise; hearing thin and sending only on dotted, it carries a signal one way, and what is given on the dotted wire does not reach the thin one through it.**

| Test | on thin and dotted while it hears and sends on both | on dotted | back on thin | a on thin with a second lever on dotted |
| --- | --- | --- | --- | --- |
| `signals/colors` | 2 | 1 | 0 | 1 |

**A rule sends its value only while its condition is true, and nothing otherwise.**

| Test | while true | while not |
| --- | --- | --- |
| `signals/typed` | 5 | 0 |

**Lines typed on a logic block's screen are read as arithmetic is written: * before +, brackets first, comparisons before not, and before or, and a line that is not finished makes nothing.**

| Test | from b = 1 + a * 3 | from c = (1 + a) * 3 | from d = c > 2 and b < 2 or a | from e = not c > 2 | from f = a + |
| --- | --- | --- | --- | --- | --- |
| `signals/typed` | 4 | 6 | 1 | 0 | 0 |

**A chest told to read out what it holds gives it to the wires touching it, of every kind.**

| Test | held | on the thin wire | on the thick wire |
| --- | --- | --- | --- |
| `signals/settings` | 8 | 8 | 8 |

**A block told not to send on a kind of wire sends nothing on it.**

| Test | on the thick wire |
| --- | --- |
| `signals/settings` | 0 |

**A pipe told to read out each item as it passes gives one tick of signal for each.**

| Test | items | steps a signal was seen on |
| --- | --- | --- |
| `signals/settings` | 5 | 5 |

**The mark on a wire runs to each side where a wire of its kind lies beside it: none alone, then an end, a line, a T and a cross as the sides fill.**

| Test | alone | one beside it | two | three | four |
| --- | --- | --- | --- | --- | --- |
| `signals/marks` | 0 | 1 | 2 | 3 | 4 |

**The mark on a wire does not run to a wire of another kind.**

| Test | sides it runs to |
| --- | --- |
| `signals/marks` | 3 |

**The mark on a wire runs on into a logic block touching it, which hears and sends on it.**

| Test | sides it runs to |
| --- | --- |
| `signals/marks` | 4 |

**The marks on two wires meet across the border of a chunk, on every side of it.**

| Test | borders | crossed |
| --- | --- | --- |
| `signals/marks` | 6 | 6 |

### Signals: acts on

[Pipes](#pipes): **A tally on a chest and a condition on its outlet keep the chest at a set number, and everything else waits.**

| Test | in the chest | in the pipes | left behind |
| --- | --- | --- | --- |
| `pipes/carry` | 8 | 3 | 14 |

[Clones](#clones): **A spool set to play only while signaled stops its clone where it is when the signal drops, and goes on from there when it returns; one set to always loop needs no signal.**

| Test | frame when the signal dropped | frame after waiting |
| --- | --- | --- |
| `clone/spool-modes` | 52 | 52 |

[Clones](#clones): **A spool set to need a signal for each loop finishes the loop it is in without one, waits at the start for the next signal, through a save, and then plays that loop to its end.**

| Test | frames into the loop when the signal dropped | frame after it ended |
| --- | --- | --- |
| `clone/spool-modes` | 29 | 0 |

[The body](#the-body): **A loaded drip feeds the blood of a body beside it only while its signal holds, and then keeps the level of its compound between the two ends of its band.**

| Test | level before the signal | lowest level held | highest level held |
| --- | --- | --- | --- |
| `systems/drip` | 0 | 0.4018 | 0.5973 |

[The body](#the-body): **With the signal off the drip stops, and the level falls out of the band for as long as the break lasts.**

| Test | level after a minute and a half off |
| --- | --- |
| `systems/drip` | 0 |

### Signals: acted on by

- [Built worlds](#built-worlds): Now and then a mast stands on a Monu's highest plateau, too narrow to stand in, and its circuit works: its lever sets it counting seconds on its displays, and turning it off clears the count.
- [Saves](#saves): Signal blocks and what is written on them are in the save.
- [The loaded world](#the-loaded-world): A machine whose place is not loaded stands still and forgets nothing: a counter left far behind has not counted, and goes on from where it was when its place is loaded again.
- [Saves](#saves): What a block reads out and the kinds of wire it hears and sends on are in the save.
- [Built worlds](#built-worlds): The circuit in a power room of the Ship is an ordinary one: its lever lights the lamps wired to it and puts them out again.

## Pipes

**A pipe with a condition carries nothing while it does not hold, by the kinds of wire it was told to hear, and only the item it was told to let in.**

| Test | in the far chest while shut | while open | of another item |
| --- | --- | --- | --- |
| `signals/settings` | 8 | 13 | 0 |

**A chest with a condition on taking is given nothing while it does not hold.**

| Test | held before | held after |
| --- | --- | --- |
| `signals/settings` | 13 | 13 |

**A better pipe carries faster: an item takes a fifth of a second through each pipe, half that through an iron pipe and a quarter through a steel one.**

| Test | pipes in line | seconds through plain pipes | through iron pipes | through steel pipes |
| --- | --- | --- | --- | --- |
| `pipes/faster` | 5 | 1 | 0.5 | 0.25 |

**An inlet takes items out of a chest one at a time, pipes carry them and an outlet puts them into another chest, and none is lost.**

| Test | put in | came out |
| --- | --- | --- |
| `pipes/carry` | 5 | 5 |

**An inlet told what to move moves only that.** Checked by `pipes/carry`.

**An item in a pipe is shown on its way from the block it came out of, further along the longer it has been there.**

| Test | times seen on its way |
| --- | --- |
| `pipes/carry` | 7 |

**Breaking a pipe gives back the pipe and what was in it.** Checked by `pipes/carry`.

**An inlet beside a chest found in the world, never opened, takes out what was in it.**

| Test | items carried into the other chest |
| --- | --- |
| `pipes/found-chest` | 1 |

### Pipes: acted on by

- [Signals](#signals): A tally on a chest and a condition on its outlet keep the chest at a set number, and everything else waits.
- [Saves](#saves): Items on their way through pipes are in the save.

## Gaps

These tests state no law: `api`, `base/containers`, `base/pool`, `structure/far-pen-stroke`, `mesh/restored`, `mesh/relaid`, `far/rock`, `tilt/unloaded-clone`, `areas/rooms-forgotten`.
