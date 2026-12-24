#version 450

#include "target.h"

STAGE_LINK(0) in vec4 shade;
STAGE_LINK(1) in vec2 texel;
layout(location = 0) out vec4 color;

BOUND(0, 1) uniform sampler2D glyph_atlas;

float coverage_at(vec2 at) {
    vec2 corner = floor(at - 0.5);
    vec2 share = at - 0.5 - corner;
    ivec2 first = ivec2(corner);
    float upper = mix(texelFetch(glyph_atlas, first, 0).r, texelFetch(glyph_atlas, first + ivec2(1, 0), 0).r, share.x);
    float lower = mix(texelFetch(glyph_atlas, first + ivec2(0, 1), 0).r, texelFetch(glyph_atlas, first + ivec2(1, 1), 0).r, share.x);
    return mix(upper, lower, share.y);
}

void main() {
    float coverage = coverage_at(texel);
    color = vec4(shade.rgb, shade.a * coverage);
}
