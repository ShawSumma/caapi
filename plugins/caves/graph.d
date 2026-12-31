module plugins.caves.graph;

import core.stdc.math : fabs, floor;
import base.maybe : Maybe;
import common.worldgen.api : Api;
import common.worldgen.grounds : HorosphereForm, MemoKind, Risen, Rising;
import common.worldgen.site : SitePart;
import common.worldgen.tags : KindTag;
import plugins.carve.carve : aimed, axisOf, carried, degreesOf, edgeHash, penCarried, upwardOf;
import plugins.caves.tables : ADIT_DOORSTEP, ADIT_DROP, ADIT_RELIEF, ADIT_SALT, BAND_COUNT, BREACH_BAND, BREACH_SALT, Bottom, CAVE_LAYER, CLIMB_SALT, DRAIN_CLEAR, Entrance, FIRST_BAND, Joint, KEEP_SALT, LEAST_CLIMB, LEAST_HEADROOM, LEVEL_SLACK, LINK_SALT, MOST_DEPTH, MOST_GRADE, MOST_KNOWN, MOUTH_HIGH, MOUTH_LOW, Mouth, Place, RELIEF_SLACK, RISEN_DEPTH, RISE_STEP, ROCK_MARGIN, ROOT_SALT, Rules, SEALED_TOP, SHAFT_LEAST_RISE, SHAFT_SALT, STEEP_RISE, SURFACE_BAND, SURFACE_KEPT, Stack, Caves, Materials, Tuning, WellDepth, WellPass, stackUnder, themeIn;
import plugins.turtle.turtle : Depth, Drawing, Found, MOST_WELL_EDGES, Turtle, VERTICAL_SLACK, WAYS, WAY_COUNT, WELL_SLACK, Way, along, higherOf, isLandingCrust, isOnPlane, isWellGround, landingEdges, lowerOf, opposite, probeBuilt, roll, wholeDepthOf;
import plugins.turtle.vectors : Vec, dot;

enum double TIED_FALL = 1e-3;

struct Root {
    const(Caves)* caves;
    ulong spawn;
}

enum Openness : ubyte {
    closed,
    open,
}

struct Known {
    ulong hash;
    Maybe!Openness openness;
}

struct Judged {
    Known[MOST_KNOWN] items;

    void note(ulong hash, Openness openness) {
        items[hash % MOST_KNOWN] = Known(hash, Maybe!Openness.of(openness));
    }

    Maybe!Openness find(ulong hash) const {
        if (items[hash % MOST_KNOWN].hash == hash) {
            return items[hash % MOST_KNOWN].openness;
        } else {
            return Maybe!Openness.init;
        }
    }
}

struct Memo {
    Judged vertices;
    Judged roofs;
}

struct Bed {
    const(Root)* root;
    const(Stack)* stack;
    Memo* memo;
    double top = 0;
    double bottom = MOST_DEPTH;
    Mouth mouth;
    ulong ground;

    static Bed ofTile(const(Api)* api, const(Root)* root, ref const Risen risen) {
        Bed bed = Bed.ofGround(root, risen, cast(Memo*) api.memo(api, CAVE_LAYER, MemoKind.of!Memo()));
        bed.ground = api.groundSeed(api);
        return bed;
    }

    static Bed ofSurface(const(Root)* root, Memo* memo) {
        return Bed(root, stackUnder(root.caves.materials, KindTag.init, Rising.none, Mouth.open), memo, 0, MOST_DEPTH, Mouth.open);
    }

    ref const(Tuning) tuning() const return {
        return root.caves.tuning;
    }

    ref const(Materials) materials() const return {
        return root.caves.materials;
    }

    static Bed ofGround(const(Root)* root, ref const Risen risen, Memo* memo) {
        Bed bed;
        bed.root = root;
        bed.memo = memo;
        if (risen.form == HorosphereForm.terrain || risen.form == HorosphereForm.dropped) {
            bed.mouth = Mouth.open;
        } else if (risen.form == HorosphereForm.solid) {
            bed.mouth = Mouth.sealed;
            bed.top = SEALED_TOP;
        }
        if (risen.hasRisen) {
            bed.bottom = RISEN_DEPTH;
        }
        bed.stack = stackUnder(root.caves.materials, risen.tag, risen.rising, bed.mouth);
        return bed;
    }
}

struct Vertex {
    Turtle frame;
    Drawing pen;
    Vec up;
    double height = 0;
    double[WAY_COUNT] climbs = 0;
}

struct Parent {
    Way way;
    Found found;
}

Vertex vertexAt(Turtle frame, Drawing pen) {
    Vertex made;
    made.frame = frame;
    made.pen = pen;
    made.up = upwardOf(pen);
    made.height = pen.height();
    double edge = frame.edgeCells();
    foreach (way; WAYS) {
        made.climbs[way] = aimed(pen, way).forward(edge).height() - made.height;
    }
    return made;
}

Vertex neighborOf(ref const Vertex at, Way way) {
    return vertexAt(carried(at.frame, way), penCarried(at.pen, way, at.frame.edgeCells()));
}

double riseOf(ref const Vertex at, Way way) {
    return degreesOf(at.up.dot(axisOf(way)));
}

double depthOf(ref const Vertex at) {
    return -at.height / at.frame.edgeCells();
}

bool isSurface(ref const Vertex at) {
    return fabs(at.height) < SURFACE_BAND;
}

uint bandOf(double depth) {
    if (depth < FIRST_BAND) {
        return 0;
    } else {
        uint band = 1 + cast(uint) floor(depth - FIRST_BAND);
        if (band >= BAND_COUNT) {
            return BAND_COUNT - 1;
        } else {
            return band;
        }
    }
}

Place placeOf(ref const Vertex at) {
    if (isSurface(at)) {
        return Place.mouth;
    } else {
        return Place.chamber;
    }
}

const(Rules)* themeOf(ref const Vertex at, ref Bed bed) {
    final switch (placeOf(at)) {
        case Place.mouth:
            return &bed.materials.opening;
        case Place.chamber:
            return themeIn(*bed.stack, depthOf(at), at.frame.probeHash(SitePart.vertex));
    }
}

struct Ways {
    Way[WAY_COUNT] items;
    uint count;

    bool has(Way way) const {
        uint index = 0;
        while (index < count && items[index] != way) {
            index += 1;
        }
        return index < count;
    }
}

Ways waysUpOf(ref const Vertex at) {
    Ways walkable;
    Parent steep;
    double steepRise = -1;
    ulong steepHash = ulong.max;
    foreach (way; WAYS) {
        if (at.climbs[way] > LEAST_CLIMB) {
            double rise = riseOf(at, way);
            ulong hash = edgeHash(at.frame, way);
            if (at.climbs[way] <= MOST_GRADE * at.frame.edgeCells()) {
                walkable.items[walkable.count] = way;
                walkable.count += 1;
            } else {
                double stepped = floor(rise / RISE_STEP);
                if (stepped > steepRise || (stepped == steepRise && hash < steepHash)) {
                    steepRise = stepped;
                    steepHash = hash;
                    steep = Parent(way, Found.some);
                }
            }
        }
    }
    if (walkable.count == 0 && steep.found == Found.some) {
        walkable.items[0] = steep.way;
        walkable.count = 1;
    }
    return walkable;
}

bool isRolledMouth(ulong hash, ref const Root root) {
    return hash == root.spawn || roll(hash, ROOT_SALT) < root.caves.tuning.rootOdds;
}

bool isOverVoid(ref const Vertex at) {
    Way down = downOf(at);
    double edge = at.frame.edgeCells();
    if (!(at.climbs[down] < VERTICAL_SLACK - edge)) {
        return false;
    } else {
        return at.height + at.climbs[down] < -(along(at.frame, down).forward(1).probeCrust() * edge + DRAIN_CLEAR);
    }
}

bool probeSunk(ref const Vertex at, ulong hash, ref Bed bed) {
    if (hash == bed.root.spawn) {
        return true;
    } else if (!(roll(hash, ROOT_SALT) < bed.tuning.rootOdds || roll(hash, ADIT_SALT) < bed.tuning.aditOdds)) {
        return false;
    } else {
        if (!isMouthGround(at, hash, bed.tuning) || !isClearAround(at)) {
            return false;
        } else {
            Vertex bottom = neighborOf(at, downOf(at));
            return keeps(bottom, bottom.frame.probeHash(SitePart.vertex), bed);
        }
    }
}

bool isLevelWay(Way way, Way down) {
    return way != down && way != opposite(down);
}

bool isClearAround(ref const Vertex at) {
    if (probeBuilt(at.frame)) {
        return false;
    } else {
        Way down = downOf(at);
        uint index = 0;
        while (index < WAY_COUNT && !(isLevelWay(WAYS[index], down) && probeBuilt(carried(at.frame, WAYS[index])))) {
            index += 1;
        }
        return index == WAY_COUNT;
    }
}

bool isMouthGround(ref const Vertex at, ulong hash, ref const Tuning tuning) {
    double relief = at.frame.probeRelief();
    if (relief > MOUTH_LOW && relief < MOUTH_HIGH) {
        return roll(hash, ROOT_SALT) < tuning.rootOdds;
    } else {
        return relief >= ADIT_RELIEF && roll(hash, ADIT_SALT) < tuning.aditOdds && hasDaylightBeside(at);
    }
}

bool isAlongGround(ref const Vertex at, Way way) {
    return fabs(at.climbs[way]) < VERTICAL_SLACK;
}

bool isDaylightAt(double relief) {
    return relief >= ADIT_DROP && relief <= ADIT_DOORSTEP;
}

Parent daylightOf(ref const Vertex at) {
    Parent best;
    ulong least = ulong.max;
    foreach (way; WAYS) {
        if (isAlongGround(at, way) && isDaylightAt(along(at.frame, way).forward(1).probeRelief())) {
            ulong hash = edgeHash(at.frame, way);
            if (hash <= least) {
                least = hash;
                best = Parent(way, Found.some);
            }
        }
    }
    return best;
}

bool hasDaylightBeside(ref const Vertex at) {
    return daylightOf(at).found == Found.some;
}

Entrance entranceOf(ref const Vertex at, ref Bed bed) {
    ulong hash = at.frame.probeHash(SitePart.vertex);
    if (!probeSunk(at, hash, bed)) {
        return Entrance.none;
    } else if (at.frame.probeRelief() >= ADIT_RELIEF && hasDaylightBeside(at)) {
        return Entrance.adit;
    } else {
        return Entrance.gully;
    }
}

bool isRolled(ref const Vertex at, ulong hash, ref Bed bed) {
    double depth = depthOf(at);
    return depth <= bed.bottom + WELL_SLACK && depth >= bed.top && roll(hash, KEEP_SALT) < bed.tuning.keepOdds[bandOf(depth)];
}

bool isRoofed(double relief, double height) {
    return relief - RELIEF_SLACK - height >= SURFACE_KEPT + LEAST_HEADROOM;
}

double lowestReliefAround(ref const Vertex at) {
    double lowest = at.frame.probeRelief();
    Way down = downOf(at);
    foreach (way; WAYS) {
        if (isLevelWay(way, down)) {
            Turtle beside = carried(at.frame, way);
            lowest = lowerOf(lowest, beside.probeRelief());
            foreach (onward; WAYS) {
                if (isLevelWay(onward, down) && onward != opposite(way)) {
                    lowest = lowerOf(lowest, carried(beside, onward).probeRelief());
                }
            }
        }
    }
    return lowest;
}

bool isRoofedAround(ref const Vertex at) {
    Way down = downOf(at);
    uint index = 0;
    while (index < WAY_COUNT && !(isLevelWay(WAYS[index], down) && !isRoofedToward(at, WAYS[index], down))) {
        index += 1;
    }
    return index == WAY_COUNT;
}

bool isRoofedToward(ref const Vertex at, Way way, Way down) {
    Turtle beside = carried(at.frame, way);
    if (!isRoofed(beside.probeRelief(), at.height)) {
        return false;
    } else {
        uint index = 0;
        while (index < WAY_COUNT && !(isLevelWay(WAYS[index], down) && WAYS[index] != opposite(way) && !isRoofed(carried(beside, WAYS[index]).probeRelief(), at.height))) {
            index += 1;
        }
        return index == WAY_COUNT;
    }
}

bool hasHeadroom(ref const Vertex at, ulong hash, ref Bed bed) {
    if (bed.mouth != Mouth.open) {
        return true;
    } else if (!isRoofed(at.frame.probeRelief(), at.height)) {
        return false;
    } else {
        Maybe!Openness known = bed.memo.roofs.find(hash ^ bed.ground);
        if (known.exists) {
            return known.value == Openness.open;
        } else {
            Openness judged = Openness.closed;
            if (isRoofedAround(at)) {
                judged = Openness.open;
            }
            bed.memo.roofs.note(hash ^ bed.ground, judged);
            return judged == Openness.open;
        }
    }
}

bool keepsInRock(ref const Vertex at, ulong hash, ref Bed bed) {
    return isRolled(at, hash, bed) && depthOf(at) <= at.frame.probeCrust() - ROCK_MARGIN && hasHeadroom(at, hash, bed);
}

bool isUnderKept(ref const Vertex at, ref Bed bed) {
    Ways ups = waysUpOf(at);
    uint index = 0;
    while (index < ups.count && !isAboveKept(at, ups.items[index], bed)) {
        index += 1;
    }
    return index < ups.count;
}

bool isAboveKept(ref const Vertex at, Way way, ref Bed bed) {
    Vertex above = neighborOf(at, way);
    return keepsInRock(above, above.frame.probeHash(SitePart.vertex), bed);
}

bool keeps(ref const Vertex at, ulong hash, ref Bed bed) {
    if (!isRolled(at, hash, bed)) {
        return false;
    } else {
        double depth = depthOf(at);
        double crust = at.frame.probeCrust();
        if (depth <= crust - ROCK_MARGIN) {
            return hasHeadroom(at, hash, bed);
        } else if (bed.mouth == Mouth.open && depth <= crust + BREACH_BAND && roll(hash, BREACH_SALT) < bed.tuning.breachOdds) {
            return hasHeadroom(at, hash, bed) && isUnderKept(at, bed);
        } else {
            return false;
        }
    }
}

bool isAboveBed(ref const Vertex at, ref Bed bed) {
    return bed.mouth == Mouth.sealed && depthOf(at) < bed.top;
}

bool isWellMouth(Turtle vertex, ref Bed bed) {
    bool port = vertex.probePort();
    if (!port) {
        return false;
    } else if (bed.mouth == Mouth.sealed) {
        return true;
    } else {
        return isWellGround(vertex.probeRelief());
    }
}

WellDepth wellDepthOf(Turtle mouth, ref Bed bed) {
    double crust = mouth.probeCrust();
    if (isLandingCrust(crust)) {
        return WellDepth(landingEdges(crust), Bottom.landing);
    } else {
        return WellDepth(cast(int) floor(bed.bottom), Bottom.chamber);
    }
}

WellPass probeWell(ref const Vertex at, ref Bed bed) {
    double edge = at.frame.edgeCells();
    Depth depth = wholeDepthOf(at.height, edge, WELL_SLACK * edge);
    int level = depth.edges;
    if (bed.mouth == Mouth.none || depth.found == Found.none || level < 1 || level > MOST_WELL_EDGES) {
        return WellPass.init;
    } else {
        Parent up;
        foreach (way; WAYS) {
            if (at.climbs[way] > edge - VERTICAL_SLACK) {
                up = Parent(way, Found.some);
            }
        }
        if (up.found == Found.none) {
            return WellPass.init;
        } else {
            Turtle mouth = along(at.frame, up.way).forward(level).rebased();
            if (!isOnPlane(mouth) || !isWellMouth(mouth, bed)) {
                return WellPass.init;
            } else {
                WellDepth well = wellDepthOf(mouth, bed);
                if (level > well.edges) {
                    return WellPass.init;
                } else {
                    return WellPass(up.way, level, well, Found.some);
                }
            }
        }
    }
}

bool isOpenedBy(WellPass pass, ref Bed bed) {
    if (pass.found == Found.none) {
        return false;
    } else if (pass.depth == pass.well.edges) {
        return pass.well.bottom == Bottom.chamber;
    } else {
        return bed.mouth == Mouth.sealed && pass.depth >= bed.top;
    }
}

bool isAlongWell(ref const WellPass pass, Way way) {
    return pass.found == Found.some && (way == pass.up || (way == opposite(pass.up) && pass.depth < pass.well.edges));
}

bool isOpenWell(ref const Vertex at, ref Bed bed) {
    return bed.mouth == Mouth.open && isOpenedBy(probeWell(at, bed), bed);
}

bool isOpenVertex(ref const Vertex at, ref Bed bed) {
    if (isSurface(at)) {
        return bed.mouth == Mouth.open && probeSunk(at, at.frame.probeHash(SitePart.vertex), bed);
    } else if (!(at.height < 0)) {
        return false;
    } else {
        ulong hash = at.frame.probeHash(SitePart.vertex);
        Maybe!Openness known = bed.memo.vertices.find(hash ^ bed.ground);
        if (known.exists) {
            return known.value == Openness.open;
        } else {
            Openness judged = Openness.closed;
            if (isJoined(at, hash, bed)) {
                judged = Openness.open;
            }
            bed.memo.vertices.note(hash ^ bed.ground, judged);
            return judged == Openness.open;
        }
    }
}

bool isTopLayer(ref const Vertex at, ref Bed bed) {
    return depthOf(at) < higherOf(FIRST_BAND, bed.top + 1);
}

bool isJoined(ref const Vertex at, ulong hash, ref Bed bed) {
    if (isOpenedBy(probeWell(at, bed), bed)) {
        return true;
    } else if (isAboveBed(at, bed) || !keeps(at, hash, bed)) {
        return false;
    } else if (isTopLayer(at, bed)) {
        return true;
    } else {
        return parentOf(at, bed).found == Found.some;
    }
}

Parent parentOf(ref const Vertex at, ref Bed bed) {
    Ways ups = waysUpOf(at);
    if (ups.count > 0 && at.climbs[ups.items[0]] > MOST_GRADE * at.frame.edgeCells() && !(roll(at.frame.probeHash(SitePart.vertex), SHAFT_SALT) < bed.tuning.shaftOdds)) {
        ups.count = 0;
    }
    ulong[WAY_COUNT] hashes;
    foreach (index; 0 .. ups.count) {
        hashes[index] = edgeHash(at.frame, ups.items[index]);
    }
    foreach (first; 0 .. ups.count) {
        uint least = first;
        foreach (index; first + 1 .. ups.count) {
            if (hashes[index] < hashes[least]) {
                least = index;
            }
        }
        Way way = ups.items[least];
        ups.items[least] = ups.items[first];
        hashes[least] = hashes[first];
        Vertex above = neighborOf(at, way);
        if (!isSurface(above) && (isWalkableGrade(at, above) || isShaftSteep(at, above, way)) && isReachable(above, way, bed)) {
            return Parent(way, Found.some);
        }
    }
    return levelParentOf(at, bed);
}

Parent levelParentOf(ref const Vertex at, ref Bed bed) {
    ulong own = at.frame.probeHash(SitePart.vertex);
    Parent best;
    ulong least = own;
    foreach (way; WAYS) {
        if (fabs(at.climbs[way]) <= LEAST_CLIMB) {
            Vertex beside = neighborOf(at, way);
            ulong hash = beside.frame.probeHash(SitePart.vertex);
            if (hash < least && !(beside.height < at.height - LEVEL_SLACK) && !isSurface(beside) && isWalkableGrade(at, beside) && keeps(beside, hash, bed)) {
                least = hash;
                best = Parent(way, Found.some);
            }
        }
    }
    if (best.found == Found.none) {
        return Parent.init;
    } else {
        Vertex beside = neighborOf(at, best.way);
        if (isReachable(beside, best.way, bed)) {
            return best;
        } else {
            return Parent.init;
        }
    }
}

bool isParentLink(ref const Vertex child, ref const Vertex above, Way way, ref Bed bed) {
    if (isTopLayer(child, bed)) {
        return false;
    } else {
        Parent parent = parentOf(child, bed);
        return parent.found == Found.some && parent.way == way;
    }
}

Joint passageJoint(ref const Vertex at, ref const Vertex to) {
    if (isWalkableGrade(at, to)) {
        return Joint.level;
    } else {
        return Joint.climb;
    }
}

bool isShaftSteep(ref const Vertex at, ref const Vertex to, Way way) {
    return fabs(riseOf(at, way)) > SHAFT_LEAST_RISE && fabs(riseOf(to, opposite(way))) > SHAFT_LEAST_RISE;
}

Joint jointOf(ref const Vertex at, ref const Vertex to, Way way, ref Bed bed) {
    if (isSurface(at)) {
        return entranceJoint(at, to, way, to, bed);
    } else if (isSurface(to)) {
        return entranceJoint(to, at, opposite(way), to, bed);
    } else if (!isReachable(to, way, bed)) {
        return Joint.none;
    } else if (isParentLink(at, to, way, bed) || isParentLink(to, at, opposite(way), bed)) {
        return passageJoint(at, to);
    } else {
        ulong hash = edgeHash(at.frame, way);
        if (isWalkableGrade(at, to) && roll(hash, LINK_SALT) < bed.tuning.linkOdds) {
            return Joint.level;
        } else if (isUpright(at, to, way) && roll(hash, CLIMB_SALT) < bed.tuning.climbOdds) {
            return Joint.climb;
        } else {
            return Joint.none;
        }
    }
}

bool isWalkableGrade(ref const Vertex at, ref const Vertex to) {
    return fabs(to.height - at.height) <= MOST_GRADE * at.frame.edgeCells();
}

bool isUpright(ref const Vertex at, ref const Vertex to, Way way) {
    return fabs(riseOf(at, way)) > STEEP_RISE && fabs(riseOf(to, opposite(way))) > STEEP_RISE;
}

bool isReachable(ref const Vertex to, Way way, ref Bed bed) {
    if (!isOpenVertex(to, bed)) {
        return false;
    } else {
        WellPass pass = probeWell(to, bed);
        return !isAlongWell(pass, opposite(way));
    }
}

Joint entranceJoint(ref const Vertex surface, ref const Vertex under, Way way, ref const Vertex other, ref Bed bed) {
    if (!isSurface(under) && way == downOf(surface) && isOpenVertex(other, bed)) {
        return Joint.entrance;
    } else {
        return Joint.none;
    }
}

Way downOf(ref const Vertex at) {
    Way lowest = Way.zPlus;
    foreach (way; WAYS) {
        if (isLowerWay(at, way, lowest)) {
            lowest = way;
        }
    }
    return lowest;
}

bool isLowerWay(ref const Vertex at, Way way, Way than) {
    double fall = at.up.dot(axisOf(than)) - at.up.dot(axisOf(way));
    if (fabs(fall) < TIED_FALL) {
        return way != than && edgeHash(at.frame, way) < edgeHash(at.frame, than);
    } else {
        return fall > 0;
    }
}
