module plugins.lattice.lattice;

import core.stdc.math : sqrt;
import contract.api : Api, Declare;
import contract.binding : bound, settingsOf;
import contract.content : Content, stateOf;
import contract.grounds : Below, Risen;
import contract.material : Material;
import contract.site : Box, Rhythm, Site, SitePart, Span;
import contract.tags : KindTag, RoomTag, kindNamed, tagNamed;
import plugins.lattice.boulders : boulderLamps, boulders, isBoulderAt, isInBoulder;
import plugins.lattice.crust : crustLamps, crustStrands;
import plugins.lattice.regions : Memo;
import plugins.lattice.storeys : WaySettings;
import plugins.lattice.ways : emitWays, layWays;
import plugins.lattice.weave : LEAST_STRAND, Lattice, MOST_FLIGHT_EDGES, MOST_STRAND, Materials, Place, Region, Regions, Root, Rule, Sides, Stair, Strut, Tuning, WELL, Weave, Weaving, Woven, axisOf, heightIn, isClimbedAs, isClimbedEdge, isFruitAt, isHung, isKept, lieIn, lifted, placeOf, probeOpen, sidesOf, strutOf, upwardOf, wovenAlong, wovenAt, wovenOf;
import plugins.turtle.turtle : Along, Axis, EVERY_HEIGHT, FACE_CORNERS, Flight, Found, Lie, Tread, Turtle, WELL_FIRST_LANE, WELL_SECOND_LANE, WELL_TREADS, WELL_WALL, along, aroundCorner, backOf, boxAcross, boxOf, cornersOf, downOf, flightAt, higherOf, isWellEdge, isWellVertex, lowerOf, mixed, near, riseOf, roll, steeperAxisOf, treadRhythm, upright, verticalOf, wayOf, waysFrom, wellTreadAt, wound;

enum int BEAM = 1;
enum int PLATFORM = 6;
enum int ROOT_PLATFORM = 10;
enum ulong PLATFORM_SALT = 0x2F4A7C15;
enum ulong DECOR_SALT = 0x5BE0CD19;
enum ulong FLOOR_SALT = 0x1F83D9AB;
enum ulong ISLAND_SALT = 0x49534C44;
enum ulong LIMB_SALT = 0x4C494D42;
enum ulong LONG_LIMB_SALT = 0x4C4F4E47;
enum ulong POLE_SALT = 0x504F4C45;
enum int LIMB_STEPS = 4;
enum int LONG_LIMB = 3;
enum int LEAST_LIMB = 2;
enum int POLE_BEAM = 2;
enum int DOUBLE_GAP = 2;
enum int ISLAND_RADIUS = 9;
enum int ISLAND_DEPTH = 7;
enum int ISLAND_SOIL = 3;
enum int ISLAND_TRUNK = 5;
enum int ISLAND_TOP = ISLAND_TRUNK + 5;
enum int BRIDGE_HALF = 1;
enum string LOOK = "lattice:look";
enum Span HUT = Span(-5, 4);
enum Span HUT_DOOR = Span(-1, 0);
enum int COLLAR = 4;
enum int LANDING = 8;
enum ulong STAR_SALT = 0x53544152;
enum ulong STAR_ACROSS_SALT = 0x53544158;
enum ulong STAR_SIDE_SALT = 0x53544159;
enum ulong STAR_HEIGHT_SALT = 0x5354415A;
enum ulong TWIN_SALT = 0x5457494E;
enum ulong SUPPORT_SALT = 0x53555050;
enum int WALK_HALF = 2;
enum int RAFTER_EVERY = 6;
enum string REGIONS = "lattice:regions";
enum uint REGIONS_TAG = tagNamed(REGIONS);
enum KindTag MAZE_TAG = kindNamed("lattice:maze");
enum uint NO_AREA = tagNamed("");
enum uint WAYS_AREA = tagNamed("lattice:ways-area");
enum ulong STAR_SPACING_SALT = 0x53544153;
enum ulong STRAND_SALT = 0x5354524E;
enum ulong STRAND_COUNT_SALT = 0x5354434E;
enum ulong STRAND_PLACE_SALT = 0x5354504C;
enum ulong STRAND_LENGTH_SALT = 0x53544C4E;
enum uint LEAST_STRANDS = 2;
enum uint MOST_STRANDS = 4;
enum ulong RING_SALT = 0x52494E47;
enum ulong BEAD_SALT = 0x42454144;
enum int BEAD_EVERY = 4;
enum int BEAD_MARGIN = 2;

enum Footing : ubyte {
    collar,
    platform,
    stairwell,
}

enum Blocked : ubyte {
    none,
    near,
    far,
    both,
}

Lattice latticeOf(const(Content)* content) {
    return Lattice(content.bound!Materials("lattice:materials"), content.bound!Regions("lattice:regions"), content.settingsOf!Tuning("lattice"), content.settingsOf!WaySettings("lattice"));
}

void resolveLattice(const(Content)* content, void* state) {
    stateOf!Lattice(state) = latticeOf(content);
}

struct End {
    Turtle frame;
    Axis vertical;
    ulong vertex;
    int sign;
}

struct Lamp {
    Found found;
    Box box;
    Rhythm rhythm;
    Material material;
}

RoomTag regionRoomAt(Turtle vertex, ref Rule rule) {
    Place place = placeOf(vertex, vertex.probeHash(SitePart.vertex), rule);
    if (!(vertex.openPen().height() < -(vertex.probeCrust() + rule.lattice.wayRules.brokenTop) * vertex.edgeCells())) {
        return RoomTag.of(WAYS_AREA);
    } else if (place.kind.area.tag == NO_AREA) {
        return RoomTag.init;
    } else {
        return RoomTag.of(place.kind.area.tag);
    }
}

bool isLaid(Turtle frame, ref Rule rule, ref const Woven woven) {
    final switch (rule.weaving) {
        case Weaving.single:
            return isKept(frame, woven);
        case Weaving.regional:
            return isKept(frame, woven) && isHung(frame, lieIn(frame, rule), rule.abyss) && blockedOf(frame, rule) == Blocked.none;
    }
}

Blocked blockedOf(Turtle start, ref Rule rule) {
    bool near = isBoulderAt(start, rule);
    bool far = isBoulderAt(backOf(start), rule);
    if (!near && !far) {
        return Blocked.none;
    } else if (!far) {
        return Blocked.near;
    } else if (!near) {
        return Blocked.far;
    } else {
        return Blocked.both;
    }
}

bool isStairEdge(Turtle frame, ref Rule rule) {
    Woven woven = wovenOf(frame, rule);
    return woven.found == Found.some && isClimbedEdge(frame, *woven.weave) && isLaid(frame, rule, woven) && strutOf(frame, *woven.weave, rule, axisOf(frame), frame.edgeCells()).stair == Stair.flights;
}

bool probeStairwell(ref const End end, ref Rule rule) {
    bool climbed = isStairEdge(along(end.frame, wayOf(end.vertical, 1)), rule);
    if (!climbed) {
        climbed = isStairEdge(along(end.frame, wayOf(end.vertical, -1)), rule);
    }
    return climbed;
}

Footing footingOf(ref const End end, ref Rule rule, ref const Woven woven) {
    if (isWellVertex(end.frame) || probeStairwell(end, rule)) {
        return Footing.stairwell;
    } else if (end.vertex == rule.root.vertex || roll(end.vertex, PLATFORM_SALT) < woven.weave.platformOdds * woven.share) {
        return Footing.platform;
    } else {
        return Footing.collar;
    }
}

bool probeUpward(ref const End end) {
    double rise = riseOf(end.frame, Axis.z);
    return rise * end.sign > 0;
}

Axis acrossOf(Axis vertical) {
    if (vertical == Axis.x) {
        return Axis.y;
    } else {
        return Axis.x;
    }
}

ulong lineHash(Turtle frame, Axis axis) {
    return lowerOf(along(frame, wayOf(axis, 1)).probeHash(SitePart.edge), along(frame, wayOf(axis, -1)).probeHash(SitePart.edge));
}

bool probeDesignated(ref const End end) {
    ulong own = lineHash(end.frame, Axis.z);
    ulong across = lineHash(end.frame, acrossOf(end.vertical));
    return own < across;
}

int reachOf(ref const End end, ref const Root root, Footing footing) {
    if (end.vertex == root.vertex) {
        return ROOT_PLATFORM;
    } else {
        final switch (footing) {
            case Footing.collar:
                return COLLAR;
            case Footing.platform:
                return PLATFORM;
            case Footing.stairwell:
                return LANDING;
        }
    }
}

void slab(ref const End end, Material floor, Span wide, Span length) {
    Span thin = Span(-BEAM, BEAM - 1);
    if (end.vertical == Axis.y) {
        end.frame.fill(floor, boxOf(wide, thin, length));
    } else {
        end.frame.fill(floor, boxOf(thin, wide, length));
    }
}

void platform(ref const End end, ref const Root root, Footing footing) {
    const(Materials)* materials = &root.lattice.materials;
    int reach = reachOf(end, root, footing);
    Material floor = materials.floors.items[cast(size_t)(roll(end.vertex, FLOOR_SALT) * materials.floors.count)];
    final switch (footing) {
        case Footing.collar:
        case Footing.platform:
            slab(end, floor, Span(-reach, reach - 1), near(end.sign, 0, reach - 1));
            break;
        case Footing.stairwell:
            slab(end, floor, Span(-reach, -WELL - 1), near(end.sign, 0, reach - 1));
            slab(end, floor, Span(WELL, reach - 1), near(end.sign, 0, reach - 1));
            slab(end, floor, Span(-WELL, WELL - 1), near(end.sign, WELL, reach - 1));
            break;
    }
}

enum Decor : ubyte {
    none,
    lantern,
    tree,
    hut,
}

Decor decorOf(ulong vertex, ref const Region kind) {
    double choice = roll(vertex, DECOR_SALT);
    if (choice < kind.lanternOdds) {
        return Decor.lantern;
    } else if (choice < kind.lanternOdds + kind.treeOdds) {
        return Decor.tree;
    } else if (choice < kind.lanternOdds + kind.treeOdds + kind.hutOdds) {
        return Decor.hut;
    } else {
        return Decor.none;
    }
}

Box lanternBox(int sign) {
    return boxOf(Span(-2, 1), Span(-2, 1), near(sign, 3, 4));
}

void decorate(ref const End end, ref const Region kind, ref const Materials materials) {
    Turtle frame = end.frame;
    int sign = end.sign;
    final switch (decorOf(end.vertex, kind)) {
        case Decor.lantern:
            frame.paint(materials.lantern, lanternBox(sign));
            break;
        case Decor.tree:
            frame.fill(materials.leaves, boxOf(Span(-4, 3), Span(-4, 3), near(sign, 5, 8)));
            frame.fill(materials.leaves, boxOf(Span(-2, 1), Span(-2, 1), near(sign, 9, 10)));
            break;
        case Decor.hut:
            Span walls = near(sign, 1, 5);
            Span inside = Span(HUT.low + 1, HUT.high - 1);
            frame.paint(materials.hut, boxOf(HUT, HUT, near(sign, 0, 0)));
            frame.paint(Material.none, boxOf(inside, inside, walls));
            frame.paint(materials.hut, boxOf(HUT, Span(HUT.low, HUT.low), walls));
            frame.paint(materials.hut, boxOf(HUT, Span(HUT.high, HUT.high), walls));
            frame.paint(materials.hut, boxOf(Span(HUT.low, HUT.low), inside, walls));
            frame.paint(materials.hut, boxOf(Span(HUT.high, HUT.high), inside, walls));
            foreach (side; [HUT.low, HUT.high]) {
                frame.paint(Material.none, boxOf(Span(side, side), HUT_DOOR, near(sign, 1, 4)));
                frame.paint(Material.none, boxOf(HUT_DOOR, Span(side, side), near(sign, 1, 4)));
            }
            frame.paint(materials.roof, boxOf(Span(HUT.low - 1, HUT.high + 1), Span(HUT.low - 1, HUT.high + 1), near(sign, 6, 6)));
            break;
        case Decor.none:
            break;
    }
}

Tread besideCore(Tread tread, int half) {
    if (tread.x == WELL_FIRST_LANE) {
        return Tread(Span(half, tread.x.high), tread.y);
    } else if (tread.x == WELL_SECOND_LANE) {
        return Tread(Span(tread.x.low, -half - 1), tread.y);
    } else {
        return tread;
    }
}

void flights(alias climbs)(Turtle start, int length, int half, Material step, Material wall) {
    Turtle up = upwardOf(start);
    int below = 1;
    while (below <= MOST_FLIGHT_EDGES && climbs(up.forward(-below))) {
        below += 1;
    }
    if (below <= MOST_FLIGHT_EDGES) {
        int under = below - 1;
        Flight flight = flightAt(up.forward(-under));
        Turtle frame = flight.frame.forward(under);
        Span whole = Span(0, length - 1);
        foreach (index; 0 .. WELL_TREADS) {
            Tread tread = wound(besideCore(wellTreadAt(index), half), flight.winding);
            frame.paint(step, boxOf(tread.x, tread.y, whole), treadRhythm(WELL_TREADS, index, under * length));
        }
        frame.fill(wall, boxOf(WELL_WALL.x, WELL_WALL.y, whole));
    }
}

End endAt(Turtle frame, int sign) {
    return End(frame, verticalOf(frame), frame.probeHash(SitePart.vertex), sign);
}

void edge(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    Turtle start = Turtle(api, site);
    Memo memo;
    Rule rule = Rule(*cast(const(Root)*) data, Weaving.single, 0, 0, &memo);
    Sides sides = sidesOf(start, rule);
    layHang(start, rule, sides, Blocked.none);
}

bool isWovenSide(ref const Sides sides) {
    return wovenAt(sides.ends[0]).found == Found.some || wovenAt(sides.ends[1]).found == Found.some;
}

void hang(Turtle start, Lie lie, ref Rule rule, ref const Sides sides) {
    if (isWovenSide(sides) && isHung(start, lie, rule.abyss)) {
        layHang(start, rule, sides, blockedOf(start, rule));
    }
}

void layHang(Turtle start, ref Rule rule, ref const Sides sides, Blocked blocked) {
    Ends at = endsOf(start, rule, sides);
    if (at.edge.found == Found.some && isKept(start, at.edge) && blocked == Blocked.none) {
        layStrut(start, at, rule);
    }
    foreach (index; 0 .. at.ends.length) {
        if (isSlabLaid(blocked, index)) {
            platformAt(at, index, rule);
        }
    }
}

bool isSlabKept(ref const End end, ref const Woven woven) {
    return isKept(end.frame, woven) && isKept(end.frame.pitchUp().pitchUp(), woven);
}

bool isSlabAt(ref const Ends at, size_t index, ref Rule rule) {
    End end = at.ends[index];
    return at.woven[index].found == Found.some && end.vertical != Axis.z && probeDesignated(end) && isSlabKept(end, at.woven[index]) && isOpenEnd(end, rule);
}

void platformAt(ref const Ends at, size_t index, ref Rule rule) {
    if (isSlabAt(at, index, rule)) {
        End end = at.ends[index];
        platform(end, rule.root, at.footings[index]);
        int reach = reachOf(end, rule.root, at.footings[index]);
        double odds = at.places[index].kind.strandOdds;
        eachStrand!paintVine(end, at.hash, reach, odds, rule.lattice.materials);
        eachStrand!paintFruit(end, at.hash, reach, odds, rule.lattice.materials);
    }
}

struct Ends {
    End[2] ends;
    Place[2] places;
    Woven[2] woven;
    Footing[2] footings;
    Woven edge;
    Strut strut;
    ulong hash;
}

Ends endsOf(Turtle start, ref Rule rule, ref const Sides sides) {
    Ends at;
    at.ends = [endAt(start, 1), endAt(start.forward(1), -1)];
    at.places = sides.ends;
    at.hash = start.probeHash(SitePart.edge);
    foreach (index; 0 .. at.ends.length) {
        at.woven[index] = wovenAt(at.places[index]);
        if (at.woven[index].found == Found.some) {
            at.footings[index] = footingOf(at.ends[index], rule, at.woven[index]);
        }
    }
    at.edge = wovenAlong(sides.along);
    if (at.edge.found == Found.some) {
        at.strut = strutOf(start, *at.edge.weave, rule, axisOf(start), start.edgeCells());
    }
    return at;
}

ulong strandSeedOf(ulong vertex, ulong edge) {
    return mixed(vertex, edge ^ STRAND_SALT);
}

bool isStranded(ulong vertex, ulong edge, double odds) {
    return roll(strandSeedOf(vertex, edge), STRAND_SALT) < odds;
}

bool isRinged(ulong edge, double odds) {
    return roll(edge, RING_SALT) < odds;
}

bool isBeaded(ulong edge, double odds) {
    return roll(edge, BEAD_SALT) < odds;
}

void eachRing(alias lay)(int half, int at, ref const Materials materials) {
    Span ring = Span(-half - 1, half);
    Span inner = Span(-half, half - 1);
    Span level = Span(at, at);
    lay(materials.ring, boxOf(ring, Span(-half - 1, -half - 1), level));
    lay(materials.ring, boxOf(ring, Span(half, half), level));
    lay(materials.ring, boxOf(Span(-half - 1, -half - 1), inner, level));
    lay(materials.ring, boxOf(Span(half, half), inner, level));
}

void eachStrutLamp(alias lay)(Turtle start, ref const Strut strut, Span span, int beam, ulong edge, ref const Region kind, ref const Materials materials) {
    if (strut.axis == Axis.z && strut.stair == Stair.none && isRinged(edge, kind.ringOdds)) {
        eachRing!lay(beam, (span.low + span.high) / 2, materials);
    } else if (strut.axis != Axis.z && isBeaded(edge, kind.beadOdds)) {
        int down = 1;
        if (riseOf(start, strut.axis) > 0) {
            down = -1;
        }
        int along = span.low + BEAD_MARGIN;
        while (along <= span.high - BEAD_MARGIN) {
            lay(materials.bead, boxAcross(strut.axis, Span(-1, -1), near(down, beam, beam), Span(along, along)));
            along += BEAD_EVERY;
        }
    }
}

Box strandBox(ref const End end, int across, Span height, int along) {
    if (end.vertical == Axis.y) {
        return boxOf(Span(across, across), height, Span(along, along));
    } else {
        return boxOf(height, Span(across, across), Span(along, along));
    }
}

int downSignOf(ref const End end) {
    if (riseOf(end.frame, end.vertical) > 0) {
        return -1;
    } else {
        return 1;
    }
}

void eachStrand(alias lay)(ref const End end, ulong edge, int reach, double odds, ref const Materials materials) {
    ulong seed = strandSeedOf(end.vertex, edge);
    if (isStranded(end.vertex, edge, odds)) {
        int down = downSignOf(end);
        uint count = LEAST_STRANDS + cast(uint)(mixed(seed, STRAND_COUNT_SALT) % (MOST_STRANDS - LEAST_STRANDS + 1));
        foreach (index; 0 .. count) {
            ulong own = mixed(seed, STRAND_PLACE_SALT + index);
            int across = -reach;
            if (own % 2 == 1) {
                across = reach - 1;
            }
            Span along = near(end.sign, 0, reach - 1);
            int at = along.low + cast(int)(mixed(own, STRAND_PLACE_SALT) % cast(ulong)(along.high - along.low + 1));
            int length = lowerOf(LEAST_STRAND + cast(int)(mixed(own, STRAND_LENGTH_SALT) % cast(ulong)(MOST_STRAND - LEAST_STRAND + 1)), end.frame.column().high + 1 - BEAM);
            lay(end, across, at, down, length, own, materials);
        }
    }
}

void paintVine(ref const End end, int across, int along, int down, int length, ulong strand, ref const Materials materials) {
    end.frame.fill(materials.vine, strandBox(end, across, near(down, BEAM, BEAM + length - 1), along));
}

void paintFruit(ref const End end, int across, int along, int down, int length, ulong strand, ref const Materials materials) {
    foreach (below; 0 .. length) {
        if (isFruitAt(strand, below, length)) {
            end.frame.fill(materials.fruit, strandBox(end, across, near(down, BEAM + below, BEAM + below), along));
        }
    }
}

void emitStrand(ref const End end, int across, int along, int down, int length, ulong strand, ref const Materials materials) {
    foreach (below; 0 .. length) {
        if (isFruitAt(strand, below, length)) {
            end.frame.emit(materials.fruit, strandBox(end, across, near(down, BEAM + below, BEAM + below), along));
        }
    }
}

Span strutSpanOf(ref const Ends at, int length) {
    Span span = at.strut.length;
    if (at.strut.axis != Axis.z) {
        if (at.footings[0] == Footing.stairwell) {
            span.low = higherOf(span.low, WELL);
        }
        if (at.footings[1] == Footing.stairwell) {
            span.high = lowerOf(span.high, length - 1 - WELL);
        }
    }
    return span;
}

bool isOpenEnd(ref const End end, ref Rule rule) {
    final switch (rule.weaving) {
        case Weaving.single:
            return true;
        case Weaving.regional:
            return probeOpen(end.frame, heightIn(end.frame, rule));
    }
}

bool isDecorated(ref const Ends at, size_t index, ref Rule rule) {
    return at.footings[index] == Footing.platform && at.strut.axis == Axis.z && at.strut.stair == Stair.none && probeUpward(at.ends[index]) && isOpenEnd(at.ends[index], rule);
}

void layStrut(Turtle start, ref const Ends at, ref Rule rule) {
    const(Materials)* materials = &rule.lattice.materials;
    const(Weave)* weave = at.edge.weave;
    const(Region)* kind = at.places[0].kind;
    int length = start.edgeCells();
    Span cross = Span(-weave.beam, weave.beam - 1);
    foreach (index, end; at.ends) {
        if (isDecorated(at, index, rule)) {
            decorate(end, *kind, *materials);
        }
    }
    Strut strut = at.strut;
    strut.length = strutSpanOf(at, length);
    start.fill(strut.material, boxOf(cross, cross, strut.length));
    if (strut.doubled == Found.some) {
        Span beside = Span(weave.beam + DOUBLE_GAP, 2 * weave.beam + DOUBLE_GAP - 1);
        start.fill(strut.material, boxOf(beside, cross, strut.length));
    }
    if (!isWellVertex(at.ends[0].frame)) {
        start.fill(materials.joint, boxOf(cross, cross, Span(0, 0)));
    }
    if (!isWellVertex(at.ends[1].frame)) {
        start.fill(materials.joint, boxOf(cross, cross, Span(length - 1, length - 1)));
    }
    void layLamp(Material material, Box box) {
        start.fill(material, box);
    }
    eachStrutLamp!layLamp(start, strut, strut.length, weave.beam, at.hash, *kind, *materials);
    if (strut.stair == Stair.flights) {
        bool climbs(Turtle way) {
            return isClimbedAs(way, rule, *weave);
        }
        flights!climbs(start, length, weave.beam, materials.step, strut.material);
    }
}

bool isSlabLaid(Blocked blocked, size_t index) {
    final switch (blocked) {
        case Blocked.none:
            return true;
        case Blocked.near:
            return index == 1;
        case Blocked.far:
            return index == 0;
        case Blocked.both:
            return false;
    }
}

bool hasLantern(ref const Sides sides, Turtle start) {
    return decorOf(start.probeHash(SitePart.vertex), *sides.ends[0].kind) == Decor.lantern || decorOf(start.forward(1).probeHash(SitePart.vertex), *sides.ends[1].kind) == Decor.lantern;
}

bool hasStrutLamp(ref const Sides sides, ulong edge) {
    return sides.along.found == Found.some && (isRinged(edge, sides.along.place.kind.ringOdds) || isBeaded(edge, sides.along.place.kind.beadOdds));
}

bool hasStrand(ref const Sides sides, Turtle start, ulong edge) {
    return isStranded(start.probeHash(SitePart.vertex), edge, sides.ends[0].kind.strandOdds) || isStranded(start.forward(1).probeHash(SitePart.vertex), edge, sides.ends[1].kind.strandOdds);
}

void emitLanterns(Turtle start, ref const Ends at, ref Rule rule) {
    int length = start.edgeCells();
    Span strut = strutSpanOf(at, length);
    Span cross = Span(-at.edge.weave.beam, at.edge.weave.beam - 1);
    foreach (index, end; at.ends) {
        if (decorOf(end.vertex, *at.places[index].kind) == Decor.lantern && isDecorated(at, index, rule)) {
            Span along = strut;
            if (index == 1) {
                along = Span(strut.low - length, strut.high - length);
            }
            emitOutside(end.frame, rule.lattice.materials.lantern, lanternBox(end.sign), cross, along);
        }
    }
}

void hangLamps(Turtle start, Lie lie, ref Rule rule, ref const Sides sides) {
    ulong edge = start.probeHash(SitePart.edge);
    if (isWovenSide(sides) && (hasLantern(sides, start) || hasStrutLamp(sides, edge) || hasStrand(sides, start, edge)) && isHung(start, lie, rule.abyss)) {
        Blocked blocked = blockedOf(start, rule);
        Ends at = endsOf(start, rule, sides);
        if (at.edge.found == Found.some && isKept(start, at.edge) && blocked == Blocked.none) {
            emitLanterns(start, at, rule);
            void emitLamp(Material material, Box box) {
                start.emit(material, box);
            }
            eachStrutLamp!emitLamp(start, at.strut, strutSpanOf(at, start.edgeCells()), at.edge.weave.beam, edge, *at.places[0].kind, rule.lattice.materials);
        }
        foreach (index, end; at.ends) {
            if (isSlabLaid(blocked, index) && isSlabAt(at, index, rule)) {
                eachStrand!emitStrand(end, at.hash, reachOf(end, rule.root, at.footings[index]), at.places[index].kind.strandOdds, rule.lattice.materials);
            }
        }
    }
}

void emitSpans(Turtle frame, Material material, Span x, Span y, Span z) {
    if (x.low <= x.high && y.low <= y.high && z.low <= z.high) {
        frame.emit(material, boxOf(x, y, z));
    }
}

void emitOutside(Turtle frame, Material material, Box box, Span cross, Span along) {
    Span x = Span(box.low.x, box.high.x);
    Span y = Span(box.low.y, box.high.y);
    Span z = Span(box.low.z, box.high.z);
    Span inside = Span(higherOf(z.low, along.low), lowerOf(z.high, along.high));
    Span across = Span(higherOf(x.low, cross.low), lowerOf(x.high, cross.high));
    emitSpans(frame, material, x, y, Span(z.low, lowerOf(z.high, along.low - 1)));
    emitSpans(frame, material, x, y, Span(higherOf(z.low, along.high + 1), z.high));
    emitSpans(frame, material, Span(x.low, lowerOf(x.high, cross.low - 1)), y, inside);
    emitSpans(frame, material, Span(higherOf(x.low, cross.high + 1), x.high), y, inside);
    emitSpans(frame, material, across, Span(y.low, lowerOf(y.high, cross.low - 1)), inside);
    emitSpans(frame, material, across, Span(higherOf(y.low, cross.high + 1), y.high), inside);
}

bool isIsland(ulong vertex, Place place) {
    return roll(vertex, ISLAND_SALT) < place.kind.islandOdds * place.share;
}

int cutOf(int half) {
    return (half * 10 + 8) / 17;
}

void octagon(Turtle frame, Material material, int half, Span z) {
    if (half > 0) {
        int cut = cutOf(half);
        frame.fill(material, boxOf(Span(-half, half - 1), Span(cut - half, half - cut - 1), z));
        frame.fill(material, boxOf(Span(cut - half, half - cut - 1), Span(-half, half - 1), z));
    }
}

void island(Turtle down, ref const Materials materials) {
    int top = ISLAND_TOP;
    foreach (step; 0 .. ISLAND_DEPTH) {
        int half = ISLAND_RADIUS - (step * step * ISLAND_RADIUS) / (ISLAND_DEPTH * ISLAND_DEPTH);
        Material material = materials.island;
        if (step == 0) {
            material = materials.turf;
        } else if (step < ISLAND_SOIL) {
            material = materials.soil;
        }
        octagon(down, material, half, Span(top + step, top + step));
    }
    down.fill(materials.joint, boxOf(Span(-1, 0), Span(-1, 0), Span(top - ISLAND_TRUNK, top - 1)));
    down.fill(materials.leaves, boxOf(Span(-3, 2), Span(-3, 2), Span(top - ISLAND_TRUNK - 3, top - ISLAND_TRUNK)));
    down.fill(materials.leaves, boxOf(Span(-2, 1), Span(-2, 1), Span(top - ISLAND_TRUNK - 4, top - ISLAND_TRUNK - 4)));
}

Turtle downFrom(Turtle frame) {
    Axis up = steeperAxisOf(frame);
    return along(frame, wayOf(up, downOf(frame, up)));
}

bool isDownShared(Turtle start) {
    Turtle end = start.forward(1);
    Axis up = verticalOf(start);
    return up != Axis.z && verticalOf(end) == up && downOf(end, up) == downOf(start, up);
}

void bridge(Turtle start, Material planks) {
    Axis up = verticalOf(start);
    int from = ISLAND_RADIUS / 2;
    start.fill(planks, boxAcross(up, Span(-BRIDGE_HALF, BRIDGE_HALF - 1), near(downOf(start, up), ISLAND_TOP, ISLAND_TOP + 1), Span(from, start.edgeCells() - 1 - from)));
}

void drift(Turtle start, Lie lie, ref Rule rule, ref const Sides sides) {
    double bottom = -rule.abyss * start.edgeCells();
    if ((sides.ends[0].kind.islandOdds > 0 || sides.ends[1].kind.islandOdds > 0) && probeOpen(start, lie.near) && probeOpen(start.forward(1), lie.far) && (lie.near > bottom || lie.far > bottom)) {
        ulong first = start.probeHash(SitePart.vertex);
        ulong second = start.forward(1).probeHash(SitePart.vertex);
        if (verticalOf(start) == Axis.z) {
            Turtle down = start;
            ulong top = first;
            Place place = sides.ends[0];
            if (riseOf(start, Axis.z) > 0) {
                down = backOf(start);
                top = second;
                place = sides.ends[1];
            }
            if (isIsland(top, place) && blockedOf(start, rule) == Blocked.none) {
                island(down, rule.lattice.materials);
            }
        } else if (sides.along.found == Found.some && isDownShared(start) && isIsland(first, sides.along.place) && isIsland(second, sides.along.place) && blockedOf(start, rule) == Blocked.none && blockedOf(downFrom(start), rule) == Blocked.none && blockedOf(downFrom(backOf(start)), rule) == Blocked.none) {
            bridge(start, rule.lattice.materials.bridge);
        }
    }
}

struct Neighbor {
    Turtle frame;
    ulong vertex;
}

Neighbor highestAround(Turtle frame) {
    Neighbor best = Neighbor(frame, 0);
    foreach (way; waysFrom(frame)) {
        Turtle next = way.forward(1);
        ulong vertex = next.probeHash(SitePart.vertex);
        if (vertex > best.vertex) {
            best = Neighbor(next, vertex);
        }
    }
    return best;
}

int stepsToTrunk(Turtle frame, ulong vertex) {
    Turtle at = frame;
    ulong here = vertex;
    Neighbor up = highestAround(at);
    int steps = 0;
    while (steps < LIMB_STEPS && up.vertex > here) {
        at = up.frame;
        here = up.vertex;
        up = highestAround(at);
        steps += 1;
    }
    return steps;
}

struct Limb {
    int half;
    Found found;
}

bool isLongLimb(Turtle start, ref const Region kind) {
    return roll(start.probeHash(SitePart.line), LONG_LIMB_SALT) < kind.longLimbOdds;
}

Limb limbOf(Turtle start, Lie lie, ref Rule rule, ref const Sides sides) {
    if (sides.along.found == Found.none || !(sides.along.place.kind.limbOdds > 0 || sides.along.place.kind.longLimbOdds > 0)) {
        return Limb.init;
    } else if (!probeOpenEdge(start, lie, rule.abyss) || isWellVertex(start) || isWellVertex(start.forward(1)) || blockedOf(start, rule) != Blocked.none) {
        return Limb.init;
    } else if (isLongLimb(start, *sides.along.place.kind)) {
        return Limb(LONG_LIMB, Found.some);
    } else {
        Turtle end = start.forward(1);
        ulong first = start.probeHash(SitePart.vertex);
        ulong second = end.probeHash(SitePart.vertex);
        Turtle child = start;
        ulong childVertex = first;
        ulong other = second;
        if (second < first) {
            child = end;
            childVertex = second;
            other = first;
        }
        if (roll(childVertex, LIMB_SALT) < sides.along.place.kind.limbOdds * sides.along.share && highestAround(child).vertex == other) {
            int half = LIMB_STEPS + 1 - stepsToTrunk(child, childVertex);
            if (half >= LEAST_LIMB) {
                return Limb(half, Found.some);
            } else {
                return Limb.init;
            }
        } else {
            return Limb.init;
        }
    }
}

bool isRingedLimb(Turtle start, ref const Sides sides) {
    return sides.along.found == Found.some && (isLongLimb(start, *sides.along.place.kind) || isRinged(start.probeHash(SitePart.edge), sides.along.place.kind.ringOdds));
}

void branch(Turtle start, Lie lie, ref Rule rule, ref const Sides sides) {
    Limb limb = limbOf(start, lie, rule, sides);
    if (limb.found == Found.some) {
        int length = start.edgeCells();
        Span across = Span(-limb.half, limb.half - 1);
        start.fill(rule.lattice.materials.limb, boxOf(across, across, Span(0, length - 1)));
        if (isRingedLimb(start, sides)) {
            void layRing(Material material, Box box) {
                start.fill(material, box);
            }
            eachRing!layRing(limb.half, length / 2, rule.lattice.materials);
        }
    }
}

void limbLamps(Turtle start, Lie lie, ref Rule rule, ref const Sides sides) {
    if (isRingedLimb(start, sides)) {
        Limb limb = limbOf(start, lie, rule, sides);
        if (limb.found == Found.some) {
            void emitRing(Material material, Box box) {
                start.emit(material, box);
            }
            eachRing!emitRing(limb.half, start.edgeCells() / 2, rule.lattice.materials);
        }
    }
}

bool probeOpenEdge(Turtle start, Lie lie, double abyss) {
    double bottom = -abyss * start.edgeCells();
    if (!(lie.near > bottom || lie.far > bottom)) {
        return false;
    } else {
        return probeOpen(start, lie.near) && probeOpen(start.forward(1), lie.far);
    }
}

bool isPoled(Turtle start, Lie lie, ref Rule rule, ref const Sides sides) {
    if (sides.along.found == Found.none || !(roll(start.probeHash(SitePart.line), POLE_SALT) < sides.along.place.kind.poleOdds)) {
        return false;
    } else {
        return axisOf(start) == Axis.z && probeOpenEdge(start, lie, rule.abyss) && !isWellVertex(start) && !isWellVertex(start.forward(1)) && blockedOf(start, rule) == Blocked.none;
    }
}

void eachPoleBead(alias lay)(Turtle start, Material beacon) {
    int length = start.edgeCells();
    int at = BEAD_MARGIN;
    uint turn = 0;
    while (at <= length - 1 - BEAD_MARGIN) {
        Span outside = Span(POLE_BEAM, POLE_BEAM);
        Span inside = Span(-POLE_BEAM - 1, -POLE_BEAM - 1);
        Span middle = Span(-1, 0);
        Span level = Span(at, at);
        Box[4] sides = [boxOf(outside, middle, level), boxOf(middle, outside, level), boxOf(inside, middle, level), boxOf(middle, inside, level)];
        lay(beacon, sides[turn % sides.length]);
        turn += 1;
        at += BEAD_EVERY;
    }
}

void pole(Turtle start, Lie lie, ref Rule rule, ref const Sides sides) {
    if (isPoled(start, lie, rule, sides)) {
        Span beam = Span(-POLE_BEAM, POLE_BEAM - 1);
        start.fill(rule.lattice.materials.pole, boxOf(beam, beam, Span(0, start.edgeCells() - 1)));
        void layBead(Material material, Box box) {
            start.fill(material, box);
        }
        eachPoleBead!layBead(start, rule.lattice.materials.beacon);
    }
}

void poleLamps(Turtle start, Lie lie, ref Rule rule, ref const Sides sides) {
    if (isPoled(start, lie, rule, sides)) {
        void emitBead(Material material, Box box) {
            start.emit(material, box);
        }
        eachPoleBead!emitBead(start, rule.lattice.materials.beacon);
    }
}

Lamp starOf(Turtle start, Lie lie, double abyss, double odds, double twinOdds, Material material) {
    ulong edge = start.probeHash(SitePart.edge);
    if (roll(edge, STAR_SALT) < odds && probeOpenEdge(start, lie, abyss) && !isWellEdge(start)) {
        Span column = start.column();
        ulong width = column.high - column.low + 1;
        int x = column.low + cast(int)(mixed(edge, STAR_ACROSS_SALT) % width);
        int y = column.low + cast(int)(mixed(edge, STAR_SIDE_SALT) % width);
        int z = cast(int)(mixed(edge, STAR_HEIGHT_SALT) % cast(ulong)(start.edgeCells() - 1));
        int twin = 0;
        if (roll(edge, TWIN_SALT) < twinOdds) {
            twin = 1;
        }
        return Lamp(Found.some, boxOf(Span(x, x), Span(y, y), Span(z, z + twin)), EVERY_HEIGHT, material);
    } else {
        return Lamp.init;
    }
}

Lamp regionalStarOf(Turtle start, Lie lie, ref Rule rule, ref const Sides sides) {
    if (sides.along.found == Found.none) {
        return Lamp.init;
    } else {
        const(Region)* kind = sides.along.place.kind;
        Lamp star = starOf(start, lie, rule.abyss, kind.starOdds * sides.along.share, kind.twinOdds, kind.star);
        if (star.found == Found.some && isStarBuried(start, star.box, rule)) {
            return Lamp.init;
        } else {
            return star;
        }
    }
}

bool isStarBuried(Turtle start, Box box, ref Rule rule) {
    return isInBoulder(start, box.low.x, box.low.y, box.low.z, rule) || isInBoulder(start, box.high.x, box.high.y, box.high.z, rule);
}

void paintStar(Turtle start, Lamp star) {
    if (star.found == Found.some) {
        start.fill(star.material, star.box, star.rhythm);
    }
}

void emitStar(Turtle start, Lamp star) {
    if (star.found == Found.some) {
        start.emit(star.material, star.box, star.rhythm);
    }
}

Rule regionalRule(double abyss, ulong ground, const(Lattice)* lattice, Memo* memo) {
    return Rule(Root(0, lattice), Weaving.regional, abyss - lattice.wayRules.brokenTop, lattice.wayRules.brokenTop, memo, ground);
}

bool probeUnderCrust(Turtle start, Lie placed) {
    return probeOpen(start, placed.near) || probeOpen(start.forward(1), placed.far);
}

void regional(Turtle start, Lie placed, double abyss, ulong ground, const(Lattice)* lattice, Memo* memo) {
    Rule rule = regionalRule(abyss, ground, lattice, memo);
    if (probeUnderCrust(start, placed)) {
        Sides sides = sidesOf(start, rule);
        Lie lie = lifted(placed, rule, start.edgeCells());
        layWays(start, rule);
        hang(start, lie, rule, sides);
        drift(start, lie, rule, sides);
        branch(start, lie, rule, sides);
        pole(start, lie, rule, sides);
        paintStar(start, regionalStarOf(start, lie, rule, sides));
        boulders(start, rule, sides);
    }
    crustStrands(start, rule);
}

void regionalLamps(Turtle start, Lie placed, double abyss, ulong ground, const(Lattice)* lattice, Memo* memo) {
    Rule rule = regionalRule(abyss, ground, lattice, memo);
    if (probeUnderCrust(start, placed)) {
        Sides sides = sidesOf(start, rule);
        Lie lie = lifted(placed, rule, start.edgeCells());
        hangLamps(start, lie, rule, sides);
        limbLamps(start, lie, rule, sides);
        poleLamps(start, lie, rule, sides);
        emitStar(start, regionalStarOf(start, lie, rule, sides));
        boulderLamps(start, rule, sides);
        emitWays(start, rule);
    }
    crustLamps(start, rule);
}

void deepen(const(Declare)* declare, KindTag ground, ref const Lattice lattice) {
    declare.under(declare, ground, LOOK, Below.crust, 0, lattice.tuning.loadRadius);
}
