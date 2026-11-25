#version 450

#include "target.h"
#include "depth.h"

const float CLEAR_ALPHA = 0.5;
const float STAR_CELLS = 5.0;
const float STAR_ODDS = 0.05;
const float SIGHT_GREY = 0.22;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
const vec3 HASH_DIRECTION = vec3(12.9898, 78.233, 37.719);
const float HASH_SCALE = 43758.5453;
const float CELL_SEED = 7.0;
const float DETAIL_BIAS = 2.0;

STAGE_LINK(0) in vec3 texcoords;
STAGE_LINK(1) in float brightness;
STAGE_LINK(2) flat in float glowing;
STAGE_LINK(3) flat in vec3 tint;
STAGE_LINK(4) flat in vec4 sight_seed;
STAGE_LINK(5) in vec2 face_uv;
STAGE_LINK(6) flat in float detail_gain;
layout(location = 0) out vec4 color;
layout(location = 1) out float glow;

BOUND(1, 1) uniform sampler2DArray textures;

float hashed(vec3 seed) {
    return fract(sin(dot(seed, HASH_DIRECTION)) * HASH_SCALE);
}

vec3 seen_with_sight(vec3 lit) {
    float grey = dot(lit, LUMA) * SIGHT_GREY;
    vec2 spot = floor(face_uv * STAR_CELLS);
    float star = step(1.0 - STAR_ODDS, hashed(vec3(spot, 0.0) + sight_seed.xyz * CELL_SEED));
    return mix(lit, vec3(grey + star), sight_seed.w);
}

void main() {
    vec4 texel = texture(textures, texcoords);
    if (texel.a < CLEAR_ALPHA) {
        discard;
    }
    vec3 surface = texel.rgb;
    if (detail_gain != 0.0) {
        vec3 coarse = texture(textures, texcoords, DETAIL_BIAS).rgb;
        surface = max(surface + detail_gain * (surface - coarse), vec3(0.0));
    }
    vec3 lit = surface * tint * mix(brightness, 1.0, glowing);
    if (sight_seed.w > 0.0) {
        lit = seen_with_sight(lit);
    }
    color = vec4(lit, 1.0);
    glow = glowing * (1.0 - sight_seed.w);
    write_depth();
}
