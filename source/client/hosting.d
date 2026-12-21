module client.hosting;

import core.stdc.math : asin, asinh, atan2, cos, fabsf, sin, sqrt;
import core.stdc.string : strlen;
import base.maybe : MaybeIndex;
import base.numbers : RADIANS_PER_DEGREE, clamped;
import base.splitmix : SplitMix, unitOf;
import base.vector3 : Vec3;
import client.calls : PortCall, TileCalls;
import client.plugins : Found, NamedVoid;
import common.node : ChunkLayout;
import common.position : Position;
import common.view : GraphView;
import common.worldgen.blueprint : CellBox, Cover, Rhythm;
import common.worldgen.climate : Climate, Land, coverOf, ensureCubeClimate, soilOf;
import common.worldgen.climatehere : ensureBottomAt, ensureClimateHere, ensureUndersideAt;
import common.worldgen.gravity : columnGravityShare, columnUp;
import common.worldgen.horospheres : ChunkPoint, Fill, Ground, Grounds, HorosphereId, ROOT, Rise, chunkPointOf, edgeOf, ensureGrounds, ensureHorospheresAt, ensurePlaneIn, ensureRise;
import common.worldgen.palette : GroundDress, Palette, shapedBy;
import common.worldgen.plane : Plane;
import common.worldgen.strokes : BoxSection, StrokeForm;
import common.worldgen.structure : ColumnSpot, SiteFrame, edgeCells, edgeLength, ensureSiteHash, forwarded, frameOf, moveToLevel, rootSite, sideAxis, siteOf, sitePlacement, turnSite;
import contract.api : Api, Structure;
import contract.registry : Choices, Entered;
import contract.material : Material, Surface;
import contract.site : Box, ColumnCell, ContractRhythm = Rhythm, Pen, Repeat, Section, Site, SitePart, Span, Turn;
import contract.tags : KindTag;
import geometry.honeycomb : Face, faces, nodeToCorner;
import geometry.lorentz : Motion, Point, Vec4;

enum size_t MESSAGE_CAPACITY = 1024;
enum string UNBOUNDED_PAINT = "paints bounded heights: give the box a z range";
enum string ONLY_WORLD_SHELLS = "only the world's own structure declares a shell around it";
enum string ONLY_LAMPS_EMIT = "only a lamp tile emits, when the engine asks where the lamps are";
enum string BOUNDED_ZONE = "a zone covers bounded heights: give its box a z range";
enum string BAD_PEN_DRAW = "a pen draws a length of at least zero with radii above zero";
enum string BAD_BOX_DRAW = "a pen draws a box of a length of at least zero, each side's low edge below its high edge";
enum string ONLY_WORLD_TILES_GROUND = "only the world's own structure tiles the ground, and only once";
enum string ONLY_WORLD_TILES_EDGES = "only the world's own structure tiles the edges, and only once";
enum string ONLY_WORLD_TILES_VERTICES = "only the world's own structure tiles the vertices, and only once";
enum string ONLY_WORLD_FLATTENS = "only the world's own structure flattens the ground";
enum string ONLY_WORLD_TURNS_GRAVITY = "only the world's own structure turns gravity around";
enum string ONLY_WORLD_SETS_LOAD_RADIUS = "only the world's own structure sets how far around a body it is loaded";
enum string ONLY_WORLD_SOWS = "only the world's own structure sows, and only once";
enum string ONLY_WORLD_GIVES_KINDS = "only the world's own structure gives horospheres their kinds";
enum string ONLY_WORLD_SETS_LOOK = "only the world's own structure sets how it looks";
enum string ONLY_WORLD_OPENS = "only the world's own structure opens horospheres";
enum string ONLY_WORLD_ROOTS = "only the world's own structure gives the root its kind, and only once";
enum string ONLY_WORLD_SHAPES_GROUND = "only the world's own structure gives a ground its crust, its bottom, its ports or its tile's reach";
enum string RULE_CANNOT_ROLL = "a port rule cannot roll: whoever asks must get the same answer, so decide from site:hash";
enum string ONLY_ROOMS_RETRACE = "only a room rule retraces what a ground's tile drew";
enum ulong PORT_SALT = 0x504F_5254_5F31;
enum double HALF_TURN = 3.141592653589793;
enum double VERTICAL_TOLERANCE = 1e-9;
enum Vec3!double ACROSS = Vec3!double(1, 0, 0);
enum Vec3!double UP = Vec3!double(0, 1, 0);
enum Vec3!double AHEAD = Vec3!double(0, 0, 1);
immutable Turn[4] GROUNDING_TURNS = [Turn.pitchDown, Turn.pitchUp, Turn.rollLeft, Turn.rollRight];
enum uint FACES_AROUND = 4;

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

const(char)* boxRefusal(Box area, ContractRhythm rhythm, Span column) {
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

Rhythm engineRhythm(ContractRhythm rhythm) {
    return Rhythm(rhythm.every, rhythm.from, rhythm.span, rhythm.repeat);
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

bool isComplete(const Api api) {
    bool complete = true;
    foreach (member; api.tupleof) {
        static if (is(typeof(member) == F*, F) && is(F == function)) {
            complete = complete && member !is null;
        }
    }
    return complete;
}

template Signature(string member) {
    static if (is(typeof(__traits(getMember, Api, member)) == Call*, Call) && is(Call Taken == function) && is(Call Given == return)) {
        alias Arguments = Taken;
        alias Result = Given;
    }
}

template refused(alias hostOf, string member, string message) {
    Signature!member.Result refused(Signature!member.Arguments arguments) {
        hostOf(arguments[0]).refuse(message.ptr);
        static if (!is(Signature!member.Result == void)) {
            return Signature!member.Result.init;
        }
    }
}

template passed(alias hostOf, string member, string method = member) {
    Signature!member.Result passed(Signature!member.Arguments arguments) {
        return __traits(getMember, *hostOf(arguments[0]), method)(arguments[1 .. $]);
    }
}

Api sharedApi(alias hostOf)() {
    Api api;
    api.failure = &apiFailure!hostOf;
    api.fail = &apiFail!hostOf;
    api.forward = &apiForward;
    api.turn = &apiTurned!hostOf;
    api.column = &apiColumn!hostOf;
    api.edgeCells = &apiEdgeCells!hostOf;
    api.pick = &apiPick!hostOf;
    api.random = &apiRandom!hostOf;
    api.probeHash = &apiHash!hostOf;
    api.paint = &apiPaint!hostOf;
    api.fill = &apiFill!hostOf;
    api.replace = &apiReplace!hostOf;
    api.penStop = &passed!(hostOf, "penStop");
    api.limb = &apiLimb!hostOf;
    api.limbBuilt = &apiLimbBuilt!hostOf;
    api.limbFilled = &apiLimbFilled!hostOf;
    api.limbBoxed = &apiLimbBoxed!hostOf;
    api.leaves = &apiLeaves!hostOf;
    api.build = &apiBuild!hostOf;
    api.probeRising = &passed!(hostOf, "probeRising", "ensureRisingTagAt");
    api.probePort = &passed!(hostOf, "probePort", "probePortAt");
    api.probeCrust = &passed!(hostOf, "probeCrust", "probeCrustAt");
    api.probeRelief = &passed!(hostOf, "probeRelief", "probeReliefAt");
    api.probeBottom = &passed!(hostOf, "probeBottom", "probeBottomAt");
    api.probeSown = &passed!(hostOf, "probeSown", "probeSownAt");
    api.probeOwns = &apiOwns!hostOf;
    api.paintVoid = &apiVoid!hostOf;
    api.emitVoid = &apiEmitVoid!hostOf;
    api.openPen = &apiPen!hostOf;
    api.penForward = &apiPenForward!hostOf;
    api.penTurn = &apiPenTurn;
    api.penRoll = &apiPenRoll;
    api.penLift = &apiPenLift;
    api.penRise = &apiPenRise;
    api.penHeight = &apiPenHeight!hostOf;
    api.penClearance = &apiPenClearance!hostOf;
    api.penCrust = &passed!(hostOf, "penCrust", "penCrustAt");
    api.penRelief = &apiPenRelief!hostOf;
    api.penSurface = &apiPenSurface!hostOf;
    api.penOverLand = &apiPenOverLand!hostOf;
    api.penKnown = &passed!(hostOf, "penKnown", "penKnownAt");
    api.penLevel = &apiPenLevel!hostOf;
    api.gridKlein = &passed!(hostOf, "gridKlein", "gridKleinAt");
    return api;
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

bool apiVoid(alias hostOf)(const(Api)* api, uint world, Site edge, double near, double far, double abyss) {
    NamedVoid found = hostOf(api).worlds.findVoid(world);
    if (found.edge is null) {
        return false;
    } else {
        found.edge(api, edge, near, far, abyss, found.state);
        return true;
    }
}

bool apiEmitVoid(alias hostOf)(const(Api)* api, uint world, Site edge, double near, double far, double abyss) {
    NamedVoid found = hostOf(api).worlds.findVoid(world);
    if (found.edge is null) {
        return false;
    } else if (found.lamps is null) {
        return true;
    } else {
        found.lamps(api, edge, near, far, abyss, found.state);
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

void apiPaint(alias hostOf)(const(Api)* api, Site site, Material material, Box area, ContractRhythm rhythm) {
    hostOf(api).paint(site, material, area, rhythm, Cover.over);
}

void apiFill(alias hostOf)(const(Api)* api, Site site, Material material, Box area, ContractRhythm rhythm) {
    hostOf(api).paint(site, material, area, rhythm, Cover.intoAir);
}

void apiReplace(alias hostOf)(const(Api)* api, Site site, Material material, Box area, ContractRhythm rhythm) {
    hostOf(api).paint(site, material, area, rhythm, Cover.intoSolid);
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

struct PenGround {
    uint slot;
    Point!float point;
    Grounds grounds;
}

PenGround penGroundOf(ref GraphView view, PenFrame pen) {
    Position at = view.ensureNormalized(Position(view.idAt(pen.node), pen.frame.as!float()));
    uint slot = view.slotOf(at.node).value;
    return PenGround(slot, at.local * Point!float.origin(), view.ensureGrounds(slot));
}

struct LandTop {
    Climate shaped;
    Climate top;
}

LandTop landTopAt(ref GraphView view, uint slot, Point!float point, ref const Ground ground) {
    ChunkPoint inChunk = chunkPointOf(point);
    const(Palette)* palette = &view.palette();
    Land land = view.ensureCubeClimate(slot, inChunk.corner).landAt(inChunk.coords);
    Climate shaped = land.climate.shaped(*palette, ground.dress);
    float surface = shapedBy(*palette, ground.dress, land.climate.relief + palette.shape.groundRoughness * land.roughness, land.climate.strata);
    return LandTop(shaped, shaped.withRelief(surface).shiftedBy(land.shift, *palette));
}

double clearanceBelow(ref GraphView view, PenFrame pen) {
    PenGround under = penGroundOf(view, pen);
    double cell = cellLengthOf(view.layout);
    double least = double.infinity;
    foreach (ground; under.grounds.items[0 .. under.grounds.count]) {
        double over = ground.surface.distanceTo(under.point) / cell;
        if (view.horospheres.fillOf(ground.horosphere) == Fill.terrain) {
            over -= view.ensureClimateHere(under.slot, under.point).over(ground.dress).relief / cell;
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
    PenGround under = penGroundOf(view, pen);
    uint nearest = nearestGroundOf(under.grounds, under.point);
    if (view.horospheres.fillOf(under.grounds.items[nearest].horosphere) != Fill.terrain) {
        return 0;
    } else {
        return view.ensureClimateHere(under.slot, under.point).over(under.grounds.items[nearest].dress).relief / cellLengthOf(view.layout);
    }
}

Surface apiPenSurface(alias hostOf)(const(Api)* api, Pen pen) {
    return surfaceUnder(hostOf(api).groundView(), PenFrame.fromPen(pen));
}

double apiPenOverLand(alias hostOf)(const(Api)* api, Pen pen) {
    return overLand(hostOf(api).groundView(), PenFrame.fromPen(pen));
}

double overLand(ref GraphView view, PenFrame pen) {
    PenGround under = penGroundOf(view, pen);
    const(Ground)* ground = &under.grounds.items[nearestGroundOf(under.grounds, under.point)];
    double over = ground.surface.distanceTo(under.point);
    if (view.horospheres.fillOf(ground.horosphere) == Fill.terrain) {
        over -= landTopAt(view, under.slot, under.point, *ground).top.relief;
    }
    return over / cellLengthOf(view.layout);
}

Surface surfaceUnder(ref GraphView view, PenFrame pen) {
    PenGround under = penGroundOf(view, pen);
    const(Ground)* ground = &under.grounds.items[nearestGroundOf(under.grounds, under.point)];
    const(Palette)* palette = &view.palette();
    if (view.horospheres.fillOf(ground.horosphere) != Fill.terrain) {
        return Surface(palette.flatFill, palette.flatFill);
    } else {
        LandTop land = landTopAt(view, under.slot, under.point, *ground);
        if (ground.dress.exists) {
            const(GroundDress)* dress = &palette.dresses.ptr[ground.dress.value];
            return Surface(dress.coverAt(land.top.warmth(*palette), land.top.wetness, land.top.relief), dress.soil);
        } else {
            return Surface(coverOf(*palette, land.top), soilOf(*palette, land.shaped));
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

BoxSection boxSectionOf(Section section, double cell) {
    return BoxSection(cast(float)(section.acrossLow * cell), cast(float)(section.acrossHigh * cell), cast(float)(section.upLow * cell), cast(float)(section.upHigh * cell));
}

void apiLeaves(alias hostOf)(const(Api)* api, Pen pen, Material material, double radius) {
    hostOf(api).draw(pen, 0, radius, radius, material, StrokeForm.leafy);
}

bool apiBuild(alias hostOf)(const(Api)* api, const(char)* world, Site site) {
    Found found = hostOf(api).worlds.find(world[0 .. strlen(world)]);
    if (found.structure is null) {
        hostOf(api).refuse("builds a world no plugin has");
        return false;
    } else {
        Entered entered = Entered(found.state, Choices.init);
        found.structure(api, site, &entered);
        return true;
    }
}
