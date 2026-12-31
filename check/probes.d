module check.probes;

import core.stdc.math : fabs, sqrt;
import base.maybe : MaybeIndex;
import base.numbers : higherOf;
import base.units : Length;
import common.character.controller : regionReach;
import common.character.features : CellRange, Features, LocalFrame, visitCells;
import common.graph : Graph;
import common.node : ChunkSlot, ChunkState;
import common.traversal : NearbyNode, NearbyScratch;
import geometry.honeycomb : CORNER_COUNT, Corner, Face, cornerToNode;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.session.game : Game;

struct UnloadedCount {
    uint fresh;
    uint generating;
    uint dropped;
    uint missingNodes;
    uint awaitingBuilding;

    void visitMissingNode(uint, Face) {
        missingNodes += 1;
    }

    void visitChunk(ref const Graph graph, LocalFrame, ChunkSlot slot, CellRange) {
        final switch (graph.chunks.at(slot).state) {
            case ChunkState.fresh:
                if (graph.structures.at(slot.slot).isBuildingQueued) {
                    awaitingBuilding += 1;
                } else {
                    fresh += 1;
                }
                break;
            case ChunkState.generating:
                generating += 1;
                break;
            case ChunkState.dropped:
                dropped += 1;
                break;
            case ChunkState.populated:
                break;
        }
    }
}

Length probeFrameDrift(ref Game game, Length radius) {
    NearbyScratch scratch;
    NearbyNode[] fresh = scratch.collectAll(game.world.graph, game.world.cameraPosition, radius.value);
    const(NearbyScratch)* drawn = &game.world.nearby[game.world.published];
    Motion!float fromFrame = game.world.cameraInNearbyFrame().inverse();
    Motion!float fromNode = game.world.cameraPosition.local.inverse();
    double most = 0;
    foreach (node; fresh) {
        MaybeIndex!uint index = drawn.indexOf(node.slot);
        if (index.exists) {
            Motion!float drawnToCamera = fromFrame * drawn.nodes.ptr[index.value].transform;
            Motion!float freshToCamera = fromNode * node.transform;
            foreach (corner; 0 .. CORNER_COUNT) {
                Motion!float toNode = (cast(Corner) corner).cornerToNode;
                Vec4!double apart = (drawnToCamera * toNode * Point!float.origin()).v.as!double() - (freshToCamera * toNode * Point!float.origin()).v.as!double();
                most = higherOf(sqrt(fabs(apart.minkowski(apart))), most);
            }
        }
    }
    scratch.release();
    return Length(cast(float) most);
}

UnloadedCount unloadedWithin(ref const Game game, Length radius) {
    UnloadedCount counted;
    visitCells(game.world.graph, game.characterState.position, radius, counted);
    return counted;
}

bool isLoadedAround(ref const Game game) {
    Features features;
    features.collect(game.world.graph, game.characterState.position, regionReach(game.character), game.bodySolid());
    uint unloaded = features.unloaded;
    features.release();
    return unloaded == 0;
}
