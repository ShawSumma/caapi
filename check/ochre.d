module check.ochre;

import core.stdc.math : fabs;
import core.stdc.stdlib : free, malloc;
import base.maybe : Maybe;
import check.claims : Measure, Topic, claim, link;
import check.clockworks : cutLens, risingLens;
import check.moon : MONU_CAVE_RINGS, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES, MOON_SOUNDING_REACH, MOON_SOUNDING_STRIDES, MoonWalker, TEMPLE_SEARCH_APART, TEMPLE_SEARCH_RINGS, nearestAtHeight, ontoMoon, ontoMoonUnder, shiftedIn, walkMoon;
import check.recipes : gliderRecipe, kickFrame, recipeOf, secondsOf;
import check.script : Script, degrees;
import check.shippaths : SHIP_HEAVY, SHIP_LIGHT, ShipFoot, enterShip, middleArmBeyond, trunkUpFrom;
import walk = check.walk : apartOn;
import client.hosting : probeRelief;
import base.units : Angle, Length;
import base.vector3 : Vec3, magnitude, rejectAlong, scaled;
import client.sights : ensureSpot, firstCorner, nearestBlock;
import client.world : Placement;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.material : Material, isOccluding;
import common.node : cellIndex;
import common.position : Position;
import common.worldgen.climatehere : ensurePlaneHeight;
import common.worldgen.gravity : ensureGravityAt;
import common.worldgen.horospheres : HorosphereId, edgeOf;
import common.worldgen.lineage : Lineage;
import common.worldgen.site : SitePart, Spot, Turn;
import common.worldgen.structure : SiteFrame, edgeCells, ensureSiteHash, siteOf, turnSite;
import geometry.cube : Cell, DIRECTIONS, Direction;
import geometry.lorentz : Shift = Motion;
import lorentz = geometry.lorentz;
import plugins.chests.storage : chestAt, ensureChest;
import plugins.controls.bindings : Rules;
import plugins.controls.keys : Key;
import plugins.crafting.crafting : stationOf;
import plugins.crafting.crafts : cancelCraft, craft;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.crafting.items : Item, itemOf;
import plugins.map.beacons : Beacon, sightingOfPosition;
import plugins.mining.around : BlockSpot, spotAt;
import plugins.pharmacology.breeding : mixtureOf;
import plugins.pharmacology.harvest : wildGenesAt;
import plugins.pharmacology.state : pharmacy;
import plugins.session.game : Held;
import plugins.ship.arches : isArchSeed;

enum uint MOST_WAY_CELLS = 16384;
enum uint WAY_DROP_CELLS = 3;
enum uint WAY_STRIDES = 60;
enum uint WAY_STALE_STRIDES = 5;
enum float WAY_NEAR_BLOCKS = 0.45f;
enum double WAY_STRIDE_SECONDS = 0.1;
enum double WAY_HOP_SECONDS = 0.5;
enum float WAY_LOADED = 2.3f;
enum float WAY_ARRIVED_BLOCKS = 2;

struct WayCell {
    Placement at;
    uint from;
    float over = 0;
}

struct Ways {
    WayCell* cells;
    size_t count;

    bool has(Placement at) const {
        size_t index = 0;
        while (index < count && cells[index].at != at) {
            index += 1;
        }
        return index < count;
    }

    void add(Placement at, uint from, float over) {
        if (count < MOST_WAY_CELLS && !has(at)) {
            cells[count] = WayCell(at, from, over);
            count += 1;
        }
    }
}

Position centerOf(ref Script world, Placement at) {
    ubyte dimension = world.game.world.graph.layout.dimension;
    return Position(at.chunk.node, lorentz.Motion!float.shiftTo(world.game.blockCenter(at.chunk, cast(uint) cellIndex(dimension, at.coords.x, at.coords.y, at.coords.z))));
}

float overOf(ref Script world, HorosphereId moon, Placement at) {
    return world.game.world.graph.view.ensurePlaneHeight(moon, centerOf(world, at));
}

bool isOpenCell(ref Script world, Placement at) {
    ubyte dimension = world.game.world.graph.layout.dimension;
    Maybe!Material held = world.game.materialAt(at.chunk, cast(uint) cellIndex(dimension, at.coords.x, at.coords.y, at.coords.z));
    return held.exists && !world.game.loaded.materials.isOccluding(held.value);
}

Maybe!Placement besideCell(ref Script world, Placement at, Direction direction) {
    Maybe!Held held = world.game.heldBeside(at, direction);
    if (held.exists) {
        return Maybe!Placement.of(held.value.at);
    } else {
        return Maybe!Placement.init;
    }
}

Maybe!Placement vertically(ref Script world, HorosphereId moon, Placement at, float sign) {
    Maybe!Placement best;
    float most = 0;
    foreach (direction; DIRECTIONS) {
        Maybe!Placement next = besideCell(world, at, direction);
        if (next.exists) {
            float over = sign * overOf(world, moon, next.value);
            if (!best.exists || over > most) {
                best = next;
                most = over;
            }
        }
    }
    return best;
}

bool isStandable(ref Script world, HorosphereId moon, Placement at) {
    Maybe!Placement under = vertically(world, moon, at, -1);
    Maybe!Placement over = vertically(world, moon, at, 1);
    return isOpenCell(world, at) && under.exists && !isOpenCell(world, under.value) && over.exists && isOpenCell(world, over.value);
}

Placement landedFrom(ref Script world, HorosphereId moon, Placement from) {
    Placement landed = from;
    Maybe!Placement under = vertically(world, moon, landed, -1);
    uint drops = 0;
    while (drops < WAY_DROP_CELLS && under.exists && isOpenCell(world, under.value)) {
        landed = under.value;
        under = vertically(world, moon, landed, -1);
        drops += 1;
    }
    return landed;
}

void findWays(ref Script world, HorosphereId moon, Placement start, ref Ways ways) {
    float block = world.game.blockLength().value;
    ways.add(start, 0, overOf(world, moon, start));
    size_t head = 0;
    while (head < ways.count) {
        WayCell from = ways.cells[head];
        foreach (direction; DIRECTIONS) {
            Maybe!Placement next = besideCell(world, from.at, direction);
            if (next.exists && fabs(overOf(world, moon, next.value) - from.over) < block / 2 && apartOn(world, centerOf(world, next.value), centerOf(world, start)) < WAY_LOADED) {
                if (isOpenCell(world, next.value)) {
                    Placement landed = landedFrom(world, moon, next.value);
                    if (isStandable(world, moon, landed)) {
                        ways.add(landed, cast(uint) head, overOf(world, moon, landed));
                    }
                } else {
                    Maybe!Placement raised = vertically(world, moon, next.value, 1);
                    Maybe!Placement head1 = vertically(world, moon, from.at, 1);
                    if (raised.exists && head1.exists && isStandable(world, moon, raised.value) && vertically(world, moon, head1.value, 1).exists && isOpenCell(world, vertically(world, moon, head1.value, 1).value)) {
                        ways.add(raised.value, cast(uint) head, overOf(world, moon, raised.value));
                    }
                }
            }
        }
        head += 1;
    }
}

uint hopsAlong(ref Script world, Placement toward) {
    float block = world.game.blockLength().value;
    Position target = centerOf(world, toward);
    float nearest = float.infinity;
    uint stale = 0;
    uint strides = 0;
    uint hops = 0;
    float apart = world.game.sightingOfPosition(target).direction.rejectAlong(world.game.camera.viewUp).magnitude;
    while (!world.isFailed && strides < WAY_STRIDES && apart > WAY_NEAR_BLOCKS * block) {
        world.game.camera.turn(world.game.yawToward(world.game.sightingOfPosition(target).direction.rejectAlong(world.game.camera.viewUp)), Angle(0));
        world.game.updateView();
        if (stale > WAY_STALE_STRIDES && world.isOnGround()) {
            world.hold(Key.forward);
            world.press(WAY_STRIDE_SECONDS, Key.jump);
            world.wait(WAY_HOP_SECONDS);
            world.release(Key.forward);
            stale = 0;
            hops += 1;
        } else {
            world.press(WAY_STRIDE_SECONDS, Key.forward);
        }
        apart = world.game.sightingOfPosition(target).direction.rejectAlong(world.game.camera.viewUp).magnitude;
        if (apart < nearest - block / 20) {
            nearest = apart;
            stale = 0;
        } else {
            stale += 1;
        }
        strides += 1;
    }
    return hops;
}

enum float TOWER_SEARCH_CELLS = 5;
enum uint TOWER_SEARCH_PLACES = 24;
enum int TOWER_TOP_BLOCKS = 7;
enum int TOWER_ROOF_BLOCKS = 5;
enum int TOWER_MOST_BLOCKS = 80;

bool isSolidAt(ref Script world, Position at) {
    world.game.generateWithin(at, Length(MOON_SOUNDING_REACH * world.game.blockLength().value));
    Maybe!Material held = walk.generatedAt(world, at);
    return held.exists && held.value != Material.none;
}

int towerFloorUnder(ref Script world, Position top, Vec3!float up) {
    float block = world.game.blockLength().value;
    int down = TOWER_TOP_BLOCKS;
    while (down < TOWER_MOST_BLOCKS && !(isSolidAt(world, shiftedIn(world, top, up.scaled(-down * block))) && isSolidAt(world, shiftedIn(world, top, up.scaled(-(down + 1) * block))) && isSolidAt(world, shiftedIn(world, top, up.scaled(-(down + 2) * block))))) {
        down += 1;
    }
    return down;
}

struct FoundTower {
    MoonWalker walker;
    Maybe!Position top;
    uint places;
    int floorDown;
}

FoundTower findOchreTower(ref Script world) {
    FoundTower found;
    found.walker = ontoMoon(world, SHIP_LIGHT);
    if (!world.isFailed) {
        walkMoon(world, found.walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        float edges = TOWER_SEARCH_CELLS / edgeCells(world.game.world.graph.layout.dimension);
        while (!found.top.exists && found.places < TOWER_SEARCH_PLACES) {
            walkMoon(world, found.walker, TEMPLE_SEARCH_APART, MOON_SOUNDING_STRIDES);
            found.top = nearestAtHeight(world, found.walker, edges, world.content.laid.ship.roofChest, TEMPLE_SEARCH_RINGS);
            found.places += 1;
        }
    }
    world.check(found.top.exists, "no chest on a tower's roof found from %u places on the Ochre", found.places);
    return found;
}

FoundTower enterOchreTower(ref Script world) {
    FoundTower found = findOchreTower(world);
    if (!world.isFailed) {
        float block = world.game.blockLength().value;
        Vec3!float up = world.game.world.graph.ensureGravityAt(found.top.value).up;
        found.floorDown = towerFloorUnder(world, found.top.value, up);
        world.game.rules = Rules.survival;
        world.game.placeAt(shiftedIn(world, found.top.value, up.scaled(-(found.floorDown - 2) * block)), Length(0));
        world.mode(MovementMode.walk);
        world.wait(walk.LANDING_SECONDS);
    }
    return found;
}

void ochreTowerStair(ref Script world) {
    FoundTower found = enterOchreTower(world);
    HorosphereId moon = found.walker.moon;
    Maybe!BlockSpot under = spotAt(world.game, world.game.characterState.position);
    world.check(under.exists, "no cell where the body stands in the tower");
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        ubyte dimension = graph.layout.dimension;
        float block = world.game.blockLength().value;
        world.game.generateWithin(world.game.characterState.position, Length(WAY_LOADED));
        uint cell = under.value.cell;
        Placement start = landedFrom(world, moon, Placement(under.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension)))));
        Ways ways;
        ways.cells = cast(WayCell*) malloc(MOST_WAY_CELLS * WayCell.sizeof);
        findWays(world, moon, start, ways);
        uint highest = 0;
        foreach (index; 0 .. ways.count) {
            if (ways.cells[index].over > ways.cells[highest].over) {
                highest = cast(uint) index;
            }
        }
        float rise = (ways.cells[highest].over - ways.cells[0].over) / block;
        float roof = found.floorDown - TOWER_ROOF_BLOCKS;
        world.claim(Topic.structures, "An Ochre tower's stair joins up: from the ground floor a way leads to the roof by cells a body can stand in, each a step sideways, one cell up or a short drop from the last.", rise > roof - WAY_ARRIVED_BLOCKS, Measure.of("places searched from", found.places), Measure.of("blocks from ground floor to roof", roof), Measure.of("blocks the way rises", rise), Measure.of("cells a body can reach", ways.count));
        uint[MOST_WAY_CELLS / 8] way;
        uint length = 0;
        uint at = highest;
        while (at != 0 && length < way.length) {
            way[length] = at;
            length += 1;
            at = ways.cells[at].from;
        }
        float started = graph.view.ensurePlaneHeight(moon, world.game.characterState.position);
        uint hops = 0;
        uint step = length;
        while (step > 0 && !world.isFailed) {
            step -= 1;
            hops += hopsAlong(world, ways.cells[way[step]].at);
        }
        world.wait(walk.SETTLE_SECONDS);
        float climbed = (graph.view.ensurePlaneHeight(moon, world.game.characterState.position) - started) / block;
        const(char)[] floor = walk.nameOf(world, walk.lookBelow(world));
        world.claim(Topic.structures, "A body in survival walks that way up an Ochre tower, from the ground floor to the roof.", climbed > roof - WAY_ARRIVED_BLOCKS && world.isOnGround(), Measure.of("cells on the way", length), Measure.of("blocks climbed", climbed), Measure.of("hops", hops), Measure.of("standing on", floor));
        free(ways.cells);
    }
}

enum float OCHRE_HOLLOW_EDGES = -0.5f;
enum float OCHRE_GROTTO_EDGES = -2;

void ochreCaves(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT, ShipFoot.found);
    Maybe!Position lamp;
    Maybe!Position grotto;
    Maybe!Position slush;
    if (!world.isFailed) {
        walkMoon(world, walker, MOON_CLEAR_OF_TRUNK, MOON_CLEAR_STRIDES);
        lamp = nearestAtHeight(world, walker, OCHRE_HOLLOW_EDGES, world.base.sunlight, MONU_CAVE_RINGS);
        grotto = nearestAtHeight(world, walker, OCHRE_GROTTO_EDGES, world.base.limestone, MONU_CAVE_RINGS);
        slush = nearestAtHeight(world, walker, OCHRE_HOLLOW_EDGES, world.base.iceSlush, MONU_CAVE_RINGS);
    }
    world.claim(Topic.structures, "An Ochre has caves of its own: under its ground its hollows are lit by sunlight, deeper down its grottos are walled in limestone, and none of the ice slush of the starting ground's upper caves lies in them.", lamp.exists && grotto.exists && !slush.exists, Measure.of("hops searched", MONU_CAVE_RINGS), Measure.of("sunlight found half an edge down", lamp.exists), Measure.of("limestone found two edges down", grotto.exists), Measure.of("ice slush found", slush.exists));
}

enum float RING_SEARCH_EDGES = 1;
enum uint RING_SEARCH_RINGS = 6;

enum double AURORA_SLACK_SECONDS = 0.5;

void anvilBeside(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Position body = world.game.characterState.position;
    float block = world.game.blockLength().value;
    Position under = (*graph).ensureNormalized(Position(body.node, body.local * Shift!float.shift(Vec3!float(0, -2 * block, 0))));
    Maybe!BlockSpot spot = spotAt(world.game, under);
    Material anvil = world.blocks.anvil;
    if (spot.exists) {
        uint cell = spot.value.cell;
        ubyte dimension = graph.layout.dimension;
        world.game.world.setVoxel(spot.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension))), anvil);
        world.game.usedStations.reach(world.game.crafting.stationOf(anvil).value.id) =Maybe!Beacon.of(Beacon(spot.value.chunk, cell));
    }
}

uint lensesMadeAt(ref Script world, Position at) {
    Item lens = risingLens(world);
    world.game.mode = MovementMode.noclip;
    world.game.placeAt(at, Length(0));
    anvilBeside(world);
    world.game.inventory = Inventory.init;
    world.game.store(Stack(itemOf(world.base.glass), 3));
    world.game.store(Stack(world.wares.ironBar, 1));
    world.game.craft(cutLens(world));
    world.wait(secondsOf(world, cutLens(world)) + AURORA_SLACK_SECONDS);
    uint made = world.game.inventory.countOf(lens);
    while (world.game.crafts.length > 0) {
        world.game.cancelCraft(0);
    }
    return made;
}

void moonRings(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_HEAVY);
    Maybe!Position light;
    uint places = 0;
    while (!world.isFailed && !light.exists && places < TOWER_SEARCH_PLACES) {
        walkMoon(world, walker, TEMPLE_SEARCH_APART, MOON_CLEAR_STRIDES);
        light = nearestAtHeight(world, walker, RING_SEARCH_EDGES, world.content.laid.ship.oxygenAurora, RING_SEARCH_RINGS);
        places += 1;
    }
    float height = 0;
    uint inside = 0;
    uint outside = 0;
    if (light.exists) {
        height = world.game.world.graph.view.ensurePlaneHeight(walker.moon, light.value) / world.game.world.graph.view.edgeOf();
        world.game.rules = Rules.survival;
        inside = lensesMadeAt(world, light.value);
        outside = lensesMadeAt(world, walker.at);
    }
    world.claim(Topic.structures, "Aurora hangs in a Monu's sky: searched from an edge up, aurora is found more than an edge over the ground plane.", light.exists && height > 1, Measure.of("hops searched", RING_SEARCH_RINGS), Measure.of("places searched from, two units apart", places),Measure.of("aurora found", light.exists), Measure.of("its height in edges", height));
    world.link(Topic.structures, Topic.crafting, "A lens is cut from plain glass at an anvil and only inside aurora: with the body in the light and an anvil beside it, three glass and an iron bar become a lens, and with an anvil beside it on the ground under the light the same work waits and makes none.", inside == 1 && outside == 0, Measure.of("lenses made in the aurora", inside), Measure.of("made on the ground", outside));
}

void ochreKickFrame(ref Script world) {
    FoundTower tower = findOchreTower(world);
    if (!world.isFailed) {
        float height = world.game.world.graph.view.ensurePlaneHeight(tower.walker.moon, tower.top.value) / world.game.world.graph.view.edgeOf();
        BlockSpot spot = spotAt(world.game, tower.top.value).value;
        ensureChest(world.game, spot, world.content.laid.ship.roofChest);
        uint held = world.game.chests.ptr[chestAt(world.game, spot).value].held.countOf(kickFrame(world));
        world.claim(Topic.structures, "Kick-frames lie in chests on the roofs of Ochre's towers: over the first tower found, one lies more than an edge over the ground plane.", held == 1 && height > 1, Measure.of("places searched from", tower.places), Measure.of("kick-frames in the chest", held), Measure.of("its height in edges", height));
    }
}

enum uint GLIDERS_MADE = 2;

void glidersMade(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    anvilBeside(world);
    world.game.rules = Rules.survival;
    world.game.inventory = Inventory.init;
    world.game.store(Stack(itemOf(world.base.woodPlanks), 9 * GLIDERS_MADE));
    world.game.store(Stack(world.wares.ironBar, 3 * GLIDERS_MADE));
    world.game.store(Stack(itemOf(world.base.carpet), 3 * GLIDERS_MADE));
    uint strapping = gliderRecipe(world);
    uint framing = recipeOf(world, kickFrame(world), itemOf(world.base.woodPlanks));
    uint queued = 0;
    foreach (_; 0 .. GLIDERS_MADE) {
        if (world.game.craft(strapping)) {
            queued += 1;
        }
        world.wait(secondsOf(world, framing) + secondsOf(world, strapping) + AURORA_SLACK_SECONDS);
    }
    uint gliders = world.game.inventory.countOf(world.wares.glider);
    world.claim(Topic.crafting, "A glider can be made as often as its materials allow, with no moon walked on: at an anvil planks and iron bars make a kick-frame, and carpet makes that into a glider.", queued == GLIDERS_MADE && gliders == GLIDERS_MADE, Measure.of("gliders asked for and queued", queued), Measure.of("gliders held", gliders));
}

enum uint GROVE_CORNERS = 3000;
enum int GROVE_CREST = 24;
enum int LEAST_CREST = 12;

struct Grove {
    SiteFrame up;
    float relief = 0;
    bool found;
}

Grove findGrove(ref Script world) {
    MoonWalker walker = ontoMoon(world, SHIP_LIGHT);
    Grove made;
    if (!world.isFailed) {
        Graph* graph = &world.game.world.graph;
        bool isDrySeed(SiteFrame corner) {
            return isArchSeed(graph.view.ensureSiteHash(corner, SitePart.vertex)) && graph.view.probeRelief(siteOf(corner), walker.moon) > 1;
        }
        Maybe!SiteFrame seed = firstCorner!isDrySeed(*graph, graph.horospheres.horosphere(walker.moon).foot, GROVE_CORNERS);
        world.check(seed.exists, "no grove of arches grows within %u vertices of an Ochre's foot", GROVE_CORNERS);
        if (seed.exists) {
            made = Grove(graph.view.turnSite(seed.value, Turn.pitchUp), cast(float) graph.view.probeRelief(siteOf(seed.value), walker.moon), true);
        }
    }
    return made;
}

void ochreArches(ref Script world) {
    Grove grove = findGrove(world);
    if (grove.found) {
        Material wood = world.base.oakLog;
        int highest = 0;
        foreach (up; 0 .. GROVE_CREST) {
            Position at = world.game.world.graph.ensureSpot(grove.up, Spot(0, 0, grove.relief + up));
            Length reach = Length(GROVE_CREST * world.game.blockLength().value);
            world.game.generateWithin(at, reach);
            if (nearestBlock(world.game.world.graph, at, wood, reach).exists) {
                highest = up;
            }
        }
        Position foot = world.game.world.graph.ensureSpot(grove.up, Spot(0, 0, grove.relief));
        bool rooted = nearestBlock(world.game.world.graph, foot, wood, Length(LEAST_CREST / 2 * world.game.blockLength().value)).exists;
        world.claim(Topic.structures, "Groves of great limbs grow on Ochre: a limb comes out of the ground there and arches high over it.", rooted && highest >= LEAST_CREST, Measure.of("wood at the grove's middle", rooted), Measure.of("blocks up with wood near", highest));
    }
}

enum uint BLOOM_RINGS = 4;

void moonBlooms(ref Script world) {
    enterShip(world);
    MoonWalker walker = ontoMoonUnder(world, trunkUpFrom(world, middleArmBeyond(world, ShipFoot.scene)));
    if (!world.isFailed) {
        Material bloom = world.content.laid.ship.ventBloom;
        Maybe!Position found = walk.ensureNearest(world, walker.at, bloom, BLOOM_RINGS);
        bool exotic = false;
        if (found.exists) {
            Maybe!BlockSpot spot = spotAt(world.game, found.value);
            if (spot.exists) {
                Lineage genes = wildGenesAt(world.game, spot.value.chunk, spot.value.cell, bloom);
                Lineage beside = wildGenesAt(world.game, spot.value.chunk, spot.value.cell + 1, bloom);
                exotic = mixtureOf(world.game.pharmacy.habits, bloom, genes).molecules[0] != mixtureOf(world.game.pharmacy.habits, bloom, beside).molecules[0];
            }
        }
        world.link(Topic.structures, Topic.plants, "Blooms of its own grow on the toxic moon's vents, and what one makes is not what the bloom a cell away would make.", found.exists && exotic, Measure.of("hops searched", BLOOM_RINGS), Measure.of("bloom found", found.exists), Measure.of("its compound differs from a neighbor's", exotic));
    }
}
