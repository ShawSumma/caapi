module common.worldgen.generation;

import core.stdc.math : acosh, asinhf, atanf, cosf, coshf, fabsf, sinh, sinhf, tanf;
import core.stdc.string : memcpy;
import base.array : Array;
import base.flags : Readiness;
import base.maybe : Maybe;
import base.murmur : murmurHash3;
import base.numbers : RADIANS_PER_DEGREE, clamped, higherOf, lowerOf;
import base.splitmix : SplitMix;
import base.vector3 : Vec3;
import common.graph : Graph, MOST_PARENTS, NodeId, ParentList;
import common.neighbors : isInside;
import common.node : ChunkLayout, Materials, Occupancy, Voxels, cellIndex;
import common.view : GraphView;
import common.worldgen.building : Building;
import common.worldgen.climate : Climate, CubeClimate, NodeClimate, dressedAt,dressedOpenAt, groundAt, openAt, underAt, uniformRock;
import common.worldgen.grown : Grown, MOST_GROWN_STROKES, grownNear;
import common.worldgen.horospheres : Fill, FlatLines, Ground, Grounds, MOST_FLAT_LINES, MOST_GROUNDS, MeasuredLine, bottomAt, crustAt, edgeOf, ensureGrounds, ensureHorospheresAt, flatLinesNear, isHollowAt, undersideUnder;
import common.worldgen.lineage : Lineage, inherited;
import common.worldgen.palette : GroundDress, Shape, highestBy, lowestBy, Tree, hasTrees, isGroundFor, isGroundForPlant, laidBy, oreFor, palette, treeAt, treeOf;
import common.worldgen.plane : Plane, PlaneMeasure, chunkPoint, cubePoint;
import common.worldgen.shell : SHELL_SALT, WorldShell;
import common.worldgen.store : Standing;
import common.worldgen.strokes : Stroke, StrokeForm, StrokeLayer, layerOf;
import common.worldgen.structure : calmAt, edgeCells, edgeLength, firstSideAmong, pathBetween, ringFaces;
import geometry.cube : CELL_STEPS;
import geometry.honeycomb : CUBE_GRID_RADIUS, CUBE_RADIUS, Corner, FACE_COUNT, Face, cubeCenter, cubeToNode, mirror;
import geometry.lorentz : Mat4, Motion, Point, Vec4;
import plugins.api.api : Choices, Material, Part;

enum Cladding : ubyte {
    climate,
    dress,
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
enum uint BASE_GROUND = 0;
enum ulong VEIN_SALT = 0x5EA1_0E5D_7A11_C0DE;
enum ulong PLANT_SALT = 0x91A7_5EED;
enum float UNKNOWN_SHARE = -1;
enum uint STROKE_BLOCK = 3;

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

    static Worldgen makeDefault() {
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

    const(char)[] structureName() const return {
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
            const(char)[] name = view.worldgen.structureName();
            Maybe!Plane reference;
            if (view.worldgen.groundTiltRadians() != 0) {
                reference = Maybe!Plane.of(Plane.ofFace(firstSideAmong(ringFaces(Face.first))));
            }
            return NodeState(Plane.ofFace(Face.first), reference, NodeClimate.init, Lineage.ofRoot(murmurHash3(cast(const(ubyte)[]) name).first));
        } else {
            NodeClimate[MOST_PARENTS] climates;
            Lineage[MOST_PARENTS] lineages;
            foreach (index, link; parents.links[0 .. parents.count]) {
                NodeState parent = view.ensureState(link.slot);
                climates[index] = parent.climate;
                lineages[index] = parent.lineage;
            }
            NodeState first = view.ensureState(parents.links[0].slot);
            Face side = parents.links[0].side;
            Plane surface = first.surface.reflectAcross(side).snappedToFaces();
            Maybe!Plane reference;
            if (first.reference.exists) {
                reference = Maybe!Plane.of(first.reference.value.reflectAcross(side).snappedToFaces());
            }
            ulong spice = view.idAt(slot).spice();
            return NodeState(surface, reference, NodeClimate.fromParents(climates[0 .. parents.count], spice), inherited(lineages[0 .. parents.count], spice));
        }
    }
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
    Standing standing;

    bool isKnown() const {
        return standing != Standing.unknown;
    }
}

enum MaterialPass : ubyte {
    deferring,
    resolving,
}

struct ChunkParams {
    const(Building)* building;
    const(Stroke)[] strokes;
    ulong nodeSpice;
    Grounds grounds;
    FlatLines flats;
    CubeClimate climate;
    Maybe!Plane reference;
    float slopeTangent;
    float slopeSecant;
    ChunkLayout layout;
    Corner chunk;
    Standing standing;
    MaterialPass materials;
    Grown grown;
    const(WorldShell)* shell;
    Motion!double toAnchor;

    bool hasStructure() const {
        return standing == Standing.inside;
    }

    static ChunkParams make(ref GraphView view, uint slot, Corner chunk) {
        ChunkStructure structure = view.ensureChunkStructure(slot);
        assert(structure.isKnown);
        return made(view, slot, chunk, structure);
    }

    static ChunkParams made(ref GraphView view, uint slot, Corner chunk, ChunkStructure structure) {
        NodeState state = view.ensureState(slot);
        FlatLines flats = flatLinesNear(view.horospheres, view.ensureHorospheresAt(slot), cubeCenter(chunk), view.edgeOf());
        CubeClimate climate = CubeClimate.ensureAround(view, slot, chunk);
        if (flats.count > 0) {
            climate = climate.reachingFlat();
        }
        Grounds grounds = view.ensureGrounds(slot);
        ChunkParams params = ChunkParams(
            structure.building,
            strokesNear(strokesIn(structure.building), chunk),
            view.idAt(slot).spice(),
            grounds,
            flats,
            climate,
            state.reference,
            tanf(view.worldgen.groundTiltRadians()),
            1.0f / cosf(view.worldgen.groundTiltRadians()),
            view.layout,
            chunk,
            structure.standing,
            MaterialPass.deferring,
            grownNear(view, slot, chunk, grounds, climate),
        );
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

    Climate lowestOver(uint index) const {
        float relief = lowestBy(ground(index).dress, climate.lowest.relief, climate.lowest.strata, climate.highest.strata);
        if (flats.count > 0) {
            relief = lowerOf(relief, 0.0f);
        }
        return climate.lowest.withRelief(relief);
    }

    Climate highestOver(uint index) const {
        float relief = highestBy(ground(index).dress, climate.highest.relief, climate.lowest.strata, climate.highest.strata);
        if (flats.count > 0) {
            relief = higherOf(relief, 0.0f);
        }
        return climate.highest.withRelief(relief);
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

    bool isClearOf(uint index) const {
        return ground(index).fill == Fill.none || groundRange(index).low > terrainCeiling(index) || isBelowCrust(index);
    }

    bool isFullOf(uint index) const {
        float highest = groundRange(index).high;
        final switch (ground(index).fill) {
            case Fill.none:
                return false;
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

    bool isProvenClear() const {
        return !hasStructure && strokes.length == 0 && grown.count == 0 && shell is null && isClearOfAll();
    }

    bool isProvenBelowTerrain(uint index, float highest) const {
        return lowestOver(index).relief > highest;
    }

    Occupancy predictOccupancy() const {
        Occupancy predicted = Occupancy.unknown;
        if (!hasStructure && strokes.length == 0 && grown.count == 0 && shell is null) {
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
        return uniformRock(lowestOver(index).relief - altitudes.high, highestOver(index).relief - altitudes.low, lowestOver(index), highestOver(index));
    }

    GeneratedVoxels generateVoxels(Yield yield = Yield.init) const {
        TerrainGenerator generator = TerrainGenerator(Voxels.filled(Material.none), this, SplitMix(nodeSpice ^ chunk), yield);
        foreach (index; 0 .. grounds.count) {
            final switch (ground(index).fill) {
                case Fill.none:
                    break;
                case Fill.flat:
                    generator.generateFlat(index);
                    generator.generateVeins();
                    break;
                case Fill.terrain:
                    generator.generateTerrain(index);
                    generator.generateVeins();
                    if (!ground(index).dress.exists) {
                        generator.generateTrees(index);
                        generator.generatePlants(index);
                    } else {
                        generator.generateDressedPlants(index);
                    }
                    break;
            }
        }
        generator.generateShell();
        generator.generateGrown();
        generator.generateStrokes(StrokeLayer.underStructure);
        generator.generateStructure();
        generator.generateStrokes(StrokeLayer.overStructure);
        generator.voxels.compress(dimension);
        generator.shares.release();
        return GeneratedVoxels(generator.voxels, generator.materials);
    }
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

struct TerrainGenerator {
    Voxels voxels;
    ChunkParams params;
    SplitMix rng;
    Yield yield;
    Materials materials;
    Readiness cells;
    Mat4!float toNode;
    PlaneMeasure[MOST_GROUNDS] surfaces;
    MeasuredLine[MOST_FLAT_LINES] flats;
    Array!float shares;
    float[ubyte.max] centers;

    void prepareCells() {
        if (cells == Readiness.pending) {
            toNode = params.chunk.cubeToNode;
            foreach (index; 0 .. params.grounds.count) {
                surfaces[index] = params.ground(index).surface.measure();
            }
            foreach (index; 0 .. params.flats.count) {
                flats[index] = MeasuredLine.of(params.flats.lines[index]);
            }
            if (params.flats.count > 0) {
                shares.resize(cast(size_t) params.dimension * params.dimension * params.dimension);
                shares.slice()[] = UNKNOWN_SHARE;
            }
            foreach (cell; 0 .. params.dimension) {
                centers[cell] = params.layout.cellCenterAlong(cell);
            }
            cells = Readiness.ready;
        }
    }

    float reliefShareAt(Vec3!uint cell) {
        if (params.flats.count == 0) {
            return 1;
        } else {
            size_t index = cellIndex(params.dimension, cell.x, cell.y, cell.z);
            if (shares.ptr[index] == UNKNOWN_SHARE) {
                Point!float point = cubePoint(toNode, centerOf(cell.x, cell.y, cell.z));
                float relief = params.climate.at(centerOf(cell.x, cell.y, cell.z)).relief;
                float share = 1;
                foreach (line, ref measured; flats[0 .. params.flats.count]) {
                    share = lowerOf(share, params.flats.footprints[line].shareAt(measured.offsetFor(params.flats.footprints[line].blend, point), relief));
                }
                shares.ptr[index] = share;
            }
            return shares.ptr[index];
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
        if (altitudes.low <= params.terrainCeiling(ground) && !params.isBelowCrust(ground)) {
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
        double sinhClear = sinh(higherOf(params.highestOver(ground).relief, params.seaLevelOf(ground)) + CLEAR_MARGIN);
        foreach (x; 0 .. dimension) {
            foreach (y; 0 .. dimension) {
                foreach (z; 0 .. dimension) {
                    size_t index = cellIndex(dimension, x, y, z);
                    if (voxels.at(index) == Material.none) {
                        Point!float point = cubePoint(toNode, centerOf(x, y, z));
                        if (!(surfaces[ground].sinhDistanceTo(point) > sinhClear)) {
                            float altitude = surfaces[ground].distanceTo(point);
                            if (rivals == 0 || isNearest(ground, altitude, point)) {
                                static if (cladding == Cladding.climate) {
                                    generateTerrainVoxel(ground, Vec3!uint(x, y, z), altitude, index);
                                } else {
                                    generateDressedVoxel(ground, Vec3!uint(x, y, z), altitude, index);
                                }
                            }
                        }
                    }
                }
            }
            yield.now();
        }
    }

    void generateVeins() {
        if (materials != Materials.deferred && !voxels.isFilledWith(Material.none)) {
            SplitMix veins = SplitMix(params.nodeSpice ^ (cast(ulong) params.chunk << CHUNK_ROLL_SHIFT) ^ VEIN_SALT);
            int radius = palette.shape.veinRadius;
            if (veins.roll() < palette.shape.veinOdds) {
                ubyte dimension = params.dimension;
                Vec3!int center = Vec3!int(cast(int)(veins.next() % dimension), cast(int)(veins.next() % dimension), cast(int)(veins.next() % dimension));
                Material rock = voxels.at(cellIndex(dimension, center.x, center.y, center.z));
                Material ore = oreFor(rock);
                if (ore != Material.none) {
                    foreach (x; higherOf(center.x - radius, 0) .. lowerOf(center.x + radius + 1, cast(int) dimension)) {
                        foreach (y; higherOf(center.y - radius, 0) .. lowerOf(center.y + radius + 1, cast(int) dimension)) {
                            foreach (z; higherOf(center.z - radius, 0) .. lowerOf(center.z + radius + 1, cast(int) dimension)) {
                                size_t index = cellIndex(dimension, x, y, z);
                                int dx = x - center.x;
                                int dy = y - center.y;
                                int dz = z - center.z;
                                if (dx * dx + dy * dy + dz * dz <= radius * radius && voxels.at(index) == rock && SplitMix(params.nodeSpice ^ VEIN_SALT ^ (cast(ulong) params.chunk << CHUNK_ROLL_SHIFT) ^ index).roll() < palette.shape.veinFill) {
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
                        double roll = SplitMix(params.nodeSpice ^ SHELL_SALT ^ (cast(ulong) params.chunk << CHUNK_ROLL_SHIFT) ^ index).roll();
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

    void generateFlat(uint ground) {
        ubyte dimension = params.dimension;
        ValueRange range = params.groundRange(ground);
        Maybe!Material rock = uniformRock(-range.high, -range.low, params.climate.lowest, params.climate.highest);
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
                            setIfEmpty(Vec3!int(x, y, z), underAt(-level, here));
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
        Array!Stroke near;
        Vec4!float center = cubeCenter(params.chunk).v;
        foreach (stroke; params.strokes) {
            if (layerOf(stroke.form) == layer && stroke.isWithin(center, CUBE_RADIUS)) {
                near.append(stroke);
            }
        }
        if (near.length > 0) {
            ubyte dimension = params.dimension;
            prepareCells();
            ChunkLayout layout = ChunkLayout.make(dimension);
            Array!Stroke local;
            for (uint bx = 0; bx < dimension; bx += STROKE_BLOCK) {
                for (uint by = 0; by < dimension; by += STROKE_BLOCK) {
                    for (uint bz = 0; bz < dimension; bz += STROKE_BLOCK) {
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
                                        Vec4!float point = cubePoint(toNode, centerOf(x, y, z)).v;
                                        size_t index = cellIndex(dimension, x, y, z);
                                        Material existing = voxels.at(index);
                                        Material material = existing;
                                        float roll = cellRoll(index);
                                        foreach (ref stroke; local.slice()) {
                                            if ((stroke.form != StrokeForm.leafy || material == Material.none) && stroke.holds(point, roll)) {
                                                material = stroke.material;
                                            }
                                        }
                                        if (material != existing) {
                                            voxels.toDense(dimension)[index] = material;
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

    void generateGrown() {
        Stroke[MOST_GROWN_STROKES] near = void;
        uint count = 0;
        Vec4!float center = cubeCenter(params.chunk).v;
        foreach (ref stroke; params.grown.slice()) {
            if (stroke.isWithin(center, CUBE_RADIUS)) {
                near[count] = stroke;
                count += 1;
            }
        }
        if (count > 0 && materials != Materials.deferred) {
            ubyte dimension = params.dimension;
            prepareCells();
            foreach (x; 0 .. dimension) {
                foreach (y; 0 .. dimension) {
                    foreach (z; 0 .. dimension) {
                        size_t index = cellIndex(dimension, x, y, z);
                        if (voxels.at(index) == Material.none) {
                            Material material = grownAt(near[0 .. count], cubePoint(toNode, centerOf(x, y, z)).v, cellRoll(index));
                            if (material != Material.none) {
                                voxels.toDense(dimension)[index] = material;
                            }
                        }
                    }
                }
                yield.now();
            }
        }
    }

    float cellRoll(size_t index) const {
        return SplitMix(params.nodeSpice ^ (cast(ulong) params.chunk << CHUNK_ROLL_SHIFT) ^ index).roll();
    }

    Climate climateOfCell(Vec3!uint cell) {
        return params.climate.at(centerOf(cell.x, cell.y, cell.z)).flattened(reliefShareAt(cell));
    }

    Climate climateOver(uint ground, Vec3!uint cell) {
        return params.climate.at(centerOf(cell.x, cell.y, cell.z)).shaped(params.ground(ground).dress).flattened(reliefShareAt(cell));
    }

    float depthAt(uint ground, Vec3!uint cell) {
        return climateOver(ground, cell).relief - surfaces[ground].distanceTo(cubePoint(toNode, centerOf(cell.x, cell.y, cell.z)));
    }

    float riserAt(uint ground, Vec3!uint cell, float depth) {
        float most = 0;
        foreach (axis; 0 .. 3) {
            Vec3!uint beside = cell;
            if (cell[axis] + 1 < params.dimension) {
                beside[axis] += 1;
            } else {
                beside[axis] -= 1;
            }
            most = higherOf(most, fabsf(depthAt(ground, beside) - depth));
        }
        return RISER_MARGIN * most;
    }

    float riserIfNeeded(uint ground, Vec3!uint cell, Climate here, float altitude) {
        float depth = here.relief - altitude;
        if (isRiserBand(depth)) {
            return riserAt(ground, cell, depth);
        } else {
            return 0;
        }
    }

    void generateTerrainVoxel(uint ground, Vec3!uint cell, float altitude, size_t index) {
        Climate here = climateOfCell(cell);
        Material material = terrainMaterial(params.ground(ground), here, altitude, riserIfNeeded(ground, cell, here, altitude));
        if (material != Material.none) {
            voxels.toDense(params.dimension)[index] = material;
        }
    }

    void generateDressedVoxel(uint ground, Vec3!uint cell, float altitude, size_t index) {
        Climate here = climateOver(ground, cell);
        Material material = dressedMaterial(params.ground(ground), here, altitude, riserIfNeeded(ground, cell, here, altitude));
        if (material != Material.none) {
            voxels.toDense(params.dimension)[index] = material;
        }
    }

    void generateTrees(uint ground) {
        ubyte dimension = params.dimension;
        if (!voxels.isUniform() && dimension > LEAST_TREE_DIMENSION && hasTrees()) {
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
                placeTree(ground, Vec3!int(x, y, z), treeAt(mean.warmth(), mean.wetness, mean.relief, roll));
            }
        }
    }

    void generatePlants(uint ground) {
        if (palette.plants.length > 0) {
            Climate mean = params.climate.mean();
            sowPlants(ground, palette.plants.slice().laidBy(mean.warmth(), mean.wetness, mean.relief), palette.shape.plantDensity);
        }
    }

    void generateDressedPlants(uint ground) {
        const(GroundDress)* dress = &palette.dresses.ptr[params.ground(ground).dress.value];
        Climate mean = params.climate.mean().shaped(params.ground(ground).dress);
        Material plant = dress.plantAt(mean.warmth(), mean.wetness, mean.relief);
        if (plant != Material.none) {
            sowPlants(ground, plant, dress.plantDensity);
        }
    }

    void sowPlants(uint ground, Material plant, float density) {
        ubyte dimension = params.dimension;
        if (!voxels.isUniform() && dimension > LEAST_TREE_DIMENSION) {
            uint interior = dimension - 2;
            uint candidateCount = cast(uint)(cast(float)(interior * interior * interior) * density);
            SplitMix plants = SplitMix(params.nodeSpice ^ (cast(ulong) params.chunk << CHUNK_ROLL_SHIFT) ^ PLANT_SALT);
            prepareCells();
            foreach (_; 0 .. candidateCount) {
                Vec3!int base = Vec3!int(cast(int)(1 + plants.next() % interior), cast(int)(1 + plants.next() % interior), cast(int)(1 + plants.next() % interior));
                if (voxels.at(cellIndex(dimension, base.x, base.y, base.z)) == Material.none && reliefShareAt(Vec3!uint(base.x, base.y, base.z)) > 0) {
                    Vec3!int up = CELL_STEPS[params.ground(ground).surface.risingNeighbor(params.chunk, params.layout, base)];
                    Material below = voxels.at(cellIndex(dimension, base.x - up.x, base.y - up.y, base.z - up.z));
                    if (voxels.at(cellIndex(dimension, base.x + up.x, base.y + up.y, base.z + up.z)) == Material.none && isGroundForPlant(plant, below)) {
                        voxels.toDense(dimension)[cellIndex(dimension, base.x, base.y, base.z)] = plant;
                    }
                }
            }
        }
    }

    void placeTree(uint ground, Vec3!int base, uint kind) {
        ubyte dimension = params.dimension;
        prepareCells();
        if (voxels.at(cellIndex(dimension, base.x, base.y, base.z)) == Material.none && reliefShareAt(Vec3!uint(base.x, base.y, base.z)) > 0) {
            int upDirection = params.ground(ground).surface.risingNeighbor(params.chunk, params.layout, base);
            Vec3!int up = CELL_STEPS[upDirection];
            if (voxels.at(cellIndex(dimension, base.x + up.x, base.y + up.y, base.z + up.z)) == Material.none && isGroundFor(kind, voxels.at(cellIndex(dimension, base.x - up.x, base.y - up.y, base.z - up.z)))) {
                Tree species = treeOf(kind);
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

bool isRiserBand(float depth) {
    return depth >= palette.shape.coverDepth && depth < palette.shape.soilDepth;
}

Material terrainMaterial(ref const Ground ground, Climate here, float altitude, float riser) {
    float depth = here.relief - altitude;
    if (isHollowAt(ground.crust, here, altitude)) {
        return Material.none;
    } else if (depth >= 0.0f) {
        return groundAt(depth, riser, here);
    } else {
        return openAt(altitude, here);
    }
}

Material dressedMaterial(ref const Ground ground, Climate here, float altitude, float riser) {
    const(GroundDress)* dress = &palette.dresses.ptr[ground.dress.value];
    float depth = here.relief - altitude;
    if (isHollowAt(ground.crust, here, altitude)) {
        return Material.none;
    } else if (depth >= 0.0f) {
        return dressedAt(*dress, depth, riser, here);
    } else {
        return dressedOpenAt(*dress, altitude);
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
