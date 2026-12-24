#version 450

#include "target.h"
#include "common.h"
#include "scene.h"
#include "depth.h"
#include "srgb.h"
#include "lens.h"
#include "dither.h"
#include "air.h"

const float CLEAR_ALPHA = 0.5;
const float GRAIN_ALPHA_SPAN = 127.0;
const float BYTE_MOST = 255.0;
const int LAST_MIP = 8;
const vec3 HASH_DIRECTION = vec3(12.9898, 78.233, 37.719);
const float HASH_SCALE = 43758.5453;
const float CELL_SEED = 7.0;
const uint FIRST_SOLID_MATERIAL = 1u;
const float HAZE_CLEAR = 0.5;
const int SCENE_SAMPLES = 4;
const uint EXPOSED_COLUMNS = 4u;
const uint EXPOSED_BITS = 8u;
const uint EXPOSED_MASK = 0xFFu;
const uint CLEAR_SOLID = 0u;
const uint CLEAR_ABSORBING = 1u;
const float FRESNEL_POWER = 5.0;
const float LEAST_SEEN = 1e-6;
const float MOST_ABSORBED = 10.0;
const float ABSORBED_FADES = 6.0;
const float GRAIN_TEXEL = 1.0 / 17.0;
const float TEXELS_PER_BLOCK = 16.0;
const vec4 RIPPLE_HEIGHTS = vec4(0.0, 0.0, 0.005, 0.014);
const vec4 RIPPLE_PHASES = vec4(0.0, 0.0, 3.0, 4.0);
const vec4 RIPPLE_RATES = vec4(0.0, 0.0, 2.3, 1.4);
const vec2 WAVER_PHASES = vec2(1.6, 2.6);
const float WAVER_RATE = 0.8;
const float WAVER_POWER = 3.0;
const float WAVER_MEAN = 0.1657;
const float WAVER_STRENGTH = 0.9;
const float CRYSTAL_INDEX = 1.9;
const float CRYSTAL_BASE = 0.0963;
const float LEAST_CUT = 0.12;
const float MOST_CUT = 0.34;
const float LEAST_WAY = 0.6;
const float MOST_WAY = 3.0;
const float INNER_DEPTH = 0.55;
const float INNER_SCALE = 1.7;
const float RIDGE_WIDTH = 0.05;
const float RIDGE_LIGHT = 0.35;
const float FACETS_FADE = 0.25;

STAGE_LINK(0) in vec3 texcoords;
STAGE_LINK(1) flat in float glowing;
STAGE_LINK(2) flat in vec4 sight_seed;
STAGE_LINK(3) in vec2 face_uv;
STAGE_LINK(4) flat in vec3 grain_tile;
STAGE_LINK(5) in vec3 recolor;
STAGE_LINK(6) centroid in vec4 world_point;
STAGE_LINK(7) flat in float clearing;
STAGE_LINK(8) flat in uint exposed;
STAGE_LINK(9) flat in uint water;
STAGE_LINK(10) flat in vec4 face_normal;
STAGE_LINK(11) flat in float water_side;
STAGE_LINK(12) centroid in vec3 light;
STAGE_LINK(13) flat in vec4 across_face;
STAGE_LINK(14) flat in vec4 along_face;
layout(location = 0) out vec4 color;
layout(location = 1) out vec4 through;

BOUND(1, 1) uniform sampler2DArray textures;
BOUND(1, 4) uniform sampler2DArray grain_noise;

float hashed(vec3 seed) {
    return fract(sin(dot(seed, HASH_DIRECTION)) * HASH_SCALE);
}

uint layer_here() {
    return uint(round(texcoords.z));
}

bool is_hazy() {
    return is_in_set(hazy_materials[0], hazy_materials[1], layer_here() + FIRST_SOLID_MATERIAL);
}

bool is_faceted() {
    return is_in_set(faceted_materials[0], faceted_materials[1], layer_here() + FIRST_SOLID_MATERIAL);
}

vec3 seen_with_sight(vec3 lit) {
    float grey = dot(lit, LUMA) * sight_grey;
    vec2 spot = floor(face_uv * star_cells);
    float star = step(1.0 - star_odds, hashed(vec3(spot, 0.0) + sight_seed.xyz * CELL_SEED));
    return mix(lit, vec3(grey + star), sight_seed.w);
}

vec2 grain_spot(vec2 across) {
    return (0.5 + across * TEXELS_PER_BLOCK) * GRAIN_TEXEL;
}

vec2 subpixel_middle() {
    vec2 counts = grain_tile.xy;
    vec2 at = face_uv * counts - 0.5;
    vec2 low = floor(at);
    vec2 widths = fwidth(face_uv) * counts;
    if (counts.x > 0.0) {
        vec2 blended = clamp((at - low - 0.5) / max(widths, vec2(LEAST_SEEN)) + 0.5, 0.0, 1.0);
        return grain_spot((clamp(low + blended, vec2(0.0), counts - 1.0) + 0.5) / counts);
    } else {
        return grain_spot(face_uv);
    }
}

vec4 grain_at(vec2 middle, float scale, float widened) {
    float stretch = TEXELS_PER_BLOCK * GRAIN_TEXEL * scale * widened;
    return textureGrad(grain_noise, vec3(middle * scale, grain_tile.z), dFdx(face_uv) * stretch, dFdy(face_uv) * stretch);
}

vec4 grain_octaves(float bias) {
    vec2 middle = subpixel_middle();
    float widened = exp2(bias);
    if (grain_scales == vec4(1.0)) {
        return grain_at(middle, 1.0, widened) * 2.0 - 1.0;
    } else {
        vec4 made = vec4(
            grain_at(middle, grain_scales.x, widened).x,
            grain_at(middle, grain_scales.y, widened).y,
            grain_at(middle, grain_scales.z, widened).z,
            grain_at(middle, grain_scales.w, widened).w
        );
        return made * 2.0 - 1.0;
    }
}

vec3 surface_at(vec3 flat_color, float amplitude, float bias) {
    float shade = 1.0 + amplitude * dot(grain_gains, grain_octaves(bias));
    return decoded(clamp(encoded(flat_color) * shade, 0.0, 1.0));
}

vec3 seen_share(vec3 kept) {
    return seen_color(kept) / max(seen_color(vec3(1.0)), vec3(LEAST_SEEN));
}

vec4 on_hyperboloid(vec4 point) {
    return point / sqrt(max(-minkowski(point, point), LEAST_LEAD));
}

float eye_distance(vec4 at) {
    return acosh(max(-minkowski(at, eye), 1.0));
}

vec4 absorption_of(uint slot) {
    if (slot == 0u) {
        return vec4(0.0);
    } else {
        return clear_absorptions[slot - 1u];
    }
}

vec3 water_glow(uint slot) {
    return clear_colors[slot - 1u].rgb * light;
}

float water_crossed(uint slot, vec4 at) {
    float crossed = eye_distance(at);
    if (water_eye != slot) {
        vec4 away = at + eye * minkowski(at, eye);
        crossed -= water_start(away / sqrt(max(minkowski(away, away), LEAST_LEAD)));
    }
    return crossed;
}

vec3 kept_over(uint slot, float crossed, float side) {
    vec3 absorbed = side * absorption_of(slot).rgb * crossed;
    vec3 held = vec3(1.0) - smoothstep(vec3(ABSORBED_FADES), vec3(MOST_ABSORBED), absorbed);
    return held * exp(clamp(-absorbed, -MOST_ABSORBED, MOST_ABSORBED));
}

vec3 seen_signed(vec3 linear) {
    return mat3(seeing) * linear;
}

float reflected_share(uint slot, float facing, float side) {
    float cosine = min(abs(facing), 1.0);
    float index = clear_colors[slot - 1u].w;
    if (side > 0.0 && index * sqrt(max(1.0 - cosine * cosine, 0.0)) > 1.0) {
        return 1.0;
    } else {
        float base = absorption_of(slot).w;
        return base + (1.0 - base) * pow(1.0 - cosine, FRESNEL_POWER);
    }
}

vec4 toward_eye(vec4 at) {
    vec4 toward = eye + at * minkowski(at, eye);
    return toward / sqrt(max(minkowski(toward, toward), LEAST_LEAD));
}

vec4 noise_beside(vec2 texels) {
    return texture(grain_noise, vec3(grain_spot(face_uv) + texels * GRAIN_TEXEL, grain_tile.z)) * 2.0 - 1.0;
}

vec2 ripple_slope() {
    vec4 across = (noise_beside(vec2(1.0, 0.0)) - noise_beside(vec2(-1.0, 0.0))) * 0.5 * TEXELS_PER_BLOCK;
    vec4 along = (noise_beside(vec2(0.0, 1.0)) - noise_beside(vec2(0.0, -1.0))) * 0.5 * TEXELS_PER_BLOCK;
    vec4 swing = RIPPLE_HEIGHTS * RIPPLE_PHASES * cos(RIPPLE_RATES * warp_seconds + RIPPLE_PHASES * noise_beside(vec2(0.0)));
    return vec2(dot(swing, across), dot(swing, along));
}

float wavering() {
    vec4 noise = noise_beside(vec2(0.0));
    float bright = 1.0 - abs(sin(WAVER_RATE * warp_seconds + dot(WAVER_PHASES, noise.zw)));
    return 1.0 + WAVER_STRENGTH * (pow(bright, WAVER_POWER) - WAVER_MEAN);
}

vec4 cut_at(vec2 spot, vec3 seed) {
    vec2 cell = floor(spot);
    vec2 within = spot - cell;
    vec3 key = seed + vec3(cell, 0.0) * CELL_SEED;
    vec2 apex = vec2(0.25) + 0.5 * vec2(hashed(key), hashed(key.yzx + 1.0));
    float rise = mix(LEAST_CUT, MOST_CUT, hashed(key.zxy + 2.0));
    vec4 runs = vec4(apex.x, 1.0 - apex.x, apex.y, 1.0 - apex.y);
    vec4 shares = vec4(within.x, 1.0 - within.x, within.y, 1.0 - within.y) / runs;
    float across = min(shares.x, shares.y);
    float along = min(shares.z, shares.w);
    vec2 slope = vec2(0.0);
    if (across < along) {
        slope.x = rise * (step(shares.x, shares.y) / runs.x - step(shares.y, shares.x) / runs.y);
    } else {
        slope.y = rise * (step(shares.z, shares.w) / runs.z - step(shares.w, shares.z) / runs.w);
    }
    return vec4(normalize(vec3(-slope, 1.0)), abs(across - along));
}

vec3 cut_color(vec3 per_block) {
    vec4 toward = toward_eye(on_hyperboloid(world_point));
    vec3 look = normalize(vec3(minkowski(toward, across_face), minkowski(toward, along_face), abs(minkowski(toward, face_normal)) + LEAST_SEEN));
    vec4 outer = cut_at(face_uv, sight_seed.xyz);
    vec3 inward = refract(-look, outer.xyz, 1.0 / CRYSTAL_INDEX);
    vec2 reached = face_uv + inward.xy / max(-inward.z, LEAST_SEEN) * INNER_DEPTH;
    vec4 inner = cut_at(reached * INNER_SCALE, sight_seed.zxy + CELL_SEED);
    float turned = clamp(dot(-inward, inner.xyz), 0.0, 1.0);
    float way = mix(MOST_WAY, LEAST_WAY, turned * turned * turned);
    float leaving = 1.0 - (CRYSTAL_BASE + (1.0 - CRYSTAL_BASE) * pow(1.0 - clamp(dot(look, outer.xyz), 0.0, 1.0), FRESNEL_POWER));
    float texels = max(fwidth(face_uv.x), fwidth(face_uv.y));
    float ridge = RIDGE_LIGHT * (1.0 - smoothstep(0.0, RIDGE_WIDTH + texels, outer.w));
    vec3 cut = mix(per_block, pow(per_block, vec3(way)), leaving) + ridge * per_block;
    return mix(cut, per_block, smoothstep(FACETS_FADE, 1.0, texels));
}

vec4 crossing_water(uint pass) {
    vec4 at = on_hyperboloid(world_point);
    vec4 toward = toward_eye(at);
    vec4 still = sea_normal(at, face_normal);
    vec2 slope = ripple_slope();
    vec4 normal = (still - slope.x * across_face - slope.y * along_face) / sqrt(1.0 + dot(slope, slope));
    float facing = minkowski(toward, normal);
    float reflected = reflected_share(water, facing, water_side);
    vec3 kept = kept_over(water, water_crossed(water, at), water_side);
    if (pass == CLEAR_ABSORBING) {
        return vec4(seen_share(kept) * (1.0 - reflected), 0.0);
    } else if (water_side > 0.0 && water_eye != water) {
        return vec4(0.0);
    } else if (water_side > 0.0) {
        return vec4(seen_color(water_glow(water)) * (vec3(1.0) - seen_share(kept) * (1.0 - reflected)), 0.0);
    } else {
        vec4 bounced = 2.0 * facing * normal - toward;
        float leaving = minkowski(bounced, still);
        if (leaving * minkowski(toward, still) < 0.0) {
            bounced -= 2.0 * leaving * still;
        }
        vec3 sky = sky_along(at, bounced);
        return vec4((1.0 - reflected) * seen_color(water_glow(water)) + reflected * seen_color(sky), 0.0);
    }
}

void draw_solid() {
    vec4 texel = texture(textures, texcoords);
#if defined(GL_ES)
    if (texel.a < CLEAR_ALPHA) {
        discard;
    }
    if (is_hazy() && dither_threshold(uvec2(gl_FragCoord.xy)) < HAZE_CLEAR) {
        discard;
    }
#else
    float covered = clamp((texel.a - CLEAR_ALPHA) / max(fwidth(texel.a), 1e-4) + 0.5, 0.0, 1.0);
    if (is_hazy()) {
        covered *= 1.0 - HAZE_CLEAR;
    }
    int kept = int(round(covered * float(SCENE_SAMPLES)));
    if (kept == 0) {
        discard;
    }
    gl_SampleMask[0] = gl_SampleMaskIn[0] & ((1 << kept) - 1);
#endif
    float amplitude = (1.0 - texelFetch(textures, ivec3(0, 0, int(layer_here())), LAST_MIP).a) * BYTE_MOST / GRAIN_ALPHA_SPAN;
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
    if (is_faceted()) {
        surface = cut_color(surface);
    }
    vec3 falling = light;
    if (water != 0u) {
        falling *= wavering();
    }
    vec3 arriving = mix(falling, vec3(1.0), glowing);
    vec3 leaving = drawn_in_dark(surface * arriving, arriving);
    vec3 lit = seen_color(leaving);
    float crossed = 0.0;
    if (water != 0u) {
        crossed = water_crossed(water, on_hyperboloid(world_point));
    }
    if (crossed > 0.0) {
        vec3 kept = kept_over(water, crossed, 1.0);
        vec3 inside = water_glow(water);
        if (water_eye == water) {
            leaving = leaving * kept + inside * (vec3(1.0) - kept);
            lit = seen_color(leaving);
        } else {
            leaving = (leaving - inside) * kept;
            lit = seen_signed(leaving);
        }
    }
    if (lens_count > 0u) {
        uint material = layer_here() + FIRST_SOLID_MATERIAL;
        if (is_lens_only(material) && !is_lens_revealed(material, world_point)) {
            discard;
        }
        lit = seen_through_lenses(leaving, world_point);
    }
    if (sight_seed.w > 0.0) {
        lit = seen_with_sight(lit);
    }
    color = vec4(lit, glowing * (1.0 - sight_seed.w));
}

void main() {
    uint pass = uint(clearing);
    through = vec4(0.0);
    if (pass == CLEAR_SOLID) {
        draw_solid();
    } else {
#if !defined(GL_ES)
        gl_SampleMask[0] = gl_SampleMaskIn[0];
#endif
        color = crossing_water(pass);
        if (water_side > 0.0) {
            through = color;
        }
    }
    write_depth();
}
