#if !defined(FACE_H)
#define FACE_H

const uint COORD_BITS = 8u;
const uint COORD_MASK = (1u << COORD_BITS) - 1u;
const uint AXIS_SHIFT = 3u * COORD_BITS;
const uint AXIS_MASK = 3u;
const uint REVERSED_BIT = 1u << 2u;
const uint FLIPPED_BIT = 1u << 3u;
const uint MATERIAL_MASK = 0xFFu;
const uint WINDOW_SHIFT = 16u;
const uint WINDOW_MASK = 0xFFu;
const uint COARSE_BIT = 1u << 4u;
const uint COARSE_SIZE = 2u;
const uint SKY_BITS = 8u;
const uint SKY_MOST = 0xFFu;
const float SKY_SCALE = 1.25;
const uint IRRADIANCE_BITS = 10u;
const uint IRRADIANCE_MOST = (1u << IRRADIANCE_BITS) - 1u;

struct Face {
    uint pos_axis;
    uint material_window;
    uint light;
    uint sky;
    uint exposed;
};

uvec3 face_position(Face face) {
    return uvec3(face.pos_axis & COORD_MASK, (face.pos_axis >> COORD_BITS) & COORD_MASK, (face.pos_axis >> (2u * COORD_BITS)) & COORD_MASK);
}

bool is_coarse_face(Face face) {
    return ((face.pos_axis >> AXIS_SHIFT) & COARSE_BIT) != 0u;
}

uint face_size(Face face) {
    if (is_coarse_face(face)) {
        return COARSE_SIZE;
    }
    return 1u;
}

uint face_code(Face face) {
    return face.pos_axis >> AXIS_SHIFT;
}

uint face_material(Face face) {
    return face.material_window & MATERIAL_MASK;
}

uint face_window(Face face) {
    return (face.material_window >> WINDOW_SHIFT) & WINDOW_MASK;
}

float face_sky(Face face, uvec2 corner) {
    uint index = corner.x | corner.y << 1u;
    return float((face.sky >> (SKY_BITS * index)) & SKY_MOST) * SKY_SCALE / float(SKY_MOST);
}

vec3 face_reflected(Face face) {
    uvec3 codes = (uvec3(face.light) >> (uvec3(0u, 1u, 2u) * IRRADIANCE_BITS)) & IRRADIANCE_MOST;
    vec3 root = vec3(codes) / float(IRRADIANCE_MOST);
    return root * root;
}

#endif
