module app.scripts.doors;

import core.stdc.math : floorf;
import app.script : Script;
import app.scripts.canopy : materialAt, towerSpot;
import app.scripts.claims : Measure, Topic, claim;
import app.scripts.grounds : groundsAround, reliefAtSite;
import app.scripts.views : aimAt;
import walk = app.scripts.walk;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf, lowerOf;
import base.units : Length;
import client.hosting : PenFrame, overLand;
import common.character.controller : MovementMode;
import common.graph : Graph;
import common.position : Position;
import common.worldgen.horospheres : ROOT, Rise, ensureHorosphereOver, ensureRise;
import common.worldgen.structure : SiteFrame, groundSite, rootedCorner, sideAxis, turnSite;
import contract.grounds : HorosphereForm;
import contract.material : Material;
import contract.site : Turn;
import geometry.honeycomb : CORNER_COUNT, Corner, Face;
import geometry.lorentz : Vec4;
import plugins.turtle.turtle : TREAD_DEPTH;

enum size_t DOOR_GROUNDS = 400;
enum size_t MOST_FEET = 48;
enum uint TURNS = 4;
enum int LEVELS_LOOKED = 14;
enum int PAST_JAMB = 4;
enum int LAND_LOOKED = 9;
enum float MOST_BANK = 1;
enum string LANDING = "base:concrete";
enum float BESIDE_DOOR = 2.5f;

immutable int[2] WALLS = [4, 10];

struct Door {
    SiteFrame tower;
    int wall;
    int level;
    float bank = 0;
    float least = 0;
}

struct Foot {
    SiteFrame site;
    float relief = 0;
}

Array!Foot connectorFeet(ref Script world) {
    Graph* graph = &world.game.world.graph;
    Array!uint grounds = groundsAround(world, DOOR_GROUNDS);
    Array!Foot feet;
    Array!uint seen;
    foreach (ground; grounds.slice()) {
        foreach (index; 0 .. CORNER_COUNT) {
            Corner corner = cast(Corner) index;
            if (feet.length < MOST_FEET && sideAxis(corner, Face.first) < 3) {
                Rise rise = graph.view.ensureRise(ground, corner, ROOT);
                if (rise.kind.exists && !graph.horospheres.isUprightKind(rise.kind.value) && graph.horospheres.kinds.ptr[rise.kind.value].form != HorosphereForm.hanging && graph.view.ensureHorosphereOver(ground, corner, ROOT).exists) {
                    uint rooted = graph.view.rootedCorner(ground, corner).key.slot * CORNER_COUNT + corner;
                    size_t known = 0;
                    while (known < seen.length && seen.ptr[known] != rooted) {
                        known += 1;
                    }
                    if (known == seen.length) {
                        SiteFrame site = groundSite(ground, corner, Face.first);
                        seen.append(rooted);
                        feet.append(Foot(site, (*graph).reliefAtSite(site)));
                    }
                }
            }
        }
    }
    seen.release();
    grounds.release();
    return feet;
}

float landOver(ref Script world, SiteFrame tower, float x, float y, int level) {
    Position at = world.game.world.graph.view.ensureNormalized(towerSpot(world, tower, x, y, level + 1));
    PenFrame pen = PenFrame(at.local.as!double(), Vec4!double.init, world.game.world.graph.slotOf(at.node).value);
    return -cast(float) overLand(world.game.world.graph.view, pen);
}

float bankBefore(ref Script world, SiteFrame tower, int wall, int level) {
    float bank = -float.infinity;
    foreach (away; 1 .. LAND_LOOKED + 1) {
        float x = -wall - away + 0.5f;
        float beside = lowerOf(landOver(world, tower, x, PAST_JAMB, level), landOver(world, tower, x, -PAST_JAMB, level));
        bank = higherOf(bank, beside - cast(float) away / TREAD_DEPTH);
    }
    return bank;
}

bool isLandingAt(ref Script world, SiteFrame tower, int wall, int level) {
    bool isLaid(float y, int z) {
        return walk.isMaterial(world, materialAt(world, towerSpot(world, tower, -wall - 0.5f, y, z + 0.5f)), LANDING);
    }
    return isLaid(-0.5f, level) && isLaid(0.5f, level) && !isLaid(PAST_JAMB, level) && !isLaid(-PAST_JAMB, level) && !isLaid(0.5f, level + 1);
}

bool isDoorwayAt(ref Script world, SiteFrame tower, int wall, int level) {
    bool isOpen(float y) {
        return materialAt(world, towerSpot(world, tower, -wall + 0.5f, y, level + 1.5f)) == Maybe!Material.of(Material.none);
    }
    return isOpen(-0.5f) && isOpen(0.5f) && !isOpen(-BESIDE_DOOR) && !isOpen(BESIDE_DOOR);
}

void doorsAt(ref Script world, Foot foot, ref Array!Door doors) {
    Graph* graph = &world.game.world.graph;
    int middle = cast(int) floorf(foot.relief / world.game.blockLength().value);
    SiteFrame tower = foot.site;
    Door found;
    foreach (wall; WALLS) {
        foreach (_; 0 .. TURNS) {
            foreach (level; middle - LEVELS_LOOKED .. middle + LEVELS_LOOKED) {
                if (found.wall == 0 && isLandingAt(world, tower, wall, level) && isDoorwayAt(world, tower, wall, level)) {
                    found = Door(tower, wall, level);
                }
            }
            tower = graph.view.turnSite(tower, Turn.right);
        }
    }
    if (found.wall > 0) {
        found.bank = bankBefore(world, found.tower, found.wall, found.level);
        found.least = float.infinity;
        foreach (_; 0 .. TURNS) {
            found.least = lowerOf(found.least, bankBefore(world, tower, found.wall, found.level));
            tower = graph.view.turnSite(tower, Turn.right);
        }
        doors.append(found);
    }
}

Array!Door doorsNearStart(ref Script world) {
    world.defaultWorld();
    Array!Foot feet = connectorFeet(world);
    Array!Door doors;
    foreach (foot; feet.slice()) {
        doorsAt(world, foot, doors);
    }
    feet.release();
    return doors;
}

void connectorDoors(ref Script world) {
    Array!Door doors = doorsNearStart(world);
    uint open = 0;
    uint chosen = 0;
    float worst = -float.infinity;
    float worstLeast = 0;
    foreach (ref door; doors.slice()) {
        if (door.bank <= MOST_BANK) {
            open += 1;
        }
        if (door.bank <= door.least + 1) {
            chosen += 1;
        }
        if (door.bank > worst) {
            worst = door.bank;
            worstLeast = door.least;
        }
    }
    world.claim(Topic.structures, "The lower door of a connector near the start of Worlds opens onto the land: nowhere in the nine blocks before it does the ground stand, on both sides of the way out, over a block higher than steps that rise one block in two.", doors.length > 0 && open == doors.length, Measure.of("doors", doors.length), Measure.of("open", open), Measure.of("facing the lowest land there is", chosen), Measure.of("blocks the land stands over such steps at the worst", worst), Measure.of("on that one's lowest side", worstLeast));
    doors.release();
}

enum float DOOR_SEEN_AWAY = 11.5f;
enum float DOOR_SEEN_ASIDE = 6;
enum float DOOR_SEEN_OVER = 14;

void worstDoorView(ref Script view) {
    Array!Door doors = doorsNearStart(view);
    view.check(doors.length > 0, "no connector's door was found near the start of Worlds");
    if (!view.isFailed) {
        size_t worst = 0;
        foreach (index, ref door; doors.slice()) {
            if (door.bank > doors.ptr[worst].bank) {
                worst = index;
            }
        }
        Door door = doors.ptr[worst];
        view.mode(MovementMode.noclip);
        view.game.placeAt(view.game.world.graph.view.ensureNormalized(towerSpot(view, door.tower, -DOOR_SEEN_AWAY, DOOR_SEEN_ASIDE, door.level + DOOR_SEEN_OVER)), Length(0));
        aimAt(view, towerSpot(view, door.tower, -door.wall, 0, door.level + 1));
        view.step();
    }
    doors.release();
}
