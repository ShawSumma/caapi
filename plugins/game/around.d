module plugins.game.around;

import base.array : Array;
import base.hashmap : FIBONACCI_MULTIPLIER, HashMap, Present;
import base.maybe : Maybe;
import base.units : Length;
import base.vector3 : Vec3, ZERO_VECTOR;
import client.world : Placement;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.graph : Graph;
import common.material : MaterialSet, has;
import common.node : ChunkId, ChunkSlot, ChunkState, cellIndex;
import common.position : Position;
import contract.material : Material;
import geometry.cube : Cell, DIRECTIONS;
import geometry.honeycomb : Corner, Face, cubeToNode;
import geometry.lorentz : Point, Vec4;
import plugins.game.game : Game, Held;

struct BlockSpot {
    ChunkId chunk;
    uint cell;

    size_t toHash() const {
        return cast(size_t)(chunk.toHash() * FIBONACCI_MULTIPLIER + cell);
    }
}

struct NearBlock {
    BlockSpot at;
    Material material;
    uint stepsAway;
}

struct BlockSearch {
    Array!NearBlock found;

    void release() {
        found.release();
    }
}

Point!float cellPointIn(ref const Graph graph, Corner corner, Vec3!int cell) {
    Vec3!float cube = graph.layout.cellCenter(cell);
    return (corner.cubeToNode * Vec4!float([cube.x, cube.y, cube.z, 1])).toPoint();
}

Cell coordsOfBlock(ref const Game game, BlockSpot spot) {
    uint dimension = game.world.graph.layout.dimension;
    return Cell(cast(ubyte)(spot.cell % dimension), cast(ubyte)(spot.cell / dimension % dimension), cast(ubyte)(spot.cell / (dimension * dimension)));
}

BlockSpot spotOf(ref const Game game, Placement at) {
    return BlockSpot(at.chunk, cast(uint) cellIndex(game.world.graph.layout.dimension, at.coords.x, at.coords.y, at.coords.z));
}

struct SpotFinder {
    Maybe!BlockSpot found;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        ubyte dimension = graph.layout.dimension;
        foreach (x; range.low.x .. range.high.x + 1) {
            foreach (y; range.low.y .. range.high.y + 1) {
                foreach (z; range.low.z .. range.high.z + 1) {
                    if (!found.exists && graph.chunks.at(slot).state == ChunkState.populated && !(frame.cell(graph.layout, slot.corner, Vec3!int(x, y, z)).distanceTo(ZERO_VECTOR) > 0)) {
                        found = Maybe!BlockSpot.of(BlockSpot(ChunkId(graph.idAt(slot.slot), slot.corner), cast(uint) cellIndex(dimension, x, y, z)));
                    }
                }
            }
        }
    }
}

Maybe!BlockSpot spotAt(ref const Game game, Position at) {
    SpotFinder finder;
    if (game.world.graph.slotOf(at.node).exists) {
        visitCells(game.world.graph, at, Length(0), finder);
    }
    return finder.found;
}

struct BlockGatherer {
    MaterialSet wanted;
    Array!NearBlock found;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            ubyte dimension = graph.layout.dimension;
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        uint cell = cast(uint) cellIndex(dimension, x, y, z);
                        Material material = graph.chunks.at(slot).voxels.at(cell);
                        if (wanted.has(material)) {
                            found.append(NearBlock(BlockSpot(ChunkId(graph.idAt(slot.slot), slot.corner), cell), material, 0));
                        }
                    }
                }
            }
        }
    }
}

BlockSearch blocksWithin(ref const Game game, Position at, Length reach, MaterialSet wanted) {
    BlockGatherer gatherer = BlockGatherer(wanted);
    visitCells(game.world.graph, at, reach, gatherer);
    return BlockSearch(gatherer.found);
}

BlockSearch searchAround(ref const Game game, BlockSpot from, uint steps, MaterialSet wanted) {
    BlockSearch search;
    HashMap!(BlockSpot, Present) seen;
    Array!NearBlock walked;
    walked.append(NearBlock(from, Material.none, 0));
    seen.insert(from, Present.init);
    size_t next = 0;
    while (next < walked.length) {
        NearBlock at = walked.ptr[next];
        next += 1;
        if (at.stepsAway < steps) {
            foreach (direction; DIRECTIONS) {
                Maybe!Held beside = game.heldBeside(Placement(at.at.chunk, coordsOfBlock(game, at.at)), direction);
                if (beside.exists) {
                    BlockSpot spot = spotOf(game, beside.value.at);
                    if (seen.find(spot) is null) {
                        seen.insert(spot, Present.init);
                        walked.append(NearBlock(spot, beside.value.material, at.stepsAway + 1));
                        if (wanted.has(beside.value.material)) {
                            search.found.append(walked.ptr[walked.length - 1]);
                        }
                    }
                }
            }
        }
    }
    walked.release();
    seen.release();
    return search;
}
