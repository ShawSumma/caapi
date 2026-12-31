module check.treebows;

import check.aiming : aimAt;
import check.canopy : loadAround;
import check.claims : Measure, Topic, claim;
import climb = check.climb;
import check.script : Script, degrees;
import check.straight : FloorBox, isFloorBox, isRainbow, stopsWalked, strokeSpot, structureNearStart;
import walk = check.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.units : Length;
import client.sights : Arrival, Arrived, searchArrivals, sightLeadingTo;
import common.character.controller : MovementMode;
import common.position : Position;
import common.worldgen.api : Declare;
import common.worldgen.blueprint : Painted, TileState;
import common.worldgen.horospheres : ROOT;
import common.worldgen.site : Site;
import common.worldgen.world : Entered, World;
import plugins.arbor.arbor : Arbor, EVERYTHING, Planted, TREE_EDGES, declareTree;
import plugins.arbor.plugin : arborScene;
import plugins.controls.keys : Key;
import plugins.grounds.tags : TREE;
import plugins.skies.skies : Skies;

struct Bow {
    Array!Position stops;
    Position beyond;

    void release() {
        stops.release();
    }
}

enum float DOOR_SHORT = 0.5f;
enum float BEYOND_BLOCKS = 8;

Maybe!uint bowTile(ref Script world) {
    Maybe!uint found;
    foreach (index; 0 .. cast(uint) world.game.world.graph.structures.blueprint.tiles.length) {
        const(Painted)* painted = &world.game.world.graph.structures.blueprint.tiles[index].painted;
        if (!found.exists && world.game.world.graph.structures.blueprint.tiles[index].state == TileState.live && world.game.world.graph.structures.blueprint.tiles[index].horosphere != ROOT && world.game.world.graph.horospheres.tagOf(world.game.world.graph.structures.blueprint.tiles[index].horosphere) == TREE && isRainbow(*painted, world.content.laid.rainbow.bands[0])) {
            found = Maybe!uint.of(index);
        }
    }
    return found;
}

Bow bowOf(ref Script world, uint tile) {
    const(Painted)* painted = &world.game.world.graph.structures.blueprint.tiles[tile].painted;
    Array!FloorBox floors;
    foreach (run; painted.strokeRuns.slice()) {
        foreach (ref stroke; painted.strokes.ptr[run.first .. run.first + run.count]) {
            if (isFloorBox(stroke) && stroke.material == world.content.laid.rainbow.bands[0]) {
                floors.append(FloorBox(run.node, stroke));
            }
        }
    }
    Bow bow;
    foreach (ref floor; floors.slice()) {
        bow.stops.append(strokeSpot(world, floor, 0));
    }
    if (floors.length > 0) {
        FloorBox last = floors.ptr[floors.length - 1];
        bow.stops.append(strokeSpot(world, last, last.stroke.length * DOOR_SHORT));
        bow.beyond = strokeSpot(world, last, last.stroke.length + BEYOND_BLOCKS * world.game.blockLength().value);
    }
    floors.release();
    return bow;
}

struct BowWalk {
    size_t stops;
    size_t down;
    size_t up;
    float fell = 0;
    float rose = 0;
    bool landed;
    bool returned;

    bool isWhole() const {
        return stops > 0 && down == stops && up == stops && landed && returned;
    }
}

enum float LEAST_BOW_BLOCKS = 15;

BowWalk walkBow(ref Script world, ref Bow bow) {
    BowWalk made;
    float block = world.game.blockLength().value;
    made.stops = bow.stops.length;
    world.game.placeAt(bow.stops.ptr[0], world.game.bodyExtent() + world.game.blockLength());
    world.wait(walk.SETTLE_SECONDS);
    float high = world.altitude().value;
    made.down = stopsWalked(world, bow.stops.slice());
    world.look(climb.waypointTo(world, bow.beyond).yaw, degrees(0));
    world.press(1, Key.forward);
    world.wait(walk.SETTLE_SECONDS);
    made.landed = world.isOnGround();
    float low = world.altitude().value;
    made.fell = (high - low) / block;
    foreach (index; 0 .. bow.stops.length / 2) {
        Position held = bow.stops.ptr[index];
        bow.stops.ptr[index] = bow.stops.ptr[bow.stops.length - 1 - index];
        bow.stops.ptr[bow.stops.length - 1 - index] = held;
    }
    made.up = stopsWalked(world, bow.stops.slice());
    world.wait(walk.SETTLE_SECONDS);
    made.returned = world.isOnGround();
    made.rose = (world.altitude().value - low) / block;
    return made;
}

void claimBow(ref Script world, string law) {
    Maybe!uint tile = bowTile(world);
    world.check(tile.exists, "no rainbow leaves the great tree");
    if (!world.isFailed) {
        Bow bow = bowOf(world, tile.value);
        BowWalk made = walkBow(world, bow);
        bow.release();
        world.claim(Topic.structures, law, made.isWhole && made.fell > LEAST_BOW_BLOCKS && made.rose > LEAST_BOW_BLOCKS, Measure.of("stops", made.stops), Measure.of("reached going down", made.down), Measure.of("reached going up", made.up), Measure.of("blocks down", made.fell), Measure.of("blocks up", made.rose), Measure.of("stood on the land", made.landed), Measure.of("stood by the trunk", made.returned));
    }
}

void inScene(ref Script world) {
    world.scene(arborScene(&world.content.places.arbor));
    walk.spawn(world);
    structureNearStart(world);
    claimBow(world, "A rainbow can leave a great tree: a body steps off the stair round its trunk, walks down the rainbow onto the land, and walks back up it to the trunk.");
}

struct InGarden {
    World garden;
    const(Arbor)* arbor;
}

void enterGarden(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(InGarden)* scene = cast(const(InGarden)*) entered.state;
    declare.build(declare, &scene.garden, site);
    declareTree(declare, 0, Planted(scene.arbor, EVERYTHING));
    declare.openHorosphere(declare, site, TREE, TREE_EDGES);
}

World gardenWorld(ref Script world) {
    size_t index = 0;
    while (index < world.content.worlds.worlds.length && world.content.worlds.worlds.ptr[index].saveName != "garden") {
        index += 1;
    }
    return world.content.worlds.worlds.ptr[index];
}

void inGarden(ref Script world) {
    InGarden scene = InGarden(gardenWorld(world), &world.content.places.arbor);
    world.scene(World("tree-in-garden", "Great tree in the garden", &enterGarden, &scene));
    structureNearStart(world);
    claimBow(world, "A great tree of the sculpture garden can put out a rainbow too, down to the garden's ground: a body walks it both ways.");
}

enum uint MOST_TREES_SEARCHED = 40;

bool findInWorlds(ref Script world) {
    world.defaultWorld();
    bool found = false;
    bool isBowed(Arrived arrived) {
        world.game.placeAt(arrived.stand, Length(0));
        world.game.generateWithin(arrived.stand, Length(1));
        found = bowTile(world).exists;
        return found;
    }
    searchArrivals!isBowed(world.game.world.graph, sightLeadingTo(world.game.world.graph, TREE).value, Arrival.beside, MOST_TREES_SEARCHED);
    return found;
}

void inWorlds(ref Script world) {
    bool found = findInWorlds(world);
    world.check(found, "none of the nearest %u great trees of Worlds puts out a rainbow", MOST_TREES_SEARCHED);
    if (!world.isFailed) {
        claimBow(world, "Now and then a great tree of Worlds puts out a rainbow to the earth: a body walks down it from the trunk to the land and back up.");
    }
}

enum float BOW_SEEN_ASIDE = 1.6f;
enum float BOW_SEEN_OVER = 0.4f;

void bowView(alias enter)(ref Script view) {
    enter(view);
    Maybe!uint tile = bowTile(view);
    view.check(tile.exists, "no rainbow leaves the great tree");
    if (!view.isFailed) {
        Bow bow = bowOf(view, tile.value);
        Position middle = bow.stops.ptr[bow.stops.length / 2];
        view.mode(MovementMode.noclip);
        view.game.placeAt(middle, Length(BOW_SEEN_OVER));
        view.look(climb.waypointTo(view, bow.stops.ptr[0]).yaw, degrees(0));
        view.look(degrees(90), degrees(0));
        view.press(BOW_SEEN_ASIDE / walk.NOCLIP_SPEED, Key.forward);
        aimAt(view, middle);
        bow.release();
        loadAround(view);
        view.step();
    }
}

void enterScene(ref Script view) {
    view.scene(arborScene(&view.content.places.arbor));
    walk.spawn(view);
    structureNearStart(view);
}

void enterWorlds(ref Script view) {
    findInWorlds(view);
}
