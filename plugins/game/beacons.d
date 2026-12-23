module plugins.game.beacons;

import core.stdc.math : asinh, log, sinh, sqrt;
import base.array : Array;
import base.numbers : lowerOf;
import base.units : Length;
import base.vector3 : Vec3, ZERO_VECTOR;
import common.edits : BlockRecord;
import common.node : ChunkId;
import common.position : Position;
import common.worldgen.lineage : Lineage;
import common.worldgen.structure : pathBetween;
import contract.material : Material;
import geometry.honeycomb : Face, mirror;
import geometry.lorentz : Point, Vec4;
import plugins.crafting.inventory : Inventory;
import plugins.game.around : BlockSpot;
import plugins.game.game : Game, System;
import plugins.game.records : BEACON_RECORD;

enum double SIGHTING_REBASE = 1e6;
enum double MOST_DIRECTION_REACH = 30;

struct Beacon {
    ChunkId chunk;
    uint cell;
}

struct BeaconSighting {
    Vec3!float direction;
    Length distance;
}

void addBeacon(ref Game game, ChunkId chunk, uint cell) {
    game.world.graph.reference(game.world.graph.slotOf(chunk.node).value);
    game.beacons.append(Beacon(chunk, cell));
    game.world.graph.edits.keepRecord(chunk, BlockRecord(Lineage.init, game.time, cell, BEACON_RECORD));
}

void removeBeacon(ref Game game, ChunkId chunk, uint cell) {
    size_t index = 0;
    while (index < game.beacons.length && !(game.beacons.ptr[index].chunk == chunk && game.beacons.ptr[index].cell == cell)) {
        index += 1;
    }
    if (index < game.beacons.length) {
        game.world.graph.unreference(game.world.graph.slotOf(chunk.node).value);
        game.beacons.ptr[index] = game.beacons.ptr[game.beacons.length - 1];
        game.beacons.length -= 1;
        game.world.graph.edits.dropRecord(chunk, cell);
    }
}

void beaconBroke(ref Game game, ref Inventory, BlockSpot at, Material broken) {
    if (broken == game.tables.roles.beaconBlock) {
        removeBeacon(game, at.chunk, at.cell);
    }
}

void beaconPlaced(ref Game game, BlockSpot at, Material placed) {
    if (placed == game.tables.roles.beaconBlock) {
        addBeacon(game, at.chunk, at.cell);
    }
}

immutable System BEACONS_SYSTEM = {broke: &beaconBroke, placed: &beaconPlaced};

BeaconSighting sightingOf(ref const Game game, Beacon beacon) {
    return game.sightingAcross(game.world.graph.slotOf(beacon.chunk.node).value, game.blockCenter(beacon.chunk, beacon.cell));
}

BeaconSighting sightingOfPlace(ref const Game game, Position place) {
    return game.sightingAcross(game.world.graph.slotOf(place.node).value, place.local * Point!float.origin());
}

BeaconSighting sightingAcross(ref const Game game, uint slot, Point!float inNode) {
    uint bodySlot = game.world.graph.slotOf(game.characterState.position.node).value;
    Array!Face path = game.world.graph.ownView.pathBetween(slot, bodySlot);
    Vec4!double carried = inNode.v.as!double();
    double grown = 0;
    foreach_reverse (side; path.slice()) {
        carried = side.mirror.as!double() * carried;
        if (carried.c[3] > SIGHTING_REBASE) {
            grown += log(carried.c[3]);
            carried = carried / carried.c[3];
        }
    }
    path.release();
    Vec4!double inBody = game.characterState.position.local.inverse().as!double() * carried;
    double across = sqrt(inBody.c[0] * inBody.c[0] + inBody.c[1] * inBody.c[1] + inBody.c[2] * inBody.c[2]);
    double distance = asinh(across);
    if (grown > 0) {
        distance = log(2 * inBody.c[3]) + grown;
    }
    Vec3!float direction = ZERO_VECTOR;
    if (across > 0) {
        double reach = sinh(lowerOf(distance, MOST_DIRECTION_REACH));
        direction = Vec3!float(cast(float)(inBody.c[0] / across * reach), cast(float)(inBody.c[1] / across * reach), cast(float)(inBody.c[2] / across * reach));
    }
    return BeaconSighting(direction, Length(cast(float) distance));
}
