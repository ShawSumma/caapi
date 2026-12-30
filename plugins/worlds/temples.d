module plugins.worlds.temples;

import core.stdc.math : fabs, floor;
import common.worldgen.site : Box, Down, SitePart, Span, Spot, Turn, Weight;
import plugins.turtle.lorentz : inverted, product;
import plugins.turtle.turtle : Found, Pass, QUARTERS, Turtle, WAYS, WAY_COUNT, Way, along, backOf, boxOf, eachPartRun, higherOf, isPainter, lowerOf, upright;
import plugins.turtle.vectors : Vec;
import plugins.worlds.relay : Relay, backRelay, forwarded, frameIn, relayFrom, turned, wayRelay;
import plugins.worlds.templedesign : Layout, Part, STEPS, Temple, materialOf, partAt;
import plugins.worlds.templesites : Anchor, anchorAt, anchorRelayOf, planOf, rolledBy;
import plugins.worlds.tuning : Worlds;

enum uint AXES = 3;
enum uint ACROSS = 0;
enum uint ALONG = 1;
enum uint UP = 2;
enum double NEAR_ABOVE_EDGES = 1.6;
enum double NEAR_BELOW_EDGES = 1.2;
enum Weight WHOLE_WEIGHT = Weight(1, 1);

struct Axes {
    int[AXES] design;
    int[AXES] sign;
    int[AXES] offset;
}

struct Mapped {
    Found found;
    Axes axes;
}

Mapped mappedOf(ref const Temple temple, double[16] frame) {
    double[16] fromAnchor = inverted(temple.anchor);
    double[16] toAnchor = product(fromAnchor, frame);
    int[AXES] block = 0;
    foreach (axis; 0 .. AXES) {
        double klein = toAnchor[12 + axis] / toAnchor[15];
        if (klein > temple.face) {
            block[axis] = 1;
        } else if (klein < -temple.face) {
            block[axis] = -1;
        }
    }
    Mapped made;
    if (block[ACROSS] == 0 && block[UP] == 0) {
        made.found = Found.some;
        made.axes.offset[ALONG] = temple.front * block[ALONG] * temple.cells;
        foreach (column; 0 .. AXES) {
            uint along = 0;
            foreach (axis; 1 .. AXES) {
                if (fabs(toAnchor[column * 4 + axis]) > fabs(toAnchor[column * 4 + along])) {
                    along = axis;
                }
            }
            int sign = 1;
            if (toAnchor[column * 4 + along] < 0) {
                sign = -1;
            }
            if (along == ALONG) {
                sign *= temple.front;
            }
            made.axes.design[column] = along;
            made.axes.sign[column] = sign;
        }
    }
    return made;
}

int[AXES] designOf(ref const Axes axes, int[AXES] cell) {
    int[AXES] made = 0;
    foreach (column; 0 .. AXES) {
        int along = axes.design[column];
        if (axes.sign[column] > 0) {
            made[along] = axes.offset[along] + cell[column];
        } else {
            made[along] = axes.offset[along] - 1 - cell[column];
        }
    }
    return made;
}

Down downOf(ref const Axes axes) {
    uint column = 0;
    while (column < AXES && axes.design[column] != UP) {
        column += 1;
    }
    if (axes.sign[column] > 0) {
        return cast(Down)(2 * column);
    } else {
        return cast(Down)(2 * column + 1);
    }
}

Part laidIn(Part part, Pass pass) {
    final switch (pass) {
        case Pass.paint:
            return part;
        case Pass.lamps:
            if (part == Part.flame) {
                return part;
            } else {
                return Part.outside;
            }
    }
}

void layPart(Turtle chunk, ref const Temple temple, Part part, Box box, Pass pass) {
    final switch (pass) {
        case Pass.paint:
            if (part == Part.footing) {
                chunk.fill(materialOf(temple, part), box);
            } else if (part != Part.outside) {
                chunk.paint(materialOf(temple, part), box);
            }
            break;
        case Pass.lamps:
            if (part == Part.flame) {
                chunk.emit(materialOf(temple, part), box);
            }
            break;
    }
}

void layChunk(Turtle chunk, ref const Temple temple, ref const Axes axes, Pass pass) {
    Part laidAt(int x, int y, int z) {
        int[AXES] at = designOf(axes, [x, y, z]);
        return laidIn(partAt(temple, at[ACROSS], at[ALONG], at[UP]), pass);
    }
    void lay(Part part, Box box) {
        layPart(chunk, temple, part, box, pass);
    }
    eachPartRun!(laidAt, lay)(chunk.edgeCells() / 2, Part.outside);
}

void declareZone(Turtle chunk, ref const Temple temple, ref const Axes axes) {
    const(Layout)* layout = &temple.layout;
    int highest = temple.cells / 2 - 1;
    zoneOver(chunk, axes, [-layout.courtX, -layout.courtY, -layout.footing], [layout.courtX - 1, layout.courtY, highest]);
    int[AXES] near = [-layout.baseX, layout.courtY + 1, -layout.footing];
    int[AXES] far = [layout.baseX - 1, layout.courtY + temple.approach.length, highest];
    Covered approach = boxOver(chunk, axes, near, far);
    if (approach.found == Found.some) {
        uint ramp = columnAlong(axes, ALONG);
        Down held = cast(Down)(2 * ramp);
        if (axes.sign[ramp] < 0) {
            held = cast(Down)(2 * ramp + 1);
        }
        chunk.turningZone(approach.box, downOf(axes), held, mappedSpan(axes, ramp, near[ALONG], far[ALONG]), WHOLE_WEIGHT);
    }
}

uint columnAlong(ref const Axes axes, uint design) {
    uint column = 0;
    while (column < AXES && axes.design[column] != design) {
        column += 1;
    }
    return column;
}

Span mappedSpan(ref const Axes axes, uint column, int low, int high) {
    int along = axes.design[column];
    int from = low - axes.offset[along];
    int to = high - axes.offset[along];
    if (axes.sign[column] < 0) {
        return Span(-1 - to, -1 - from);
    } else {
        return Span(from, to);
    }
}

struct Covered {
    Found found;
    Box box;
}

Covered boxOver(Turtle chunk, ref const Axes axes, int[AXES] low, int[AXES] high) {
    int across = chunk.edgeCells() / 2;
    Span[AXES] spans;
    uint open = 0;
    foreach (column; 0 .. AXES) {
        int along = axes.design[column];
        Span mapped = mappedSpan(axes, column, low[along], high[along]);
        spans[column] = Span(higherOf(mapped.low, 0), lowerOf(mapped.high, across - 1));
        if (spans[column].low <= spans[column].high) {
            open += 1;
        }
    }
    if (open == AXES) {
        return Covered(Found.some, boxOf(spans[0], spans[1], spans[2]));
    } else {
        return Covered.init;
    }
}

void zoneOver(Turtle chunk, ref const Axes axes, int[AXES] low, int[AXES] high) {
    Covered covered = boxOver(chunk, axes, low, high);
    if (covered.found == Found.some) {
        chunk.zone(covered.box, downOf(axes), WHOLE_WEIGHT);
    }
}

bool isNearBottom(Turtle end) {
    double depth = -end.openPen().height() / end.edgeCells();
    double bottom = end.probeBottom();
    return bottom < double.infinity && depth - bottom <= NEAR_BELOW_EDGES && bottom - depth <= NEAR_ABOVE_EDGES;
}

void paintAround(Relay end, ulong edge, Relay found, Anchor anchor, Pass pass, ref const Worlds worlds) {
    Relay relay = anchorRelayOf(found, anchor);
    Temple temple = planOf(relay.at, anchor, frameIn(relay), worlds);
    if (temple.found == Found.some) {
        Relay chunk = end;
        foreach (quarter; 0 .. QUARTERS) {
            if (isPainter(chunk.at, edge)) {
                Mapped mapped = mappedOf(temple, frameIn(chunk));
                if (mapped.found == Found.some) {
                    layChunk(chunk.at, temple, mapped.axes, pass);
                    final switch (pass) {
                        case Pass.paint:
                            declareZone(chunk.at, temple, mapped.axes);
                            break;
                        case Pass.lamps:
                            break;
                    }
                }
            }
            chunk = turned(chunk, Turn.rollRight);
        }
    }
}

void templesAt(Relay end, ulong edge, Pass pass, ref const Worlds worlds) {
    Turtle at = end.at;
    Anchor here = anchorAt(at, worlds);
    if (here.found == Found.some) {
        paintAround(end, edge, end, here, pass, worlds);
    }
    foreach (outward; WAYS) {
        Anchor beside = anchorAt(along(at, outward).forward(1), worlds);
        if (beside.found == Found.some) {
            paintAround(end, edge, forwarded(wayRelay(end, outward), 1), beside, pass, worlds);
        }
    }
}

void temples(Turtle start, Pass pass, ref const Worlds worlds) {
    if (isNearBottom(start) || isNearBottom(backOf(start))) {
        ulong edge = start.probeHash(SitePart.edge);
        Relay first = relayFrom(start);
        Relay[2] ends = [first, backRelay(first)];
        foreach (end; ends) {
            if (isNearBottom(end.at)) {
                templesAt(end, edge, pass, worlds);
            }
        }
    }
}

Vec bodyIn(Turtle anchor, ref const Temple temple) {
    Spot spot = anchor.probeSpot();
    double half = temple.cells / 2.0;
    if (spot.y >= half) {
        Spot beyond = anchor.pitchUp().forward(1).pitchDown().probeSpot();
        return Vec(beyond.x, temple.front * (beyond.y + temple.cells), beyond.z);
    } else if (spot.y < -half) {
        Spot behind = anchor.pitchDown().forward(1).pitchUp().probeSpot();
        return Vec(behind.x, temple.front * (behind.y - temple.cells), behind.z);
    } else {
        return Vec(spot.x, temple.front * spot.y, spot.z);
    }
}

bool isWithinTemple(Relay found, Anchor anchor, ref const Worlds worlds) {
    Relay relay = anchorRelayOf(found, anchor);
    Temple temple = planOf(relay.at, anchor, frameIn(relay), worlds);
    if (temple.found != Found.some) {
        return false;
    } else {
        const(Layout)* layout = &temple.layout;
        Vec at = bodyIn(relay.at, temple);
        return at.x >= -layout.baseX && at.x < layout.baseX && at.y >= -layout.baseY && at.y < layout.baseY + 1 && at.z >= -STEPS && at.z < layout.top;
    }
}

bool isInTemple(Turtle vertex, ref const Worlds worlds) {
    if (!isNearBottom(vertex)) {
        return false;
    } else {
        Relay start = relayFrom(vertex);
        Anchor here = anchorAt(vertex, worlds);
        bool inside = here.found == Found.some && isWithinTemple(start, here, worlds);
        uint index = 0;
        while (!inside && index < WAY_COUNT) {
            Way outward = WAYS[index];
            Anchor beside = anchorAt(along(vertex, outward).forward(1), worlds);
            inside = beside.found == Found.some && isWithinTemple(forwarded(wayRelay(start, outward), 1), beside, worlds);
            index += 1;
        }
        return inside;
    }
}

struct Placed {
    Found found;
    Turtle anchor;
    Temple temple;
}

Placed placedUnder(Turtle ground, ref const Worlds worlds) {
    double bottom = ground.probeBottom();
    if (!(bottom < double.infinity)) {
        return Placed.init;
    } else {
        Turtle at = upright(ground).forward(-cast(int) floor(bottom)).rebased();
        Anchor found = anchorAt(at, worlds);
        if (found.found == Found.none) {
            return Placed.init;
        } else {
            Turtle anchor = rolledBy(along(at, found.up), found.rolls);
            Temple temple = planOf(anchor, found, anchor.openPen().pen.frame, worlds);
            if (temple.found == Found.some) {
                return Placed(Found.some, anchor, temple);
            } else {
                return Placed.init;
            }
        }
    }
}

Spot columnSpotOf(ref const Temple temple, Vec at) {
    return Spot(cast(float) at.x, cast(float)(temple.front * at.y), cast(float) at.z);
}
