module plugins.ship.riding;

import base.array : Array;
import base.maybe : Maybe;
import base.units : Time;
import base.vector3 : Vec3, ZERO_VECTOR, dot, magnitude, minus, plus, scaled;
import client.camera : CAMERA_FORWARD;
import client.world : Placement;
import common.character.controller : Footing;
import base.flags : Flags;
import common.material : Material;
import common.position : Position;
import geometry.cube : DIRECTIONS;
import geometry.lorentz : Motion;
import plugins.controls.keys : Key;
import plugins.crafting.facts : Facts;
import plugins.map.beacons : Beacon, sightingOf;
import plugins.mining.around : BlockSpot, coordsOfBlock, spotAt, spotOf;
import plugins.session.game : Game, Held;

enum uint LAUNCH_STEPS = 2;

struct Ride {
    Maybe!BlockSpot car;
    Time owed;
    Vec3!float last = ZERO_VECTOR;
    Vec3!float before = ZERO_VECTOR;
    uint moved;
}

struct Onward {
    Maybe!Held next;
    Vec3!float delta = ZERO_VECTOR;
    float toward = 0;
}

struct Cars {
    Array!float speeds;
    Array!Material rails;
}

void buildRiding(ref const Facts facts, ref Cars made) {
    foreach (ref block; facts.blocks.slice()) {
        made.speeds.append(block.carSpeed);
        made.rails.append(block.rail);
    }
}

bool isCar(ref const Cars cars, Material material) {
    return cars.speeds.ptr[material.id] > 0 && cars.rails.ptr[material.id] != Material.none;
}

Maybe!BlockSpot carUnder(ref const Game game) {
    if (!game.characterState.isOnGround()) {
        return Maybe!BlockSpot.init;
    } else {
        Maybe!BlockSpot under = spotAt(game, game.underFoot());
        if (!under.exists) {
            return Maybe!BlockSpot.init;
        } else {
            Maybe!Material there = game.materialAt(under.value.chunk, under.value.cell);
            if (there.exists && game.tables.cars.isCar(there.value)) {
                return under;
            } else {
                return Maybe!BlockSpot.init;
            }
        }
    }
}

Vec3!float seenFromBody(ref const Game game, BlockSpot spot) {
    return game.sightingOf(Beacon(spot.chunk, spot.cell)).direction;
}

Onward onwardFrom(ref const Game game, BlockSpot car, Material rail) {
    Onward best;
    Vec3!float look = game.camera.orientation.rotate(CAMERA_FORWARD);
    Vec3!float from = seenFromBody(game, car);
    foreach (direction; DIRECTIONS) {
        Maybe!Held beside = game.heldBeside(Placement(car.chunk, coordsOfBlock(game, car)), direction);
        if (beside.exists && beside.value.material == rail) {
            Vec3!float delta = seenFromBody(game, spotOf(game, beside.value.at)).minus(from);
            float toward = delta.dot(look) / delta.magnitude;
            if (toward > best.toward) {
                best = Onward(beside, delta, toward);
            }
        }
    }
    return best;
}

void launch(ref Game game) {
    Vec3!float leaving = game.ride.last;
    if (game.ride.moved >= LAUNCH_STEPS) {
        leaving = game.ride.last.plus(game.ride.before).scaled(1.0f / LAUNCH_STEPS);
    }
    if (leaving.dot(game.camera.orientation.rotate(CAMERA_FORWARD)) > 0) {
        game.characterState.velocity = leaving;
        game.characterState.footing = Footing.airborne;
    }
    game.ride = Ride.init;
}

void carry(ref Game game, Time each) {
    BlockSpot car = game.ride.car.value;
    Material riding = game.materialAt(car.chunk, car.cell).value;
    Material rail = game.tables.cars.rails.ptr[riding.id];
    Onward onward = onwardFrom(game, car, rail);
    if (!onward.next.exists) {
        if (game.ride.moved > 0) {
            launch(game);
        }
    } else if (game.world.setVoxel(onward.next.value.at.chunk, onward.next.value.at.coords, riding) && game.world.setVoxel(car.chunk, coordsOfBlock(game, car), rail)) {
        Position body = game.characterState.position;
        game.characterState.position = game.world.graph.ensureNormalized(Position(body.node, (body.local * Motion!float.shift(onward.delta)).orthonormalized()));
        game.ride.car = Maybe!BlockSpot.of(spotOf(game, onward.next.value.at));
        game.ride.before = game.ride.last;
        game.ride.last = onward.delta.scaled(1 / each.value);
        game.ride.moved += 1;
    }
}

void stepRide(ref Game game, Flags!Key held, Time dt) {
    Maybe!BlockSpot under;
    if (held.has(Key.use)) {
        under = carUnder(game);
    }
    if (!under.exists) {
        game.ride = Ride.init;
    } else {
        if (!game.ride.car.exists || game.ride.car.value != under.value) {
            game.ride = Ride(under);
        }
        Time each = Time(1 / game.tables.cars.speeds.ptr[game.materialAt(under.value.chunk, under.value.cell).value.id]);
        game.ride.owed = game.ride.owed + dt;
        while (game.ride.car.exists && game.ride.owed >= each) {
            game.ride.owed = game.ride.owed - each;
            carry(game, each);
        }
    }
}
