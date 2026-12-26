#if !defined(FACE_H)
#define FACE_H

const uint COORD_BITS = 8u;
const uint COORD_MASK = (1u << COORD_BITS) - 1u;
const uint AXIS_SHIFT = 3u * COORD_BITS;
const uint AXIS_MASK = 3u;
const uint REVERSED_BIT = 1u << 2u;
const uint MATERIAL_MASK = 0xFFu;
const uint WINDOW_SHIFT = 16u;
const uint WINDOW_MASK = 0xFFu;
const uint SIGN_SHIFT = 24u;
const uint COARSE_BIT = 1u << 4u;
const uint COARSE_SIZE = 2u;
const uint WATER_SHIFT = 5u;
const uint WATER_MASK = 7u;
const uint SURFACE_SHIFT = 8u;
const uint RISE_SHIFT = 12u;
const uint RISE_BIT = 1u << 14u;
const uint LETTERED_BIT = 1u << 15u;
const uint LETTERS_SWAPPED = 1u;
const uint LETTERS_TURNED_ACROSS = 2u;
const uint LETTERS_TURNED_DOWN = 4u;
const uint LETTERS_BLANK = 8u;

struct Face {
    uint pos_axis;
    uint material_window;
    uint exposed;
    uint glow;
};

const uint CORNER_BITS = 2u;
const uint CORNER_MASK = 3u;
const uint SKY_SHIFT = 8u;
const uint SKY_BITS = 6u;
const uint SKY_MASK = 63u;
const uint GLOW_BITS = 5u;
const uint GLOW_MASK = 31u;
const uint HUE_SHIFT = 20u;
const uint HUE_BITS = 4u;
const uint HUE_MASK = 15u;
const float MOST_LEVEL = 31.0;
const float OPEN_LEVEL = 19.0;
const float LIGHT_STEP = 0.85;

uint face_closed(Face face, uint corner) {
    return (face.exposed >> (CORNER_BITS * corner)) & CORNER_MASK;
}

float face_sky(Face face, uint corner) {
    float level = 0.5 * float((face.exposed >> (SKY_SHIFT + SKY_BITS * corner)) & SKY_MASK);
    return pow(LIGHT_STEP, max(OPEN_LEVEL - level, 0.0)) * min(level, 1.0);
}

vec3 face_glow(Face face, uint corner) {
    float level = float((face.glow >> (GLOW_BITS * corner)) & GLOW_MASK);
    vec3 below = vec3(uvec3(face.glow >> HUE_SHIFT, face.glow >> (HUE_SHIFT + HUE_BITS), face.glow >> (HUE_SHIFT + 2u * HUE_BITS)) & uvec3(HUE_MASK));
    return pow(vec3(LIGHT_STEP), MOST_LEVEL - level + below) * min(level, 1.0);
}

uvec3 face_position(Face face) {
    return uvec3(face.pos_axis & COORD_MASK, (face.pos_axis >> COORD_BITS) & COORD_MASK, (face.pos_axis >> (2u * COORD_BITS)) & COORD_MASK);
}

bool is_coarse_face(Face face) {
    return ((face.pos_axis >> AXIS_SHIFT) & COARSE_BIT) != 0u;
}

uint face_size(Face face) {
    if (is_coarse_face(face)) {
        return COARSE_SIZE;
    } else {
        return 1u;
    }
}

uint face_code(Face face) {
    return face.pos_axis >> AXIS_SHIFT;
}

uint face_water(Face face) {
    return (face_code(face) >> WATER_SHIFT) & WATER_MASK;
}

bool is_on_surface(Face face, uint corner) {
    return ((face.material_window >> (SURFACE_SHIFT + corner)) & 1u) != 0u;
}

vec3 face_rise(Face face) {
    vec3 upward = vec3(equal(uvec3((face.material_window >> RISE_SHIFT) & AXIS_MASK), uvec3(0u, 1u, 2u)));
    if ((face.material_window & RISE_BIT) != 0u) {
        return upward;
    } else {
        return -upward;
    }
}

uint face_material(Face face) {
    return face.material_window & MATERIAL_MASK;
}

uint face_window(Face face) {
    return (face.material_window >> WINDOW_SHIFT) & WINDOW_MASK;
}

uint face_sign(Face face) {
    return face.material_window >> SIGN_SHIFT;
}

bool is_lettered(Face face) {
    return (face.material_window & LETTERED_BIT) != 0u;
}

vec2 letters_at(uint window, uvec2 corner, bool is_mirrored) {
    if ((window & LETTERS_BLANK) != 0u) {
        return vec2(0.0);
    } else {
        vec2 spot = vec2(corner);
        if ((window & LETTERS_SWAPPED) != 0u) {
            spot = spot.yx;
        }
        if (((window & LETTERS_TURNED_ACROSS) != 0u) != is_mirrored) {
            spot.x = 1.0 - spot.x;
        }
        if ((window & LETTERS_TURNED_DOWN) != 0u) {
            spot.y = 1.0 - spot.y;
        }
        return spot;
    }
}

#endif
