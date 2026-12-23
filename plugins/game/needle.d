module plugins.game.needle;

import base.array : Array;
import base.numbers : higherOf;
import base.readiness : Readiness;
import base.units : Length, Time;
import base.vector3 : Vec3, ZERO_VECTOR, magnitude, plus, rejectAlong, scaled;
import common.character.features : CellRange, LocalFrame, visitCells;
import common.content.graph : ContentGraph;
import common.graph : Graph;
import common.material : MATERIAL_KIND, MaterialSet, has, including, isEmpty, materialOfNode;
import common.node : ChunkSlot, ChunkState, cellIndex;
import contract.content : ContentRef, Holder;
import contract.material : Material;
import geometry.honeycomb : Face;
import geometry.lorentz : Point;
import plugins.game.around : cellPointIn;
import plugins.game.game : Game, LEAST_COMPASS_LENGTH, System;
import plugins.game.notes : Note, NoteKind;
import plugins.game.save : Reader, Remap, Section, Writer;

enum string COMPASS_SECTION = "game:compass";
enum float DEFLECT_REACH_BLOCKS = 6;
enum Time NEEDLE_REFRESH = Time(0.5f);
enum string TRIMMED = "the compass is trimmed against this beacon: iron no longer turns it";
enum string NOTHING_TO_TRIM = "the compass reads true here: there is nothing to trim it against";

struct Iron {
    Array!float deflections;
    MaterialSet deflecting;
}

void buildNeedle(ref ContentGraph graph, ref Iron made) {
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, MATERIAL_KIND)) {
            float deflects = cast(float) graph.number(ContentRef(node, Holder.node), "deflects");
            made.deflections.append(deflects);
            if (deflects > 0) {
                made.deflecting = made.deflecting.including(graph.materialOfNode(node));
            }
        }
    }
}

struct IronGatherer {
    const(Iron)* iron;
    float block = 0;
    Vec3!float pull = ZERO_VECTOR;

    void visitMissingNode(uint, Face) {
    }

    void visitChunk(ref const Graph graph, LocalFrame frame, ChunkSlot slot, CellRange range) {
        if (graph.chunks.at(slot).state == ChunkState.populated) {
            ubyte dimension = graph.layout.dimension;
            foreach (x; range.low.x .. range.high.x + 1) {
                foreach (y; range.low.y .. range.high.y + 1) {
                    foreach (z; range.low.z .. range.high.z + 1) {
                        Material material = graph.chunks.at(slot).voxels.at(cellIndex(dimension, x, y, z));
                        if (iron.deflecting.has(material)) {
                            Point!float seen = frame.toBody * cellPointIn(graph, slot.corner, Vec3!int(x, y, z));
                            Vec3!float toward = seen.v.spatial();
                            float length = toward.magnitude;
                            if (length > 0) {
                                float away = higherOf(length / block, 1.0f);
                                pull = pull.plus(toward.scaled(iron.deflections.ptr[material.id] * higherOf(1 / away - 1 / DEFLECT_REACH_BLOCKS, 0.0f) / length));
                            }
                        }
                    }
                }
            }
        }
    }
}

Vec3!float needlePullAt(ref const Game game) {
    if (game.tables.iron.deflecting.isEmpty) {
        return ZERO_VECTOR;
    } else {
        IronGatherer gatherer = IronGatherer(&game.tables.iron, game.blockLength().value);
        visitCells(game.world.graph, game.characterState.position, Length(DEFLECT_REACH_BLOCKS * gatherer.block), gatherer);
        return gatherer.pull;
    }
}

void stepNeedle(ref Game game, Time dt) {
    game.needleAge = game.needleAge + dt;
    if (game.needleAge >= NEEDLE_REFRESH) {
        game.needlePull = needlePullAt(game);
        game.needleAge = Time(0);
    }
}

Vec3!float needleOf(ref const Game game) {
    Vec3!float level = game.compass.plus(game.needlePull).rejectAlong(game.characterState.up);
    float length = level.magnitude;
    if (game.compassTrim == Readiness.pending && length > LEAST_COMPASS_LENGTH) {
        return level.scaled(1 / length);
    } else {
        return game.compass;
    }
}

bool isBeacon(ref const Game game, Material material) {
    return material == game.tables.roles.beaconBlock;
}

void trimCompass(ref Game game) {
    Note made = {kind: NoteKind.told, label: NOTHING_TO_TRIM};
    if (game.compassTrim == Readiness.pending && game.needlePull.rejectAlong(game.characterState.up).magnitude > 0) {
        game.compassTrim = Readiness.ready;
        made.label = TRIMMED;
    }
    game.post(made);
}

void writeCompass(ref const Game game, ref Writer writer) {
    writer.put(game.compassTrim);
}

void readCompass(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    Readiness trim;
    if (reader.take(trim)) {
        game.compassTrim = trim;
    }
}

immutable System NEEDLE_SYSTEM = {step: &stepNeedle};
immutable Section COMPASS = Section(COMPASS_SECTION, &writeCompass, &readCompass);
