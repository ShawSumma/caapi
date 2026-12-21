module client.graphics.shaderchecks;

import client.detail : DETAIL_CORNERS, DETAIL_HEIGHT_MOST, DETAIL_WORDS, SNORM_NARROW_MOST, SNORM_WIDE_MOST;
import client.farlands : MOST_LAND_PLANES;
import client.graphics.core : SCENE_SAMPLES;
import client.graphics.frustum : FRUSTUM_PLANE_COUNT;
import client.graphics.uniforms : CELL_FACES, LENS_CELLS, MAP_VECTORS, VECTOR_FLOATS;
import common.color : COLOR_CHANNELS;
import common.material : MOST_CLEAR_MATERIALS, MaterialSet;
import common.worldgen.farmap : LAND_ABSENT;
import common.worldgen.gardens : GARDEN_KINDS, GARDEN_ODDS, GARDEN_SALT, Garden, LEAST_GARDEN_LEVEL, MOST_GARDEN_LEVEL, PYRAMID_SIDE, SPONGE_SIDE, TERRACE_SIDE, isPyramidSolid, isSpongeSolid;
import common.worldgen.shell : AXIS_Y_MIX, AXIS_Z_MIX, FIRST_MIX, HEDGE_CELLS, HEDGE_RISE, LATTICE_BIAS, MAZE_GAP_SALT, MAZE_HALVES, MAZE_SALT, MOST_SHELL_REGIONS, RELIEF_OCTAVES, SALT_MIX, SECOND_MIX, SLOPE_SALT, VALUE_BITS, WARP_COMPONENTS;

enum string FAR_HEADER = import("source/shaders/far.h");
enum string FAR_STAGE = import("source/shaders/far.frag");
enum string LAND_HEADER = import("source/shaders/land.h");
enum string COMMON_HEADER = import("source/shaders/common.h");
enum string DETAIL_HEADER = import("source/shaders/detail.h");
enum string DECLARED = "const ";
enum string ASSIGNED = " = ";
enum double COVER_SLACK = 1e-12;

string valueOf()(string text, string name) {
    string found;
    size_t start = 0;
    while (start < text.length) {
        size_t end = start;
        while (end < text.length && text[end] != '\n') {
            end += 1;
        }
        string line = text[start .. end];
        if (line.length > DECLARED.length && line[0 .. DECLARED.length] == DECLARED) {
            size_t at = DECLARED.length;
            while (at < line.length && line[at] != ' ') {
                at += 1;
            }
            if (at < line.length) {
                string rest = line[at + 1 .. $];
                if (rest.length > name.length + ASSIGNED.length && rest[0 .. name.length] == name && rest[name.length .. name.length + ASSIGNED.length] == ASSIGNED) {
                    found = rest[name.length + ASSIGNED.length .. $ - 1];
                }
            }
        }
        start = end + 1;
    }
    assert(found.length > 0, name);
    return found;
}

uint digitOf()(char digit) {
    if (digit >= '0' && digit <= '9') {
        return digit - '0';
    } else if (digit >= 'A' && digit <= 'F') {
        return digit - 'A' + 10;
    } else {
        assert(digit >= 'a' && digit <= 'f');
        return digit - 'a' + 10;
    }
}

bool isDecimal()(char digit) {
    return digit >= '0' && digit <= '9';
}

double numberOf()(string value) {
    size_t at = 0;
    double sign = 1;
    if (value[0] == '-') {
        sign = -1;
        at = 1;
    }
    double made = 0;
    if (value.length > at + 2 && value[at .. at + 2] == "0x") {
        at += 2;
        while (at < value.length && value[at] != 'u') {
            made = made * 16 + digitOf(value[at]);
            at += 1;
        }
    } else {
        while (at < value.length && isDecimal(value[at])) {
            made = made * 10 + digitOf(value[at]);
            at += 1;
        }
        if (at < value.length && value[at] == '.') {
            at += 1;
            double scale = 1;
            while (at < value.length && isDecimal(value[at])) {
                made = made * 10 + digitOf(value[at]);
                scale *= 10;
                at += 1;
            }
            made /= scale;
        }
    }
    if (at < value.length && value[at] == 'u') {
        at += 1;
    }
    assert(at == value.length, value);
    return sign * made;
}

double shaderConstant()(string text, string name) {
    return numberOf(valueOf(text, name));
}

uint shaderLength()(string text, string name) {
    string opened = name ~ "[";
    size_t at = 0;
    while (at + opened.length < text.length && text[at .. at + opened.length] != opened) {
        at += 1;
    }
    assert(at + opened.length < text.length, name);
    at += opened.length;
    uint made = 0;
    while (isDecimal(text[at])) {
        made = made * 10 + digitOf(text[at]);
        at += 1;
    }
    assert(text[at] == ']', name);
    return made;
}

double coverOf(alias isSolid)(int side) {
    uint covered = 0;
    foreach (x; 0 .. side) {
        foreach (z; 0 .. side) {
            uint solid = 0;
            foreach (y; 0 .. side) {
                if (isSolid(x, y, z)) {
                    solid += 1;
                }
            }
            if (solid > 0) {
                covered += 1;
            }
        }
    }
    return cast(double) covered / (side * side);
}

bool isCover()(double shader, double made) {
    return shader > made - COVER_SLACK && shader < made + COVER_SLACK;
}

static assert(shaderConstant(FAR_HEADER, "WARP_COMPONENTS") == WARP_COMPONENTS);
static assert(shaderConstant(FAR_HEADER, "AXIS_Y_MIX") == AXIS_Y_MIX);
static assert(shaderConstant(FAR_HEADER, "AXIS_Z_MIX") == AXIS_Z_MIX);
static assert(shaderConstant(FAR_HEADER, "SALT_MIX") == SALT_MIX);
static assert(shaderConstant(FAR_HEADER, "LATTICE_BIAS") == LATTICE_BIAS);
static assert(shaderConstant(FAR_HEADER, "FIRST_MIX") == FIRST_MIX);
static assert(shaderConstant(FAR_HEADER, "SECOND_MIX") == SECOND_MIX);
static assert(shaderConstant(FAR_HEADER, "VALUE_BITS") == VALUE_BITS);
static assert(shaderConstant(FAR_HEADER, "SLOPE_SALT") == SLOPE_SALT);
static assert(shaderConstant(FAR_HEADER, "RELIEF_OCTAVES") == RELIEF_OCTAVES);
static assert(shaderConstant(FAR_HEADER, "MAZE_SALT") == MAZE_SALT);
static assert(shaderConstant(FAR_HEADER, "MAZE_GAP_SALT") == MAZE_GAP_SALT);
static assert(shaderConstant(FAR_HEADER, "MAZE_HALVES") == MAZE_HALVES);
static assert(shaderConstant(FAR_HEADER, "GARDEN_SALT") == GARDEN_SALT);
static assert(shaderConstant(FAR_HEADER, "GARDEN_ODDS") == GARDEN_ODDS);
static assert(shaderConstant(FAR_HEADER, "GARDEN_KINDS") == GARDEN_KINDS);
static assert(shaderConstant(FAR_HEADER, "LEAST_GARDEN_LEVEL") == LEAST_GARDEN_LEVEL);
static assert(shaderConstant(FAR_HEADER, "MOST_GARDEN_LEVEL") == MOST_GARDEN_LEVEL);
static assert(shaderConstant(FAR_HEADER, "HEDGE_RISE") == HEDGE_RISE);
static assert(shaderConstant(FAR_HEADER, "HEDGE_CELLS") == HEDGE_CELLS);
static assert(shaderConstant(FAR_HEADER, "GARDEN_TRIANGLE") == Garden.triangle);
static assert(shaderConstant(FAR_HEADER, "GARDEN_TURNED") == Garden.triangleTurned);
static assert(shaderConstant(FAR_HEADER, "GARDEN_FLIPPED") == Garden.triangleFlipped);
static assert(shaderConstant(FAR_HEADER, "GARDEN_BACK") == Garden.triangleBack);
static assert(shaderConstant(FAR_HEADER, "GARDEN_PARITY") == Garden.parity);
static assert(shaderConstant(FAR_HEADER, "GARDEN_SPONGE") == Garden.sponge);
static assert(shaderConstant(FAR_HEADER, "GARDEN_PYRAMID") == Garden.pyramid);
static assert(shaderConstant(FAR_HEADER, "GARDEN_TERRACES") == Garden.terraces);
static assert(shaderConstant(FAR_HEADER, "GARDEN_HTREE") == Garden.htree);
static assert(2 * shaderConstant(FAR_HEADER, "SPONGE_HALF") == SPONGE_SIDE);
static assert(2 * shaderConstant(FAR_HEADER, "PYRAMID_HALF") == PYRAMID_SIDE);
static assert(2 * shaderConstant(FAR_HEADER, "TERRACE_HALF") == TERRACE_SIDE);
static assert(isCover(shaderConstant(FAR_HEADER, "SPONGE_COVER"), coverOf!isSpongeSolid(SPONGE_SIDE)));
static assert(isCover(shaderConstant(FAR_HEADER, "PYRAMID_COVER"), coverOf!isPyramidSolid(PYRAMID_SIDE)));
static assert(shaderConstant(FAR_STAGE, "SCENE_SAMPLE_COUNT") == SCENE_SAMPLES);
static assert(shaderConstant(LAND_HEADER, "LAND_ABSENT") == LAND_ABSENT);
static assert(shaderConstant(LAND_HEADER, "LAND_PLANES") == MOST_LAND_PLANES);
static assert(shaderConstant(COMMON_HEADER, "LENS_CELLS") == LENS_CELLS);
static assert(shaderConstant(COMMON_HEADER, "CELL_FACES") == CELL_FACES);
static assert(shaderConstant(COMMON_HEADER, "MAP_VECTORS") == MAP_VECTORS);
static assert(shaderConstant(COMMON_HEADER, "SET_VECTORS") * VECTOR_FLOATS * uint.sizeof == MaterialSet.sizeof);
static assert(shaderConstant(COMMON_HEADER, "SPECTRUM_BANDS") == COLOR_CHANNELS);
static assert(shaderLength(COMMON_HEADER, "frustum_planes") == FRUSTUM_PLANE_COUNT);
static assert(shaderLength(COMMON_HEADER, "lettered_materials") * VECTOR_FLOATS * uint.sizeof == MaterialSet.sizeof);
static assert(shaderLength(COMMON_HEADER, "hazy_materials") * VECTOR_FLOATS * uint.sizeof == MaterialSet.sizeof);
static assert(shaderLength(COMMON_HEADER, "clear_materials") * VECTOR_FLOATS * uint.sizeof == MaterialSet.sizeof);
static assert(shaderLength(COMMON_HEADER, "far_directions") == MOST_SHELL_REGIONS);
static assert(shaderLength(COMMON_HEADER, "far_colors") == MOST_SHELL_REGIONS);
static assert(shaderLength(COMMON_HEADER, "far_spreads") == MOST_SHELL_REGIONS);
static assert(shaderLength(COMMON_HEADER, "clear_absorptions") == MOST_CLEAR_MATERIALS);
static assert(shaderLength(COMMON_HEADER, "clear_colors") == MOST_CLEAR_MATERIALS);
static assert(shaderLength(COMMON_HEADER, "land_normals") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_bottoms") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_unders") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_maps") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_map_ranges") == MOST_LAND_PLANES);
static assert(shaderConstant(DETAIL_HEADER, "DETAIL_WORDS") == DETAIL_WORDS);
static assert(shaderConstant(DETAIL_HEADER, "DETAIL_CORNERS") == DETAIL_CORNERS);
static assert(shaderConstant(DETAIL_HEADER, "DETAIL_HEIGHT_MOST") == DETAIL_HEIGHT_MOST);
static assert(shaderConstant(DETAIL_HEADER, "SNORM_WIDE_MOST") == SNORM_WIDE_MOST);
static assert(shaderConstant(DETAIL_HEADER, "SNORM_NARROW_MOST") == SNORM_NARROW_MOST);
