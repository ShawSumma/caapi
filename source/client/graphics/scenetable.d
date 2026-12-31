module client.graphics.scenetable;

import core.stdc.math : asinhf, coshf, fabsf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import client.farlands : GROUNDS_BLEND, LandPlane, LandPlanes, airOver, deepAirUnder, litReachOf;
import client.frustum : FRUSTUM_PLANE_COUNT;
import client.graphics.matrices : transformed;
import client.graphics.materialtable : TEXEL_WORDS, Texel;
import client.graphics.uniforms : CUBE_CORNERS, CommonUniforms;
import client.hosting : cellLengthOf;
import client.lenses : PlacedLens;
import client.world : LocalWorld;
import common.color : COLOR_CHANNELS;
import common.graph : Graph;
import common.look : Air;
import common.material : Material, has, materialAt, materialCount;
import common.node : ChunkLayout;
import common.perception : Lens;
import geometry.honeycomb : CUBE_RADIUS, cubeToNode;
import geometry.lorentz : Mat4, Vec4;

enum uint LIT_TEXELS = 4;
enum uint CELL_FACES = 6;
enum uint MAP_VECTORS = (COLOR_CHANNELS * COLOR_CHANNELS + TEXEL_WORDS - 1) / TEXEL_WORDS;
enum uint LENS_HEAD = CELL_FACES + MAP_VECTORS;
enum uint LENS_REVEALS = LENS_HEAD + 1;
enum uint WORD_BITS = uint.sizeof * 8;
enum uint CELL_FACE_CORNERS = 4;
enum float SHARED_CORNER = 1e-4f;
enum float NEIGHBOR_CELLS = 2;

struct SeenLens {
    Vec4!float[CUBE_CORNERS] corners;
    Vec4!float center;
    Material material;
}

struct LitRun {
    uint start;
    uint count;
}

struct SceneTable {
    Array!Texel texels;
    Array!uint litRows;
    Array!SeenLens seen;
    Array!uint elements;
    Array!Material lenses;
    uint litCount;
    uint lensFrom;
    uint lensStride;

    void lay(ref const LocalWorld world, ref const LandPlanes planes, ref CommonUniforms uniforms) {
        texels.clear();
        litRows.clear();
        layGrounds(world, planes);
        layLenses(world, uniforms);
        uniforms.litCount = litCount;
        uniforms.lensFrom = lensFrom;
        uniforms.lensStride = lensStride;
        uniforms.lensCount = cast(uint) seen.length;
    }

    void add(float[TEXEL_WORDS] values) {
        texels.append(*cast(Texel*) &values);
    }

    void layGrounds(ref const LocalWorld world, ref const LandPlanes planes) {
        litCount = 0;
        float reach = litReachOf(world, planes);
        foreach (ref plane; planes.planes.slice()) {
            if (!(planes.distanceTo(plane) > reach)) {
                addGround(world.graph, plane);
            }
        }
    }

    void addGround(ref const Graph graph, ref const LandPlane plane) {
        Air air = airOver(graph, plane.ground);
        Air deep = deepAirUnder(graph, plane.ground);
        if (air.isGlowing() || deep.isGlowing()) {
            float[TEXEL_WORDS] glow = 0;
            float[TEXEL_WORDS] deepGlow = 0;
            float[TEXEL_WORDS] bands = 0;
            if (air.isGlowing()) {
                glow[0 .. 3] = air.glow[];
                bands[0] = air.low;
                bands[1] = air.high;
            }
            if (deep.isGlowing()) {
                deepGlow[0 .. 3] = deep.glow[];
                bands[2] = deep.low;
                bands[3] = deep.high;
            }
            add(plane.normal.as!float().c);
            add(glow);
            add(deepGlow);
            add(bands);
            litCount += 1;
        }
    }

    Vec4!float litNormal(uint ground) const {
        return Vec4!float(*cast(const(float[TEXEL_WORDS])*) &texels.ptr[ground * LIT_TEXELS]);
    }

    LitRun litRunAt(Vec4!float center) {
        LitRun made = LitRun(cast(uint) litRows.length);
        uint closest = 0;
        float nearest = float.infinity;
        foreach (ground; 0 .. litCount) {
            float apart = fabsf(asinhf(litNormal(ground).minkowski(center)));
            if (apart < nearest) {
                nearest = apart;
                closest = ground;
            }
        }
        if (litCount > 0) {
            litRows.append(closest);
        }
        float reach = nearest + GROUNDS_BLEND + 2 * CUBE_RADIUS;
        foreach (ground; 0 .. litCount) {
            if (ground != closest && fabsf(asinhf(litNormal(ground).minkowski(center))) < reach) {
                litRows.append(ground);
            }
        }
        made.count = cast(uint) litRows.length - made.start;
        return made;
    }

    uint layRows() {
        uint from = cast(uint) texels.length;
        foreach (index, ground; litRows.slice()) {
            if (index % TEXEL_WORDS == 0) {
                texels.append(Texel.init);
            }
            texels.ptr[from + index / TEXEL_WORDS][index % TEXEL_WORDS] = ground;
        }
        return from;
    }

    void layLenses(ref const LocalWorld world, ref const CommonUniforms uniforms) {
        uint revealWords = (world.graph.materials().materialCount() + WORD_BITS - 1) / WORD_BITS;
        lensFrom = cast(uint) texels.length;
        lensStride = LENS_REVEALS + (revealWords + TEXEL_WORDS - 1) / TEXEL_WORDS;
        seen.clear();
        elements.clear();
        lenses.clear();
        foreach (placed; world.lenses.placed.slice()) {
            Maybe!SeenLens found = seenLens(world, placed);
            if (found.exists && isInView(found.value, uniforms)) {
                seen.append(found.value);
                noteLens(placed.material);
            }
        }
        joinElements(coshf(NEIGHBOR_CELLS * cast(float) cellLengthOf(world.graph.layout)));
        foreach (uint element; 0 .. cast(uint) seen.length) {
            addElement(world, element);
        }
    }

    void noteLens(Material material) {
        size_t index = 0;
        while (index < lenses.length && lenses.ptr[index] != material) {
            index += 1;
        }
        if (index == lenses.length) {
            lenses.append(material);
        }
    }

    uint rootOf(uint cell) const {
        uint at = cell;
        while (elements.ptr[at] != at) {
            at = elements.ptr[at];
        }
        return at;
    }

    void joinElements(float coshApart) {
        foreach (uint cell; 0 .. cast(uint) seen.length) {
            elements.append(cell);
            foreach (uint other; 0 .. cell) {
                if (isTouching(seen.ptr[cell], seen.ptr[other], coshApart)) {
                    elements.ptr[rootOf(cell)] = rootOf(other);
                }
            }
        }
    }

    void addElement(ref const LocalWorld world, uint element) {
        size_t head = texels.length + LENS_HEAD;
        uint run = 0;
        foreach (uint cell; 0 .. cast(uint) seen.length) {
            if (rootOf(cell) == element) {
                addLens(world, seen.ptr[cell]);
                run += 1;
            }
        }
        if (run > 0) {
            texels.ptr[head][0] = run;
        }
    }

    void addLens(ref const LocalWorld world, ref const SeenLens lens) {
        foreach (axis; 0 .. 3) {
            foreach (side; 0 .. 2) {
                add(facePlane(lens, axis, side).c);
            }
        }
        const(Lens)* cut = &world.graph.loaded.lenses.lenses.ptr[lens.material.id];
        float[TEXEL_WORDS][MAP_VECTORS] map = 0;
        foreach (band; 0 .. COLOR_CHANNELS) {
            foreach (row; 0 .. COLOR_CHANNELS) {
                uint at = band * COLOR_CHANNELS + row;
                map[at / TEXEL_WORDS][at % TEXEL_WORDS] = cut.map.columns[band][row];
            }
        }
        foreach (vector; map) {
            add(vector);
        }
        texels.append(Texel.init);
        size_t from = texels.length;
        texels.resize(from + lensStride - LENS_REVEALS);
        foreach (index; 0 .. world.graph.materials().materialCount()) {
            if (cut.reveals.has(materialAt(index))) {
                size_t word = index / WORD_BITS;
                texels.ptr[from + word / TEXEL_WORDS][word % TEXEL_WORDS] |= 1u << (index % WORD_BITS);
            }
        }
    }

    void release() {
        texels.release();
        litRows.release();
        seen.release();
        elements.release();
        lenses.release();
    }
}

bool isInView(ref const SeenLens lens, ref const CommonUniforms uniforms) {
    size_t plane = 0;
    while (plane < FRUSTUM_PLANE_COUNT && !isWhollyBehind(lens, uniforms, plane)) {
        plane += 1;
    }
    return plane == FRUSTUM_PLANE_COUNT;
}

bool isWhollyBehind(ref const SeenLens lens, ref const CommonUniforms uniforms, size_t plane) {
    size_t corner = 0;
    while (corner < CUBE_CORNERS && uniforms.frustumPlanes[plane].minkowski(transformed(uniforms.cameraInverse, lens.corners[corner])) < 0) {
        corner += 1;
    }
    return corner == CUBE_CORNERS;
}

Maybe!SeenLens seenLens(ref const LocalWorld world, PlacedLens placed) {
    MaybeIndex!uint slot = world.graph.slotOf(placed.chunk.node);
    if (!slot.exists) {
        return Maybe!SeenLens.init;
    } else {
        MaybeIndex!uint index = world.nearby[world.published].indexOf(slot.value);
        if (!index.exists) {
            return Maybe!SeenLens.init;
        } else {
            ChunkLayout layout = world.graph.layout;
            uint dimension = layout.dimension;
            uint[3] cell = [placed.cell % dimension, placed.cell / dimension % dimension, placed.cell / (dimension * dimension)];
            Mat4!float toWorld = world.cachedNodes[index.value].transform.m * cubeToNode(placed.chunk.corner);
            SeenLens made;
            made.material = placed.material;
            foreach (corner; 0 .. CUBE_CORNERS) {
                float[3] grid;
                foreach (axis; 0 .. 3) {
                    grid[axis] = layout.gridToCube(cell[axis] + ((corner >> axis) & 1));
                }
                made.corners[corner] = toWorld * Vec4!float([grid[0], grid[1], grid[2], 1]);
            }
            made.center = toWorld * Vec4!float([layout.cellCenterAlong(cell[0]), layout.cellCenterAlong(cell[1]), layout.cellCenterAlong(cell[2]), 1]);
            return Maybe!SeenLens.of(made);
        }
    }
}

Vec4!float spannedBy(Vec4!float a, Vec4!float b, Vec4!float c) {
    Mat4!float under;
    foreach (axis; 0 .. 4) {
        under.c[axis][1] = a.c[axis];
        under.c[axis][2] = b.c[axis];
        under.c[axis][3] = c.c[axis];
    }
    float[4] made;
    foreach (skipped; 0 .. 4) {
        if (skipped % 2 == 0) {
            made[skipped] = under.minor(skipped);
        } else {
            made[skipped] = -under.minor(skipped);
        }
    }
    return Vec4!float(made);
}

Vec4!float facePlane(ref const SeenLens lens, uint axis, uint side) {
    Vec4!float[4] on;
    uint count = 0;
    foreach (corner; 0 .. CUBE_CORNERS) {
        if (((corner >> axis) & 1) == side) {
            on[count] = lens.corners[corner];
            count += 1;
        }
    }
    Vec4!float plane = spannedBy(on[0], on[1], on[3]);
    if (plane.dot(lens.center) < 0) {
        return -plane;
    } else {
        return plane;
    }
}

bool isSameCorner(Vec4!float a, Vec4!float b) {
    Vec4!float apart = a * (1 / a.c[3]) - b * (1 / b.c[3]);
    return apart.dot(apart) < SHARED_CORNER * SHARED_CORNER;
}

bool isTouching(ref const SeenLens a, ref const SeenLens b, float coshApart) {
    if (a.material != b.material || a.center.toPoint().coshDistance(b.center.toPoint()) > coshApart) {
        return false;
    } else {
        uint met = 0;
        foreach (corner; a.corners) {
            foreach (other; b.corners) {
                if (isSameCorner(corner, other)) {
                    met += 1;
                }
            }
        }
        return met == CELL_FACE_CORNERS;
    }
}
