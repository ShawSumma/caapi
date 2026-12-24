module app.scripts.lens;

import app.script : Script, degrees, materialNamed, named, recipeNamed, stationNamed;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : Bench, benchUnder;
import walk = app.scripts.walk;
import base.maybe : Maybe;
import base.vector3 : Vec3, cross, plus, scaled;
import client.camera : CAMERA_FORWARD;
import common.color : COLOR_CHANNELS, Spectrum;
import common.graph : Graph;
import common.perception : Lens;
import common.position : Position;
import geometry.cube : Cell;
import geometry.lorentz : Shift = Motion;
import contract.material : Material;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.beacons : Beacon;
import plugins.game.crafts : craft;
import plugins.game.hud : LINE_CAPACITY;
import plugins.game.overlays : craftWait;

enum float LENS_AHEAD = 2.5f;
enum float LENS_LIFT = 0.5f;
enum double LENS_PITCH = 10;
enum int LENS_WIDE = 4;
enum int LENS_HIGH = 4;

void lensScene(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(LENS_PITCH));
    world.step();
}

uint placeLensPanel(ref Script world, Material cut) {
    lensScene(world);
    return placePanel(world, cut, LENS_AHEAD);
}

uint placePanel(ref Script world, Material material, float ahead) {
    Graph* graph = &world.game.world.graph;
    Position eye = world.game.world.cameraPosition;
    float block = world.game.blockLength().value;
    Vec3!float up = Vec3!float(0, 1, 0);
    Vec3!float right = cross(CAMERA_FORWARD, up);
    ubyte dimension = graph.layout.dimension;
    BlockSpot[LENS_WIDE * LENS_HIGH] placed;
    uint count = 0;
    foreach (high; -LENS_HIGH / 2 .. LENS_HIGH / 2) {
        foreach (aside; 0 .. LENS_WIDE) {
            Vec3!float shift = CAMERA_FORWARD.scaled(ahead * block).plus(up.scaled((high + LENS_LIFT) * block)).plus(right.scaled(aside * block));
            Position at = (*graph).ensureNormalized(Position(eye.node, eye.local * Shift!float.shift(shift)));
            Maybe!BlockSpot spot = spotAt(world.game, at);
            if (spot.exists && !isAmongSpots(spot.value, placed[0 .. count])) {
                uint cell = spot.value.cell;
                if (world.game.world.setVoxel(spot.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension))), material)) {
                    placed[count] = spot.value;
                    count += 1;
                }
            }
        }
    }
    world.step();
    return count;
}

bool isAmongSpots(BlockSpot spot, const(BlockSpot)[] spots) {
    size_t index = 0;
    while (index < spots.length && spots[index] != spot) {
        index += 1;
    }
    return index < spots.length;
}

void lensPlaced(ref Script world) {
    uint placed = placeLensPanel(world, world.game.materialNamed("ship:rising-lens"));
    world.game.world.lenses.refresh(world.game.loaded.lenses,world.game.world.graph.edits);
    size_t gathered = world.game.world.lenses.placed.length;
    world.claim(Topic.perception, "A lens block set into the world is one the eye looks through: every lens cell placed is gathered for the view, by where it is and what cut it is.", placed > 0 && gathered == placed, Measure.of("lens cells placed", placed), Measure.of("gathered for the view", gathered));
}

void lensAurora(ref Script world) {
    Bench bench = benchUnder(world);
    if (!world.isFailed) {
        BlockSpot anvil = bench.set(world, Cell(1, 3, 3), "game:anvil");
        world.game.usedStations[world.game.stationNamed("game:anvil-station").id] = Maybe!Beacon.of(Beacon(anvil.chunk, anvil.cell));
        world.game.inventory = Inventory.init;
        world.game.store(Stack(world.game.named("base:glass"), 3));
        world.game.store(Stack(world.game.named("game:iron-bar"), 1));
        world.check(world.game.craft(world.game.recipeNamed("ship:cut-falling-lens")), "could not queue a falling lens");
        world.step();
        if (!world.isFailed) {
            char[LINE_CAPACITY] buffer;
            const(char)[] told = craftWait(world.game, world.game.crafts.ptr[0], "1 falling lens", buffer[]);
            world.claim(Topic.crafting, "A lens block queued at an anvil outside an aurora says to stand inside an aurora.", told == "Stand inside an aurora to make 1 falling lens", Measure.of("said", told));
        }
    }
}

float meanBand(Spectrum light) {
    float weighted = 0;
    float total = 0;
    foreach (band; 0 .. COLOR_CHANNELS) {
        weighted += band * light[band];
        total += light[band];
    }
    return weighted / total;
}

void lensCompose(ref Script world) {
    world.plane(degrees(0));
    const(Lens)* rising = &world.game.loaded.lenses.lenses.ptr[world.game.materialNamed("ship:rising-lens").id];
    const(Lens)* falling = &world.game.loaded.lenses.lenses.ptr[world.game.materialNamed("ship:falling-lens").id];
    Spectrum green = [0, 1, 0, 0, 0];
    Spectrum once = rising.map.mapped(green);
    Spectrum twice = rising.map.mapped(once);
    Spectrum back = falling.map.mapped(once);
    world.claim(Topic.perception, "Lenses compose: green light through a rising cut moves up the five bands, through a second rising cut further up, and through a falling cut after the rising one comes back down.", meanBand(once) > meanBand(green) && meanBand(twice) > meanBand(once) && meanBand(back) < meanBand(once), Measure.of("mean band of green", meanBand(green)), Measure.of("after one rising cut", meanBand(once)), Measure.of("after two", meanBand(twice)), Measure.of("after rising then falling", meanBand(back)));
}
