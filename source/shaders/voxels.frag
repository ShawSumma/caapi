#version 450

#include "target.h"
#include "common.h"
#include "depth.h"
#include "srgb.h"
#include "lens.h"
#include "dither.h"

const float CLEAR_ALPHA = 0.5;
const float GRAIN_ALPHA_SPAN = 127.0;
const float BYTE_MOST = 255.0;
const int LAST_MIP = 8;
const float GRAIN_LAYER_SHIFT = 37.0 / 256.0;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);
const vec3 HASH_DIRECTION = vec3(12.9898, 78.233, 37.719);
const float HASH_SCALE = 43758.5453;
const float CELL_SEED = 7.0;
const uint FIRST_SOLID_MATERIAL = 1u;
const float HAZE_CLEAR = 0.5;
const float CLEAR_SHARE = 0.6;
const int SCENE_SAMPLES = 4;
const uint EXPOSED_COLUMNS = 4u;
const uint EXPOSED_BITS = 8u;
const uint EXPOSED_MASK = 0xFFu;

STAGE_LINK(0) in vec3 texcoords;
STAGE_LINK(1) in float brightness;
STAGE_LINK(2) flat in float glowing;
STAGE_LINK(3) flat in vec4 sight_seed;
STAGE_LINK(4) in vec2 face_uv;
STAGE_LINK(5) in vec2 grain_uv;
STAGE_LINK(6) in vec3 recolor;
STAGE_LINK(7) in vec4 world_point;
STAGE_LINK(8) flat in float clearing;
STAGE_LINK(9) flat in vec3 lamp_reflected;
STAGE_LINK(10) flat in uint exposed;
layout(location = 0) out vec4 color;
layout(location = 1) out float glow;

BOUND(1, 1) uniform sampler2DArray textures;
BOUND(1, 4) uniform sampler2DArray grain_noise;

float hashed(vec3 seed) {
    return fract(sin(dot(seed, HASH_DIRECTION)) * HASH_SCALE);
}

vec3 seen_with_sight(vec3 lit) {
    float grey = dot(lit, LUMA) * sight_grey;
    vec2 spot = floor(face_uv * star_cells);
    float star = step(1.0 - star_odds, hashed(vec3(spot, 0.0) + sight_seed.xyz * CELL_SEED));
    return mix(lit, vec3(grey + star), sight_seed.w);
}

vec4 grain_at(float scale, float offset, float bias) {
    return texture(grain_noise, vec3(grain_uv * scale + offset, 0.0), bias);
}

vec4 grain_octaves(float bias) {
    float offset = fract(texcoords.z * GRAIN_LAYER_SHIFT);
    if (grain_scales == vec4(1.0)) {
        return texture(grain_noise, vec3(grain_uv + offset, 0.0), bias) * 2.0 - 1.0;
    }
    vec4 made = vec4(
        grain_at(grain_scales.x, offset, bias).x,
        grain_at(grain_scales.y, offset, bias).y,
        grain_at(grain_scales.z, offset, bias).z,
        grain_at(grain_scales.w, offset, bias).w
    );
    return made * 2.0 - 1.0;
}

vec3 surface_at(vec3 flat_color, float amplitude, float bias) {
    float shade = 1.0 + amplitude * dot(grain_gains, grain_octaves(bias));
    return decoded(clamp(encoded(flat_color) * shade, 0.0, 1.0));
}

void main() {
    vec4 texel = texture(textures, texcoords);
#if defined(GL_ES)
    if (texel.a < CLEAR_ALPHA) {
        discard;
    }
#else
    float covered = clamp((texel.a - CLEAR_ALPHA) / max(fwidth(texel.a), 1e-4) + 0.5, 0.0, 1.0);
    int kept = int(round(covered * float(SCENE_SAMPLES)));
    if (kept == 0) {
        discard;
    }
    gl_SampleMask[0] = gl_SampleMaskIn[0] & ((1 << kept) - 1);
#endif
    if (is_in_set(hazy_materials[0], hazy_materials[1], uint(texcoords.z) + FIRST_SOLID_MATERIAL) && dither_threshold(uvec2(gl_FragCoord.xy)) < HAZE_CLEAR) {
        discard;
    }
    float amplitude = (1.0 - texelFetch(textures, ivec3(0, 0, int(texcoords.z)), LAST_MIP).a) * BYTE_MOST / GRAIN_ALPHA_SPAN;
    vec3 flat_color = texel.rgb;
    if (exposed != 0u) {
        vec3 sum = vec3(0.0);
        float count = 0.0;
        for (uint column = 0u; column < EXPOSED_COLUMNS; column += 1u) {
            uint part = (exposed >> (EXPOSED_BITS * column)) & EXPOSED_MASK;
            if (part != 0u) {
                sum += texelFetch(textures, ivec3(0, 0, int(part - FIRST_SOLID_MATERIAL)), LAST_MIP).rgb;
                count += 1.0;
            }
        }
        flat_color = sum / count;
    }
    vec3 surface = surface_at(flat_color, amplitude, 0.0);
    if (texture_sharpen != 0.0) {
        vec3 coarse = surface_at(texture(textures, texcoords, texture_sharpen_scale).rgb, amplitude, texture_sharpen_scale);
        surface = max(surface + texture_sharpen * (surface - coarse), vec3(0.0));
    }
    surface = max(surface + recolor, vec3(0.0));
    vec3 leaving = surface * mix(vec3(brightness) + lamp_reflected, vec3(1.0), glowing);
    vec3 lit = seen_color(leaving);
    if (lens_count > 0u) {
        uint material = uint(texcoords.z) + FIRST_SOLID_MATERIAL;
        if (is_lens_only(material) && !is_lens_revealed(material, world_point)) {
            discard;
        }
        lit = seen_through_lenses(leaving, world_point);
    }
    if (sight_seed.w > 0.0) {
        lit = seen_with_sight(lit);
    }
    glow = glowing * (1.0 - sight_seed.w);
    color = vec4(lit, mix(glow, CLEAR_SHARE, clearing));
    write_depth();
}
