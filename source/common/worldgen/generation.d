module common.worldgen.generation;

import core.stdc.math : acosh, asinh, asinhf, atanf, cosf, coshf, fabsf, sinh, sinhf, tanf;
import core.stdc.string : memcpy;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.murmur : murmurHash3;
import base.numbers : RADIANS_PER_DEGREE, clamped, higherOf, lowerOf;
import base.readiness : Readiness;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import common.graph : Graph, MOST_PARENTS, NodeId, ParentList;
import common.neighbors : isInside;
import common.position : Position;
import common.node : BlockShape, ChunkLayout, Materials, Occupancy, Voxels, cellIndex;
import common.view : GraphView;
import common.worldgen.blueprint : LaidBy;
import common.worldgen.building : Building;
import common.worldgen.climate : CHANNELS, CLIMATE_FIELDS, Channel, Climate, ClimateSpan, CoverShift, CubeBox, CubeClimate, LandWeights, NodeClimate, dressedAt, dressedOpenAt, ensureCubeClimate, groundAt, openAt, underAt, uniformRock;
import common.worldgen.climatehere : footPositionOf;
import common.worldgen.grown : grownNear;
import common.worldgen.horospheres : Crust, Fill, Ground, Grounds, MOST_GROUNDS, bottomAt, chunkPointOf, crustAt, ensureGrounds, isHollowAt, undersideUnder;
import common.worldgen.lineage : Lineage, inherited;
import common.worldgen.palette : GroundDress, Palette, Shape, highestBy, lowestBy, Tree, hasTrees, isFooted, isGroundFor, isGroundForPlant, laidBy, oreFor, shapedBy, treeAt, treeOf;
import common.worldgen.plane : Plane, PlaneMeasure, chunkPoint, cubePoint;
import common.worldgen.shell : SHELL_SALT, WorldShell;
import common.worldgen.store : Membership, isCleared;
import common.worldgen.strokes : Stroke, StrokeForm, StrokeLayer, isIntoAir, layerOf;
import common.worldgen.structure : calmAt, edgeCells, edgeLength, firstSideAmong, pathBetween, ringFaces;
import contract.material : Material;
import contract.registry : Choices, Part;
import geometry.cube : AXIS_COUNT, CELL_STEPS;
import geometry.honeycomb : CUBE_GRID_RADIUS, CUBE_RADIUS, Corner, FACE_COUNT, Face, across, axisMaps, cubeCenter, cubeScale, cubeToNode, mirror, nodeToCorner;
import geometry.lorentz : Mat4, Motion, Point, Vec4;

enum Cladding : ubyte {
    climate,
    dress,
}

enum StrokeSource : ubyte {
    drawn,
    grown,
}

enum WorldgenKind : ubyte {
    plane,
    structure,
}

enum size_t STRUCTURE_NAME_CAPACITY = 256;
enum ubyte LEAST_TREE_DIMENSION = 4;
enum uint CHUNK_ROLL_SHIFT = 32;
enum float RISER_MARGIN = 1.2f;
enum float CLEAR_MARGIN = 1e-3f;
enum float CERTAIN_SLACK = 1e-3f;
enum uint BASE_GROUND = 0;
enum ulong VEIN_SALT = 0x5EA1_0E5D_7A11_C0DE;
enum ulong PLANT_SALT = 0x91A7_5EED;
enum uint STROKE_BLOCK = 3;
enum uint LAND_BLOCK = 4;
immutable int[2] BESIDE_STEPS = [-1, 1];

struct PlaneWorld {
    float tiltRadians;
}

struct StructureWorld {
    char[STRUCTURE_NAME_CAPACITY] text;
    size_t length;
    Choices choices;

    static StructureWorld fromName(const(char)[] name) {
        assert(name.length <= STRUCTURE_NAME_CAPACITY);
        StructureWorld world = StructureWorld(' ', name.length);
        memcpy(world.text.ptr, name.ptr, name.length);
        return world;
    }

    const(char)[] name() const return {
        return text[0 .. length];
    }
}

struct Worldgen {
    union {
        PlaneWorld plane;
        StructureWorld structure;
    }
    WorldgenKind kind;
    BlockShape shape;

    static Worldgen makeDefault(ref const Palette palette) {
        return Worldgen.fromStructure(StructureWorld.fromName(palette.world));
    }

    static Worldgen fromPlane(PlaneWorld plane) {
        Worldgen worldgen;
        worldgen.plane = plane;
        worldgen.kind = WorldgenKind.plane;
        return worldgen;
    }

    static Worldgen fromStructure(StructureWorld structure) {
        Worldgen worldgen;
        worldgen.structure = structure;
        worldgen.kind = WorldgenKind.structure;
        return worldgen;
    }

    bool hasStructure() const {
        return kind == WorldgenKind.structure;
    }

    const(char)[] structureName(ref const Palette palette) const return {
        final switch (kind) {
            case WorldgenKind.plane:
                return palette.world;
            case WorldgenKind.structure:
                return structure.name();
        }
    }

    Choices choices() const {
        final switch (kind) {
            case WorldgenKind.plane:
                return Choices.init;
            case WorldgenKind.structure:
                return structure.choices;
        }
    }

    float groundTiltRadians() const {
        float tilt = 0;
        final switch (kind) {
            case WorldgenKind.structure:
                break;
            case WorldgenKind.plane:
                tilt = plane.tiltRadians;
                break;
        }
        return tilt;
    }
}

float degreesToRadians(float degrees) {
    return cast(float)(degrees * RADIANS_PER_DEGREE);
}

struct NodeState {
    Plane surface;
    Maybe!Plane reference;
    NodeClimate climate;
    Lineage lineage;

    static NodeState fromParents(ref GraphView view, uint slot) {
        NodeState state = NodeState.uncalmed(view, slot);
        state.climate.calm = view.calmAt(slot);
        return state;
    }

    static NodeState uncalmed(ref GraphView view, uint slot) {
        ParentList parents = view.parents(slot);
        if (parents.count == 0) {
            const(char)[] name = view.worldgen.structureName(view.palette);
            Maybe!Plane reference;
            if (view.worldgen.groundTiltRadians() != 0) {
                reference = Maybe!Plane.of(Plane.ofFace(firstSideAmong(ringFaces(Face.first))));
            }
            return NodeState(Plane.ofFace(Face.first), reference, NodeClimate.init, Lineage.ofRoot(murmurHash3(cast(const(ubyte)[]) name).first));
        } else {
            NodeClimate[MOST_PARENTS] climates;
            Lineage[MOST_PARENTS] lineages;
            NodeState first = view.ensureState(parents.links[0].slot);
            climates[0] = first.climate;
            lineages[0] = first.lineage;
            foreach (index; 1 .. parents.count) {
                NodeState parent = view.ensureState(parents.links[index].slot);
                climates[index] = parent.climate;
                lineages[index] = parent.lineage;
            }
            Face side = parents.links[0].side;
            Plane surface = first.surface.reflectAcross(side).snappedToFaces();
            Maybe!Plane reference;
            if (first.reference.exists) {
                reference = Maybe!Plane.of(first.reference.value.reflectAcross(side).snappedToFaces());
            }
            ulong spice = view.idAt(slot).spice();
            return NodeState(surface, reference, NodeClimate.fromParents(climates[0 .. parents.count], spice, view.palette), inherited(lineages[0 .. parents.count], spice));
        }
    }
}

NodeClimate climateFromParents(ref GraphView view, uint slot) {
    ParentList parents = view.parents(slot);
    NodeClimate[MOST_PARENTS] climates;
    foreach (index; 0 .. parents.count) {
        climates[index] = view.ensureClimate(parents.links[index].slot);
    }
    NodeClimate made = NodeClimate.fromParents(climates[0 .. parents.count], view.idAt(slot).spice(), view.palette);
    made.calm = view.calmAt(slot);
    return made;
}

Motion!double anchorMotionOf(ref const GraphView view, uint slot) {
    Array!Face path = view.pathBetween(slot, view.graph.anchorSlot);
    Motion!double motion = Motion!double.identity();
    foreach (side; path.slice()) {
        motion = motion * mirror(side).as!double();
    }
    path.release();
    return motion;
}

double anchorDistanceOf(ref const GraphView view, uint slot) {
    return acosh((view.anchorMotionOf(slot) * Vec4!double.origin()).c[3]);
}

struct ValueRange {
    float low;
    float high;
}

struct ChunkStructure {
    const(Building)* building;
    Membership standing;

    bool isKnown() const {
        return standing != Membership.unknown;
    }
}

enum MaterialPass : ubyte {
    deferring,
    resolving,
}

enum Growth : ubyte {
    wild,
    cleared,
}

struct FootClimate {
    NodeId node;
    Corner corner;
    Mat4!float toCube;
    CubeClimate climate;
}

struct FootSpot {
    const(CubeClimate)* climate;
    Vec3!float cube;
}

enum float FOOT_INSET = 0.05f;
immutable float[2] FOOT_SIDES = [FOOT_INSET, 1 - FOOT_INSET];
enum uint CUBE_CORNERS = 1 << AXIS_COUNT;

Vec3!float insetCorner(uint corner) {
    return Vec3!float(FOOT_SIDES[corner & 1], FOOT_SIDES[(corner >> 1) & 1], FOOT_SIDES[(corner >> 2) & 1]);
}

void addFoot(ref Array!FootClimate feet, ref GraphView view, uint slot, Point!float point, Plane surface) {
    Position start = footPositionOf(view.idAt(slot), point, surface);
    Position at = view.ensureNormalized(start);
    Corner corner = chunkPointOf(at.local * Point!float.origin()).corner;
    size_t index = 0;
    while (index < feet.length && !(feet.ptr[index].node == at.node && feet.ptr[index].corner == corner)) {
        index += 1;
    }
    if (index == feet.length) {
        Mat4!float toFoot = (at.local * start.local.inverse()).m;
        feet.append(FootClimate(at.node, corner, corner.nodeToCorner.m * toFoot, view.ensureCubeClimate(view.slotOf(at.node).value, corner)));
    }
}

Array!FootClimate feetUnder(ref GraphView view, uint slot, Corner chunk, Plane surface) {
    Array!FootClimate feet;
    foreach (corner; 0 .. CUBE_CORNERS) {
        Vec3!float inside = insetCorner(corner);
        addFoot(feet, view, slot, chunkPoint(chunk, inside), surface);
        foreach (axis; 0 .. AXIS_COUNT) {
            Vec3!float beyond = inside;
            beyond[axis] = -inside[axis];
            addFoot(feet, view, slot, chunkPoint(chunk, beyond), surface);
            addFoot(feet, view, slot, chunkPoint(chunk.across[axis], inside), surface);
        }
    }
    return feet;
}

FootSpot spotIn(const(FootClimate)[] feet, Point!float point, Plane surface) {
    Vec4!float foot = footPositionOf(NodeId.init, point, surface).local.m.column(3);
    FootSpot best;
    float leastOutside = float.infinity;
    foreach (ref each; feet) {
        Vec4!float dual = each.toCube * foot;
        Vec3!float cube = void;
        float outside = 0;
        foreach (axis; 0 .. AXIS_COUNT) {
            float coord = dual.c[axis] / dual.c[AXIS_COUNT] / cubeScale();
            cube[axis] = clamped(coord, 0.0f, 1.0f);
            outside = higherOf(outside, fabsf(coord - cube[axis]));
        }
        if (outside < leastOutside) {
            leastOutside = outside;
            best = FootSpot(&each.climate, cube);
        }
    }
    return best;
}

ClimateSpan joined(ClimateSpan first, ClimateSpan second) {
    float[CLIMATE_FIELDS] lowest = first.lowest.fields();
    float[CLIMATE_FIELDS] highest = first.highest.fields();
    float[CLIMATE_FIELDS] low = second.lowest.fields();
    float[CLIMATE_FIELDS] high = second.highest.fields();
    foreach (field; 0 .. CLIMATE_FIELDS) {
        lowest[field] = lowerOf(lowest[field], low[field]);
        highest[field] = higherOf(highest[field], high[field]);
    }
    return ClimateSpan(Climate.ofFields(lowest), Climate.ofFields(highest));
}

struct ChunkParams {
    const(Building)* building;
    const(Stroke)[] strokes;
    ulong nodeSpice;
    Grounds grounds;
    CubeClimate climate;
    Maybe!Plane reference;
    float slopeTangent;
    float slopeSecant;
    ChunkLayout layout;
    Corner chunk;
    Membership standing;
    MaterialPass materials;
    Array!Stroke grown;
    Array!CubeClimate walls;
    Array!FootClimate[MOST_GROUNDS] feet;
    const(WorldShell)* shell;
    Motion!double toAnchor;
    const(Palette)* kept;
    Growth[MOST_GROUNDS] growth;

    void release() {
        grown.release();
        walls.release();
        foreach (ref under; feet) {
            under.release();
        }
    }

    bool isFootedAt(uint index) const {
        return palette.isFooted(ground(index).dress);
    }

    ClimateSpan spanOver(uint index) const {
        if (!isFootedAt(index)) {
            return climate.span();
        } else {
            const(FootClimate)[] under = feet[index].slice();
            ClimateSpan span = under[0].climate.span();
            foreach (ref each; under[1 .. $]) {
                span = joined(span, each.climate.span());
            }
            return span;
        }
    }

    Climate meanOver(uint index) const {
        if (isFootedAt(index)) {
            return feet[index].slice()[0].climate.mean();
        } else {
            return climate.mean();
        }
    }

    ref const(Palette) palette() const return {
        return *kept;
    }

    bool isWooded(uint index) const {
        return ground(index).fill == Fill.terrain && !ground(index).dress.exists && palette.hasTrees() && !isClearOf(index) && !isFullOf(index);
    }

    bool hasStructure() const {
        return standing == Membership.inside;
    }

    static ChunkParams make(ref GraphView view, uint slot, Corner chunk) {
        ChunkStructure structure = view.ensureChunkStructure(slot);
        assert(structure.isKnown);
        return made(view, slot, chunk, structure);
    }

    static ChunkParams made(ref GraphView view, uint slot, Corner chunk, ChunkStructure structure) {
        ChunkParams params;
        params.building = structure.building;
        params.strokes = strokesNear(strokesIn(structure.building), chunk);
        params.nodeSpice = view.idAt(slot).spice();
        params.reference = view.ensureState(slot).reference;
        params.climate = view.ensureCubeClimate(slot, chunk);
        params.grounds = view.ensureGrounds(slot);
        params.slopeTangent = tanf(view.worldgen.groundTiltRadians());
        params.slopeSecant = 1.0f / cosf(view.worldgen.groundTiltRadians());
        params.layout = view.layout;
        params.chunk = chunk;
        params.standing = structure.standing;
        params.materials = MaterialPass.deferring;
        params.grown = grownNear(view, slot, chunk, params.grounds, params.climate);
        params.kept = &view.palette();
        foreach (index; 0 .. params.grounds.count) {
            if (params.isFootedAt(index)) {
                params.feet[index] = feetUnder(view, slot, chunk, params.ground(index).surface);
            }
            if (params.isWooded(index) && view.isCleared(slot, chunk, params.grounds.items[index].horosphere)) {
                params.growth[index] = Growth.cleared;
            }
        }
        if (params.isAnyWalled()) {
            params.walls.reserve(AXIS_COUNT);
            foreach (axis; 0 .. AXIS_COUNT) {
                params.walls.append(view.ensureCubeClimate(slot, chunk.across[axis]));
            }
        }
        if (view.blueprint.shell.exists) {
            Motion!double toAnchor = view.anchorMotionOf(slot);
            double center = acosh((toAnchor * chunkPoint(chunk, Vec3!float(0.5f, 0.5f, 0.5f)).v.as!double()).c[3]);
            if (view.blueprint.shell.meets(center - CUBE_RADIUS, center + CUBE_RADIUS)) {
                params.shell = &view.blueprint.shell;
                params.toAnchor = toAnchor;
            }
        }
        return params;
    }

    ubyte dimension() const {
        return layout.dimension;
    }

    ref const(Ground) ground(uint index) const return {
        return grounds.items[index];
    }

    ValueRange altitudes(uint index) const {
        float center = ground(index).surface.distanceToChunk(chunk, Vec3!float(0.5f, 0.5f, 0.5f));
        return ValueRange(center - CUBE_GRID_RADIUS, center + CUBE_GRID_RADIUS);
    }

    bool isTilted(uint index) const {
        return index == BASE_GROUND && slopeTangent != 0;
    }

    uint rivalsOf(uint index) const {
        float highest = altitudes(index).high;
        uint rivals = 0;
        foreach (other; 0 .. grounds.count) {
            if (other != index && !(altitudes(other).low >= highest)) {
                rivals += 1;
            }
        }
        return rivals;
    }

    float levelFrom(uint index, float height, Point!float point) const {
        if (!isTilted(index)) {
            return height;
        } else {
            float across = asinhf(sinhf(reference.value.distanceTo(point)) / coshf(height));
            return atanf(sinhf(height)) + slopeTangent * across;
        }
    }

    ValueRange groundRange(uint index) const {
        Point!float middle = chunkPoint(chunk, Vec3!float(0.5f, 0.5f, 0.5f));
        float center = levelFrom(index, ground(index).surface.distanceTo(middle), middle);
        float radius = CUBE_GRID_RADIUS;
        if (isTilted(index)) {
            radius = radius * slopeSecant;
        }
        return ValueRange(center - radius, center + radius);
    }

    float seaLevelOf(uint index) const {
        if (ground(index).dress.exists) {
            return palette.dresses.ptr[ground(index).dress.value].seaLevel;
        } else {
            return palette.shape.waterLevel;
        }
    }

    Climate lowestOf(uint index, ClimateSpan span) const {
        return span.lowest.withRelief(palette.lowestBy(ground(index).dress, span.lowest.relief, span.lowest.strata, span.highest.strata));
    }

    Climate highestOf(uint index, ClimateSpan span) const {
        return span.highest.withRelief(palette.highestBy(ground(index).dress, span.highest.relief, span.lowest.strata, span.highest.strata));
    }

    Climate lowestOver(uint index) const {
        return lowestOf(index, spanOver(index));
    }

    Climate highestOver(uint index) const {
        return highestOf(index, spanOver(index));
    }

    float terrainCeiling(uint index) const {
        if (ground(index).fill == Fill.flat) {
            return 0;
        } else if (lowestOver(index).relief < seaLevelOf(index)) {
            return higherOf(highestOver(index).relief, seaLevelOf(index));
        } else {
            return highestOver(index).relief;
        }
    }

    bool hasTerrainCells(uint index) const {
        return altitudes(index).low <= terrainCeiling(index) && !isBelowCrust(index);
    }

    bool isWalled(uint index) const {
        return ground(index).fill == Fill.terrain && hasTerrainCells(index) && (ground(index).dress.exists || lowestOver(index).relief - altitudes(index).high < palette.shape.soilDepth + CERTAIN_SLACK);
    }

    bool isAnyWalled() const {
        uint index = 0;
        while (index < grounds.count && !isWalled(index)) {
            index += 1;
        }
        return index < grounds.count;
    }

    float thickestCrust(uint index) const {
        return higherOf(crustAt(ground(index).crust, climate.lowest.shield), crustAt(ground(index).crust, climate.highest.shield));
    }

    float thinnestCrust(uint index) const {
        return lowerOf(crustAt(ground(index).crust, climate.lowest.shield), crustAt(ground(index).crust, climate.highest.shield));
    }

    bool isBelowCrust(uint index) const {
        return altitudes(index).high < -undersideUnder(thickestCrust(index), climate.highest.swell, lowestOver(index).relief) && altitudes(index).low > -bottomAt(ground(index).crust, climate.lowest.swell);
    }

    bool isBelowBottom(uint index) const {
        return altitudes(index).high < -bottomAt(ground(index).crust, climate.highest.swell);
    }

    bool isSolidBand(uint index) const {
        return isWithinCrust(index) || isBelowBottom(index);
    }

    bool isWithinCrust(uint index) const {
        return altitudes(index).low > -undersideUnder(thinnestCrust(index), climate.lowest.swell, highestOver(index).relief);
    }

    bool isAtBottom(uint index) const {
        return altitudes(index).low < -bottomAt(ground(index).crust, climate.lowest.swell);
    }

    bool isClearOf(uint index) const {
        if (ground(index).fill == Fill.none) {
            return !isAtBottom(index);
        } else {
            return groundRange(index).low > terrainCeiling(index) || isBelowCrust(index);
        }
    }

    bool isFullOf(uint index) const {
        float highest = groundRange(index).high;
        final switch (ground(index).fill) {
            case Fill.none:
                return isBelowBottom(index);
            case Fill.flat:
                return highest < 0 && isSolidBand(index);
            case Fill.terrain:
                return isProvenBelowTerrain(index, highest) && rivalsOf(index) == 0 && isSolidBand(index);
        }
    }

    bool isClearOfAll() const {
        uint index = 0;
        while (index < grounds.count && isClearOf(index)) {
            index += 1;
        }
        return index == grounds.count;
    }

    bool isFullOfAny() const {
        uint index = 0;
        while (index < grounds.count && !isFullOf(index)) {
            index += 1;
        }
        return index < grounds.count;
    }

    bool hasNoFeatures() const {
        return !hasStructure && strokes.length == 0 && grown.length == 0 && shell is null;
    }

    bool isProvenClear() const {
        return hasNoFeatures() && isClearOfAll();
    }

    bool isProvenBelowTerrain(uint index, float highest) const {
        return lowestOver(index).relief > highest;
    }

    Occupancy predictOccupancy() const {
        Occupancy predicted = Occupancy.unknown;
        if (hasNoFeatures()) {
            if (isClearOfAll()) {
                predicted = Occupancy.empty;
            } else if (isFullOfAny()) {
                predicted = Occupancy.full;
            }
        }
        return predicted;
    }

    bool isUniformlyFilled(Occupancy predicted) const {
        return predicted == Occupancy.empty || (predicted == Occupancy.full && grounds.count == 1);
    }

    Maybe!Material provenUniformRock(uint index, ValueRange altitudes) const {
        return palette.uniformRock(lowestOver(index).relief - altitudes.high, highestOver(index).relief - altitudes.low, lowestOver(index), highestOver(index));
    }

    GeneratedVoxels generateVoxels(Yield yield = Yield.init) const {
        TerrainGenerator generator = TerrainGenerator(Voxels.filled(Material.none), &this, SplitMix(nodeSpice ^ chunk), yield);
        foreach (index; 0 .. grounds.count) {
            final switch (ground(index).fill) {
                case Fill.none:
                    generator.generateBottom(index);
                    break;
                case Fill.flat:
                    generator.generateFlat(index);
                    break;
                case Fill.terrain:
                    generator.generateTerrain(index);
                    if (!ground(index).dress.exists) {
                        final switch (growth[index]) {
                            case Growth.wild:
                                generator.generateTrees(index);
                                break;
                            case Growth.cleared:
                                break;
                        }
                        generator.generatePlants(index);
                    } else {
                        generator.generateDressedPlants(index);
                    }
                    break;
            }
        }
        generator.generateVeins();
        generator.generateShell();
        generator.generateGrown();
        generator.generateStrokes(StrokeLayer.underStructure);
        generator.generateStructure();
        generator.generateStrokes(StrokeLayer.overStructure);
        generator.voxels.compress(dimension);
        generator.lands.release();
        return GeneratedVoxels(generator.voxels, generator.materials);
    }
}

GeneratedVoxels generatedAt(ref GraphView view, uint slot, Corner chunk, MaterialPass materials = MaterialPass.deferring) {
    ChunkParams params = ChunkParams.make(view, slot, chunk);
    params.materials = materials;
    GeneratedVoxels generated = params.generateVoxels();
    params.release();
    return generated;
}

Material grownAt(const(Stroke)[] near, Vec4!float point, float roll) {
    Material leaves = Material.none;
    size_t index = 0;
    while (index < near.length && !(near[index].form == StrokeForm.solid && near[index].holds(point, roll))) {
        if (leaves == Material.none && near[index].form == StrokeForm.leafy && near[index].holds(point, roll)) {
            leaves = near[index].material;
        }
        index += 1;
    }
    if (index < near.length) {
        return near[index].material;
    } else {
        return leaves;
    }
}

const(Stroke)[] strokesIn(const(Building)* building) {
    if (building is null) {
        return null;
    } else {
        return building.strokes.slice();
    }
}

const(Stroke)[] strokesNear(const(Stroke)[] strokes, Corner chunk) {
    Vec4!float center = cubeCenter(chunk).v;
    size_t index = 0;
    while (index < strokes.length && !strokes[index].isWithin(center, CUBE_RADIUS)) {
        index += 1;
    }
    if (index < strokes.length) {
        return strokes;
    } else {
        return null;
    }
}

struct GeneratedVoxels {
    Voxels voxels;
    Materials materials;
}

struct Yield {
    void function(void* context) call;
    void* context;

    void now() {
        if (call !is null) {
            call(context);
        }
    }
}

struct CellLand {
    Climate climate;
    float surface = 0;
    CoverShift shift;
    float altitude = 0;
    Readiness laid;
    Readiness counted;
    float fromTop = 0;

    float depth() const {
        return surface - altitude;
    }
}

float topDepth(float depth, float rise) {
    if (depth < rise) {
        return depth;
    } else {
        return rise * 0.5f;
    }
}

Climate widened(Climate climate, float by) {
    return Climate(climate.relief + by, climate.heat + by, climate.wetness + by, climate.strata + by, climate.shield + by, climate.swell + by);
}

struct CertainRock {
    Climate lowest;
    Climate highest;
    float crustAbove = 0;
    float bottomBelow = 0;
    const(Palette)* palette;

    static CertainRock of(ref const ChunkParams params, uint ground, ClimateSpan span) {
        Climate lowest = widened(params.lowestOf(ground, span), -CERTAIN_SLACK);
        Climate highest = widened(params.highestOf(ground, span), CERTAIN_SLACK);
        Crust crust = params.ground(ground).crust;
        float thinnest = lowerOf(crustAt(crust, lowest.shield), crustAt(crust, highest.shield));
        return CertainRock(lowest, highest, -undersideUnder(thinnest, lowest.swell, highest.relief) + CERTAIN_SLACK, -bottomAt(crust, highest.swell) - CERTAIN_SLACK, params.kept);
    }

    Maybe!Material at(ValueRange altitudes) const {
        float shallowest = lowest.relief - altitudes.high;
        if (!(shallowest >= palette.shape.coverDepth) || !(altitudes.low > crustAbove || !(altitudes.high > bottomBelow))) {
            return Maybe!Material.init;
        } else {
            return uniformRock(*palette, shallowest, highest.relief - altitudes.low, lowest, highest);
        }
    }
}

struct SinhRange {
    double low;
    double high;

    ValueRange altitudes() const {
        return ValueRange(cast(float) asinh(low), cast(float) asinh(high));
    }
}

struct PlaneFlat {
    double[AXIS_COUNT] along;
    double middle;
    double scale;

    static PlaneFlat of(ref const PlaneMeasure plane, Mat4!float cubeToNode) {
        PlaneFlat made;
        foreach (axis; 0 .. AXIS_COUNT) {
            made.along[axis] = plane.normal.minkowski(cubeToNode.column(axis).as!double());
        }
        made.middle = plane.normal.minkowski(cubeToNode.column(AXIS_COUNT).as!double());
        made.scale = plane.scale;
        return made;
    }

    SinhRange within(ref const CubeBox box) const {
        double low = middle;
        double high = middle;
        foreach (axis; 0 .. AXIS_COUNT) {
            double near = along[axis] * box.low[axis];
            double far = along[axis] * box.high[axis];
            low += lowerOf(near, far);
            high += higherOf(near, far);
        }
        return SinhRange(scale * lowerOf(low * box.least, low * box.most), scale * higherOf(high * box.least, high * box.most));
    }
}

struct TerrainGenerator {
    Voxels voxels;
    const(ChunkParams)* params;
    SplitMix rng;
    Yield yield;
    Materials materials;
    Readiness cells;
    Mat4!float toNode;
    Mat4!float[AXIS_COUNT] wallsToNode;
    PlaneMeasure[MOST_GROUNDS] surfaces;
    float[ubyte.max] centers;
    Array!CellLand lands;

    ref const(Palette) palette() const return {
        return params.palette;
    }

    void prepareCells() {
        if (cells == Readiness.pending) {
            toNode = params.chunk.cubeToNode;
            foreach (axis; 0 .. AXIS_COUNT) {
                wallsToNode[axis] = params.chunk.across[axis].cubeToNode;
            }
            foreach (index; 0 .. params.grounds.count) {
                surfaces[index] = params.ground(index).surface.measure();
            }
            foreach (cell; 0 .. params.dimension) {
                centers[cell] = params.layout.cellCenterAlong(cell);
            }
            cells = Readiness.ready;
        }
    }

    Vec3!float centerOf(uint x, uint y, uint z) const {
        return Vec3!float(centers[x], centers[y], centers[z]);
    }

    bool isNearest(uint ground, float own, Point!float point) const {
        uint other = 0;
        while (other < params.grounds.count && (other == ground || surfaces[other].distanceTo(point) >= own)) {
            other += 1;
        }
        return other == params.grounds.count;
    }

    void generateTerrain(uint ground) {
        ValueRange altitudes = params.altitudes(ground);
        if (params.hasTerrainCells(ground)) {
            Maybe!Material rock = params.provenUniformRock(ground, altitudes);
            uint rivals = params.rivalsOf(ground);
            bool whole = params.isSolidBand(ground);
            if (rock.exists && rivals == 0 && whole) {
                fillEmpty(rock.value);
            } else if (params.materials == MaterialPass.deferring && !params.hasStructure && params.strokes.length == 0 && rivals == 0 && whole && params.isProvenBelowTerrain(ground, altitudes.high)) {
                voxels = Voxels.filled(palette.standIn);
                materials = Materials.deferred;
            } else {
                prepareCells();
                if (params.ground(ground).dress.exists) {
                    generateTerrainCells!(Cladding.dress)(ground, rivals);
                } else {
                    generateTerrainCells!(Cladding.climate)(ground, rivals);
                }
            }
        }
    }

    void generateTerrainCells(Cladding cladding)(uint ground, uint rivals) {
        ubyte dimension = params.dimension;
        PlaneFlat flat = PlaneFlat.of(surfaces[ground], toNode);
        lands.resize(cast(size_t) dimension * dimension * dimension);
        foreach (ref land; lands.slice()) {
            land.laid = Readiness.pending;
        }
        uint blocks = (dimension + LAND_BLOCK - 1) / LAND_BLOCK;
        foreach (x; 0 .. blocks) {
            foreach (y; 0 .. blocks) {
                foreach (z; 0 .. blocks) {
                    layBlock!cladding(ground, rivals, flat, Vec3!uint(x * LAND_BLOCK, y * LAND_BLOCK, z * LAND_BLOCK));
                }
            }
            yield.now();
        }
        foreach (x; 0 .. dimension) {
            foreach (y; 0 .. dimension) {
                foreach (z; 0 .. dimension) {
                    size_t index = cellIndex(dimension, x, y, z);
                    if (lands.ptr[index].laid == Readiness.ready) {
                        Material material = cellMaterial!cladding(ground, Vec3!uint(x, y, z), lands.ptr[index]);
                        if (material != Material.none) {
                            voxels.toDense(dimension)[index] = material;
                        }
                    }
                }
            }
            yield.now();
        }
    }

    void layBlock(Cladding cladding)(uint ground, uint rivals, ref const PlaneFlat flat, Vec3!uint low) {
        uint dimension = params.dimension;
        Vec3!uint high = Vec3!uint(lowerOf(low.x + LAND_BLOCK, dimension), lowerOf(low.y + LAND_BLOCK, dimension), lowerOf(low.z + LAND_BLOCK, dimension));
        CubeBox box = CubeBox.of(centerOf(low.x, low.y, low.z), centerOf(high.x - 1, high.y - 1, high.z - 1));
        ClimateSpan span;
        if (params.isFootedAt(ground)) {
            span = params.spanOver(ground);
        } else {
            span = params.climate.spanWithin(box, palette);
        }
        double sinhClear = sinh(higherOf(params.highestOf(ground, span).relief, params.seaLevelOf(ground)) + CLEAR_MARGIN);
        SinhRange range = flat.within(box);
        if (!(range.low > sinhClear)) {
            static if (cladding == Cladding.climate) {
                CertainRock certain = CertainRock.of(*params, ground, span);
            } else {
                CertainRock certain = CertainRock.of(*params, ground, params.spanOver(ground));
            }
            Maybe!Material whole;
            if (rivals == 0) {
                whole = certain.at(range.altitudes());
            }
            foreach (x; low.x .. high.x) {
                foreach (y; low.y .. high.y) {
                    foreach (z; low.z .. high.z) {
                        size_t index = cellIndex(params.dimension, x, y, z);
                        if (voxels.at(index) == Material.none) {
                            if (whole.exists) {
                                voxels.toDense(params.dimension)[index] = whole.value;
                            } else {
                                layCell(ground, rivals, certain, sinhClear, centerOf(x, y, z), index);
                            }
                        }
                    }
                }
            }
        }
    }

    void layCell(uint ground, uint rivals, ref const CertainRock certain, double sinhClear, Vec3!float center, size_t index) {
        Point!float point = cubePoint(toNode, center);
        if (!(surfaces[ground].sinhDistanceTo(point) > sinhClear)) {
            float altitude = surfaces[ground].distanceTo(point);
            if (rivals == 0 || isNearest(ground, altitude, point)) {
                Maybe!Material rock = certain.at(ValueRange(altitude, altitude));
                if (rock.exists) {
                    voxels.toDense(params.dimension)[index] = rock.value;
                } else {
                    lands.ptr[index] = landOver(ground, params.climate, center, point, altitude);
                }
            }
        }
    }

    Material cellMaterial(Cladding cladding)(uint ground, Vec3!uint cell, CellLand land) {
        static if (cladding == Cladding.climate) {
            float riser = 0;
            if (palette.isRiserBand(land.depth())) {
                riser = riserAt(ground, cell, land.depth());
            }
            return palette.terrainMaterial(params.ground(ground), land, riser);
        } else {
            float depth = land.depth();
            if (depth >= 0) {
                depth = depthFromTop(ground, cell);
            }
            float riser = 0;
            if (palette.isRiserBand(depth)) {
                riser = riserAt(ground, cell, land.depth());
            }
            return palette.dressedMaterial(params.ground(ground), land, depth, riser);
        }
    }

    float depthFromTop(uint ground, Vec3!uint cell) {
        CellLand* land = &lands.ptr[cellIndex(params.dimension, cell.x, cell.y, cell.z)];
        if (land.counted == Readiness.pending) {
            land.fromTop = countedFromTop(ground, cell, *land);
            land.counted = Readiness.ready;
        }
        return land.fromTop;
    }

    float countedFromTop(uint ground, Vec3!uint cell, CellLand land) {
        int rising = params.ground(ground).surface.risingNeighbor(params.chunk, params.layout, Vec3!int(cell.x, cell.y, cell.z));
        size_t axis = rising / 2;
        int step = CELL_STEPS[rising][axis];
        int moved = cast(int) cell[axis] + step;
        if (moved < 0 || moved >= params.dimension) {
            return countedOutside(ground, cell, axis, step, land);
        } else {
            Vec3!uint above = cell;
            above[axis] = cast(uint) moved;
            size_t index = cellIndex(params.dimension, above.x, above.y, above.z);
            const(CellLand)* over = &lands.ptr[index];
            if (over.laid == Readiness.ready && over.depth() >= 0) {
                return over.altitude - land.altitude + depthFromTop(ground, above);
            } else if (over.laid == Readiness.ready) {
                return topDepth(land.depth(), over.altitude - land.altitude);
            } else {
                float rise = surfaces[ground].distanceTo(cubePoint(toNode, centerOf(above.x, above.y, above.z))) - land.altitude;
                if (voxels.at(index) != Material.none) {
                    return rise + palette.shape.soilDepth;
                } else {
                    return topDepth(land.depth(), rise);
                }
            }
        }
    }

    float countedOutside(uint ground, Vec3!uint cell, size_t axis, int step, CellLand land) {
        CellLand top = land;
        int moved = cast(int) cell[axis] + step;
        CellLand over = landOutside(ground, cell, axis, moved);
        while (over.depth() >= 0 && over.altitude - land.altitude < palette.shape.soilDepth && isOutsideReach(moved + step)) {
            top = over;
            moved += step;
            over = landOutside(ground, cell, axis, moved);
        }
        if (over.depth() >= 0) {
            return over.altitude - land.altitude + over.depth();
        } else {
            return top.altitude - land.altitude + topDepth(top.depth(), over.altitude - top.altitude);
        }
    }

    bool isOutsideReach(int moved) const {
        int dimension = params.dimension;
        return (moved < 0 && moved >= -dimension) || (moved >= dimension && moved < 2 * dimension);
    }

    CellLand landOutside(uint ground, Vec3!uint cell, size_t axis, int moved) const {
        if (moved < 0) {
            Vec3!float mirrored = centerOf(cell.x, cell.y, cell.z);
            mirrored[axis] = -centers[-moved - 1];
            return landWith(ground, params.climate, toNode, mirrored);
        } else {
            Vec3!uint inside = cell;
            inside[axis] = cast(uint)(2 * params.dimension - 1 - moved);
            Vec3!uint wall = params.chunk.axisMaps[axis].apply(inside);
            return landWith(ground, params.walls.slice()[axis], wallsToNode[axis], centerOf(wall.x, wall.y, wall.z));
        }
    }

    void generateVeins() {
        if (materials != Materials.deferred && !voxels.isFilledWith(Material.none)) {
            SplitMix veins = SplitMix(chunkSeed(VEIN_SALT));
            int radius = palette.shape.veinRadius;
            if (veins.roll() < palette.shape.veinOdds) {
                ubyte dimension = params.dimension;
                Vec3!int center = Vec3!int(cast(int)(veins.next() % dimension), cast(int)(veins.next() % dimension), cast(int)(veins.next() % dimension));
                Material rock = voxels.at(cellIndex(dimension, center.x, center.y, center.z));
                Material ore = palette.oreFor(rock);
                if (ore != Material.none) {
                    foreach (x; higherOf(center.x - radius, 0) .. lowerOf(center.x + radius + 1, cast(int) dimension)) {
                        foreach (y; higherOf(center.y - radius, 0) .. lowerOf(center.y + radius + 1, cast(int) dimension)) {
                            foreach (z; higherOf(center.z - radius, 0) .. lowerOf(center.z + radius + 1, cast(int) dimension)) {
                                size_t index = cellIndex(dimension, x, y, z);
                                int dx = x - center.x;
                                int dy = y - center.y;
                                int dz = z - center.z;
                                if (dx * dx + dy * dy + dz * dz <= radius * radius && voxels.at(index) == rock && SplitMix(chunkSeed(VEIN_SALT ^ index)).roll() < palette.shape.veinFill) {
                                    voxels.toDense(dimension)[index] = ore;
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    void generateShell() {
        if (params.shell !is null) {
            prepareCells();
            ubyte dimension = params.dimension;
            foreach (x; 0 .. dimension) {
                foreach (y; 0 .. dimension) {
                    foreach (z; 0 .. dimension) {
                        Vec4!double point = params.toAnchor * cubePoint(toNode, centerOf(x, y, z)).v.as!double();
                        size_t index = cellIndex(dimension, x, y, z);
                        double roll = SplitMix(chunkSeed(SHELL_SALT ^ index)).roll();
                        Material laid = params.shell.materialAt(point.c[0], point.c[1], point.c[2], acosh(point.c[3]), roll);
                        if (laid != Material.none) {
                            setIfEmpty(Vec3!int(x, y, z), laid);
                        }
                    }
                }
            }
        }
    }

    void fillEmpty(Material material) {
        if (voxels.isFilledWith(Material.none)) {
            voxels = Voxels.filled(material);
        } else if (!voxels.isUniform()) {
            ubyte dimension = params.dimension;
            foreach (x; 0 .. dimension) {
                foreach (y; 0 .. dimension) {
                    foreach (z; 0 .. dimension) {
                        setIfEmpty(Vec3!int(x, y, z), material);
                    }
                }
            }
        }
    }

    void generateBottom(uint ground) {
        if (params.isAtBottom(ground)) {
            ValueRange altitudes = params.altitudes(ground);
            Maybe!Material rock = palette.uniformRock(-altitudes.high, -altitudes.low, params.climate.lowest, params.climate.highest);
            if (params.isBelowBottom(ground) && rock.exists) {
                fillEmpty(rock.value);
            } else {
                prepareCells();
                foreach (x; 0 .. params.dimension) {
                    foreach (y; 0 .. params.dimension) {
                        foreach (z; 0 .. params.dimension) {
                            float altitude = surfaces[ground].distanceTo(cubePoint(toNode, centerOf(x, y, z)));
                            Climate here = climateOfCell(Vec3!uint(x, y, z));
                            if (altitude < -bottomAt(params.ground(ground).crust, here.swell)) {
                                setIfEmpty(Vec3!int(x, y, z), palette.underAt(-altitude, here));
                            }
                        }
                    }
                    yield.now();
                }
            }
        }
    }

    void generateFlat(uint ground) {
        ubyte dimension = params.dimension;
        ValueRange range = params.groundRange(ground);
        Maybe!Material rock = palette.uniformRock(-range.high, -range.low, params.climate.lowest, params.climate.highest);
        bool buried = range.high < 0 && params.isSolidBand(ground);
        if (buried && -range.low < palette.shape.soilDepth) {
            fillEmpty(palette.flatFill);
        } else if (buried && rock.exists) {
            fillEmpty(rock.value);
        } else if (buried && params.materials == MaterialPass.deferring && !params.hasStructure && params.strokes.length == 0 && voxels.isFilledWith(Material.none)) {
            voxels = Voxels.filled(palette.standIn);
            materials = Materials.deferred;
        } else if (range.low <= 0 && !params.isBelowCrust(ground)) {
            prepareCells();
            foreach (x; 0 .. dimension) {
                foreach (y; 0 .. dimension) {
                    foreach (z; 0 .. dimension) {
                        Point!float point = cubePoint(toNode, centerOf(x, y, z));
                        float altitude = surfaces[ground].distanceTo(point);
                        float level = params.levelFrom(ground, altitude, point);
                        Climate here = climateOfCell(Vec3!uint(x, y, z));
                        if (level < 0 && !isHollowAt(params.ground(ground).crust, here, altitude)) {
                            setIfEmpty(Vec3!int(x, y, z), palette.underAt(-level, here));
                        }
                    }
                }
                yield.now();
            }
        }
    }

    void generateStructure() {
        if (params.hasStructure) {
            ubyte dimension = params.dimension;
            foreach (x; 0 .. dimension) {
                foreach (y; 0 .. dimension) {
                    foreach (z; 0 .. dimension) {
                        size_t index = cellIndex(dimension, x, y, z);
                        Material existing = voxels.at(index);
                        Material material = params.building.materialAt(params.chunk, Vec3!int(x, y, z), existing);
                        if (material != existing) {
                            voxels.toDense(dimension)[index] = material;
                        }
                    }
                }
                yield.now();
            }
        }
    }

    static uint blockBound(uint corner, uint bit, uint low, uint high) {
        if ((corner & bit) != 0) {
            return high;
        } else {
            return low;
        }
    }

    void generateStrokes(StrokeLayer layer) {
        layStrokes!(StrokeSource.drawn)(params.strokes, layer);
    }

    void generateGrown() {
        if (materials != Materials.deferred) {
            layStrokes!(StrokeSource.grown)(params.grown.slice(), StrokeLayer.underStructure);
        }
    }

    bool isKeptFrom(ref const Stroke stroke, Vec3!int cell) const {
        return stroke.by == LaidBy.tile && params.hasStructure && params.building.isStructureAt(params.chunk, cell);
    }

    void layDrawnCell(size_t index, Vec3!int cell, const(Stroke)[] near) {
        Vec4!float point = cubePoint(toNode, centerOf(cell.x, cell.y, cell.z)).v;
        Material existing = voxels.at(index);
        Material material = existing;
        float roll = cellRoll(index);
        foreach (ref stroke; near) {
            if ((!isIntoAir(stroke.form) || material == Material.none) && stroke.holds(point, roll) && !isKeptFrom(stroke, cell)) {
                material = stroke.material;
            }
        }
        if (material != existing) {
            voxels.toDense(params.dimension)[index] = material;
        }
    }

    void layGrownCell(size_t index, Vec3!float cube, const(Stroke)[] near) {
        if (voxels.at(index) == Material.none) {
            Material material = grownAt(near, cubePoint(toNode, cube).v, cellRoll(index));
            if (material != Material.none) {
                voxels.toDense(params.dimension)[index] = material;
            }
        }
    }

    void layStrokes(StrokeSource source)(const(Stroke)[] strokes, StrokeLayer layer) {
        Array!Stroke near;
        Vec4!float center = cubeCenter(params.chunk).v;
        foreach (ref stroke; strokes) {
            if (layerOf(stroke.form) == layer && stroke.isWithin(center, CUBE_RADIUS)) {
                near.append(stroke);
            }
        }
        if (near.length > 0) {
            ubyte dimension = params.dimension;
            prepareCells();
            ChunkLayout layout = params.layout;
            Array!Stroke local;
            uint blocks = (dimension + STROKE_BLOCK - 1) / STROKE_BLOCK;
            foreach (blockX; 0 .. blocks) {
                foreach (blockY; 0 .. blocks) {
                    foreach (blockZ; 0 .. blocks) {
                        uint bx = blockX * STROKE_BLOCK;
                        uint by = blockY * STROKE_BLOCK;
                        uint bz = blockZ * STROKE_BLOCK;
                        Vec3!uint low = Vec3!uint(bx, by, bz);
                        Vec3!uint high = Vec3!uint(lowerOf(bx + STROKE_BLOCK, cast(uint) dimension), lowerOf(by + STROKE_BLOCK, cast(uint) dimension), lowerOf(bz + STROKE_BLOCK, cast(uint) dimension));
                        Point!float middle = cubePoint(toNode, centerOf((low.x + high.x - 1) / 2, (low.y + high.y - 1) / 2, (low.z + high.z - 1) / 2));
                        float radius = 0;
                        foreach (corner; 0 .. 8) {
                            Vec3!float at = Vec3!float(layout.gridToCube(blockBound(corner, 1, low.x, high.x)), layout.gridToCube(blockBound(corner, 2, low.y, high.y)), layout.gridToCube(blockBound(corner, 4, low.z, high.z)));
                            radius = higherOf(radius, middle.distance(cubePoint(toNode, at)));
                        }
                        local.clear();
                        foreach (ref stroke; near.slice()) {
                            if (stroke.isWithin(middle.v, radius)) {
                                local.append(stroke);
                            }
                        }
                        if (local.length > 0) {
                            foreach (x; low.x .. high.x) {
                                foreach (y; low.y .. high.y) {
                                    foreach (z; low.z .. high.z) {
                                        static if (source == StrokeSource.drawn) {
                                            layDrawnCell(cellIndex(dimension, x, y, z), Vec3!int(x, y, z), local.slice());
                                        } else {
                                            layGrownCell(cellIndex(dimension, x, y, z), centerOf(x, y, z), local.slice());
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                yield.now();
            }
            local.release();
        }
        near.release();
    }

    ulong chunkSeed(ulong salt) const {
        return params.nodeSpice ^ (cast(ulong) params.chunk << CHUNK_ROLL_SHIFT) ^ salt;
    }

    float cellRoll(size_t index) const {
        return SplitMix(chunkSeed(index)).roll();
    }

    Climate climateOfCell(Vec3!uint cell) {
        return params.climate.at(centerOf(cell.x, cell.y, cell.z));
    }

    CellLand landAround(uint ground, ref const CubeClimate climate, Vec3!float cube, float altitude) const {
        MaybeIndex!ubyte dress = params.ground(ground).dress;
        LandWeights weights = climate.weightsAt(cube);
        Climate smooth = climate.climateOf(weights);
        Climate shaped = smooth.shaped(palette, dress);
        CellLand made = CellLand(shaped, shaped.relief, CoverShift.init, altitude, Readiness.ready);
        if (palette.isNearSurface(dress, smooth, altitude)) {
            float[CHANNELS] channels = climate.channelsOf(weights);
            made.surface = palette.shapedBy(dress, smooth.relief + palette.shape.groundRoughness * channels[Channel.surface], smooth.strata);
            made.shift = CoverShift(channels[Channel.coverRelief], channels[Channel.coverHeat], channels[Channel.coverWetness]);
        }
        return made;
    }

    CellLand landWith(uint ground, ref const CubeClimate climate, Mat4!float frame, Vec3!float cube) const {
        Point!float point = cubePoint(frame, cube);
        return landOver(ground, climate, cube, point, surfaces[ground].distanceTo(point));
    }

    CellLand landOver(uint ground, ref const CubeClimate climate, Vec3!float cube, Point!float point, float altitude) const {
        if (params.isFootedAt(ground)) {
            FootSpot spot = spotIn(params.feet[ground].slice(), point, params.ground(ground).surface);
            return landAround(ground, *spot.climate, spot.cube, altitude);
        } else {
            return landAround(ground, climate, cube, altitude);
        }
    }

    float depthBeside(uint ground, Vec3!uint cell, size_t axis, int step) {
        int moved = cast(int) cell[axis] + step;
        if (moved < 0 || moved >= params.dimension) {
            return landOutside(ground, cell, axis, moved).depth();
        } else {
            Vec3!uint beside = cell;
            beside[axis] = cast(uint) moved;
            const(CellLand)* known = &lands.ptr[cellIndex(params.dimension, beside.x, beside.y, beside.z)];
            if (known.laid == Readiness.ready) {
                return known.depth();
            } else {
                return landWith(ground, params.climate, toNode, centerOf(beside.x, beside.y, beside.z)).depth();
            }
        }
    }

    float riserAt(uint ground, Vec3!uint cell, float depth) {
        float most = 0;
        foreach (axis; 0 .. AXIS_COUNT) {
            foreach (step; BESIDE_STEPS) {
                most = higherOf(most, fabsf(depthBeside(ground, cell, axis, step) - depth));
            }
        }
        return RISER_MARGIN * most;
    }

    void generateTrees(uint ground) {
        ubyte dimension = params.dimension;
        if (!voxels.isUniform() && dimension > LEAST_TREE_DIMENSION && palette.hasTrees()) {
            Climate mean = params.climate.mean();
            Shape shape = palette.shape;
            float density = clamped(shape.baseTreeDensity + mean.wetness / shape.wetnessPerTreeDensity, shape.leastTreeDensity, shape.mostTreeDensity);
            uint interior = dimension - 2;
            uint candidateCount = cast(uint)(cast(float)(interior * interior * interior) * density);
            foreach (_; 0 .. candidateCount) {
                int x = cast(int)(1 + (rng.next() % interior));
                int y = cast(int)(1 + (rng.next() % interior));
                int z = cast(int)(1 + (rng.next() % interior));
                ulong roll = rng.next();
                placeTree(ground, Vec3!int(x, y, z), palette.treeAt(mean.warmth(palette), mean.wetness, mean.relief, roll));
            }
        }
    }

    void generatePlants(uint ground) {
        if (palette.plants.length > 0) {
            Climate mean = params.climate.mean();
            sowPlants(ground, palette.plants.slice().laidBy(mean.warmth(palette), mean.wetness, mean.relief), palette.shape.plantDensity);
        }
    }

    void generateDressedPlants(uint ground) {
        const(GroundDress)* dress = &palette.dresses.ptr[params.ground(ground).dress.value];
        Climate mean = params.meanOver(ground).shaped(palette, params.ground(ground).dress);
        Material plant = dress.plantAt(mean.warmth(palette), mean.wetness, mean.relief);
        if (plant != Material.none) {
            sowPlants(ground, plant, dress.plantDensity);
        }
    }

    void sowPlants(uint ground, Material plant, float density) {
        ubyte dimension = params.dimension;
        if (!voxels.isUniform() && dimension > LEAST_TREE_DIMENSION) {
            uint interior = dimension - 2;
            uint candidateCount = cast(uint)(cast(float)(interior * interior * interior) * density);
            SplitMix plants = SplitMix(chunkSeed(PLANT_SALT));
            foreach (_; 0 .. candidateCount) {
                Vec3!int base = Vec3!int(cast(int)(1 + plants.next() % interior), cast(int)(1 + plants.next() % interior), cast(int)(1 + plants.next() % interior));
                if (voxels.at(cellIndex(dimension, base.x, base.y, base.z)) == Material.none) {
                    Vec3!int up = CELL_STEPS[params.ground(ground).surface.risingNeighbor(params.chunk, params.layout, base)];
                    Material below = voxels.at(cellIndex(dimension, base.x - up.x, base.y - up.y, base.z - up.z));
                    if (voxels.at(cellIndex(dimension, base.x + up.x, base.y + up.y, base.z + up.z)) == Material.none && palette.isGroundForPlant(plant, below)) {
                        voxels.toDense(dimension)[cellIndex(dimension, base.x, base.y, base.z)] = plant;
                    }
                }
            }
        }
    }

    void placeTree(uint ground, Vec3!int base, uint kind) {
        ubyte dimension = params.dimension;
        if (voxels.at(cellIndex(dimension, base.x, base.y, base.z)) == Material.none) {
            int upDirection = params.ground(ground).surface.risingNeighbor(params.chunk, params.layout, base);
            Vec3!int up = CELL_STEPS[upDirection];
            if (voxels.at(cellIndex(dimension, base.x + up.x, base.y + up.y, base.z + up.z)) == Material.none && palette.isGroundFor(kind, voxels.at(cellIndex(dimension, base.x - up.x, base.y - up.y, base.z - up.z)))) {
                Tree species = palette.treeOf(kind);
                ulong roll = rng.next();
                TreeFrame frame = TreeFrame.fromUp(base, upDirection, cast(int)(species.minTrunk + roll % species.trunkChoices), species.form.above, species.reach);
                if (frame.fitsWithin(dimension)) {
                    growTree(frame, species);
                }
            }
        }
    }

    void growTree(TreeFrame frame, ref const Tree species) {
        int reach = frame.reach;
        Material[Part.max + 1] grown = [Part.none: Material.none, Part.wood: species.wood, Part.heart: species.heart, Part.leaves: species.leaves];
        foreach (level; 0 .. frame.top + 1) {
            foreach (i; -reach .. reach + 1) {
                foreach (j; -reach .. reach + 1) {
                    Material material = grown[species.form.shape(frame.trunk, level, i, j)];
                    if (material != Material.none) {
                        setIfEmpty(frame.cell(level, i, j), material);
                    }
                }
            }
        }
    }

    void setIfEmpty(Vec3!int cell, Material material) {
        size_t index = cellIndex(params.dimension, cell.x, cell.y, cell.z);
        if (voxels.at(index) == Material.none) {
            voxels.toDense(params.dimension)[index] = material;
        }
    }
}

bool isRiserBand(ref const Palette palette, float depth) {
    return depth >= palette.shape.coverDepth && depth < palette.shape.soilDepth;
}

bool isNearSurface(ref const Palette palette, MaybeIndex!ubyte dress, Climate smooth, float altitude) {
    float reach = palette.shape.groundRoughness;
    return !(palette.shapedBy(dress, smooth.relief + reach, smooth.strata) < altitude) && palette.shapedBy(dress, smooth.relief - reach, smooth.strata) - altitude < palette.shape.soilDepth;
}

Material terrainMaterial(ref const Palette palette, ref const Ground ground, ref const CellLand land, float riser) {
    float depth = land.depth();
    if (isHollowAt(ground.crust, land.climate, land.altitude)) {
        return Material.none;
    } else if (depth >= 0.0f) {
        return palette.groundAt(depth, riser, land.altitude, land.climate, land.shift);
    } else {
        return palette.openAt(land.altitude, land.climate);
    }
}

Material dressedMaterial(ref const Palette palette, ref const Ground ground, ref const CellLand land, float depth, float riser) {
    const(GroundDress)* dress = &palette.dresses.ptr[ground.dress.value];
    if (isHollowAt(ground.crust, land.climate, land.altitude)) {
        return Material.none;
    } else if (depth >= 0.0f) {
        return palette.dressedAt(*dress, depth, riser, land.altitude, land.climate, land.shift);
    } else {
        return dressedOpenAt(*dress, land.altitude);
    }
}

struct TreeFrame {
    Vec3!int base;
    Vec3!int up;
    size_t across;
    size_t along;
    int trunk;
    int top;
    int reach;

    static TreeFrame fromUp(Vec3!int base, int upDirection, int trunk, int above, int reach) {
        size_t axis = upDirection / 2;
        return TreeFrame(base, CELL_STEPS[upDirection], (axis + 1) % 3, (axis + 2) % 3, trunk, trunk + above, reach);
    }

    Vec3!int cell(int level, int i, int j) const {
        Vec3!int result = Vec3!int(base.x + up.x * level, base.y + up.y * level, base.z + up.z * level);
        result[across] += i;
        result[along] += j;
        return result;
    }

    bool fitsWithin(ubyte dimension) const {
        return isInside(dimension, cell(0, -reach, -reach)) && isInside(dimension, cell(top, reach, reach));
    }
}
