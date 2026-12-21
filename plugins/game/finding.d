module plugins.game.finding;

import base.maybe : Maybe;
import base.stdio : printed;
import base.units : Angle, Length;
import client.sights : Arrival, Arrived, Probed, arrivalsOf, ensureSpot, nearestBlock, probeSight, sightAt, sightCount;
import common.character.controller : MovementMode;
import common.position : Position;
import common.worldgen.structure : frameOf;
import contract.flags : Flags;
import contract.material : Material;
import contract.site : Spot;
import plugins.game.beacons : sightingOfPlace;
import plugins.game.bindings : Rules;
import plugins.game.game : Game;
import plugins.game.marks : keepHome;
import plugins.game.notes : NOTE_CAPACITY;

enum int DOWN_STEP_CELLS = 7;
enum int MOST_DOWN_STEPS = 24;
enum Length END_REACH = Length(0.45f);
enum uint MOST_LIFT_BLOCKS = 96;

struct SightVisit {
    Maybe!Position at;
    uint corners;
}

SightVisit visitOf(ref const Game game, uint index) {
    if (index < game.visits.length) {
        return game.visits.ptr[index];
    } else {
        return SightVisit.init;
    }
}

void keepVisit(ref Game game, uint index, Position at, uint corners) {
    while (game.visits.length <= index) {
        game.visits.append(SightVisit.init);
    }
    if (game.visits.ptr[index].at.exists) {
        game.world.graph.unreference(game.world.graph.slotOf(game.visits.ptr[index].at.value.node).value);
    }
    game.world.graph.reference(game.world.graph.slotOf(at.node).value);
    game.visits.ptr[index] = SightVisit(Maybe!Position.of(at), corners);
}

Maybe!Position ensureBlockBelow(ref Game game, ref const Arrived arrived, Material wanted) {
    Maybe!Position found;
    int step = 0;
    while (!found.exists && step < MOST_DOWN_STEPS) {
        Position at = ensureSpot(game.world.graph, frameOf(arrived.column), Spot(0, 0, arrived.height - step * DOWN_STEP_CELLS));
        game.generateWithin(at, END_REACH);
        found = nearestBlock(game.world.graph, at, wanted, END_REACH);
        step += 1;
    }
    return found;
}

void liftClear(ref Game game) {
    uint lifted = 0;
    game.generateWithin(game.characterState.position, game.bodyReach());
    while (lifted < MOST_LIFT_BLOCKS && game.isBodyInside(game.character.solid)) {
        game.placeAt(game.characterState.position, game.blockLength());
        game.generateWithin(game.characterState.position, game.bodyReach());
        lifted += 1;
    }
}

void face(ref Game game, Position toward) {
    game.camera.turn(game.yawToward(game.sightingOfPlace(toward).direction), Angle(0));
    game.updateView();
}

void tellNotFound(ref Game game, const(char)[] title, uint corners) {
    char[NOTE_CAPACITY] buffer;
    game.write(0, printed(buffer[], "no %.*s within %u corners of the ground by the start", cast(int) title.length, title.ptr, corners));
}

bool goToSight(ref Game game, uint index, Arrival arrival) {
    if (game.rules != Rules.creative) {
        return false;
    } else {
        return arriveAtSight(game, index, arrival);
    }
}

Arrival firstArrivalOf(ref const Game game, uint index) {
    Flags!Arrival offered = arrivalsOf(game.world.graph, index);
    if (offered.has(Arrival.upon)) {
        return Arrival.upon;
    } else {
        return Arrival.beside;
    }
}

bool startAtSight(ref Game game, uint index) {
    bool arrived = index < sightCount(game.world.graph) && arriveAtSight(game, index, firstArrivalOf(game, index));
    if (arrived) {
        game.mode = MovementMode.walk;
        game.keepHome(game.characterState.position);
    }
    return arrived;
}

bool arriveAtSight(ref Game game, uint index, Arrival arrival) {
    if (index >= sightCount(game.world.graph)) {
        return false;
    } else {
        game.world.joinAhead();
        const(char)[] title = sightAt(game.world.graph, index).title;
        Material below = sightAt(game.world.graph, index).below;
        Probed probed = probeSight(game.world.graph, index, arrival);
        Maybe!Position target;
        if (probed.found.exists && arrival == Arrival.below) {
            target = ensureBlockBelow(game, probed.found.value, below);
        } else if (probed.found.exists) {
            target = Maybe!Position.of(probed.found.value.stand);
        }
        if (!target.exists) {
            tellNotFound(game, title, probed.corners);
            return false;
        } else {
            game.mode = MovementMode.fly;
            game.placeAt(target.value, Length(0));
            liftClear(game);
            face(game, probed.found.value.toward);
            keepVisit(game, index, game.characterState.position, probed.corners);
            char[NOTE_CAPACITY] buffer;
            if (probed.corners > 0) {
                game.write(0, printed(buffer[], "%.*s: the nearest to the start, found after %u corners of ground", cast(int) title.length, title.ptr, probed.corners));
            } else {
                game.write(0, printed(buffer[], "%.*s", cast(int) title.length, title.ptr));
            }
            return true;
        }
    }
}
