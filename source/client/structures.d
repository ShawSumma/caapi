module client.structures;

import common.worldgen.blueprint : Spin, Turning, ZoneTurn;

import core.stdc.math : asin, asinh, atan2, cos, cosh, fabsf, sin, sinh, sqrt;
import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcpy, strlen;
import base.array : Array;
import base.clock : Allowance, Deadline, nowMilliseconds;
import base.hashmap : HashMap, Present;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE, clamped, higherOf;
import base.parallel : Executor;
import base.splitmix : SplitMix, unitOf;
import base.stdio : snprintf;
import base.vector3 : Vec3;
import client.plugins : NamedVoid, registry, worldCount;
import client.sowing : SowCall, hasRolledVertex, probeSown, probeSownBy, visitRolledVertices;
import client.tiles : Blocking, FootCall, PortCall, RoomCall, TileCall,TileCalls, TileSpan, TileWork, isTiledBy, visitTilesAt;
import common.graph : Graph, NodeId, nextClimateEra;
import common.look : Look, lookNamed;
import common.node : ChunkLayout;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.blueprint : Below, BlueprintBuilder, BuilderPhase, CellBox, Cover, PLACER, PaintOwner, PaintResult, Rhythm, SiteLine, Under;
import common.worldgen.generation : StructureWorld, Worldgen;
import common.worldgen.horospheres : ChunkPoint, chunkPointOf, Fill, GravityPull, Grounds, ensureGrounds, HorosphereId, HorosphereKind, Horospheres, LOWEST_RISE_EDGES, ROOT, Rise, Thickness, TileReach, columnGravityShare, columnUp, dropGround, edgeOf, ensureClimateHere, ensureBottomAt, ensureColumnSite, ensureHorospheresAt, ensurePlaneIn, ensureRise, ensureUndersideAt, openHorosphere;
import common.worldgen.palette : dressNamed;
import common.worldgen.plane : Plane;
import common.worldgen.store : AheadPass, AheadStart, Grower, NodeMark, TileKey;
import common.worldgen.strokes : BoxSection, PlacedStroke, StrokeForm, placedBox, placedStroke;
import common.worldgen.structure : ClaimKey, ColumnSpot, PLACE_SLACK, RootedCorner, SiteFrame, anchorBits, calmAt, edgeCells, edgeLength, ensureClaimKey, ensureSiteHash, ensureSiteOrigin, forwarded, frameOf, isBeyond, moveToLevel, rootSite, sideAxis, siteOf, sitePlacement, spreadCalm, turnSite;
import geometry.honeycomb : Corner, Face, faces, nodeToCorner;
import geometry.lorentz : Motion, Point, Vec4;
import plugins.api.api : Shell, ShellRegion;
import common.worldgen.shell : MOST_SHELL_REGIONS, WorldShell, mazeLevelsOf, warpOctaves;
import plugins.api.api : Api, Box, Choices, ColumnCell, Down, Extent, Heights, HorosphereForm, KindId, KindTag, Material, Pen, PortRule, Repeat, RisingKind, RoomEdge, RoomTag, Section, Sight, SightKind, Site, SitePart, Sowing, Span, Spot, Structure, Surface, Tile, Traced, Turn, Weight;
import common.worldgen.climate : Climate, Land, coverOf, ensureCubeClimate, soilOf;
import common.worldgen.horospheres : Ground;
import common.worldgen.palette : GroundDress, palette, shapedBy;
import plugins.api.api : ApiRhythm = Rhythm;

enum size_t MESSAGE_CAPACITY = 1024;
enum string UNBOUNDED_PAINT = "paints bounded heights: give the box a z range";
enum string ONLY_WORLD_SHELLS = "only the world's own structure declares a shell around it";
enum string ONLY_LAMPS_EMIT = "only a lamp tile emits, when the engine asks where the lamps are";
enum string BOUNDED_ZONE = "a zone covers bounded heights: give its box a z range";
enum string UNKNOWN_LOOK = "names a look that no mod defines";
enum string PLAIN_LOOK = "base:sky";
enum string BAD_PEN_DRAW = "a pen draws a length of at least zero with radii above zero";
enum string BAD_BOX_DRAW = "a pen draws a box of a length of at least zero, each side's low edge below its high edge";
enum string ONLY_WORLD_TILES_GROUND = "only the world's own structure tiles the ground, and only once";
enum string ONLY_WORLD_TILES_EDGES = "only the world's own structure tiles the edges, and only once";
enum string ONLY_WORLD_TILES_VERTICES = "only the world's own structure tiles the vertices, and only once";
enum string ONLY_WORLD_FLATTENS = "only the world's own structure flattens the ground";
enum string ONLY_WORLD_TURNS_GRAVITY = "only the world's own structure turns gravity around";
enum string ONLY_WORLD_SETS_LOAD_RADIUS = "only the world's own structure sets how far around a body it is loaded";
enum string ONLY_WORLD_SOWS = "only the world's own structure sows, and only once";
enum string ONLY_WORLD_GIVES_KINDS ="only the world's own structure gives horospheres their kinds";
enum string ONLY_WORLD_SETS_LOOK = "only the world's own structure sets how it looks";
enum string ONLY_WORLD_OPENS = "only the world's own structure opens horospheres";
enum string ONLY_WORLD_ROOTS = "only the world's own structure gives the root its kind, and only once";
enum string ONLY_WORLD_SHAPES_GROUND = "only the world's own structure gives a ground its crust, its bottom, its ports or its tile's reach";
enum string BOTTOM_UNDER_CRUST = "a ground's bottom lies below the whole of its crust: give the ground a crust first, thinner than the bottom is deep";
enum string NOT_AN_EDGE_CLAIM = "a site claims its vertex or face, not its edge";
enum string RULE_CANNOT_ROLL = "a port rule cannot roll: whoever asks must get the same answer, so decide from site:hash";
enum string ONLY_ROOMS_RETRACE = "only a room rule retraces what a ground's tile drew";
enum string SPROUT_BEHIND = "a grown structure paints only beyond its site's corner, as seen from the world's start";
enum string SPROUT_CANNOT_PLACE = "a grown structure cannot place: what it places would run by depth, not where someone is, so grow it";
enum string SPROUT_CANNOT_ROLL = "a grown structure cannot roll: it runs when someone comes near, in any order, so decide from site:hash";
enum string SPROUT_CANNOT_CLAIM = "a grown structure cannot claim: it runs when someone comes near, in any order";
enum string SPROUT_CANNOT_ROUTE = "a grown structure cannot lay the route or the entrance: it runs when someone comes near, in any order";
enum ulong PORT_SALT = 0x504F_5254_5F31;
enum string UNKNOWN_KIND = "unknown kind of horosphere";
enum double HALF_TURN = 3.141592653589793;
enum double VERTICAL_TOLERANCE = 1e-9;
enum Vec3!double ACROSS = Vec3!double(1, 0, 0);
enum Vec3!double UP = Vec3!double(0, 1, 0);
enum Vec3!double AHEAD = Vec3!double(0, 0, 1);
immutable Turn[4] GROUNDING_TURNS =[Turn.pitchDown, Turn.pitchUp, Turn.rollLeft, Turn.rollRight];
enum uint FACES_AROUND = 4;

struct StructureProblem {
    char[MESSAGE_CAPACITY] text = 0;

    bool isPresent() const {
        return text[0] != 0;
    }

    static StructureProblem fromMessage(const(char)[] name, const(char)* message) {
        StructureProblem problem;
        snprintf(problem.text.ptr, problem.text.length, "structure %.*s: %s", cast(int) name.length, name.ptr, message);
        return problem;
    }
}

struct QueuedStructure {
    SiteFrame site;
    Array!uint held;
    Array!ubyte data;
    Structure structure;
    uint key;
    uint author;
}

struct PenFrame {
    Motion!double frame;
    Vec4!double ground;
    uint node;

    static PenFrame fromPen(Pen pen) {
        PenFrame made;
        foreach (col; 0 .. 4) {
            foreach (row; 0 .. 4) {
                made.frame.m.c[col][row] = pen.frame[col * 4 + row];
            }
        }
        made.ground = Vec4!double(pen.ground);
        made.node = pen.node;
        return made;
    }

    Pen toPen() const {
        Pen pen;
        foreach (col; 0 .. 4) {
            foreach (row; 0 .. 4) {
                pen.frame[col * 4 + row] = frame.m.c[col][row];
            }
        }
        pen.ground = ground.c;
        pen.node = node;
        return pen;
    }

    Vec3!double up() const {
        Vec4!double local = frame.inverse() * ground;
        double length = sqrt(local.c[0] * local.c[0] + local.c[1] * local.c[1] + local.c[2] * local.c[2]);
        return Vec3!double(local.c[0] / length, local.c[1] / length, local.c[2] / length);
    }

    PenFrame moved(double distance) const {
        return PenFrame((frame * Motion!double.shift(Vec3!double(0, 0, distance))).orthonormalized(), ground, node);
    }

    PenFrame turned(Vec3!double from, Vec3!double toward, double degrees) const {
        return PenFrame(frame * planeRotation(from, toward, degrees * RADIANS_PER_DEGREE), ground, node);
    }

    PenFrame lifted(double degrees) const {
        return liftedAgainst(up(), degrees);
    }

    PenFrame liftedAgainst(Vec3!double rising, double degrees) const {
        double side = sqrt(rising.x * rising.x + rising.y * rising.y);
        if (side < VERTICAL_TOLERANCE) {
            return this;
        } else {
            double toUp = atan2(side, rising.z);
            double angle = clamped(degrees * RADIANS_PER_DEGREE, toUp - HALF_TURN, toUp);
            return PenFrame(frame * planeRotation(AHEAD, Vec3!double(rising.x / side, rising.y / side, 0), angle), ground, node);
        }
    }
}

Motion!double planeRotation(Vec3!double from, Vec3!double toward, double angle) {
    Motion!double rotation = Motion!double.identity();
    double turn = sin(angle);
    double shrink = cos(angle) - 1;
    foreach (col; 0 .. 3) {
        foreach (row; 0 .. 3) {
            rotation.m.c[col][row] += turn * (toward[row] * from[col] - from[row] * toward[col]) + shrink * (from[row] * from[col] + toward[row] * toward[col]);
        }
    }
    return rotation;
}

Vec4!double unitNormal(Plane plane) {
    double stretch = cosh(plane.height);
    return Vec4!double([plane.up.x * stretch, plane.up.y * stretch, plane.up.z * stretch, -sinh(plane.height)]);
}

struct SiteSpot {
    SiteFrame site;
    ColumnSpot spot;
}

SiteSpot siteSpotOf(ref GraphView view, PenFrame pen) {
    Position found = view.ensureNormalized(Position(view.idAt(pen.node), pen.frame.as!float()));
    ChunkPoint inChunk = chunkPointOf(found.local * Point!float.origin());
    Vec4!float ahead = inChunk.corner.nodeToCorner * found.local.m.column(2);
    uint along = 0;
    foreach (axis; 1 .. 3) {
        if (fabsf(ahead.c[axis]) > fabsf(ahead.c[along])) {
            along = axis;
        }
    }
    uint across = (along + 1) % 3;
    uint rest = (along + 2) % 3;
    byte sign = 1;
    float x = view.layout.cubeToGrid(inChunk.coords[along]);
    if (ahead.c[along] < 0) {
        sign = -1;
        x = -x;
    }
    Face[3] sides = inChunk.corner.faces;
    SiteFrame site = SiteFrame(0, view.slotOf(found.node).value, inChunk.corner, sides[along], sides[across], sign, 1, 1);
    return SiteSpot(site, ColumnSpot(x, view.layout.cubeToGrid(inChunk.coords[across]), view.layout.cubeToGrid(inChunk.coords[rest])));
}

Span columnOf(ubyte dimension) {
    return Span(-cast(int) dimension, dimension - 1);
}

double cellLengthOf(ref const ChunkLayout layout) {
    return edgeLength(layout).value / edgeCells(layout.dimension);
}

mixin template Refusing() {
    const(char)* refusal;

    void refuse(const(char)* message) {
        if (refusal is null) {
            refusal = message;
        }
    }

    void takeRefusal() {
        if (refusal !is null) {
            fail(refusal);
            refusal = null;
        }
    }
}

bool isWithin(Box area, Span column) {
    return area.low.x >= column.low && area.high.x <= column.high && area.low.y >= column.low && area.high.y <= column.high;
}

bool isOrdered(Box area) {
    return area.low.x <= area.high.x && area.low.y <= area.high.y && area.low.z <= area.high.z;
}

Vec3!int cellOf(ColumnCell cell) {
    return Vec3!int(cell.x, cell.y, cell.z);
}

CellBox cellBoxOf(Box area) {
    return CellBox(cellOf(area.low), cellOf(area.high), area.extent);
}

const(char)* boxRefusal(Box area, ApiRhythm rhythm, Span column) {
    if (!isOrdered(area)) {
        return "a box runs from high to low";
    } else if (!area.isWithin(column)) {
        return "a box leaves the site's column";
    } else if (rhythm.repeat == Repeat.rhythmic && (rhythm.every <= 0 || rhythm.span <= 0)) {
        return "a rhythm needs a positive every and span";
    } else {
        return null;
    }
}

Rhythm engineRhythm(ApiRhythm rhythm) {
    return Rhythm(rhythm.every, rhythm.from, rhythm.span, rhythm.repeat);
}

Array!ubyte copied(const(void)* data, size_t size) {
    Array!ubyte bytes;
    bytes.resize(size);
    if (size > 0) {
        memcpy(bytes.ptr, data, size);
    }
    return bytes;
}

Structure worldNamed(const(char)* name) {
    return registry().find(name[0 .. strlen(name)]);
}

enum WorldStep : ubyte {
    previous,
    next,
}

uint steppedWorld(uint index, WorldStep direction) {
    uint count = worldCount();
    uint step = count - 1;
    if (direction == WorldStep.next) {
        step = 1;
    }
    return (index + step) % count;
}

Worldgen worldgenAt(uint index) {
    return Worldgen.fromStructure(StructureWorld.fromName(registry().allNames()[index]));
}

bool isAlongFace(Plane ground, Face face) {
    Plane snapped = ground.snappedToFaces();
    return snapped == Plane.ofFace(face) || snapped == -Plane.ofFace(face);
}

Site groundedSite(ref GraphView view, Site site, HorosphereId over) {
    SiteFrame frame = view.moveToLevel(frameOf(site), 0);
    Plane ground = view.ensurePlaneIn(over, frame.node);
    SiteFrame lying = frame;
    foreach (turn; GROUNDING_TURNS) {
        if (!isAlongFace(ground, lying.ySide)) {
            SiteFrame turned = view.turnSite(frame, turn);
            if (isAlongFace(ground, turned.ySide)) {
                lying = turned;
            }
        }
    }
    return siteOf(lying);
}

double portOddsOf(ref GraphView view, ref const TileCalls calls, MaybeIndex!uint call) {
    if (call.exists) {
        return calls.ports.ptr[call.value].most;
    } else {
        return view.blueprint.portOdds;
    }
}

bool probeRuledPort(ref GraphView view, ref const TileCalls calls, MaybeIndex!uint call, const(Api)* api, Site site, HorosphereId over, double rolled) {
    if (!call.exists) {
        return true;
    } else {
        const(PortCall)* ruled = &calls.ports.ptr[call.value];
        return ruled.rule(api, groundedSite(view, site, over), rolled, ruled.data.ptr);
    }
}

bool probePort(ref GraphView view, ref const TileCalls calls, const(Api)* api, Site site, HorosphereId over) {
    MaybeIndex!uint call = calls.portCallOf(view.horospheres.tagOf(over));
    double odds = portOddsOf(view, calls, call);
    if (!(odds > 0)) {
        return false;
    } else {
        ulong hash = view.ensureSiteHash(frameOf(site), SitePart.vertex);
        double rolled = unitOf(SplitMix(hash ^ PORT_SALT).next());
        if (!(rolled < odds) || hash == view.ensureSiteHash(startOf(view, over), SitePart.vertex)) {
            return false;
        } else {
            bool ruled = probeRuledPort(view, calls, call, api, site, over, rolled);
            if (!ruled) {
                return false;
            } else {
                bool rising = view.ensureRisingTag(site, over).exists;
                return !rising;
            }
        }
    }
}

bool probeWorldPort(ref Graph graph, Site site) {
    if (graph.structures.grower.context is null) {
        return false;
    } else {
        StructureHost* host = cast(StructureHost*) graph.structures.grower.context;
        bool port = host.probePortAt(site);
        host.takeRefusal();
        return port;
    }
}

double probeCrust(ref GraphView view, Site site, HorosphereId over) {
    SiteFrame frame = frameOf(site);
    return view.crustAt(Position(view.idAt(frame.node), sitePlacement(frame, view.layout)), over);
}

double crustAt(ref GraphView view, Position place, HorosphereId over) {
    if (view.horospheres.crustOf(over).isBottomless()) {
        return double.infinity;
    } else {
        Position at = view.ensureNormalized(place);
        return view.ensureUndersideAt(over, at) / view.edgeOf();
    }
}

double penCrust(ref GraphView view, Pen pen, HorosphereId over) {
    PenFrame frame = PenFrame.fromPen(pen);
    return view.crustAt(Position(view.idAt(frame.node), frame.frame.as!float()), over);
}

double probeBottom(ref GraphView view, Site site, HorosphereId over) {
    if (!view.horospheres.crustOf(over).bottom.exists) {
        return double.infinity;
    } else {
        SiteFrame frame = frameOf(site);
        Position at = view.ensureNormalized(Position(view.idAt(frame.node), sitePlacement(frame, view.layout)));
        return view.ensureBottomAt(over, at) / view.edgeOf();
    }
}

double probeRelief(ref GraphView view, Site site, HorosphereId over) {
    if (view.horospheres.fillOf(over) != Fill.terrain) {
        return 0;
    } else {
        SiteFrame frame = frameOf(site);
        Position at = view.ensureNormalized(Position(view.idAt(frame.node), sitePlacement(frame, view.layout)));
        return view.ensureClimateHere(view.slotOf(at.node).value, at.local * Point!float.origin()).over(view.horospheres.dressOf(over)).relief / cellLengthOf(view.layout);
    }
}

SiteFrame startOf(ref GraphView view, HorosphereId over) {
    if (over == ROOT) {
        return rootSite(view.graph.anchorSlot);
    } else {
        return view.horospheres.horosphere(over).foot;
    }
}

KindTag ensureRisingTag(ref GraphView view, Site site, HorosphereId over) {
    SiteFrame at = view.moveToLevel(frameOf(site), 0);
    if (sideAxis(at.corner, view.horospheres.labelOf(over)) == 3) {
        return KindTag.init;
    } else {
        Rise rise = view.ensureRise(at.node, at.corner, over);
        if (rise.kind.exists) {
            return KindTag.of(view.horospheres.kinds.ptr[rise.kind.value].tag);
        } else {
            return KindTag.init;
        }
    }
}

struct KeptSight {
    Sight declared;
    Array!ubyte data;
    Array!ubyte title;
}

struct UncoveredTile {
    TileKey key;
    SiteFrame site;
    HorosphereId over;
    int segment;
    TileSpan span;
}

struct StructureHost {
    BlueprintBuilder builder;
    Array!(Array!QueuedStructure) queue;
    HashMap!(NodeId, Array!QueuedStructure) sprouts;
    uint waiting;
    uint grownByThis;
    TileCalls calls;
    TileCalls lamps;
    TileWork tiles;
    Executor executor;
    SplitMix random;
    Api api;
    StructureWorld name;
    Choices choices;
    uint key;
    uint nextKey;
    uint rules;
    StructureProblem problem;
    Array!KeptSight sights;
    Array!(HashMap!(NodeId, Present)) seeded;
    Array!UncoveredTile uncovered;

    mixin Refusing;

    static StructureHost make(ref Graph graph) {
        StructureHost host;
        host.builder = BlueprintBuilder.make(graph);
        host.random = SplitMix(graph.anchorBits(graph.anchorSlot));
        host.name = StructureWorld.fromName(graph.worldgen.structureName());
        host.choices = graph.worldgen.choices();
        return host;
    }

    bool hasCover() const {
        foreach (call; calls.kinds.slice()) {
            if (call.tile !is null) {
                return true;
            }
        }
        return calls.root.tile !is null || calls.vertex.tile !is null || calls.hasEdge || calls.feet.length > 0;
    }

    void build(SiteFrame root) {
        api = mainApi(&this);
        tiles.calls = &calls;
        Structure world = registry().find(name.name());
        if (world is null) {
            fail("no plugin has a world by this name");
        } else {
            world(&api, siteOf(root), &choices);
            takeRefusal();
        }
    }

    void fail(const(char)* message) {
        if (!problem.isPresent) {
            problem = StructureProblem.fromMessage(name.name(), message);
        }
    }

    void grow(ref Graph graph, int through) {
        builder.graph = &graph;
        while (!problem.isPresent && nextKey < queue.length && cast(int) nextKey <= through) {
            size_t index = 0;
            while (!problem.isPresent && index < queue.ptr[nextKey].length) {
                run(queue.ptr[nextKey].ptr[index]);
                index += 1;
            }
            if (!problem.isPresent) {
                queue.ptr[nextKey].release();
                nextKey += 1;
            }
        }
    }

    void run(ref QueuedStructure queued) {
        key = queued.key;
        builder.growFrom(queued.key);
        runQueued(queued);
    }

    void runQueued(ref QueuedStructure queued) {
        foreach (slot; queued.held.slice()) {
            builder.graph.unreference(slot);
        }
        queued.held.release();
        grownByThis = 0;
        queued.structure(&api, siteOf(queued.site), queued.data.ptr);
        queued.data.release();
        takeRefusal();
    }

    void sprout(ref Graph graph, uint slot) {
        builder.graph = &graph;
        BlueprintBuilder held = builder;
        builder.known = Array!SiteLine.init;
        uint grown = grownByThis;
        const(char)* pending = refusal;
        refusal = null;
        if (!problem.isPresent && isSeedDue(graph.view, slot)) {
            seed(graph, slot);
        }
        NodeId id = graph.idAt(slot);
        Array!QueuedStructure* found = sprouts.find(id);
        while (!problem.isPresent && found !is null) {
            Array!QueuedStructure ready = *found;
            sprouts.remove(id);
            foreach (ref queued; ready.slice()) {
                waiting -= 1;
                builder.sproutFrom(slot, queued.author);
                runQueued(queued);
            }
            ready.release();
            found = sprouts.find(id);
        }
        builder.known.release();
        builder = held;
        grownByThis = grown;
        refusal = pending;
    }

    bool isSeedDueBy(ref GraphView view, uint index, uint slot) {
        return view.hasRolledVertex(calls.sowings.ptr[index], slot) && seeded.ptr[index].find(view.idAt(slot)) is null;
    }

    bool isSeedDue(ref GraphView view, uint slot) {
        uint index = 0;
        while (index < calls.sowings.length && !isSeedDueBy(view, index, slot)) {
            index += 1;
        }
        return index < calls.sowings.length;
    }

    void seed(ref Graph graph, uint slot) {
        foreach (index; 0 .. cast(uint) calls.sowings.length) {
            if (!problem.isPresent && isSeedDueBy(graph.view, index, slot)) {
                seedBy(graph, index, slot);
            }
        }
    }

    void seedBy(ref Graph graph, uint index, uint slot) {
        seeded.ptr[index].insert(graph.idAt(slot), Present.init);
        void onRoll(SiteFrame ground) {
            Site frame;
            rules += 1;
            bool sown = builder.graph.view.probeSownBy(calls.sowings.ptr[index], calls, &api, siteOf(ground), &frame);
            rules -= 1;
            takeRefusal();
            if (sown) {
                grownByThis = 0;
                builder.sproutFrom(slot, builder.blueprint.addAuthor(PLACER, graph.idAt(slot).spice() ^ ground.corner ^ (cast(ulong) index << 40)));
                calls.sowings.ptr[index].structure(&api, frame, calls.sowings.ptr[index].data.ptr);
                takeRefusal();
            }
        }
        graph.view.visitRolledVertices!onRoll(calls.sowings.ptr[index], slot);
    }

    bool probeSownAt(Site vertex, Site* ground) {
        return probeSownOver(vertex, ROOT, ground);
    }

    bool probeSownOver(Site vertex, HorosphereId over, Site* ground) {
        rules += 1;
        bool sown = builder.graph.view.probeSown(calls, &api, vertex, over, ground);
        rules -= 1;
        return sown;
    }

    bool isSowingOn(KindTag ground) const {
        uint index = 0;
        while (index < calls.sowings.length && calls.sowings.ptr[index].ground != ground) {
            index += 1;
        }
        return index < calls.sowings.length;
    }

    void sow(const(Sowing)* sowing) {
        if (builder.isGrowing || isSowingOn(sowing.ground)) {
            refuse(ONLY_WORLD_SOWS);
        } else if (sowing.structure is null || !(sowing.odds >= 0) || sowing.odds > 1) {
            refuse("sowing takes a structure and a chance per vertex from 0 to 1");
        } else {
            calls.sowings.append(SowCall(sowing.odds, sowing.heights, sowing.rule, copied(sowing.ruleData, sowing.ruleSize), sowing.structure, copied(sowing.data, sowing.size), sowing.ground));
            HashMap!(NodeId, Present) sown;
            sown.admitReaders();
            seeded.append(sown);
            uint index = cast(uint) calls.sowings.length - 1;
            foreach (slot; 0 .. builder.graph.slotCount) {
                if (builder.graph.isLive(slot) && (builder.graph.isFinished(slot) || builder.graph.horospheres.hasHorospheresAt(slot)) && builder.graph.view.hasRolledVertex(calls.sowings.ptr[index], slot)) {
                    seeded.ptr[index].insert(builder.graph.idAt(slot), Present.init);
                }
            }
        }
    }

    size_t cover(ref Graph graph, const(uint)[] slots, Deadline deadline) {
        builder.graph = &graph;
        if (!problem.isPresent && hasCover()) {
            void onTile(TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
                coverTile(graph, key, site, over, segment, span);
            }
            uncovered.clear();
            size_t visited = 0;
            while (visited < slots.length && (visited == 0 || !deadline.isOverdue(nowMilliseconds()))) {
                visitTilesAt!onTile(graph.view, calls, slots[visited]);
                visited += 1;
            }
            if (uncovered.length > 0) {
                tiles.settle(graph, executor);
                foreach (ref wanted; uncovered.slice()) {
                    tiles.addTask(graph, wanted.key, wanted.site.node, null, wanted.over, wanted.site, wanted.segment, wanted.span);
                }
                runTiles(graph);
            }
            return visited;
        } else {
            return slots.length;
        }
    }

    void coverAll(ref Graph graph, const(uint)[] slots, Deadline deadline) {
        builder.graph = &graph;
        if (!problem.isPresent && hasCover()) {
            tiles.coverAll(graph, slots, executor, deadline);
            if (tiles.hasFailed) {
                fail(tiles.failure.ptr);
            }
        }
    }

    void coverTile(ref Graph graph, TileKey key, SiteFrame site, HorosphereId over, int segment, TileSpan span) {
        const(uint)* known = graph.structures.tiledFaces.find(key);
        if (known !is null && !graph.structures.blueprint.tiles.ptr[*known].isDropped) {
            graph.structures.blueprint.useTile(*known);
        } else {
            uncovered.append(UncoveredTile(key, site, over, segment, span));
        }
    }

    void runTiles(ref Graph graph) {
        tiles.fallbackTiles += cast(uint) tiles.tasks.length;
        tiles.runTasks(graph, executor, Deadline.init, Blocking.paintedHere);
        if (tiles.hasFailed) {
            fail(tiles.failure.ptr);
        }
    }

    AheadStart paintAhead(ref Graph graph, const(uint)[] candidates, Executor chosen, Allowance allowance) {
        executor = chosen;
        builder.graph = &graph;
        AheadStart started = AheadStart.none;
        if (!problem.isPresent && hasCover()) {
            started = tiles.paintAhead(graph, candidates, executor, allowance);
            if (tiles.hasFailed) {
                fail(tiles.failure.ptr);
            }
        }
        return started;
    }

    void settleAhead(ref Graph graph, Executor chosen) {
        executor = chosen;
        builder.graph = &graph;
        tiles.settle(graph, executor);
        if (tiles.hasFailed) {
            fail(tiles.failure.ptr);
        }
    }

    AheadStart startAhead(ref Graph graph, const(uint)[] candidates, Executor chosen, Allowance allowance) {
        executor = chosen;
        builder.graph = &graph;
        AheadStart started = AheadStart.none;
        if (!problem.isPresent && hasCover()) {
            started = tiles.startAhead(graph, candidates, executor, allowance);
            if (tiles.hasFailed) {
                fail(tiles.failure.ptr);
            }
        }
        return started;
    }

    AheadPass finishAhead(ref Graph graph, Executor chosen) {
        executor = chosen;
        builder.graph = &graph;
        AheadPass pass = tiles.finishAhead(graph, executor);
        if (tiles.hasFailed) {
            fail(tiles.failure.ptr);
        }
        return pass;
    }

    void enqueue(QueuedStructure queued) {
        while (queue.length <= queued.key) {
            queue.append(Array!QueuedStructure.init);
        }
        builder.graph.reference(queued.site.node);
        queued.held.append(queued.site.node);
        queue.ptr[queued.key].append(queued);
    }

    ref GraphView hostView() {
        return builder.graph.view;
    }

    ubyte dimension() const {
        return builder.graph.layout.dimension;
    }

    Span column() const {
        return columnOf(dimension());
    }

    double cellLength() const {
        return cellLengthOf(builder.graph.layout);
    }

    void paint(Site site, Material material, Box area, ApiRhythm rhythm, Cover cover) {
        const(char)* wrong = boxRefusal(area, rhythm, column());
        if (wrong !is null) {
            refuse(wrong);
        } else {
            PaintResult result = builder.paint(frameOf(site), cellBoxOf(area), engineRhythm(rhythm), material, cover);
            if (result == PaintResult.endless) {
                refuse(UNBOUNDED_PAINT);
            } else if (result == PaintResult.behind && isSprouting) {
                refuse(SPROUT_BEHIND);
            } else if (result == PaintResult.behind) {
                refuse("paints too far behind its site: a placed structure stays near where it was placed");
            }
        }
    }

    void zone(Site site, Box area, Down down, Weight weight, Spin spin, ZoneTurn turn) {
        const(char)* wrong = boxRefusal(area, ApiRhythm(0, 0, 0, Repeat.always), column());
        if (wrong !is null) {
            refuse(wrong);
        } else if (area.extent == Extent.endless) {
            refuse(BOUNDED_ZONE);
        } else if (!(weight.atLow >= 0) || !(weight.atHigh >= 0)) {
            refuse("a zone's weight is at least zero");
        } else {
            PaintResult result = builder.declareZone(frameOf(site), cellBoxOf(area), down, weight, spin, turn);
            if (result == PaintResult.behind && isSprouting) {
                refuse(SPROUT_BEHIND);
            } else if (result == PaintResult.behind) {
                refuse("declares a zone too far behind its site: a placed structure stays near where it was placed");
            }
        }
    }

    void room(Site site, Box area, RoomTag named) {
        const(char)* wrong = boxRefusal(area, ApiRhythm(0, 0, 0, Repeat.always), column());
        if (wrong !is null) {
            refuse(wrong);
        } else if (area.extent == Extent.endless) {
            refuse("a room covers bounded heights: give its box a z range");
        } else if (!named.exists) {
            refuse("a room is named by the area it is");
        } else {
            PaintResult result = builder.declareRoom(frameOf(site), cellBoxOf(area), named);
            if (result == PaintResult.behind && isSprouting) {
                refuse(SPROUT_BEHIND);
            } else if (result == PaintResult.behind) {
                refuse("names a room too far behind its site: a placed structure stays near where it was placed");
            }
        }
    }

    void roomEdges(RoomEdge rule, const(void)* data, size_t size) {
        if (builder.isGrowing || calls.room.rule !is null) {
            refuse("only the world's own structure says which rooms its edges build, and only once");
        } else if (rule is null) {
            refuse("a room rule is a function");
        } else {
            calls.room = RoomCall(rule, copied(data, size));
        }
    }

    bool isSprouting() const {
        return builder.phase == BuilderPhase.sprouting;
    }

    bool grow(Site site, Structure structure, const(void)* data, size_t size) {
        SiteFrame frame = frameOf(site);
        RootedCorner origin = builder.graph.view.ensureSiteOrigin(frame);
        uint root = origin.key.slot;
        if (builder.graph.isFinished(root) || builder.graph.horospheres.hasHorospheresAt(root) || (isSprouting && !builder.graph.view.isBeyond(root, builder.root))) {
            return false;
        } else {
            builder.graph.structures.at(root).marks.set(NodeMark.sprouting);
            ulong mark = builder.graph.idAt(root).spice() ^ (cast(ulong) origin.key.feature << 32 | grownByThis);
            grownByThis += 1;
            QueuedStructure made = QueuedStructure(frame, Array!uint.init, copied(data, size), structure, 0, builder.blueprint.addAuthor(builder.author, mark));
            builder.graph.reference(frame.node);
            made.held.append(frame.node);
            builder.graph.reference(root);
            made.held.append(root);
            NodeId id = builder.graph.idAt(root);
            Array!QueuedStructure* found = sprouts.find(id);
            if (found !is null) {
                found.append(made);
            } else {
                Array!QueuedStructure list;
                list.append(made);
                sprouts.insert(id, list);
            }
            waiting += 1;
            return true;
        }
    }

    void weigh(KindId kind, double weight) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!isKnownKind(kind) || builder.graph.horospheres.kinds.ptr[kind.value].form != HorosphereForm.dropped) {
            refuse("only a kind of the dropped form is given a weight");
        } else if (!(weight > 0)) {
            refuse("a ground's weight is above zero");
        } else {
            builder.graph.horospheres.kinds.ptr[kind.value].weight = cast(float) weight;
        }
    }

    void dropUnder(KindId ground, KindId dropped, uint edges) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!isKnownKind(ground) || !isKnownKind(dropped)) {
            refuse(UNKNOWN_KIND);
        } else if (builder.graph.horospheres.kinds.ptr[dropped.value].form != HorosphereForm.dropped) {
            refuse("dropUnder drops a kind of the dropped form");
        } else if (builder.graph.horospheres.kinds.ptr[ground.value].form == HorosphereForm.dropped || builder.graph.horospheres.isUprightKind(cast(ubyte) ground.value)) {
            refuse("a ground is dropped under a risen ground that lies flat");
        } else if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            refuse("a ground is dropped at least two edges");
        } else {
            builder.graph.horospheres.kinds.ptr[ground.value].dropsKind = MaybeIndex!ubyte.of(cast(ubyte) dropped.value);
            builder.graph.horospheres.kinds.ptr[ground.value].dropsEdges = cast(ubyte) edges;
        }
    }

    void bears(KindId kind, double share, uint leastEdges) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!isKnownKind(kind)) {
            refuse(UNKNOWN_KIND);
        } else if (!(share >= 0) || share > 1) {
            refuse("the share of a ground's vertices that bear grounds is from 0 to 1");
        } else if (leastEdges < LOWEST_RISE_EDGES || leastEdges > builder.graph.horospheres.tallestRise) {
            refuse("a ground rises at least two edges and at most as far as the tallest rise");
        } else {
            builder.graph.horospheres.kinds.ptr[kind.value].bears = cast(float) share;
            builder.graph.horospheres.kinds.ptr[kind.value].leastRise = cast(ubyte) leastEdges;
        }
    }

    void dress(KindId kind, const(char)[] name) {
        MaybeIndex!ubyte found = dressNamed(name);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!isKnownKind(kind) || builder.graph.horospheres.kinds.ptr[kind.value].form != HorosphereForm.dropped) {
            refuse("only a kind of the dropped form is dressed");
        } else if (!found.exists) {
            refuse("names a ground dress that no mod defines");
        } else {
            builder.graph.horospheres.kinds.ptr[kind.value].dress = found;
        }
    }

    void dropGroundAt(Site site, KindId kind, uint edges) {
        SiteFrame frame = frameOf(site);
        if (!isSprouting) {
            refuse("only a grown structure drops a ground: it has to be there before anyone looks past its corner");
        } else if (!isKnownKind(kind) || builder.graph.horospheres.kinds.ptr[kind.value].form != HorosphereForm.dropped) {
            refuse("dropGround takes a kind of the dropped form");
        } else if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            refuse("a ground is dropped at least two edges");
        } else if (builder.graph.view.ensureSiteOrigin(frame).key.slot != builder.root || builder.graph.horospheres.hasHorospheresAt(builder.root)) {
            refuse("a ground is dropped from the grown structure's own corner");
        } else {
            Corner corner = cast(Corner) builder.graph.view.ensureSiteOrigin(frame).key.feature;
            SiteFrame down = builder.graph.view.moveToLevel(frame, 0);
            if (!(*builder.graph).dropGround(builder.root, corner, down, cast(ubyte) kind.value, cast(ubyte) edges)) {
                refuse("one corner drops one ground");
            }
        }
    }

    bool place(Site site, Structure structure, const(void)* data, size_t size) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_PLACE);
            return true;
        }
        SiteFrame frame = frameOf(site);
        RootedCorner origin = builder.graph.view.ensureSiteOrigin(frame);
        if (cast(int) origin.depth + PLACE_SLACK >= cast(int) key) {
            enqueue(QueuedStructure(frame, Array!uint.init, copied(data, size), structure, higherOf(origin.depth, key)));
            return true;
        } else {
            return false;
        }
    }

    ClaimKey ensureClaimKeyAt(Site site, SitePart part) {
        return builder.graph.view.ensureClaimKey(frameOf(site), part);
    }

    const(char)* rollRefusal() const {
        if (rules > 0) {
            return RULE_CANNOT_ROLL.ptr;
        } else if (isSprouting) {
            return SPROUT_CANNOT_ROLL.ptr;
        } else {
            return null;
        }
    }

    void stop(Site site, Spot spot) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_ROUTE);
        } else {
            builder.stop(builder.graph.view.moveToLevel(frameOf(site), 0), ColumnSpot(spot.x, spot.y, spot.z));
        }
    }

    void entrance(Site site, Spot spot) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_ROUTE);
        } else {
            builder.enter(frameOf(site), ColumnSpot(spot.x, spot.y, spot.z));
        }
    }

    void penStop(Pen pen) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_ROUTE);
        } else {
            SiteSpot at = siteSpotOf(builder.graph.view, PenFrame.fromPen(pen));
            builder.stop(at.site, at.spot);
        }
    }

    bool claim(Site site, SitePart part) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_CLAIM);
            return false;
        } else if (part == SitePart.edge) {
            refuse(NOT_AN_EDGE_CLAIM);
            return false;
        } else {
            return builder.claim(ensureClaimKeyAt(site, part));
        }
    }

    bool probeClaimed(Site site, SitePart part) {
        if (isSprouting) {
            refuse(SPROUT_CANNOT_CLAIM);
            return false;
        } else if (part == SitePart.edge) {
            refuse(NOT_AN_EDGE_CLAIM);
            return false;
        } else {
            ClaimKey key = ensureClaimKeyAt(site, part);
            return builder.blueprint.isClaimed(key);
        }
    }

    void tile(Tile tile, const(void)* data, size_t size) {
        if (builder.isGrowing || calls.hasRoot) {
            refuse(ONLY_WORLD_TILES_GROUND);
        } else {
            calls.root = TileCall(tile, copied(data, size));
        }
    }

    void tileVertices(Tile tile, const(void)* data, size_t size) {
        if (builder.isGrowing || calls.vertex.tile !is null) {
            refuse(ONLY_WORLD_TILES_VERTICES);
        } else if (tile is null) {
            refuse("a vertex tile is a function");
        } else {
            calls.vertex = TileCall(tile, copied(data, size));
        }
    }

    void tileEdges(Tile tile, const(void)* data, size_t size) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_TILES_EDGES);
        } else if (tile is null) {
            refuse("an edge tile is a function");
        } else {
            calls.edges.append(TileCall(tile, copied(data, size)));
        }
    }

    void lampEdges(Tile tile, const(void)* data, size_t size) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_TILES_EDGES);
        } else if (tile is null) {
            refuse("a lamp tile is a function");
        } else {
            lamps.edges.append(TileCall(tile, copied(data, size)));
        }
    }

    void lampKind(KindId kind, Tile tile, const(void)* data, size_t size) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_GIVES_KINDS);
        } else if (!isKnownKind(kind)) {
            refuse(UNKNOWN_KIND);
        } else if (lamps.kinds.ptr[kind.value].tile !is null) {
            refuse("a kind of ground has one lamp tile");
        } else if (tile is null) {
            refuse("a lamp tile is a function");
        } else {
            lamps.kinds.ptr[kind.value] = TileCall(tile, copied(data, size));
        }
    }

    void edgeCeiling(double cells) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_TILES_EDGES);
        } else if (!(cells >= 0)) {
            refuse("the edge tile's ceiling is at least zero cells over a ground");
        } else {
            calls.edgeCeiling = Maybe!float.of(cast(float)(cells * cellLength()));
            lamps.edgeCeiling = calls.edgeCeiling;
        }
    }

    void flatten(Site site) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_FLATTENS);
        } else {
            SiteFrame at = builder.graph.view.moveToLevel(frameOf(site), 0);
            builder.graph.structures.blueprint.flats.append(at);
            builder.graph.reference(at.node);
            (*builder.graph).spreadCalm(at);
            foreach (slot; 0 .. builder.graph.slotCount) {
                if (builder.graph.nodeAt(slot).hasState) {
                    builder.graph.states.at(slot).climate.calm = builder.graph.view.calmAt(slot);
                }
            }
            builder.graph.climateEra = nextClimateEra();
        }
    }

    void invertGravity() {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_TURNS_GRAVITY);
        } else {
            builder.graph.horospheres.pull = GravityPull.up;
        }
    }

    void loadRadius(double units) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SETS_LOAD_RADIUS);
        } else if (!(units > 0)) {
            refuse("the world is loaded within a radius above zero");
        } else {
            builder.graph.structures.blueprint.loadRadius = Maybe!float.of(cast(float) units);
        }
    }

    void shell(const(Shell)* declared) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHELLS);
        } else if (!(declared.radius > 0) || !(declared.thickness > 0) || declared.count == 0 || declared.count > MOST_SHELL_REGIONS) {
            refuse("a shell has a radius and a thickness above zero and from one to sixteen regions");
        } else if (!(declared.warp >= 0) || !(declared.warpFrequency > 0) || !(declared.warpGain >= 0) || !(declared.warpGain < 1)) {
            refuse("a shell's warp is at least zero, its frequency above zero and its gain from 0 to under 1");
        } else if (!(declared.hedgeHeight >= 0) || !(declared.mazePitch >= 2) || !(declared.slope >= 0) || !(declared.slopeLength > 0)) {
            refuse("a shell's hedges are at least zero tall, its maze at least two blocks a cell, its slope at least zero over a length above zero");
        } else {
            WorldShell* made = &builder.graph.structures.blueprint.shell;
            made.release();
            made.radius = declared.radius;
            made.thickness = declared.thickness;
            made.warp = declared.warp;
            made.warpFrequency = declared.warpFrequency;
            made.warpGain = declared.warpGain;
            made.octaves = warpOctaves(declared.warpFrequency, declared.radius, cellLengthOf(builder.graph.layout));
            made.cell = cellLengthOf(builder.graph.layout);
            made.floorMaterial = declared.floor;
            made.stone = declared.stone;
            made.light = declared.light;
            made.water = declared.water;
            made.flower = declared.flower;
            made.chest = declared.chest;
            made.hedgeHeight = declared.hedgeHeight;
            made.slope = declared.slope;
            made.slopeLength = declared.slopeLength;
            made.mazeLevels = mazeLevelsOf(declared.radius, declared.mazePitch * made.cell);
            foreach (region; declared.regions[0 .. declared.count]) {
                double length = sqrt(region.direction[0] * region.direction[0] + region.direction[1] * region.direction[1] + region.direction[2] * region.direction[2]);
                if (!(length > 0) || !(region.share >= 0) || region.share > 1) {
                    refuse("a shell region points somewhere and mixes its two materials by a share from 0 to 1");
                } else {
                    ShellRegion kept = region;
                    foreach (axis; 0 .. 3) {
                        kept.direction[axis] = region.direction[axis] / length;
                    }
                    made.regions.append(kept);
                }
            }
        }
    }

    KindId horosphere(double odds, HorosphereForm form, uint tag, Tile tile, const(void)* data, size_t size) {
        if (form == HorosphereForm.hanging) {
            refuse("a hanging kind says how many edges it hangs under its ground, so it is given with hanging");
            return KindId.init;
        } else {
            return addKind(odds, form, tag, tile, data, size);
        }
    }

    KindId addKind(double odds, HorosphereForm form, uint tag, Tile tile, const(void)* data, size_t size) {
        Horospheres* horospheres = &builder.graph.horospheres;
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_GIVES_KINDS);
            return KindId.init;
        } else if (!(odds >= 0) || horospheres.totalOdds() + odds > 1) {
            refuse("horosphere odds are chances per vertex, and all kinds together add up to at most 1");
            return KindId.init;
        } else if (horospheres.kinds.length == ubyte.max) {
            refuse("too many kinds of horosphere");
            return KindId.init;
        } else {
            horospheres.kinds.append(HorosphereKind(odds, form, tag));
            calls.kinds.append(TileCall(tile, copied(data, size)));
            lamps.kinds.append(TileCall.init);
            return KindId.of(cast(uint) horospheres.kinds.length - 1);
        }
    }

    KindId sunken(double odds, uint under, uint tag, Tile tile, const(void)* data, size_t size) {
        KindId made = horosphere(odds, HorosphereForm.sunken, tag, tile, data, size);
        if (refusal is null) {
            builder.graph.horospheres.kinds.ptr[made.value].under = under;
        }
        return made;
    }

    KindId hanging(double odds, uint under, uint edges, uint tag, Tile tile, const(void)* data, size_t size) {
        if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            refuse("a ground hangs at least two edges under the ground it hangs from");
            return KindId.init;
        } else {
            KindId made = addKind(odds, HorosphereForm.hanging, tag, tile, data, size);
            if (refusal is null) {
                builder.graph.horospheres.kinds.ptr[made.value].under = under;
                builder.graph.horospheres.kinds.ptr[made.value].hang = cast(ubyte) edges;
            }
            return made;
        }
    }

    void look(KindId kind, const(char)[] name) {
        Maybe!Look chosen = lookNamed(name);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SETS_LOOK);
        } else if (!isKnownKind(kind)) {
            refuse(UNKNOWN_KIND);
        } else if (!chosen.exists) {
            refuse(UNKNOWN_LOOK);
        } else {
            builder.graph.horospheres.kinds.ptr[kind.value].look = chosen.value;
        }
    }

    void worldLook(const(char)[] name) {
        Maybe!Look chosen = lookNamed(name);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SETS_LOOK);
        } else if (!chosen.exists) {
            refuse(UNKNOWN_LOOK);
        } else {
            builder.graph.structures.blueprint.look = chosen.value;
        }
    }

    void under(KindTag ground, const(char)[] name, double depth, double loadRadius, Below below) {
        Maybe!Look chosen = lookNamed(name);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SETS_LOOK);
        } else if (!chosen.exists) {
            refuse(UNKNOWN_LOOK);
        } else if (!(depth >= 0) || !(loadRadius > 0)) {
            refuse("a ground has a layer below a depth of at least zero edges, loaded within a radius above zero");
        } else {
            builder.graph.structures.blueprint.unders.append(Under(ground, chosen.value, cast(float)(depth * edgeLength(builder.graph.layout).value), cast(float) loadRadius, below));
        }
    }

    void crust(KindTag ground, double edges, Thickness thickness) {
        Horospheres* horospheres = &builder.graph.horospheres;
        float units = cast(float)(edges * edgeLength(builder.graph.layout).value);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(edges > 0)) {
            refuse("a ground's crust is thicker than zero edges");
        } else if (!ground.exists) {
            horospheres.rootCrust = horospheres.rootCrust.withThickness(units, thickness);
        } else {
            foreach (ref kind; horospheres.kinds.slice()) {
                if (kind.tag == ground.value) {
                    kind.crust = kind.crust.withThickness(units, thickness);
                }
            }
        }
    }

    double probeCrustAt(Site site) {
        return builder.graph.view.probeCrust(site, ROOT);
    }

    double probeReliefAt(Site site) {
        return builder.graph.view.probeRelief(site, ROOT);
    }

    ref GraphView groundView() {
        return builder.graph.view;
    }

    double probeBottomAt(Site site) {
        return builder.graph.view.probeBottom(site, ROOT);
    }

    void abyss(KindTag ground, double edges) {
        Horospheres* horospheres = &builder.graph.horospheres;
        float units = cast(float)(edges * edgeLength(builder.graph.layout).value);
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(edges > 0)) {
            refuse("a ground's bottom lies deeper than zero edges");
        } else if (!ground.exists && !horospheres.rootCrust.isShallowerThan(units)) {
            refuse(BOTTOM_UNDER_CRUST);
        } else if (!ground.exists) {
            horospheres.rootAbyss = Maybe!float.of(units);
        } else {
            foreach (index, ref kind; horospheres.kinds.slice()) {
                if (kind.tag == ground.value && horospheres.fillOfKind(cast(ubyte) index) != Fill.none && !kind.crust.isShallowerThan(units)) {
                    refuse(BOTTOM_UNDER_CRUST);
                } else if (kind.tag == ground.value) {
                    kind.abyss = Maybe!float.of(units);
                }
            }
        }
    }

    void ports(double odds) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(odds >= 0) || odds > 1) {
            refuse("ports are a chance per vertex from 0 to 1");
        } else {
            builder.graph.structures.blueprint.portOdds = odds;
        }
    }

    bool probePortAt(Site site) {
        rules += 1;
        bool port = builder.graph.view.probePort(calls, &api, site, ROOT);
        rules -= 1;
        return port;
    }

    void portRule(KindTag ground, double most, PortRule rule, const(void)* data, size_t size) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(most >= 0) || most > 1) {
            refuse("a port rule takes at most a share of the vertices from 0 to 1");
        } else if (calls.portCallOf(ground).exists) {
            refuse("a ground has one rule for its ports");
        } else if (rule is null) {
            refuse("a port rule is a function");
        } else {
            calls.ports.append(PortCall(ground, most, rule, copied(data, size)));
        }
    }

    void foot(uint tag, Tile tile, const(void)* data, size_t size, double spread) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_GIVES_KINDS);
        } else if (tile is null) {
            refuse("a foot tile is a function");
        } else if (!(spread >= 0)) {
            refuse("a foot tile spreads from its foot line by a share of the rise of at least zero");
        } else if (calls.footCallOf(KindTag.of(tag)).exists) {
            refuse("a ground has one foot tile");
        } else {
            calls.feet.append(FootCall(tag, TileCall(tile, copied(data, size))));
            foreach (ref kind; builder.graph.horospheres.kinds.slice()) {
                if (kind.tag == tag) {
                    kind.footSpread = cast(float) spread;
                }
            }
        }
    }

    void tileReach(KindTag ground, double above, double below) {
        Horospheres* horospheres = &builder.graph.horospheres;
        TileReach reach = TileReach(cast(float)(above * cellLength()), cast(float)(below * cellLength()));
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(above >= 0) || !(below >= 0)) {
            refuse("a ground's tile reaches at least zero cells above its ground and at least zero below it");
        } else if (!ground.exists) {
            horospheres.rootReach = reach;
        } else {
            foreach (index, ref kind; horospheres.kinds.slice()) {
                if (kind.tag == ground.value && horospheres.isUprightKind(cast(ubyte) index)) {
                    refuse("an upright horosphere's tiles follow its column, so they have no reach above a ground to give");
                } else if (kind.tag == ground.value) {
                    kind.reach = reach;
                }
            }
        }
    }

    void heights(KindTag ground, Heights wanted) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_SHAPES_GROUND);
        } else if (!(wanted.leastPeak <= wanted.mostPeak)) {
            refuse("the least peak a ground rises over is at most the most");
        } else {
            foreach (ref kind; builder.graph.horospheres.kinds.slice()) {
                if (ground.exists && kind.tag == ground.value) {
                    kind.heights = wanted;
                }
            }
        }
    }

    void addRisingKinds(double odds) {
        foreach (ref kind; registry().risingKinds[0 .. registry().kindCount]) {
            KindId made = horosphere(odds * kind.share, kind.form, kind.tag, kind.tile, kind.data, kind.size);
            if (refusal is null) {
                builder.graph.horospheres.kinds.ptr[made.value].under = kind.under;
                look(made, kind.look);
                if (kind.ports !is null) {
                    portRule(KindTag.of(kind.tag), kind.mostPorts(), kind.ports, null, 0);
                }
                if (kind.above < double.infinity || kind.below < double.infinity) {
                    tileReach(KindTag.of(kind.tag), kind.above, kind.below);
                }
                if (kind.foot !is null) {
                    foot(kind.tag, kind.foot, kind.footData, kind.footSize, kind.footSpread);
                }
                builder.graph.horospheres.kinds.ptr[made.value].heights = kind.heights;
            }
        }
    }

    void sight(const(Sight)* declared) {
        if (builder.isGrowing) {
            refuse("only the world's own structure declares what can be found");
        } else if (declared.kind == SightKind.sought && declared.rule is null) {
            refuse("a sought sight has a rule that says where it is");
        } else {
            if (declared.kind == SightKind.place) {
                builder.graph.reference(declared.at.site.node);
            }
            KeptSight kept = KeptSight(*declared, copied(declared.data, declared.size), copied(declared.title.ptr, declared.title.length));
            kept.declared.title = cast(const(char)[]) kept.title.slice();
            sights.append(kept);
        }
    }

    bool isKnownKind(KindId kind) const {
        return kind.exists && kind.value < builder.graph.horospheres.kinds.length;
    }

    void openHorosphereAt(Site site, KindId kind, uint edges) {
        if (builder.isGrowing) {
            refuse(ONLY_WORLD_OPENS);
        } else if (!isKnownKind(kind)) {
            refuse(UNKNOWN_KIND);
        } else if (edges < LOWEST_RISE_EDGES || edges > ubyte.max) {
            refuse("a horosphere rises at least two edges");
        } else {
            bool opened = (*builder.graph).openHorosphere(frameOf(site), Rise(MaybeIndex!ubyte.of(cast(ubyte) kind.value), cast(ubyte) edges));
            if (!opened) {
                refuse("a horosphere beside another one would cross it");
            }
        }
    }

    void rooted(KindId kind) {
        Horospheres* horospheres = &builder.graph.horospheres;
        if (builder.isGrowing || horospheres.rootKind.exists) {
            refuse(ONLY_WORLD_ROOTS);
        } else if (!isKnownKind(kind)) {
            refuse(UNKNOWN_KIND);
        } else if (horospheres.isUprightKind(cast(ubyte) kind.value)) {
            refuse("the root is a plane, so it cannot be an upright kind");
        } else if (horospheres.kinds.ptr[kind.value].form == HorosphereForm.hanging) {
            refuse("the root hangs from no ground, so it cannot be a hanging kind");
        } else {
            horospheres.rootKind = MaybeIndex!ubyte.of(cast(ubyte) kind.value);
        }
    }

    KindTag ensureRisingTagAt(Site site) {
        return builder.graph.view.ensureRisingTag(site, ROOT);
    }

    PenFrame ensurePen(Site site) {
        Graph* graph = builder.graph;
        SiteFrame frame = frameOf(site);
        return PenFrame(sitePlacement(frame, graph.layout).as!double(), unitNormal(graph.ensureState(frame.node).surface), frame.node);
    }

    double penCrustAt(Pen pen) {
        return builder.graph.view.penCrust(pen, ROOT);
    }

    double gridKleinAt(double grid) const {
        return builder.graph.layout.gridToKlein(cast(float) grid);
    }

    void draw(Pen pen, double cells, double fromRadius, double toRadius, Material material, StrokeForm form) {
        if (builder.isGrowing) {
            refuse("only the world's own structure draws with a pen");
        } else if (!(cells >= 0) || !(fromRadius > 0) || !(toRadius > 0)) {
            refuse(BAD_PEN_DRAW);
        } else {
            Graph* graph = builder.graph;
            double cell = cellLength();
            PenFrame frame = PenFrame.fromPen(pen);
            PlacedStroke placed = placedStroke(graph.view, frame.node, frame.frame, cells * cell, cast(float)(fromRadius * cell), cast(float)(toRadius * cell), material, form);
            graph.structures.addStroke(graph.view, PaintOwner.init, placed.node, placed.stroke);
        }
    }

    void drawBox(Pen pen, double cells, Section section, Material material) {
        if (builder.isGrowing) {
            refuse("only the world's own structure draws with a pen");
        } else if (!(cells >= 0) || !(section.acrossLow < section.acrossHigh) || !(section.upLow < section.upHigh)) {
            refuse(BAD_BOX_DRAW);
        } else {
            Graph* graph = builder.graph;
            PenFrame frame = PenFrame.fromPen(pen);
            PlacedStroke placed = placedBox(graph.view, frame.node, frame.frame, cells * cellLength(), boxSectionOf(section, cellLength()), material);
            graph.structures.addStroke(graph.view, PaintOwner.init, placed.node, placed.stroke);
        }
    }

    bool penKnownAt(Pen pen, double cells, Section section) {
        return true;
    }

    void release() {
        foreach (ref bucket; queue.slice()) {
            foreach (ref queued; bucket.slice()) {
                queued.held.release();
                queued.data.release();
            }
            bucket.release();
        }
        queue.release();
        foreach (ref const id, ref list; sprouts) {
            foreach (ref queued; list.slice()) {
                queued.held.release();
                queued.data.release();
            }
            list.release();
        }
        sprouts.release();
        foreach (ref kept; sights.slice()) {
            kept.data.release();
            kept.title.release();
        }
        sights.release();
        foreach (ref sown; seeded.slice()) {
            sown.release();
        }
        seeded.release();
        uncovered.release();
        calls.release();
        lamps.release();
        tiles.release();
        builder.release();
    }
}

StructureHost* mainHost(const(Api)* api) {
    return cast(StructureHost*) api.host;
}

Api mainApi(StructureHost* host) {
    Api api;
    api.host = host;
    api.failure = &apiFailure!mainHost;
    api.fail = &apiFail!mainHost;
    api.forward = &apiForward;
    api.turn = &apiTurned!mainHost;
    api.column = &apiColumn!mainHost;
    api.edgeCells = &apiEdgeCells!mainHost;
    api.pick = &apiPick!mainHost;
    api.random = &apiRandom!mainHost;
    api.probeHash = &apiHash!mainHost;
    api.paint = &apiPaint!mainHost;
    api.fill = &apiFill!mainHost;
    api.stop = &mainStop;
    api.penStop = &apiPenStop!mainHost;
    api.limbBuilt = &apiLimbBuilt!mainHost;
    api.entrance = &mainEntrance;
    api.place = &mainPlace;
    api.claim = &mainClaim;
    api.probeClaimed = &mainProbeClaimed;
    api.tile = &mainTile;
    api.tileEdges = &mainTileEdges;
    api.horosphere = &mainHorosphere;
    api.sunken = &mainSunken;
    api.openHorosphere = &mainOpenHorosphere;
    api.columnSite = &mainColumnSite;
    api.flatten = &mainFlatten;
    api.rooted = &mainRooted;
    api.invertGravity = &mainInvertGravity;
    api.loadRadius = &mainLoadRadius;
    api.probeRising = &apiRising!mainHost;
    api.probeBalance = &mainBalance;
    api.openPen = &apiPen!mainHost;
    api.penForward = &apiPenForward!mainHost;
    api.penTurn = &apiPenTurn;
    api.penRoll = &apiPenRoll;
    api.penLift = &apiPenLift;
    api.penRise = &apiPenRise;
    api.penHeight = &apiPenHeight!mainHost;
    api.limb = &apiLimb!mainHost;
    api.leaves = &apiLeaves!mainHost;
    api.build = &apiBuild!mainHost;
    api.look = &mainLook;
    api.worldLook = &mainWorldLook;
    api.risingKinds = &mainRisingKinds;
    api.landmark = &mainLandmark;
    api.under = &mainUnder;
    api.crust = &mainCrust;
    api.ports = &mainPorts;
    api.probePort = &apiPort!mainHost;
    api.thinCrust = &mainThinCrust;
    api.probeCrust = &apiCrust!mainHost;
    api.underCrust = &mainUnderCrust;
    api.abyss = &mainAbyss;
    api.edgeCeiling = &mainEdgeCeiling;
    api.probeRelief = &apiRelief!mainHost;
    api.replace = &apiReplace!mainHost;
    api.portRule = &mainPortRule;
    api.tileReach = &mainTileReach;
    api.hanging = &mainHanging;
    api.probeOwns = &apiOwns!mainHost;
    api.paintVoid = &apiVoid;
    api.foot = &mainFoot;
    api.tileVertices = &mainTileVertices;
    api.probeBottom = &apiBottom!mainHost;
    api.zone = &mainZone;
    api.grow = &mainGrow;
    api.dropGround = &mainDropGround;
    api.weigh = &mainWeigh;
    api.dress = &mainDress;
    api.heights = &mainHeights;
    api.sight = &mainSight;
    api.sow = &mainSow;
    api.probeSown = &apiSown!mainHost;
    api.bears = &mainBears;
    api.spinZone = &mainSpinZone;
    api.dropUnder = &mainDropUnder;
    api.penClearance = &apiPenClearance!mainHost;
    api.shell = &mainShell;
    api.emit = &mainEmit;
    api.emitVoid = &apiEmitVoid;
    api.lampEdges = &mainLampEdges;
    api.lampKind = &mainLampKind;
    api.gridKlein = &apiGridKlein!mainHost;
    api.penCrust = &apiPenCrust!mainHost;
    api.probeSpot = &mainSpot;
    api.roomEdges = &mainRoomEdges;
    api.room = &mainRoom;
    api.retrace = &mainRetrace;
    api.penRelief = &apiPenRelief!mainHost;
    api.limbFilled = &apiLimbFilled!mainHost;
    api.penSurface = &apiPenSurface!mainHost;
    api.turningZone = &mainTurningZone;
    api.penOverLand = &apiPenOverLand!mainHost;
    api.limbBoxed = &apiLimbBoxed!mainHost;
    api.penKnown = &apiPenKnown!mainHost;
    api.penLevel = &apiPenLevel!mainHost;
    return api;
}

bool isComplete(const Api api) {
    bool complete = true;
    foreach (member; api.tupleof) {
        static if (is(typeof(member) == F*, F) && is(F == function)) {
            complete = complete && member !is null;
        }
    }
    return complete;
}

static assert(isComplete(mainApi(null)));

Spot mainSpot(const(Api)* api, Site site) {
    mainHost(api).refuse("only a room rule asks where a body is");
    return Spot.init;
}

Traced mainRetrace(const(Api)* api, Site site) {
    mainHost(api).refuse(ONLY_ROOMS_RETRACE);
    return Traced.init;
}

void mainRoomEdges(const(Api)* api, RoomEdge rule, const(void)* data, size_t size) {
    mainHost(api).roomEdges(rule, data, size);
}

void mainRoom(const(Api)* api, Site site, Box area, RoomTag room) {
    mainHost(api).room(site, area, room);
}

double apiGridKlein(alias hostOf)(const(Api)* api, double grid) {
    return hostOf(api).gridKleinAt(grid);
}

double apiPenCrust(alias hostOf)(const(Api)* api, Pen pen) {
    return hostOf(api).penCrustAt(pen);
}

void mainShell(const(Api)* api, const(Shell)* shell) {
    mainHost(api).shell(shell);
}

void mainEmit(const(Api)* api, Site site, Material material, Box area, ApiRhythm rhythm) {
    mainHost(api).refuse(ONLY_LAMPS_EMIT);
}

void mainLampEdges(const(Api)* api, Tile tile, const(void)* data, size_t size) {
    mainHost(api).lampEdges(tile, data, size);
}

void mainLampKind(const(Api)* api, KindId kind, Tile tile, const(void)* data, size_t size) {
    mainHost(api).lampKind(kind, tile, data, size);
}

void mainDropUnder(const(Api)* api, KindId ground, KindId dropped, uint edges) {
    mainHost(api).dropUnder(ground, dropped, edges);
}

void mainBears(const(Api)* api, KindId kind, double share, uint leastEdges) {
    mainHost(api).bears(kind, share, leastEdges);
}

void mainSow(const(Api)* api, const(Sowing)* sowing) {
    mainHost(api).sow(sowing);
}

bool apiSown(alias hostOf)(const(Api)* api, Site vertex, Site* ground) {
    return hostOf(api).probeSownAt(vertex, ground);
}

bool probeWorldSown(ref Graph graph, Site vertex, HorosphereId over, Site* ground) {
    if (graph.structures.grower.context is null) {
        return false;
    } else {
        StructureHost* host = cast(StructureHost*) graph.structures.grower.context;
        host.builder.graph = &graph;
        bool sown = host.probeSownOver(vertex, over, ground);
        host.takeRefusal();
        return sown;
    }
}

bool isSeedDueAt(void* context, ref GraphView view, uint slot) {
    return (cast(StructureHost*) context).isSeedDue(view, slot);
}

void mainSight(const(Api)* api, const(Sight)* sight) {
    mainHost(api).sight(sight);
}

void mainHeights(const(Api)* api, KindTag ground, Heights heights) {
    mainHost(api).heights(ground, heights);
}

void mainDress(const(Api)* api, KindId kind, const(char)[] dress) {
    mainHost(api).dress(kind, dress);
}

void mainWeigh(const(Api)* api, KindId kind, double weight) {
    mainHost(api).weigh(kind, weight);
}

void mainDropGround(const(Api)* api, Site site, KindId kind, uint edges) {
    mainHost(api).dropGroundAt(site, kind, edges);
}

bool mainGrow(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) {
    return mainHost(api).grow(site, structure, data, size);
}

void mainZone(const(Api)* api, Site site, Box area, Down down, Weight weight) {
    mainHost(api).zone(site, area, down, weight, Spin.still, ZoneTurn.init);
}

void mainSpinZone(const(Api)* api, Site site, Box area, Down down, Weight weight) {
    mainHost(api).zone(site, area, down, weight, Spin.spinning, ZoneTurn.init);
}

void mainTurningZone(const(Api)* api, Site site, Box area, Down down, Down held, Span ramp, Weight weight) {
    mainHost(api).zone(site, area, down, weight, Spin.still, ZoneTurn(Turning.outward, held, ramp));
}

void mainFoot(const(Api)* api, uint tag, Tile tile, const(void)* data, size_t size, double spread) {
    mainHost(api).foot(tag, tile, data, size, spread);
}

void mainTileVertices(const(Api)* api, Tile tile, const(void)* data, size_t size) {
    mainHost(api).tileVertices(tile, data, size);
}

KindId mainHanging(const(Api)* api, double odds, uint under, uint edges, uint tag, Tile tile, const(void)* data, size_t size) {
    return mainHost(api).hanging(odds, under, edges, tag, tile, data, size);
}

void mainTileReach(const(Api)* api, KindTag ground, double above, double below) {
    mainHost(api).tileReach(ground, above, below);
}

void mainPortRule(const(Api)* api, KindTag ground, double most, PortRule rule, const(void)* data, size_t size) {
    mainHost(api).portRule(ground, most, rule, data, size);
}

void mainEdgeCeiling(const(Api)* api, double cells) {
    mainHost(api).edgeCeiling(cells);
}

const(char)* apiFailure(alias hostOf)(const(Api)* api) {
    const(char)* refusal = hostOf(api).refusal;
    hostOf(api).refusal = null;
    return refusal;
}

void apiFail(alias hostOf)(const(Api)* api, const(char)* message) {
    hostOf(api).refuse(message);
}

Site apiForward(const(Api)* api, Site site, int edges) {
    return siteOf(forwarded(frameOf(site), edges));
}

Site apiTurned(alias hostOf)(const(Api)* api, Site site, Turn turn) {
    return siteOf(hostOf(api).hostView.turnSite(frameOf(site), turn));
}

ulong apiHash(alias hostOf)(const(Api)* api, Site site, SitePart part) {
    return hostOf(api).hostView.ensureSiteHash(frameOf(site), part);
}

bool apiOwns(alias hostOf)(const(Api)* api, Site site, SitePart part) {
    final switch (part) {
        case SitePart.vertex:
            return isLeastAround(hostOf(api).hostView, frameOf(site), Turn.right);
        case SitePart.edge:
            return isLeastAround(hostOf(api).hostView, frameOf(site), Turn.rollRight);
        case SitePart.face:
        case SitePart.line:
            hostOf(api).refuse("a face or a line is not shared among faces: ask who owns a vertex or an edge");
            return false;
    }
}

bool apiVoid(const(Api)* api, uint world, Site edge, double near, double far, double abyss) {
    const(NamedVoid)* found = registry().findVoid(world);
    if (found is null) {
        return false;
    } else {
        found.edge(api, edge, near, far, abyss);
        return true;
    }
}

bool apiEmitVoid(const(Api)* api, uint world, Site edge, double near, double far, double abyss) {
    const(NamedVoid)* found = registry().findVoid(world);
    if (found is null) {
        return false;
    } else if (found.lamps is null) {
        return true;
    } else {
        found.lamps(api, edge, near, far, abyss);
        return true;
    }
}

bool isLeastAround(ref GraphView view, SiteFrame frame, Turn turn) {
    ulong own = view.ensureSiteHash(frame, SitePart.face);
    SiteFrame other = view.turnSite(frame, turn);
    uint index = 1;
    while (index < FACES_AROUND && own <= view.ensureSiteHash(other, SitePart.face)) {
        other = view.turnSite(other, turn);
        index += 1;
    }
    return index == FACES_AROUND;
}

Span apiColumn(alias hostOf)(const(Api)* api) {
    return hostOf(api).column();
}

int apiEdgeCells(alias hostOf)(const(Api)* api) {
    return edgeCells(hostOf(api).dimension());
}

uint apiPick(alias hostOf)(const(Api)* api, uint count) {
    const(char)* refused = hostOf(api).rollRefusal();
    if (refused !is null) {
        hostOf(api).refuse(refused);
        return 0;
    } else if (count == 0) {
        hostOf(api).refuse("a pick is among at least one");
        return 0;
    } else {
        return cast(uint)(hostOf(api).random.next() % count);
    }
}

double apiRandom(alias hostOf)(const(Api)* api) {
    const(char)* refused = hostOf(api).rollRefusal();
    if (refused !is null) {
        hostOf(api).refuse(refused);
        return 0;
    } else {
        return hostOf(api).random.unit();
    }
}

void apiPaint(alias hostOf)(const(Api)* api, Site site, Material material, Box area, ApiRhythm rhythm) {
    hostOf(api).paint(site, material, area, rhythm, Cover.over);
}

void apiFill(alias hostOf)(const(Api)* api, Site site, Material material, Box area, ApiRhythm rhythm) {
    hostOf(api).paint(site, material, area, rhythm, Cover.intoAir);
}

void apiReplace(alias hostOf)(const(Api)* api, Site site, Material material, Box area, ApiRhythm rhythm) {
    hostOf(api).paint(site, material, area, rhythm, Cover.intoSolid);
}

KindTag apiRising(alias hostOf)(const(Api)* api, Site site) {
    return hostOf(api).ensureRisingTagAt(site);
}

Pen apiPen(alias hostOf)(const(Api)* api, Site site) {
    return hostOf(api).ensurePen(site).toPen();
}

Pen apiPenForward(alias hostOf)(const(Api)* api, Pen pen, double cells) {
    return PenFrame.fromPen(pen).moved(cells * hostOf(api).cellLength()).toPen();
}

Pen apiPenTurn(const(Api)* api, Pen pen, double yaw, double pitch) {
    return PenFrame.fromPen(pen).turned(AHEAD, ACROSS, yaw).turned(AHEAD, UP, pitch).toPen();
}

Pen apiPenRoll(const(Api)* api, Pen pen, double degrees) {
    return PenFrame.fromPen(pen).turned(ACROSS, UP, degrees).toPen();
}

Pen apiPenLift(const(Api)* api, Pen pen, double degrees) {
    return PenFrame.fromPen(pen).lifted(degrees).toPen();
}

double apiPenRise(const(Api)* api, Pen pen) {
    return asin(PenFrame.fromPen(pen).up().z) / RADIANS_PER_DEGREE;
}

Vec3!double feltUp(ref GraphView view, PenFrame pen) {
    Position at = view.ensureNormalized(Position(view.idAt(pen.node), pen.frame.as!float()));
    uint slot = view.slotOf(at.node).value;
    Point!float point = at.local * Point!float.origin();
    Vec3!double up = pen.up();
    foreach (ref near; view.ensureHorospheresAt(slot)) {
        double share = view.horospheres.columnGravityShare(near, point);
        if (share > 0) {
            Vec3!float column = columnUp(near, at.local);
            up = Vec3!double(up.x * (1 - share) + column.x * share, up.y * (1 - share) + column.y * share, up.z * (1 - share) + column.z * share);
        }
    }
    double length = sqrt(up.x * up.x + up.y * up.y + up.z * up.z);
    return Vec3!double(up.x / length, up.y / length, up.z / length);
}

Pen apiPenLevel(alias hostOf)(const(Api)* api, Pen pen) {
    PenFrame frame = PenFrame.fromPen(pen);
    Vec3!double up = feltUp(hostOf(api).groundView(), frame);
    return frame.liftedAgainst(up, -asin(up.z) / RADIANS_PER_DEGREE).toPen();
}

double apiPenClearance(alias hostOf)(const(Api)* api, Pen pen) {
    return clearanceBelow(hostOf(api).groundView(), PenFrame.fromPen(pen));
}

double clearanceBelow(ref GraphView view, PenFrame pen) {
    Position at = view.ensureNormalized(Position(view.idAt(pen.node), pen.frame.as!float()));
    uint slot = view.slotOf(at.node).value;
    Point!float point = at.local * Point!float.origin();
    Grounds grounds = view.ensureGrounds(slot);
    double cell = cellLengthOf(view.layout);
    double least = double.infinity;
    foreach (ground; grounds.items[0 .. grounds.count]) {
        double over = ground.surface.distanceTo(point) / cell;
        if (view.horospheres.fillOf(ground.horosphere) == Fill.terrain) {
            over -= view.ensureClimateHere(slot, point).over(ground.dress).relief / cell;
        }
        if (over >= 0 && over < least) {
            least = over;
        }
    }
    return least;
}

double apiPenRelief(alias hostOf)(const(Api)* api, Pen pen) {
    return reliefUnder(hostOf(api).groundView(), PenFrame.fromPen(pen));
}

uint nearestGroundOf(ref const Grounds grounds, Point!float point) {
    uint nearest = 0;
    foreach (index; 1 .. grounds.count) {
        if (fabsf(grounds.items[index].surface.distanceTo(point)) < fabsf(grounds.items[nearest].surface.distanceTo(point))) {
            nearest = index;
        }
    }
    return nearest;
}

double reliefUnder(ref GraphView view, PenFrame pen) {
    Position at = view.ensureNormalized(Position(view.idAt(pen.node), pen.frame.as!float()));
    uint slot = view.slotOf(at.node).value;
    Point!float point = at.local * Point!float.origin();
    Grounds grounds = view.ensureGrounds(slot);
    uint nearest = nearestGroundOf(grounds, point);
    if (view.horospheres.fillOf(grounds.items[nearest].horosphere) != Fill.terrain) {
        return 0;
    } else {
        return view.ensureClimateHere(slot, point).over(grounds.items[nearest].dress).relief / cellLengthOf(view.layout);
    }
}

Surface apiPenSurface(alias hostOf)(const(Api)* api, Pen pen) {
    return surfaceUnder(hostOf(api).groundView(), PenFrame.fromPen(pen));
}

double apiPenOverLand(alias hostOf)(const(Api)* api, Pen pen) {
    return overLand(hostOf(api).groundView(), PenFrame.fromPen(pen));
}

double overLand(ref GraphView view, PenFrame pen) {
    Position at = view.ensureNormalized(Position(view.idAt(pen.node), pen.frame.as!float()));
    uint slot = view.slotOf(at.node).value;
    Point!float point = at.local * Point!float.origin();
    Grounds grounds = view.ensureGrounds(slot);
    const(Ground)* ground = &grounds.items[nearestGroundOf(grounds, point)];
    double over = ground.surface.distanceTo(point);
    if (view.horospheres.fillOf(ground.horosphere) == Fill.terrain) {
        ChunkPoint inChunk = chunkPointOf(point);
        Land land = view.ensureCubeClimate(slot, inChunk.corner).landAt(inChunk.coords);
        Climate shaped = land.climate.shaped(ground.dress);
        float surface = shapedBy(ground.dress, land.climate.relief + palette.shape.groundRoughness * land.roughness, land.climate.strata);
        over -= shaped.withRelief(surface).shiftedBy(land.shift).relief;
    }
    return over / cellLengthOf(view.layout);
}

Surface surfaceUnder(ref GraphView view, PenFrame pen) {
    Position at = view.ensureNormalized(Position(view.idAt(pen.node), pen.frame.as!float()));
    uint slot = view.slotOf(at.node).value;
    Point!float point = at.local * Point!float.origin();
    Grounds grounds = view.ensureGrounds(slot);
    const(Ground)* ground = &grounds.items[nearestGroundOf(grounds, point)];
    if (view.horospheres.fillOf(ground.horosphere) != Fill.terrain) {
        return Surface(palette.flatFill, palette.flatFill);
    } else {
        ChunkPoint inChunk = chunkPointOf(point);
        Land land = view.ensureCubeClimate(slot, inChunk.corner).landAt(inChunk.coords);
        Climate shaped = land.climate.shaped(ground.dress);
        float surface = shapedBy(ground.dress, land.climate.relief + palette.shape.groundRoughness * land.roughness, land.climate.strata);
        Climate top = shaped.withRelief(surface).shiftedBy(land.shift);
        if (ground.dress.exists) {
            const(GroundDress)* dress = &palette.dresses.ptr[ground.dress.value];
            return Surface(dress.coverAt(top.warmth(), top.wetness, top.relief), dress.soil);
        } else {
            return Surface(coverOf(top), soilOf(shaped));
        }
    }
}

double apiPenHeight(alias hostOf)(const(Api)* api, Pen pen) {
    PenFrame frame = PenFrame.fromPen(pen);
    return asinh(frame.ground.minkowski(frame.frame.m.column(3))) / hostOf(api).cellLength();
}

void apiLimb(alias hostOf)(const(Api)* api, Pen pen, Material material, double cells, double fromRadius, double toRadius) {
    hostOf(api).draw(pen, cells, fromRadius, toRadius, material, StrokeForm.solid);
}

void apiLimbBuilt(alias hostOf)(const(Api)* api, Pen pen, Material material, double cells, double fromRadius, double toRadius) {
    hostOf(api).draw(pen, cells, fromRadius, toRadius, material, StrokeForm.built);
}

void apiLimbFilled(alias hostOf)(const(Api)* api, Pen pen, Material material, double cells, double fromRadius, double toRadius) {
    hostOf(api).draw(pen, cells, fromRadius, toRadius, material, StrokeForm.filled);
}

void apiLimbBoxed(alias hostOf)(const(Api)* api, Pen pen, Material material, double cells, Section section) {
    hostOf(api).drawBox(pen, cells, section, material);
}

bool apiPenKnown(alias hostOf)(const(Api)* api, Pen pen, double cells, Section section) {
    return hostOf(api).penKnownAt(pen, cells, section);
}

BoxSection boxSectionOf(Section section, double cell) {
    return BoxSection(cast(float)(section.acrossLow * cell), cast(float)(section.acrossHigh * cell), cast(float)(section.upLow * cell), cast(float)(section.upHigh * cell));
}

void apiPenStop(alias hostOf)(const(Api)* api, Pen pen) {
    hostOf(api).penStop(pen);
}

void apiLeaves(alias hostOf)(const(Api)* api, Pen pen, Material material, double radius) {
    hostOf(api).draw(pen, 0, radius, radius, material, StrokeForm.leafy);
}

bool apiBuild(alias hostOf)(const(Api)* api, const(char)* world, Site site) {
    Structure found = worldNamed(world);
    if (found is null) {
        hostOf(api).refuse("builds a world no plugin has");
        return false;
    } else {
        found(api, site, null);
        return true;
    }
}

void mainStop(const(Api)* api, Site site, Spot spot) {
    mainHost(api).stop(site, spot);
}

void mainEntrance(const(Api)* api, Site site, Spot spot) {
    mainHost(api).entrance(site, spot);
}

bool mainPlace(const(Api)* api, Site site, Structure structure, const(void)* data, size_t size) {
    return mainHost(api).place(site, structure, data, size);
}

void mainFlatten(const(Api)* api, Site site) {
    mainHost(api).flatten(site);
}

bool mainClaim(const(Api)* api, Site site, SitePart part) {
    return mainHost(api).claim(site, part);
}

bool mainProbeClaimed(const(Api)* api, Site site, SitePart part) {
    return mainHost(api).probeClaimed(site, part);
}

void mainTile(const(Api)* api, Tile tile, const(void)* data, size_t size) {
    mainHost(api).tile(tile, data, size);
}

KindId mainHorosphere(const(Api)* api, double odds, HorosphereForm form, uint tag, Tile tile, const(void)* data, size_t size) {
    return mainHost(api).horosphere(odds, form, tag, tile, data, size);
}

KindId mainSunken(const(Api)* api, double odds, uint under, uint tag, Tile tile, const(void)* data, size_t size) {
    return mainHost(api).sunken(odds, under, tag, tile, data, size);
}

void mainOpenHorosphere(const(Api)* api, Site site, KindId kind, uint edges) {
    mainHost(api).openHorosphereAt(site, kind, edges);
}

Site mainColumnSite(const(Api)* api, Site site) {
    return siteOf((*mainHost(api).builder.graph).ensureColumnSite(frameOf(site)));
}

void mainRooted(const(Api)* api, KindId kind) {
    mainHost(api).rooted(kind);
}

void mainTileEdges(const(Api)* api, Tile tile, const(void)* data, size_t size) {
    mainHost(api).tileEdges(tile, data, size);
}

void mainInvertGravity(const(Api)* api) {
    mainHost(api).invertGravity();
}

void mainLoadRadius(const(Api)* api, double units) {
    mainHost(api).loadRadius(units);
}

int mainBalance(const(Api)* api, Site site, int most) {
    mainHost(api).refuse("only a horosphere's tiles have a plane below to balance against");
    return 0;
}

void mainLook(const(Api)* api, KindId kind, const(char)[] look) {
    mainHost(api).look(kind, look);
}

void mainWorldLook(const(Api)* api, const(char)[] look) {
    mainHost(api).worldLook(look);
}

void mainRisingKinds(const(Api)* api, double odds) {
    mainHost(api).addRisingKinds(odds);
}

void mainUnder(const(Api)* api, KindTag ground, const(char)[] look, double depth, double loadRadius) {
    mainHost(api).under(ground, look, depth, loadRadius, Below.ground);
}

void mainUnderCrust(const(Api)* api, KindTag ground, const(char)[] look, double edges, double loadRadius) {
    mainHost(api).under(ground, look, edges, loadRadius, Below.crust);
}

void mainCrust(const(Api)* api, KindTag ground, double edges) {
    mainHost(api).crust(ground, edges, Thickness.thick);
}

void mainThinCrust(const(Api)* api, KindTag ground, double edges) {
    mainHost(api).crust(ground, edges, Thickness.thin);
}

void mainAbyss(const(Api)* api, KindTag ground, double edges) {
    mainHost(api).abyss(ground, edges);
}

void mainPorts(const(Api)* api, double odds) {
    mainHost(api).ports(odds);
}

bool apiPort(alias hostOf)(const(Api)* api, Site site) {
    return hostOf(api).probePortAt(site);
}

double apiCrust(alias hostOf)(const(Api)* api, Site site) {
    return hostOf(api).probeCrustAt(site);
}

double apiRelief(alias hostOf)(const(Api)* api, Site site) {
    return hostOf(api).probeReliefAt(site);
}

double apiBottom(alias hostOf)(const(Api)* api, Site site) {
    return hostOf(api).probeBottomAt(site);
}

bool mainLandmark(const(Api)* api, uint index, Site site) {
    if (index >= registry().landmarkCount) {
        return false;
    } else {
        registry().landmarks[index](api, site, null);
        return true;
    }
}

StructureProblem placeWorldStructure(ref Graph graph) {
    StructureProblem problem = placeDeclaredStructure(graph);
    Maybe!Look sky = lookNamed(PLAIN_LOOK);
    if (!problem.isPresent && !sky.exists) {
        problem = StructureProblem.fromMessage(PLAIN_LOOK, UNKNOWN_LOOK);
    } else if (!problem.isPresent) {
        if (graph.structures.blueprint.look.name.length == 0) {
            graph.structures.blueprint.look = sky.value;
        }
        foreach (ref kind; graph.horospheres.kinds.slice()) {
            if (kind.look.name.length == 0) {
                kind.look = sky.value;
            }
        }
    }
    return problem;
}

StructureProblem placeDeclaredStructure(ref Graph graph) {
    if (!graph.worldgen.hasStructure()) {
        return StructureProblem.init;
    } else {
        StructureHost* host = cast(StructureHost*) malloc(StructureHost.sizeof);
        *host = StructureHost.make(graph);
        host.build(rootSite(graph.anchorSlot));
        StructureProblem problem = host.problem;
        if (problem.isPresent || !(host.nextKey < host.queue.length || host.waiting > 0 || host.hasCover() || host.sights.length > 0 || host.calls.sowings.length > 0)) {
            releaseStructureHost(host);
        } else {
            graph.structures.grower = Grower(&growStructures, &sproutStructures, &isSeedDueAt, &coverStructures, &coverAllStructures, &paintStructuresAhead, &startStructuresAhead, &finishStructuresAhead, &settleStructuresAhead, &areStructuresSettled, &releaseStructureHost, host);
        }
        return problem;
    }
}

void growStructures(void* context, ref Graph graph, int through) {
    (cast(StructureHost*) context).grow(graph, through);
}

void sproutStructures(void* context, ref Graph graph, uint slot) {
    (cast(StructureHost*) context).sprout(graph, slot);
}

size_t coverStructures(void* context, ref Graph graph, const(uint)[] slots, Deadline deadline) {
    return (cast(StructureHost*) context).cover(graph, slots, deadline);
}

void coverAllStructures(void* context, ref Graph graph, const(uint)[] slots, Deadline deadline) {
    (cast(StructureHost*) context).coverAll(graph, slots, deadline);
}
AheadStart paintStructuresAhead(void* context, ref Graph graph, const(uint)[] candidates, Executor executor, Allowance allowance) {
    return (cast(StructureHost*) context).paintAhead(graph, candidates, executor, allowance);
}

void settleStructuresAhead(void* context, ref Graph graph, Executor executor) {
    (cast(StructureHost*) context).settleAhead(graph, executor);
}

bool areStructuresSettled(const(void)* context) {
    return (cast(const(StructureHost)*) context).tiles.isSettled();
}

AheadStart startStructuresAhead(void* context, ref Graph graph, const(uint)[] candidates, Executor executor, Allowance allowance) {
    return (cast(StructureHost*) context).startAhead(graph, candidates, executor, allowance);
}

AheadPass finishStructuresAhead(void* context, ref Graph graph, Executor executor) {
    return (cast(StructureHost*) context).finishAhead(graph, executor);
}

void releaseStructureHost(void* context) {
    StructureHost* host = cast(StructureHost*) context;
    host.release();
    free(host);
}

struct TileCounts {
    uint prepared;
    uint fallback;
    uint repainted;
    uint replanned;
    uint sprouts;
}

TileCounts tileCounts(ref const Graph graph) {
    if (graph.structures.grower.context is null) {
        return TileCounts.init;
    } else {
        const(StructureHost)* host = cast(const(StructureHost)*) graph.structures.grower.context;
        const(TileWork)* tiles = &host.tiles;
        return TileCounts(tiles.preparedTiles, tiles.fallbackTiles, tiles.repaintedTiles, tiles.replannedCandidates, host.waiting);
    }
}

const(TileCalls)* tileCallsOf(ref const Graph graph) {
    assert(graph.structures.grower.context !is null);
    return &(cast(const(StructureHost)*) graph.structures.grower.context).calls;
}

const(TileCalls)* lampCallsOf(ref const Graph graph) {
    assert(graph.structures.grower.context !is null);
    return &(cast(const(StructureHost)*) graph.structures.grower.context).lamps;
}

void collectWaitingGrowth(ref Graph graph, ref Array!NodeId into) {
    if (graph.structures.grower.context !is null) {
        StructureHost* host = cast(StructureHost*) graph.structures.grower.context;
        foreach (ref const id, ref list; host.sprouts) {
            into.append(id);
        }
    }
}

StructureProblem growthProblem(ref const Graph graph) {
    if (graph.structures.grower.context is null) {
        return StructureProblem.init;
    } else {
        return (cast(const(StructureHost)*) graph.structures.grower.context).problem;
    }
}
