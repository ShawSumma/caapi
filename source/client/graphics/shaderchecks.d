module client.graphics.shaderchecks;

import base.vector3 : Vec3;
import client.drawing : MarkerLook, OCCLUSION_BITS, OCCLUSION_LEVELS;
import client.farlands : GROUNDS_BLEND, LandUniforms, MOST_LAND_PLANES, MOST_STAR_FRAMES;
import client.frustum : FRUSTUM_PLANE_COUNT;
import client.graphics.core : SCENE_SAMPLES;
import client.graphics.post : GRADE_CONTRAST, VIGNETTE_FROM, VIGNETTE_STRENGTH, VIGNETTE_TO;
import client.graphics.materialtable : Shown, TEXELS_PER_MATERIAL, TEXELS_PER_TINT;
import client.graphics.scenetable : CELL_FACES, LENS_HEAD, LENS_REVEALS, LIT_TEXELS, MAP_VECTORS, WORD_BITS;
import client.graphics.uniforms : CommonUniforms, FarUniforms, VECTOR_FLOATS;
import client.meshing : AXIS_MASK, AXIS_SHIFT, CLOSED_BITS, COARSE_BIT, COORD_BITS, COORD_MASK, CORNERS_PER_FACE, EXPOSED_COLUMNS, GROWN_MASK, GROWN_UNKNOWN, HUE_BITS, HUE_SHIFT, LETTERED_BIT, LETTERS_BLANK, LETTERS_SWAPPED, LETTERS_TURNED_ACROSS, LETTERS_TURNED_DOWN, MATERIAL_BITS, MATERIAL_MASK, MOST_CLOSED, MOST_HUE, Quad, REVERSED_BIT, RISE_BIT, RISE_SHIFT, SIGN_SHIFT, SKY_BITS, SKY_SHIFT, SURFACE_SHIFT, WINDOWS_PER_SIDE, WINDOW_BITS;
import client.texels : SubpixelFit, TEXTURE_SIZE;
import common.color : COLOR_CHANNELS;
import common.detail : DETAIL_CORNERS, DETAIL_HEIGHT_MOST, DETAIL_WORDS, SNORM_NARROW_MOST, SNORM_WIDE_MOST;
import common.finish : DYE_SHIFT;
import common.lightfield : LEVEL_BITS, MOST_LEVEL, OPEN_LEVEL;
import common.material : NOISE_PATTERN_BITS, NOISE_WEIGHT_BITS, NOISE_WEIGHT_STEPS, Pattern;
import common.node : COARSE_SCALE;
import common.settings : CHUNK_DIMENSION;
import common.worldgen.farmap : LAND_ABSENT;
import common.worldgen.gardens : GARDEN_KINDS, GARDEN_ODDS, GARDEN_SALT, Garden, LEAST_GARDEN_LEVEL, MOST_GARDEN_LEVEL, PYRAMID_SIDE, SPONGE_SIDE, TERRACE_SIDE, isPyramidSolid, isSpongeSolid;
import common.worldgen.shell : AXIS_Y_MIX, AXIS_Z_MIX, FIRST_MIX, HEDGE_CELLS, HEDGE_RISE, LATTICE_BIAS, MAZE_GAP_SALT, MAZE_HALVES, MAZE_SALT, MOST_SHELL_REGIONS, RELIEF_OCTAVES, SALT_MIX, SECOND_MIX, SLOPE_SALT, VALUE_BITS, WARP_COMPONENTS;
import geometry.lorentz : MATRIX_FLOATS;

enum string FAR_HEADER = withoutReturns(import("source/shaders/far.h"));
enum string HASH_HEADER = withoutReturns(import("source/shaders/hash.h"));
enum string FAR_STAGE =withoutReturns(import("source/shaders/far.frag"));
enum string LAND_HEADER = withoutReturns(import("source/shaders/land.h"));
enum string AIR_HEADER = withoutReturns(import("source/shaders/air.h"));
enum string COMMON_HEADER = withoutReturns(import("source/shaders/common.h"));
enum string TABLE_HEADER = withoutReturns(import("source/shaders/table.h"));
enum string LENS_HEADER = withoutReturns(import("source/shaders/lens.h"));
enum string DETAIL_HEADER =withoutReturns(import("source/shaders/detail.h"));
enum string FACE_HEADER = withoutReturns(import("source/shaders/face.h"));
enum string MATERIALS_HEADER = withoutReturns(import("source/shaders/materials.h"));
enum string VOXELS_STAGE = withoutReturns(import("source/shaders/voxels.vert"));
enum string VOXELS_PIXELS = withoutReturns(import("source/shaders/voxels.frag"));
enum string MARKER_CORNERS= withoutReturns(import("source/shaders/marker.vert"));
enum string MARKER_PIXELS = withoutReturns(import("source/shaders/marker.frag"));
enum string POST_STAGE = withoutReturns(import("source/shaders/post.frag"));
enum string DECLARED = "const ";
enum string ASSIGNED = " = ";
enum double COVER_SLACK = 1e-12;

string withoutReturns()(string text) {
    string made;
    size_t start = 0;
    foreach (index, letter; text) {
        if (letter == '\r') {
            made ~= text[start .. index];
            start = index + 1;
        }
    }
    return made ~ text[start .. $];
}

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

bool isNamePart()(char letter) {
    return letter == '_' || isDecimal(letter) || (letter >= 'a' && letter <= 'z') || (letter >= 'A' && letter <= 'Z');
}

void skipSpaces()(string value, ref size_t at) {
    while (at < value.length && value[at] == ' ') {
        at += 1;
    }
}

bool isAt()(string value, size_t at, string sign) {
    return at + sign.length <= value.length && value[at .. at + sign.length] == sign;
}

double literalAt()(string value, ref size_t at) {
    double made = 0;
    if (isAt(value, at, "0x")) {
        at += 2;
        while (at < value.length && value[at] != 'u' && isNamePart(value[at])) {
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
    return made;
}

double termAt()(string text, string value, ref size_t at) {
    skipSpaces(value, at);
    double made = 0;
    if (value[at] == '-') {
        at += 1;
        made = -termAt(text, value, at);
    } else if (value[at] == '(') {
        at += 1;
        made = shiftAt(text, value, at);
        assert(value[at] == ')', value);
        at += 1;
    } else if (isDecimal(value[at])) {
        made = literalAt(value, at);
    } else {
        size_t start = at;
        while (at < value.length && isNamePart(value[at])) {
            at += 1;
        }
        made = shaderConstant(text, value[start .. at]);
    }
    skipSpaces(value, at);
    return made;
}

double productAt()(string text, string value, ref size_t at) {
    double made = termAt(text, value, at);
    while (at < value.length && (value[at] == '*' || value[at] == '/')) {
        char sign = value[at];
        at += 1;
        double next = termAt(text, value, at);
        if (sign == '*') {
            made *= next;
        } else {
            made /= next;
        }
    }
    return made;
}

double sumAt()(string text, string value, ref size_t at) {
    double made = productAt(text, value, at);
    while (at < value.length && (value[at] == '+' || value[at] == '-')) {
        char sign = value[at];
        at += 1;
        double next = productAt(text, value, at);
        if (sign == '+') {
            made += next;
        } else {
            made -= next;
        }
    }
    return made;
}

double shiftAt()(string text, string value, ref size_t at) {
    double made = sumAt(text, value, at);
    while (isAt(value, at, "<<")) {
        at += 2;
        double places = sumAt(text, value, at);
        while (places > 0) {
            made *= 2;
            places -= 1;
        }
    }
    return made;
}

double evaluated()(string text, string value) {
    size_t at = 0;
    double made = shiftAt(text, value, at);
    assert(at == value.length, value);
    return made;
}

double shaderConstant()(string text, string name) {
    return evaluated(text, valueOf(text, name));
}

uint shaderLength()(string text, string name) {
    string opened = name ~ "[";
    size_t at = 0;
    while (at + opened.length < text.length && text[at .. at + opened.length] != opened) {
        at += 1;
    }
    assert(at + opened.length < text.length, name);
    at += opened.length;
    size_t end = at;
    while (text[end] != ']') {
        end += 1;
    }
    return cast(uint) evaluated(text, text[at .. end]);
}

struct BlockField {
    string name;
    string scalar;
    size_t offset;
    size_t size;
}

struct ShaderType {
    string name;
    string scalar;
    size_t alignment;
    size_t size;
}

enum size_t VECTOR_BYTES = VECTOR_FLOATS * float.sizeof;

immutable ShaderType[6] SHADER_TYPES = [
    ShaderType("float", "float", float.sizeof, float.sizeof),
    ShaderType("uint", "uint", uint.sizeof, uint.sizeof),
    ShaderType("vec2", "float", 2 * float.sizeof, 2 * float.sizeof),
    ShaderType("vec4", "float", VECTOR_BYTES, VECTOR_BYTES),
    ShaderType("uvec4", "uint", VECTOR_BYTES, VECTOR_BYTES),
    ShaderType("mat4", "float", VECTOR_BYTES, MATRIX_FLOATS * float.sizeof),
];

ShaderType typeNamed()(string name) {
    size_t index = 0;
    while (index < SHADER_TYPES.length && SHADER_TYPES[index].name != name) {
        index += 1;
    }
    assert(index < SHADER_TYPES.length, name);
    return SHADER_TYPES[index];
}

BlockField[] shaderFields()(string text, string opened) {
    size_t at = 0;
    while (!isAt(text, at, opened)) {
        at += 1;
        assert(at < text.length, opened);
    }
    at += opened.length;
    BlockField[] made;
    size_t end = 0;
    while (!isAt(text, at, "\n}")) {
        at += 1;
        skipSpaces(text, at);
        size_t start = at;
        while (isNamePart(text[at])) {
            at += 1;
        }
        ShaderType type = typeNamed(text[start .. at]);
        skipSpaces(text, at);
        start = at;
        while (isNamePart(text[at])) {
            at += 1;
        }
        string name = text[start .. at];
        size_t size = type.size;
        if (text[at] == '[') {
            assert(type.size % VECTOR_BYTES == 0, name);
            start = at + 1;
            while (text[at] != ']') {
                at += 1;
            }
            size *= cast(size_t) evaluated(text, text[start .. at]);
            at += 1;
        }
        assert(text[at] == ';', name);
        at += 1;
        size_t offset = (end + type.alignment - 1) / type.alignment * type.alignment;
        made ~= BlockField(name, type.scalar, offset, size);
        end = offset + size;
    }
    return made;
}

template ScalarOf(T) {
    static if (is(T == Element[length], Element, size_t length)) {
        alias ScalarOf = ScalarOf!Element;
    } else static if (is(T == struct)) {
        alias ScalarOf = ScalarOf!(typeof(T.tupleof[0]));
    } else {
        alias ScalarOf = T;
    }
}

BlockField[] fieldsOf(T)(size_t from) {
    BlockField[] made;
    static foreach (index; 0 .. T.tupleof.length) {{
        alias Held = typeof(T.tupleof[index]);
        enum string name = __traits(identifier, T.tupleof[index]);
        enum size_t offset = T.tupleof[index].offsetof;
        static if (is(Held == FarUniforms) || is(Held == LandUniforms)) {
            made ~= fieldsOf!Held(from + offset);
        } else static if (is(Held == Vec3!float)) {
            made ~= BlockField(name ~ "X", "float", from + offset, float.sizeof);
            made ~= BlockField(name ~ "Y", "float", from + offset + float.sizeof, float.sizeof);
            made ~= BlockField(name ~ "Z", "float", from + offset + 2 * float.sizeof, float.sizeof);
        } else {
            made ~= BlockField(name, ScalarOf!Held.stringof, from + offset, Held.sizeof);
        }
    }}
    return made;
}

string snakeCased()(string name) {
    string made;
    foreach (letter; name) {
        if (letter >= 'A' && letter <= 'Z') {
            made ~= '_';
            made ~= cast(char)(letter - 'A' + 'a');
        } else {
            made ~= letter;
        }
    }
    return made;
}

bool isNamedFor()(string shader, string name) {
    string wanted = snakeCased(name);
    return shader == wanted || (shader.length > wanted.length && shader[$ - wanted.length - 1 .. $] == "_" ~ wanted);
}

bool isLaidAs()(const(BlockField)[] shader, const(BlockField)[] made) {
    foreach (index, field; shader) {
        assert(index < made.length, field.name);
        assert(isNamedFor(field.name, made[index].name), field.name ~ " stands where D has " ~ made[index].name);
        assert(field.scalar == made[index].scalar, field.name ~ " has another type");
        assert(field.offset == made[index].offset, field.name ~ " has another offset");
        assert(field.size == made[index].size, field.name ~ " has another size");
    }
    return shader.length == made.length;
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
static assert(shaderConstant(HASH_HEADER, "AXIS_Y_MIX") == AXIS_Y_MIX);
static assert(shaderConstant(HASH_HEADER, "AXIS_Z_MIX") == AXIS_Z_MIX);
static assert(shaderConstant(HASH_HEADER, "SALT_MIX") == SALT_MIX);
static assert(shaderConstant(HASH_HEADER, "LATTICE_BIAS") == LATTICE_BIAS);
static assert(shaderConstant(HASH_HEADER, "FIRST_MIX") == FIRST_MIX);
static assert(shaderConstant(HASH_HEADER, "SECOND_MIX") == SECOND_MIX);
static assert(shaderConstant(HASH_HEADER, "VALUE_BITS") == VALUE_BITS);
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
static assert(shaderConstant(AIR_HEADER, "LAND_PLANES") == MOST_LAND_PLANES);
static assert(shaderConstant(AIR_HEADER, "GROUNDS_BLEND") == GROUNDS_BLEND);
static assert(shaderConstant(TABLE_HEADER, "LIT_TEXELS") == LIT_TEXELS);
static assert(shaderConstant(TABLE_HEADER, "LENS_HEAD") == LENS_HEAD);
static assert(shaderConstant(TABLE_HEADER, "LENS_REVEALS") == LENS_REVEALS);
static assert(shaderConstant(LENS_HEADER, "WORD_BITS") == WORD_BITS);
static assert(shaderConstant(COMMON_HEADER, "STAR_FRAMES") == MOST_STAR_FRAMES);
static assert(shaderLength(COMMON_HEADER, "land_airs") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_vapors") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_reaches") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_bands") == MOST_LAND_PLANES);
static assert(shaderConstant(TABLE_HEADER, "CELL_FACES") == CELL_FACES);
static assert(shaderConstant(TABLE_HEADER, "MAP_VECTORS") == MAP_VECTORS);
static assert(shaderConstant(MATERIALS_HEADER, "TEXELS_PER_MATERIAL") == TEXELS_PER_MATERIAL);
static assert(shaderConstant(MATERIALS_HEADER, "TEXELS_PER_TINT") == TEXELS_PER_TINT);
static assert(shaderConstant(MATERIALS_HEADER, "SHOWN_GLOWING") == Shown.glowing);
static assert(shaderConstant(MATERIALS_HEADER, "SHOWN_FRAMED") == Shown.framed);
static assert(shaderConstant(MATERIALS_HEADER, "SHOWN_HAZY") == Shown.hazy);
static assert(shaderConstant(MATERIALS_HEADER, "SHOWN_CLEAR") == Shown.clear);
static assert(shaderConstant(MATERIALS_HEADER, "SHOWN_FACETED") == Shown.faceted);
static assert(shaderConstant(MATERIALS_HEADER, "SHOWN_UNSEEN") == Shown.unseen);
static assert(shaderConstant(MATERIALS_HEADER, "SHOWN_LENS_ONLY") == Shown.lensOnly);
static assert(shaderConstant(COMMON_HEADER, "SPECTRUM_BANDS") == COLOR_CHANNELS);
static assert(shaderLength(COMMON_HEADER, "frustum_planes") == FRUSTUM_PLANE_COUNT);
static assert(shaderLength(COMMON_HEADER, "far_directions") == MOST_SHELL_REGIONS);
static assert(shaderLength(COMMON_HEADER, "far_colors") == MOST_SHELL_REGIONS);
static assert(shaderLength(COMMON_HEADER, "far_spreads") == MOST_SHELL_REGIONS);
static assert(shaderLength(COMMON_HEADER, "land_normals") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_bottoms") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_unders") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_maps") == MOST_LAND_PLANES);
static assert(shaderLength(COMMON_HEADER, "land_map_ranges") == MOST_LAND_PLANES);
static assert(isLaidAs(shaderFields(COMMON_HEADER, "uniform Common {"), fieldsOf!CommonUniforms(0)));
static assert(isLaidAs(shaderFields(FACE_HEADER, "struct Face {"), fieldsOf!Quad(0)));
static assert(shaderConstant(FACE_HEADER, "COORD_BITS") == COORD_BITS);
static assert(shaderConstant(FACE_HEADER, "COORD_MASK") == COORD_MASK);
static assert(shaderConstant(FACE_HEADER, "AXIS_SHIFT") == AXIS_SHIFT);
static assert(shaderConstant(FACE_HEADER, "AXIS_MASK") == AXIS_MASK);
static assert(shaderConstant(FACE_HEADER, "REVERSED_BIT") == REVERSED_BIT);
static assert(shaderConstant(FACE_HEADER, "MATERIAL_BITS") == MATERIAL_BITS);
static assert(shaderConstant(FACE_HEADER, "MATERIAL_MASK") == MATERIAL_MASK);
static assert(shaderConstant(FACE_HEADER, "SIGN_SHIFT") == SIGN_SHIFT);
static assert(shaderConstant(VOXELS_PIXELS, "EXPOSED_BITS") == MATERIAL_BITS);
static assert(shaderConstant(VOXELS_PIXELS, "EXPOSED_MASK") == MATERIAL_MASK);
static assert(shaderConstant(VOXELS_PIXELS, "EXPOSED_COLUMNS") == EXPOSED_COLUMNS);
static assert(shaderConstant(VOXELS_PIXELS, "DYE_SHIFT") == DYE_SHIFT);
static assert(shaderConstant(FACE_HEADER, "WINDOW_MASK") == (1 << WINDOW_BITS) - 1);
static assert(shaderConstant(FACE_HEADER, "COARSE_BIT") == COARSE_BIT);
static assert(shaderConstant(FACE_HEADER, "COARSE_SIZE") == COARSE_SCALE);
static assert(shaderConstant(FACE_HEADER, "SURFACE_SHIFT") == SURFACE_SHIFT);
static assert(shaderConstant(FACE_HEADER, "RISE_SHIFT") == RISE_SHIFT);
static assert(shaderConstant(FACE_HEADER, "RISE_BIT") == RISE_BIT);
static assert(shaderConstant(FACE_HEADER, "LETTERED_BIT") == LETTERED_BIT);
static assert(shaderConstant(FACE_HEADER, "LETTERS_SWAPPED") == LETTERS_SWAPPED);
static assert(shaderConstant(FACE_HEADER, "LETTERS_TURNED_ACROSS") == LETTERS_TURNED_ACROSS);
static assert(shaderConstant(FACE_HEADER, "LETTERS_TURNED_DOWN") == LETTERS_TURNED_DOWN);
static assert(shaderConstant(FACE_HEADER, "LETTERS_BLANK") == LETTERS_BLANK);
static assert(shaderConstant(FACE_HEADER, "CORNER_BITS") == CLOSED_BITS);
static assert(shaderConstant(FACE_HEADER, "CORNER_MASK") == MOST_CLOSED);
static assert(shaderConstant(FACE_HEADER, "SKY_SHIFT") == SKY_SHIFT);
static assert(shaderConstant(FACE_HEADER, "SKY_BITS") == SKY_BITS);
static assert(shaderConstant(FACE_HEADER, "SKY_MASK") == (1 << SKY_BITS) - 1);
static assert(shaderConstant(FACE_HEADER, "GLOW_BITS") == LEVEL_BITS);
static assert(shaderConstant(FACE_HEADER, "GLOW_MASK") == (1 << LEVEL_BITS) - 1);
static assert(shaderConstant(FACE_HEADER, "HUE_SHIFT") == HUE_SHIFT);
static assert(shaderConstant(FACE_HEADER, "HUE_BITS") == HUE_BITS);
static assert(shaderConstant(FACE_HEADER, "HUE_MASK") == MOST_HUE);
static assert(shaderConstant(FACE_HEADER, "MOST_LEVEL") == MOST_LEVEL);
static assert(shaderConstant(FACE_HEADER, "OPEN_LEVEL") == OPEN_LEVEL);
static assert(shaderConstant(VOXELS_STAGE, "FIT_SQUARE") == SubpixelFit.square);
static assert(shaderConstant(VOXELS_STAGE, "TURNED_GLOW") == shaderConstant(VOXELS_PIXELS, "TURNED_GLOW"));
static assert(shaderConstant(VOXELS_STAGE, "LEVEL_GLOW") == shaderConstant(VOXELS_PIXELS, "LEVEL_GLOW"));
static assert(shaderConstant(VOXELS_PIXELS, "CHUNK_CELLS") == CHUNK_DIMENSION);
static assert(shaderConstant(VOXELS_PIXELS, "ATLAS_TEXELS") == TEXTURE_SIZE);
static assert(shaderConstant(VOXELS_PIXELS, "WINDOWS_PER_SIDE") == WINDOWS_PER_SIDE);
static assert(shaderConstant(VOXELS_PIXELS, "NOISE_PATTERN_BITS") == NOISE_PATTERN_BITS);
static assert(shaderConstant(VOXELS_PIXELS, "NOISE_WEIGHT_BITS") == NOISE_WEIGHT_BITS);
static assert(shaderConstant(VOXELS_PIXELS, "NOISE_WEIGHT_STEP") * NOISE_WEIGHT_STEPS == 1);
static assert(shaderConstant(VOXELS_PIXELS, "PATTERN_CLOUDY") == Pattern.cloudy);
static assert(shaderConstant(VOXELS_PIXELS, "PATTERN_SPECKLED") == Pattern.speckled);
static assert(shaderConstant(VOXELS_PIXELS, "PATTERN_VEINED") == Pattern.veined);
static assert(shaderConstant(VOXELS_PIXELS, "PATTERN_PITTED") == Pattern.pitted);
static assert(shaderConstant(VOXELS_PIXELS, "PATTERN_LAYERED") == Pattern.layered);
static assert(shaderConstant(VOXELS_PIXELS, "PATTERN_STREAKED") == Pattern.streaked);
static assert(shaderConstant(VOXELS_PIXELS, "PATTERN_PLANKED") == Pattern.planked);
static assert(shaderConstant(VOXELS_PIXELS, "PATTERN_BARKED") == Pattern.barked);
static assert(shaderConstant(VOXELS_PIXELS, "GROWN_MASK") == GROWN_MASK);
static assert(shaderConstant(VOXELS_PIXELS, "GROWN_UNKNOWN") == GROWN_UNKNOWN);
static assert(shaderConstant(MARKER_CORNERS, "LOOK_BLOCK") == MarkerLook.block);
static assert(shaderConstant(MARKER_CORNERS, "LOOK_SOUGHT") == MarkerLook.sought);
static assert(shaderConstant(MARKER_CORNERS, "LOOK_LENSED") == MarkerLook.lensed);
static assert(shaderConstant(MARKER_CORNERS, "CORNERS_PER_SIDE") == CORNERS_PER_FACE);
static assert(shaderConstant(MARKER_CORNERS, "OCCLUSION_BITS") == OCCLUSION_BITS);
static assert(shaderConstant(MARKER_CORNERS, "OCCLUSION_LEVELS") == OCCLUSION_LEVELS);
static assert(shaderConstant(MARKER_PIXELS, "LOOK_BLOCK") == MarkerLook.block);
static assert(shaderConstant(MARKER_PIXELS, "LOOK_EDGES") == MarkerLook.edges);
static assert(shaderConstant(MARKER_PIXELS, "LOOK_SOUGHT") == MarkerLook.sought);
static assert(shaderConstant(MARKER_PIXELS, "LOOK_LENSED") == MarkerLook.lensed);
static assert(shaderConstant(POST_STAGE, "CONTRAST") == GRADE_CONTRAST);
static assert(shaderConstant(POST_STAGE, "VIGNETTE_STRENGTH") == VIGNETTE_STRENGTH);
static assert(shaderConstant(POST_STAGE, "VIGNETTE_FROM") == VIGNETTE_FROM);
static assert(shaderConstant(POST_STAGE, "VIGNETTE_TO") == VIGNETTE_TO);
static assert(shaderConstant(DETAIL_HEADER, "DETAIL_WORDS") == DETAIL_WORDS);
static assert(shaderConstant(DETAIL_HEADER, "DETAIL_CORNERS") == DETAIL_CORNERS);
static assert(shaderConstant(DETAIL_HEADER, "DETAIL_HEIGHT_MOST") == DETAIL_HEIGHT_MOST);
static assert(shaderConstant(DETAIL_HEADER, "SNORM_WIDE_MOST") == SNORM_WIDE_MOST);
static assert(shaderConstant(DETAIL_HEADER, "SNORM_NARROW_MOST") == SNORM_NARROW_MOST);
