#if !defined(TABLE_H)
#define TABLE_H

#include "common.h"

const uint LIT_TEXELS = 4u;
const uint CELL_FACES = 6u;
const uint MAP_VECTORS = 7u;
const uint LENS_HEAD = CELL_FACES + MAP_VECTORS;
const uint LENS_REVEALS = LENS_HEAD + 1u;

#if defined(GL_ES)
    const uint SCENE_ROW_SHIFT = 12u;
    const uint SCENE_COLUMN_MASK = 4095u;

    uniform usampler2D scene_texture;

    uvec4 scene_texel(uint index) {
        return texelFetch(scene_texture, ivec2(index & SCENE_COLUMN_MASK, index >> SCENE_ROW_SHIFT), 0);
    }
#else
    #if !defined(SCENE_BINDING)
    #define SCENE_BINDING 5
    #endif
    BOUND(0, SCENE_BINDING) readonly restrict buffer SceneTable {
        uvec4 scene_texels[];
    };

    uvec4 scene_texel(uint index) {
        return scene_texels[index];
    }
#endif

vec4 scene_vector(uint index) {
    return uintBitsToFloat(scene_texel(index));
}

vec4 lit_normal_of(uint plane) {
    return scene_vector(plane * LIT_TEXELS);
}

vec4 lit_air_of(uint plane) {
    return scene_vector(plane * LIT_TEXELS + 1u);
}

vec4 lit_deep_of(uint plane) {
    return scene_vector(plane * LIT_TEXELS + 2u);
}

vec4 lit_band_of(uint plane) {
    return scene_vector(plane * LIT_TEXELS + 3u);
}

#endif
