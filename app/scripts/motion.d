module app.scripts.motion;

import core.stdc.math : atanhf, cosf, fabs, sinf, sinhf, tanhf;
import app.script : Script, degrees, insightNamed, materialNamed;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.tests : sightTitled;
import walk = app.scripts.walk;
import app.scripts.walls : buildWall;
import base.maybe : Maybe;
import base.units : Length;
import base.vector3 : Vec3, cross, dot, magnitude, plus, rejectAlong, scaled;
import client.camera : CAMERA_FORWARD;
import client.sights : Arrival;
import common.character.controller : MovementMode, Mover, PlaneSet, SkinRule, clipToPlanes;
import common.character.features : Features;
import common.character.sweep : ContactPlane;
import common.graph : Graph;
import common.position : Position;
import common.raycast.graph : GraphCastHit;
import common.settings : CharacterConfig;
import contract.tags : KindTag, tagNamed;
import geometry.cube : Cell;
import geometry.lorentz : Shift = Motion;
import plugins.crafting.crafting : Insight;
import plugins.crafting.inventory : Inventory, Stack;
import plugins.game.around : BlockSpot, spotAt;
import plugins.game.bindings : Rules;
import plugins.game.finding : goToSight;
import plugins.game.gliding : DollyStage, ZOOM_REACH, canGlide;
import plugins.game.keys : Key;
import plugins.game.landing : nearestGroundTag;

enum float KICK_WALL_AHEAD = 1;
enum double KICK_WALK_SECONDS = 0.5;
enum double KICK_RISE_SECONDS = 0.15;
enum double KICK_AFTER_SECONDS = 0.05;

void kickWall(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    world.look(degrees(0), degrees(0));
    world.step();
    float block = world.game.blockLength().value;
    Graph* graph = &world.game.world.graph;
    Position eye = world.game.world.cameraPosition;
    ubyte dimension = graph.layout.dimension;
    foreach (high; -2 .. 4) {
        foreach (aside; -2 .. 3) {
            Vec3!float shift = CAMERA_FORWARD.scaled(KICK_WALL_AHEAD * block).plus(Vec3!float(0, 1, 0).scaled(high * block)).plus(cross(CAMERA_FORWARD, Vec3!float(0, 1, 0)).scaled(aside * block));
            Maybe!BlockSpot spot = spotAt(world.game, (*graph).ensureNormalized(Position(eye.node, eye.local * Shift!float.shift(shift))));
            if (spot.exists) {
                uint cell = spot.value.cell;
                world.game.world.setVoxel(spot.value.chunk, Cell(cast(ubyte)(cell % dimension), cast(ubyte)(cell / dimension % dimension), cast(ubyte)(cell / (dimension * dimension))), world.game.materialNamed("base:steel"));
            }
        }
    }
}

float kickedAway(ref Script world) {
    world.press(KICK_WALK_SECONDS, Key.forward);
    world.press(KICK_RISE_SECONDS, Key.jump);
    world.wait(KICK_AFTER_SECONDS);
    Vec3!float facing = world.game.levelMove(0, -1);
    float before = world.game.characterState.velocity.dot(facing);
    world.press(KICK_AFTER_SECONDS, Key.jump);
    float after = world.game.characterState.velocity.dot(facing);
    return before - after;
}

void wallKick(ref Script world) {
    kickWall(world);
    float plain = kickedAway(world);
    world.wait(walk.LANDING_SECONDS);
    world.game.store(Stack(world.game.tables.roles.gliderItem, 1));
    float kicked = kickedAway(world);
    float level = world.game.characterState.velocity.rejectAlong(world.game.characterState.up).magnitude;
    float jump = world.game.character.jumpSpeed.value;
    world.wait(walk.LANDING_SECONDS);
    world.press(KICK_WALK_SECONDS, Key.forward);
    world.hold(Key.forward);
    world.press(KICK_RISE_SECONDS, Key.jump);
    world.wait(KICK_AFTER_SECONDS);
    Vec3!float into = world.game.levelMove(0, -1);
    world.press(KICK_AFTER_SECONDS, Key.jump);
    float away = -world.game.characterState.velocity.dot(into);
    world.release(Key.forward);
    world.claim(Topic.movement, "The glider never pushes a body off a wall it is walking into: with a movement key held, jumping again beside the wall leaves it at the wall to climb.", away < jump / 10, Measure.of("speed away from the wall with a movement key held", away), Measure.of("with none held", kicked));
    world.claim(Topic.movement, "A carried glider turns a jump in the air beside a wall into a push off it: jumping again next to a wall sends the body away from it about as fast as a jump leaves the ground, and without the glider the same jump does nothing.", kicked > jump / 10 && level > jump / 2 && plain < jump / 10, Measure.of("speed away from the wall with the glider", kicked), Measure.of("without it", plain), Measure.of("speed of a jump", jump), Measure.of("level speed after the kick", level));
}

enum float WEDGE_ANGLE = 0.01f;

void wedgedInside(ref Script world) {
    CharacterConfig character = world.game.character;
    Features features;
    Mover mover = Mover.make(character, features, Vec3!float(0, 1, 0), Length(0));
    float skin = character.skin.value;
    PlaneSet planes;
    planes.add(ContactPlane(Vec3!float(0, 1, 0), 0));
    planes.add(ContactPlane(Vec3!float(sinf(WEDGE_ANGLE), cosf(WEDGE_ANGLE), 0), character.radius.value));
    planes.add(ContactPlane(Vec3!float(1, 0, 0), skin));
    Vec3!float wish = Vec3!float(-skin, -skin, 0);
    float thrown = clipToPlanes(planes.slice(), wish, SkinRule.restore).magnitude;
    float moved = mover.restored(planes, wish).magnitude;
    world.claim(Topic.movement, "A body wedged in rock is never thrown out of it: where nearly level faces and a wall overlap it, getting clear moves it no farther than it was going and its own radius.", moved <= (wish.magnitude + character.radius.value) * 1.001f && thrown > 2 * moved, Measure.of("moved", moved), Measure.of("clear of every face at", thrown), Measure.of("the body's radius", character.radius.value));
}

enum uint DOLLY_WALL_BLOCKS = 2;
enum double DOLLY_ZOOM_SECONDS = 1;
enum double DOLLY_MOST_SECONDS = 10;
enum float DOLLY_AGREES = 0.05f;

float viewDistance(ref Script world) {
    Maybe!GraphCastHit hit = world.game.world.castViewRay(tanhf(ZOOM_REACH.value));
    if (hit.exists) {
        return atanhf(hit.value.tanhDistance);
    } else {
        return float.infinity;
    }
}

void moveDolly(ref Script world) {
    world.plane(degrees(0));
    walk.spawn(world);
    buildWall(world, DOLLY_WALL_BLOCKS);
    world.game.inventory = Inventory.init;
    world.game.store(Stack(world.game.tables.roles.lensItem, 1));
    world.look(degrees(0), degrees(0));
    world.step();
    float before = viewDistance(world);
    world.press(DOLLY_ZOOM_SECONDS, Key.zoom);
    bool still = world.game.dolly.zoom.value == 1 && world.game.dolly.stage == DollyStage.idle;
    world.claim(Topic.movement, "Without a glider carried, holding the zoom does nothing in survival.", still && world.game.rules == Rules.survival, Measure.of("zoom", world.game.dolly.zoom.value));
    world.game.store(Stack(world.game.tables.roles.gliderItem, 1));
    world.press(DOLLY_ZOOM_SECONDS, Key.zoom);
    float zoom = world.game.dolly.zoom.value;
    world.step();
    double glided = 0;
    while (world.game.dolly.stage == DollyStage.gliding && glided < DOLLY_MOST_SECONDS && !world.isFailed) {
        world.step();
        glided += world.timestep.value;
    }
    float after = viewDistance(world);
    float seenBefore = sinhf(before) * zoom;
    float seenAfter = sinhf(after) * world.game.dolly.zoom.value;
    world.claim(Topic.movement, "With a glider carried, zooming in and letting go with a lens carries the body forward while the view widens, so what was zoomed on keeps its size: the sinh of the distance to it times the zoom is the same before and after, the zoom ends at one, and the lens is spent.", fabs(seenAfter - seenBefore) < DOLLY_AGREES * seenBefore && world.game.dolly.zoom.value == 1 && after < before && world.game.inventory.countOf(world.game.tables.roles.lensItem) == 0, Measure.of("distance before", before), Measure.of("zoom", zoom), Measure.of("distance after", after), Measure.of("size before", seenBefore), Measure.of("size after", seenAfter), Measure.of("seconds gliding", glided));
}

void checkMoon(ref Script world, const(char)[] title, const(char)[] tag) {
    world.game.rules = Rules.creative;
    bool went = goToSight(world.game, sightTitled(world, title), Arrival.beside);
    world.check(went, "could not go to %.*s", cast(int) title.length, title.ptr);
    if (went) {
        world.check(nearestGroundTag(world.game) == KindTag.of(tagNamed(tag)), "going to %.*s did not arrive over its ground", cast(int) title.length, title.ptr);
    }
}

enum double LANDFALL_SECONDS = 4;

void landOn(ref Script world) {
    world.game.rules = Rules.survival;
    world.mode(MovementMode.walk);
    world.wait(LANDFALL_SECONDS);
    world.check(world.isOnGround(), "the body did not come to stand at the foot of the moon's trunk");
}

void glideEnding(ref Script world) {
    world.defaultWorld();
    Insight ochre = world.game.insightNamed("ship:ochre-landfall");
    Insight monu = world.game.insightNamed("ship:monu-landfall");
    world.wait(1);
    world.check(!world.game.noticed.has(ochre.id) && !world.game.noticed.has(monu.id), "a landfall was learned at the start");
    checkMoon(world, "Ochre", "ship:ochre");
    if (!world.isFailed) {
        landOn(world);
        bool first = world.game.noticed.has(ochre.id);
        uint early = world.game.inventory.countOf(world.game.tables.roles.gliderItem);
        checkMoon(world, "Monu", "ship:monu");
        if (!world.isFailed) {
            landOn(world);
            uint gliders = world.game.inventory.countOf(world.game.tables.roles.gliderItem);
            world.claim(Topic.movement, "A glider is the reward for walking out onto both moons: one landfall alone does not give it, the second puts one in the inventory, and carrying it lets the body glide.", first && early == 0 && world.game.noticed.has(monu.id) && gliders == 1 && world.game.canGlide(), Measure.of("Ochre walked", first), Measure.of("gliders after one moon", early), Measure.of("gliders after both", gliders));
        }
    }
}
