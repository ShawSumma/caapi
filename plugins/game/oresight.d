module plugins.game.oresight;

import base.array : Array;
import base.units : Length, Time;
import base.vector3 : Vec3;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.graph : Graph;
import common.material : MaterialSet, has, including, materialCount;
import common.node : Chunk, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import common.worldgen.palette : oreFor;
import contract.material : Material;
import geometry.honeycomb : Face;
import geometry.lorentz : Motion;
import plugins.game.around : cellPointIn;
import plugins.game.game : Game, System;

enum uint MOST_SOUGHT = 729;
enum Length SIGHT_REACH = Length(1.2f);
enum Time SIGHT_REFRESH = Time(0.5f);

struct SoughtCells {
    MaterialSet ores;
    Array!Position found;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame, ChunkSlot slot, CellRange range) {
        const(Chunk)* chunk = graph.chunks.at(slot);
        if (chunk.state == ChunkState.populated && !chunk.voxels.isUniform()) {
            ubyte dimension = graph.layout.dimension;
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        if (found.length < MOST_SOUGHT && ores.has(chunk.voxels.at(cellIndex(dimension, x, y, z)))) {
                            found.append(Position(graph.idAt(slot.slot), Motion!float.shiftTo(cellPointIn(graph, slot.corner, Vec3!int(x, y, z)))));
                        }
                    }
                }
            }
        }
    }
}

MaterialSet oreMaterials(ref const Game game) {
    MaterialSet ores;
    foreach (id; 1 .. game.loaded.materials.materialCount()) {
        Material ore = game.loaded.palette.oreFor(Material(cast(ubyte) id));
        if (ore != Material.none) {
            ores = ores.including(ore);
        }
    }
    return ores;
}

immutable System ORES_SYSTEM = {step: &seekOres};

void seekOres(ref Game game, Time dt) {
    if (!(game.world.view.oreSight.strength > 0)) {
        game.sought.clear();
        game.soughtAge = SIGHT_REFRESH;
    } else {
        game.soughtAge = game.soughtAge + dt;
        if (game.soughtAge >= SIGHT_REFRESH) {
            SoughtCells cells = SoughtCells(oreMaterials(game));
            visitCells(game.world.graph, game.characterState.position, SIGHT_REACH, cells);
            game.sought.release();
            game.sought = cells.found;
            game.soughtAge = Time(0);
        }
    }
}
