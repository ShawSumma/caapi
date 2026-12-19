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
const uint COARSE_BIT = 1u << 4u;
const uint COARSE_SIZE = 2u;
const uint WATER_SHIFT = 5u;
const uint WATER_MASK = 7u;

struct Face {
    uint pos_axis;
    uint material_window;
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

uint face_water(Face face) {
    return (face_code(face) >> WATER_SHIFT) & WATER_MASK;
}

uint face_material(Face face) {
    return face.material_window & MATERIAL_MASK;
}

uint face_window(Face face) {
    return (face.material_window >> WINDOW_SHIFT) & WINDOW_MASK;
}

#endif
