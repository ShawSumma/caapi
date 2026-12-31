module plugins.caves.tiles;

import core.stdc.math : ceil, fabs;
import common.material : Material, Surface;
import common.worldgen.api : Api, Declare;
import common.worldgen.grounds : Below, Risen;
import common.worldgen.site : Site, SitePart, Span;
import common.worldgen.tags : KindTag;
import plugins.carve.carve : Cell3, Choice, Slab, Triad, emit, isOwnedBy, slabAt, triadAt, upwardOf;
import plugins.caves.caves : Cut, Relief, Scene, SpaceGrid, choiceAt, cutOf, cutSpaceOf, floorDressed, levelAcross, nearestStep, reliefAround, sceneAt, surfaceAt, underDressed;
import plugins.caves.graph : Bed, Memo, Root, Vertex, daylightOf, entranceOf, isDaylightAt, isOpenVertex, isRoofed, isWellMouth, probeWell, vertexAt, wellDepthOf;
import plugins.caves.tables : ADIT_SALT, Bottom, CHUTE_HALF, Caves, DRAIN_CLEAR, DRAIN_SALT, DRAIN_SHORT, Entrance, FLOOR_SALT, GALLERY_DEPTH, GALLERY_GRADE, GALLERY_HALF, GALLERY_SALT, GALLERY_TALL,LANDING_HALF, MOUTH_SALT, Mouth, NOISE_SCALE, ROCK_MARGIN, SEALED_UNDER, SQUARE_INNER, SQUARE_SIDES, SQUARE_TREADS, SURFACE_BAND, Space, WELL_ROOM, WELL_SALT, Well, WellDepth, caveLook, wellUnder;
import plugins.turtle.turtle : Drawing, Flight, Found, Lie, MouthAbove, NEWEL, PORT, Tread, Turtle, VERTICAL_SLACK, WELL_EDGES, WELL_SLACK, WELL_TREADS, Way, WellSegment, Winding, along, at, backOf, boxOf, boxesAround, centered, flightAt, higherOf, isOnPlane, isTrunkLevel, isTrunkMouth, isWellVertex, lieOf, mouthAbove, negated, reversed, rimBoxes, roll, settled, treadAround, treadRhythm, wellSegmentOf, wellTreadAt, wound;
import plugins.turtle.vectors : Vec, dot, mixed, noiseAt, normalized, plus, rejected, squared;

void paintEnd(Turtle frame, Way own, ref Bed bed) {
    Drawing pen = frame.openPen();
    double height = pen.height();
    double edge = frame.edgeCells();
    if (height < SURFACE_BAND && height > -(bed.bottom + 1) * edge) {
        Triad triad = triadAt(frame);
        if (isOwnedBy(triad, own)) {
            Vertex at = vertexAt(frame, pen);
            if (isOpenVertex(at, bed)) {
                Scene scene = sceneAt(at, bed);
                Slab slab = slabAt(frame, own);
                SpaceGrid grid = SpaceGrid.of(scene, slab);
                Choice choose(Cell3 cell) {
                    return choiceAt(scene, grid, cell);
                }
                bool isBlankRow(int y, int z) {
                    return grid.isBlankRow(y, z);
                }
                emit!(choose, isBlankRow)(slab);
            }
        }
    }
}

void tile(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle start = Turtle(api, site);
    tileAlong(start, lieOf(start), risen, cast(const(Root)*) data);
}

void tileAlong(Turtle start, Lie lie, const(Risen)* risen, const(Root)* root) {
    Memo memo;
    Bed bed = Bed.ofGround(root, *risen, &memo);
    if (bed.mouth != Mouth.none) {
        paintEnd(start, Way.zPlus, bed);
        paintEnd(start.forward(1), Way.zMinus, bed);
        Well kind = wellUnder(bed.materials, risen.tag);
        Found sunk = well(start, lie, kind, bed);
        if (bed.mouth == Mouth.open) {
            if (sunk == Found.none) {
                drain(start, lie, bed, bed.materials.drain);
            }
            gallery(start, lie, bed);
            mouth(start, lie, bed);
            adits(start, lie, bed);
            wellMouth(start, lie, kind, bed);
        }
    }
}

void adits(Turtle start, Lie lie, ref Bed bed) {
    double edge = start.edgeCells();
    if (fabs(lie.near) < WELL_SLACK * edge && fabs(lie.far) < WELL_SLACK * edge) {
        Turtle back = backOf(start);
        if (isAditToward(start, back, bed)) {
            adit(start, back.probeRelief(), bed.materials.rubble);
        }
        if (isAditToward(back, start, bed)) {
            adit(back, start.probeRelief(), bed.materials.rubble);
        }
    }
}

bool isAditToward(Turtle from, Turtle outward, ref Bed bed) {
    ulong hash = from.probeHash(SitePart.vertex);
    if (!((hash == bed.root.spawn || roll(hash, ADIT_SALT) < bed.tuning.aditOdds) && isDaylightAt(outward.probeRelief()))) {
        return false;
    } else {
        Vertex at = vertexAt(from, from.openPen());
        if (entranceOf(at, bed) != Entrance.adit) {
            return false;
        } else {
            return along(at.frame, daylightOf(at).way).forward(1).probeHash(SitePart.vertex) == outward.probeHash(SitePart.vertex);
        }
    }
}

void adit(Turtle from, double daylight, Material rubble) {
    Drawing pen = from.openPen();
    int edge = from.edgeCells();
    Vec up = upwardOf(pen);
    Cut cut = cutOf(up, Way.zPlus, from.probeHash(SitePart.edge), daylight, edge);
    Relief relief = reliefAround(pen.forward(edge), up, Way.zPlus, levelAcross(up), Vec(0, 0, edge));
    Surface ground = pen.forward(edge).surface();
    Cell3 step = nearestStep(up);
    Span column = from.column();
    Slab slab = Slab(from, column, column, Span(edge / 2, edge - 1));
    Choice choose(Cell3 cell) {
        return approachAt(cut, relief, ground, step, cell.center(), rubble);
    }
    emit!choose(slab);
}

Choice approachAt(ref const Cut cut, ref const Relief relief, ref const Surface ground, Cell3 step, Vec point, Material rubble) {
    Vec rise = Vec(step.x, step.y, step.z);
    Vec above = point.plus(rise);
    double depth = surfaceAt(relief, point) - point.dot(cut.up) - 0.5;
    if (cutSpaceOf(cut, relief, point) == Space.air) {
        return Choice.of(Material.none);
    } else if (cutSpaceOf(cut, relief, above) == Space.air) {
        return floorDressed(ground, depth, noiseAt(cut.hash ^ FLOOR_SALT, point, NOISE_SCALE), rubble);
    } else if (cutSpaceOf(cut, relief, above.plus(rise)) == Space.air) {
        return underDressed(ground, depth);
    } else {
        return Choice.keep();
    }
}

bool isGalleryEnd(Turtle vertex, double height) {
    double edge = vertex.edgeCells();
    double depth = -height / edge;
    double crust = vertex.probeCrust();
    return crust < double.infinity && depth >= GALLERY_DEPTH && depth <= crust - ROCK_MARGIN && isRoofed(vertex.probeRelief(), height);
}

void gallery(Turtle start, Lie lie, ref Bed bed) {
    double edge = start.edgeCells();
    if (fabs(lie.far - lie.near) < GALLERY_GRADE * edge && roll(start.probeHash(SitePart.line), GALLERY_SALT) < bed.tuning.galleryOdds && isGalleryEnd(start, lie.near) && isGalleryEnd(start.forward(1), lie.far)) {
        tunnel(start, bed);
    }
}

void mouth(Turtle start, Lie lie, ref Bed bed) {
    double edge = start.edgeCells();
    Turtle end = start.forward(1);
    if (fabs(lie.far - lie.near) < GALLERY_GRADE * edge && roll(start.probeHash(SitePart.edge), MOUTH_SALT) < bed.tuning.mouthOdds && (isMouthFrom(start, end, lie.far, bed) || isMouthFrom(end, start, lie.near, bed))) {
        tunnel(start, bed);
    }
}

bool isWellAt(Turtle vertex, ref Bed bed) {
    Vertex at = vertexAt(vertex, vertex.openPen());
    return probeWell(at, bed).found == Found.some || isWellVertex(vertex);
}

bool isMouthFrom(Turtle chamber, Turtle open, double openHeight, ref Bed bed) {
    if (!isInOpen(open, openHeight)) {
        return false;
    } else {
        Vertex at = vertexAt(chamber, chamber.openPen());
        return isOpenVertex(at, bed);
    }
}

enum Vec ALONG_EDGE = Vec(0, 0, 1);

void tunnel(Turtle start, ref Bed bed) {
    Span along = Span(0, start.edgeCells() - 1);
    if (isWellAt(start, bed)) {
        along.low = PORT;
    }
    if (isWellAt(start.forward(1).rebased(), bed)) {
        along.high -= PORT;
    }
    Vec near = upwardOf(start.openPen()).rejected(ALONG_EDGE);
    Vec far = upwardOf(start.forward(1).openPen()).rejected(ALONG_EDGE);
    Span column = start.column();
    Choice choose(Cell3 cell) {
        Vec across = cell.center().rejected(ALONG_EDGE);
        double height = across.dot(mixed(near, far, cell.center().z / start.edgeCells()).normalized);
        if (height > 0 && (across.squared - height * height) / (GALLERY_HALF * GALLERY_HALF) + height * height / (GALLERY_TALL * GALLERY_TALL) < 1) {
            return Choice.dress(Material.none);
        } else {
            return Choice.keep();
        }
    }
    emit!choose(Slab(start, column, column, along));
}

bool isInOpen(Turtle vertex, double height) {
    double edge = vertex.edgeCells();
    return height < -(vertex.probeCrust() * edge + DRAIN_CLEAR);
}

bool isStairDrain(ulong edge, ref const Bed bed) {
    return roll(edge, DRAIN_SALT + 1) < bed.tuning.drainStairOdds;
}

void drain(Turtle start, Lie lie, ref Bed bed, Material stair) {
    double edge = start.edgeCells();
    double near = lie.near;
    double far = lie.far;
    if (fabs(fabs(far - near) - edge) < VERTICAL_SLACK && near < -SURFACE_BAND && far < -SURFACE_BAND) {
        Turtle top = start;
        Turtle bottom = start.forward(1);
        double topHeight = near;
        double bottomHeight = far;
        if (far > near) {
            top = backOf(start);
            bottom = start;
            topHeight = far;
            bottomHeight = near;
        }
        ulong hash = start.probeHash(SitePart.edge);
        if (roll(hash, DRAIN_SALT) < bed.tuning.drainOdds && isInOpen(bottom, bottomHeight)) {
            Vertex upper = vertexAt(top, top.openPen());
            if (isOpenVertex(upper, bed)) {
                if (isStairDrain(hash, bed)) {
                    stairDown(Flight(top, Winding.straight), 0, stair, WellShape.spiral);
                } else {
                    Span chute = centered(CHUTE_HALF);
                    top.paint(Material.none, boxOf(chute, chute, Span(0, cast(int) edge - DRAIN_SHORT)));
                }
                landing(top, stair, Onward.ends);
            }
        }
    }
}

Found well(Turtle start, Lie lie, ref const Well kind, ref Bed bed) {
    WellSegment segment = wellSegmentOf(start, lie);
    if (segment.found == Found.none || !isOnPlane(segment.mouth) || !isWellMouth(segment.mouth, bed)) {
        return Found.none;
    } else {
        WellDepth depth = wellDepthOf(segment.mouth, bed);
        if (segment.above < depth.edges) {
            sink(segment.mouth, segment.above, depth, kind, bed);
            return Found.some;
        } else if (isTrunkMouth(segment.mouth) && isTrunkLevel(segment.mouth, segment.above + 1)) {
            trunk(segment.mouth, segment.above, kind, bed);
            return Found.some;
        } else {
            return Found.none;
        }
    }
}

enum Onward : ubyte {
    ends,
    continues,
}

Onward onwardBelow(Turtle mouth, int level) {
    Turtle below = flightAt(mouth).frame.forward(level).rebased();
    WellSegment next = wellSegmentOf(below, lieOf(below));
    if (next.found == Found.some && next.above == level && isTrunkMouth(next.mouth) && isTrunkLevel(next.mouth, level + 1)) {
        return Onward.continues;
    } else {
        return Onward.ends;
    }
}

void sink(Turtle mouth, int above, WellDepth depth, ref const Well kind, ref Bed bed) {
    Flight flight = flightAt(mouth);
    WellShape shape = shapeOf(mouth, bed);
    Material stair = stairOf(kind, shape, bed);
    Turtle top = flight.frame.forward(above);
    stairDown(flight, above, stair, shape);
    lining(top, kind, liningOf(kind, bed, above, top.edgeCells()));
    if (above == depth.edges - 1 && depth.bottom == Bottom.landing) {
        landing(top, stair, onwardBelow(mouth, depth.edges));
    }
}

void trunk(Turtle mouth, int above, ref const Well kind, ref Bed bed) {
    Flight flight = flightAt(mouth);
    WellShape shape = shapeOf(mouth, bed);
    Material stair = stairOf(kind, shape, bed);
    stairDown(flight, above, stair, shape);
    landing(flight.frame.forward(above), stair, onwardBelow(mouth, above + 1));
}

void landing(Turtle top, Material stair, Onward onward) {
    Span level = at(top.edgeCells() - 1);
    Span deck = centered(LANDING_HALF);
    final switch (onward) {
        case Onward.ends:
            top.paint(stair, boxOf(deck, deck, level));
            break;
        case Onward.continues:
            Span port = centered(PORT);
            foreach (box; boxesAround(deck, deck, port, port, level)) {
                top.paint(stair, box);
            }
            break;
    }
}

void wellMouth(Turtle start, Lie lie, ref const Well kind, ref Bed bed) {
    MouthAbove mouth = mouthAbove(start, lie);
    if (mouth.found == Found.some && isWellMouth(mouth.up, bed)) {
        Turtle up = mouth.up;
        int ground = cast(int) ceil(up.probeRelief());
        Turtle column = settled(up);
        Span port = centered(PORT);
        column.paint(Material.none, boxOf(port, port, Span(0, ground + WELL_ROOM)));
        lining(column, kind, Span(0, ground - 1));
        stairUp(up, ground, kind, bed);
    }
}

void stairUp(Turtle up, int ground, ref const Well kind, ref Bed bed) {
    Turtle mouth = reversed(up);
    Flight flight = flightAt(mouth);
    WellShape shape = shapeOf(mouth, bed);
    Material stair = stairOf(kind, shape, bed);
    Turtle turned = reversed(flight.frame);
    foreach (height; 1 .. ground + 1) {
        Tread tread = wound(treadOf(shape, -height), flight.winding);
        turned.paint(stair, boxOf(tread.x, negated(tread.y), at(height - 1)));
    }
    if (ground > 0 && shape == WellShape.spiral) {
        turned.paint(stair, boxOf(NEWEL, NEWEL, Span(0, ground - 1)));
    }
}

enum WellShape : ubyte {
    spiral,
    square,
}

WellShape shapeOf(Turtle mouth, ref Bed bed) {
    if (bed.mouth == Mouth.open && roll(mouth.probeHash(SitePart.vertex), WELL_SALT) < bed.tuning.squareWellOdds) {
        return WellShape.square;
    } else {
        return WellShape.spiral;
    }
}

Material stairOf(ref const Well kind, WellShape shape, ref Bed bed) {
    final switch (shape) {
        case WellShape.spiral:
            return kind.stair;
        case WellShape.square:
            return bed.materials.drain;
    }
}

int treadsOf(WellShape shape) {
    final switch (shape) {
        case WellShape.spiral:
            return WELL_TREADS;
        case WellShape.square:
            return SQUARE_TREADS;
    }
}

Tread treadOf(WellShape shape, int index) {
    final switch (shape) {
        case WellShape.spiral:
            return wellTreadAt(index);
        case WellShape.square:
            return treadAround(SQUARE_INNER, PORT - SQUARE_INNER, SQUARE_SIDES, index);
    }
}

Span liningOf(ref const Well kind, ref Bed bed, int above, int edge) {
    if (above >= WELL_EDGES || (bed.mouth == Mouth.open && above > 0)) {
        return Span(0, -1);
    } else {
        return Span(higherOf(0, kind.liningBelow - above * edge), edge - 1);
    }
}

void lining(Turtle top, ref const Well kind, Span z) {
    if (z.low <= z.high) {
        Span across = centered(PORT + 1);
        foreach (box; rimBoxes(across, across, z)) {
            top.replace(kind.lining, box);
        }
    }
}

void stairDown(Flight flight, int above, Material stair, WellShape shape) {
    Turtle top = flight.frame.forward(above);
    int edge = top.edgeCells();
    int descended = above * edge;
    Span port = centered(PORT);
    Span whole = Span(0, edge - 1);
    top.paint(Material.none, boxOf(port, port, whole));
    if (shape == WellShape.spiral) {
        top.paint(stair, boxOf(NEWEL, NEWEL, whole));
    }
    int treads = treadsOf(shape);
    foreach (index; 0 .. treads) {
        Tread tread = wound(treadOf(shape, index), flight.winding);
        top.paint(stair, boxOf(tread.x, tread.y, whole), treadRhythm(treads, index, descended));
    }
}

void carve(const(Declare)* declare, const(Caves)* caves) {
    Root root = Root(caves);
    declare.tileEdges(declare, &tile, &root, Root.sizeof);
    declare.edgeCeiling(declare, SURFACE_BAND);
}

void layCaves(const(Declare)* declare, ref const Caves caves, KindTag ground, double depth) {
    declare.under(declare, ground, caveLook(), Below.ground, depth, caves.tuning.loadRadius);
}

void underlie(const(Declare)* declare, const(Caves)* caves) {
    carve(declare, caves);
    declare.ports(declare, caves.tuning.portOdds);
    layCaves(declare, *caves, KindTag.init, SEALED_UNDER);
}
