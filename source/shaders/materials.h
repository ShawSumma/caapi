#if !defined(MATERIALS_H)
#define MATERIALS_H

#include "common.h"

const uint TEXELS_PER_MATERIAL = 3u;
const uint TEXELS_PER_TINT = 2u;
const uint SHOWN_GLOWING = 0u;
const uint SHOWN_FRAMED = 1u;
const uint SHOWN_HAZY = 2u;
const uint SHOWN_CLEAR = 3u;
const uint SHOWN_FACETED = 4u;
const uint SHOWN_UNSEEN = 5u;
const uint SHOWN_LENS_ONLY = 6u;

#if defined(GL_ES)
    const uint MATERIAL_ROW_SHIFT = 12u;
    const uint MATERIAL_COLUMN_MASK = 4095u;

    uniform usampler2D material_texture;

    uvec4 material_texel(uint index) {
        return texelFetch(material_texture, ivec2(index & MATERIAL_COLUMN_MASK, index >> MATERIAL_ROW_SHIFT), 0);
    }
#else
    BOUND(0, 4) readonly restrict buffer MaterialTable {
        uvec4 material_texels[];
    };

    uvec4 material_texel(uint index) {
        return material_texels[index];
    }
#endif

bool is_shown(uint material, uint shown) {
    return ((material_texel(material * TEXELS_PER_MATERIAL).x >> shown) & 1u) != 0u;
}

uint material_noise(uint material) {
    return material_texel(material * TEXELS_PER_MATERIAL).y;
}

vec4 liquid_absorption(uint material) {
    return uintBitsToFloat(material_texel(material * TEXELS_PER_MATERIAL + 1u));
}

vec4 liquid_color(uint material) {
    return uintBitsToFloat(material_texel(material * TEXELS_PER_MATERIAL + 2u));
}

vec2 material_beyond(uint material) {
    return uintBitsToFloat(material_texel(material * TEXELS_PER_MATERIAL).zw);
}

struct Tint {
    vec3 seen;
    vec2 beyond;
};

Tint tint_at(uint from, uint index) {
    vec4 first = uintBitsToFloat(material_texel(from + index * TEXELS_PER_TINT));
    vec4 second = uintBitsToFloat(material_texel(from + index * TEXELS_PER_TINT + 1u));
    return Tint(first.rgb, vec2(first.a, second.r));
}

#endif
