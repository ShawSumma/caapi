#if !defined(PICK_H)
#define PICK_H

float part_of(vec4 values, uint index) {
    return dot(values, vec4(equal(uvec4(index), uvec4(0u, 1u, 2u, 3u))));
}

uint word_of(uvec4 words, uint index) {
    uvec4 kept = words * uvec4(equal(uvec4(index), uvec4(0u, 1u, 2u, 3u)));
    return kept.x | kept.y | kept.z | kept.w;
}

vec4 column_of(mat4 columns, uint index) {
    return columns * vec4(equal(uvec4(index), uvec4(0u, 1u, 2u, 3u)));
}

uvec3 step_along(uint axis) {
    return uvec3(equal(uvec3(axis), uvec3(0u, 1u, 2u)));
}

#endif
