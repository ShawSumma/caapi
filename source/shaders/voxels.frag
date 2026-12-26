#version 450

#include "target.h"
#include "common.h"
#include "scene.h"
#include "depth.h"
#include "srgb.h"
#include "lens.h"
#include "dither.h"
#include "air.h"
#include "water.h"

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
const float SURFACE_SLACK = -0.02;
const float FRESNEL_POWER = 5.0;
const float GRAIN_TEXEL = 1.0 / 17.0;
const float TEXELS_PER_BLOCK = 16.0;
const vec4 RIPPLE_HEIGHTS = vec4(0.0, 0.0, 0.005, 0.014);
const vec4 RIPPLE_PHASES = vec4(0.0, 0.0, 3.0, 4.0);
const vec4 RIPPLE_RATES = vec4(0.0, 0.0, 2.3, 1.4);
const float CHUNK_CELLS = 12.0;
const vec2 WAVER_RATES = vec2(0.5, -0.35);
const vec2 WAVER_NOISE = vec2(0.5, 0.7);
const float WAVER_ROUND = 0.03;
const float WAVER_MEAN = 0.18;
const float WAVER_STRENGTH = 0.55;
const float ATLAS_TEXELS = 256.0;
const float WINDOWS_PER_SIDE = 16.0;
const float WINDOW_SLACK = 1e-3;
const float TURNED_GLOW = 2.0;
const float SIGN_GLOW = 4.0;
const float SIGN_SLOTS = 64.0;
const uint NOISE_PATTERN_BITS = 3u;
const uint NOISE_WEIGHT_BITS = 6u;
const float NOISE_WEIGHT_STEP = 1.0 / 16.0;
const uint PATTERN_CLOUDY = 0u;
const uint PATTERN_SPECKLED = 1u;
const uint PATTERN_VEINED = 2u;
const uint PATTERN_PITTED = 3u;
const uint PATTERN_LAYERED = 4u;
const uint PATTERN_STREAKED = 5u;
const float SPARSE_GAIN = 2.6;
const float STREAK_GAIN = 1.8;
const float FLECK_FROM = 0.3;
const float FLECK_TO = 0.45;
const float VEIN_HALF = 0.16;
const float VEIN_MEAN = 0.2;
const float PIT_FROM = -0.2;
const float PIT_TO = -0.6;
const float PIT_MEAN = 0.2;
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
STAGE_LINK(5) in vec4 recolor;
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
#if !defined(SHEEN)
layout(location = 1) out vec4 through;
#endif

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

vec4 streaks_along(vec2 middle, vec2 across, float widened) {
    vec4 near = vec4(
        grain_at(middle * (1.0 - across), grain_scales.x, widened).x,
        grain_at(middle * (1.0 - across), grain_scales.y, widened).y,
        grain_at(middle * (1.0 - across), grain_scales.z, widened).z,
        grain_at(middle * (1.0 - across), grain_scales.w, widened).w
    );
    vec2 far_edge = across * (0.5 + TEXELS_PER_BLOCK) * GRAIN_TEXEL;
    vec4 far = vec4(
        grain_at(middle * (1.0 - across) + far_edge, grain_scales.x, widened).x,
        grain_at(middle * (1.0 - across) + far_edge, grain_scales.y, widened).y,
        grain_at(middle * (1.0 - across) + far_edge, grain_scales.z, widened).z,
        grain_at(middle * (1.0 - across) + far_edge, grain_scales.w, widened).w
    );
    return mix(near, far, dot(face_uv, across)) * 2.0 - 1.0;
}

bool is_across_upright() {
    return mod(glowing, SIGN_GLOW) >= TURNED_GLOW;
}

float glow_here() {
    return mod(glowing, TURNED_GLOW);
}

vec3 finish_tint() {
    uint finish = uint(glowing / SIGN_GLOW);
    if (finish >= FINISHES_FROM) {
        finish -= FINISHES_FROM;
        return make_tints[finish & (MAKE_SLOTS - 1u)].rgb * dye_tints[finish >> MAKE_BITS].rgb;
    } else {
        return vec3(1.0);
    }
}

vec3 drawn_from(vec2 spot) {
    float sign_here = floor(glowing / SIGN_GLOW);
    if (sign_here > 0.0 && sign_here < float(FINISHES_FROM)) {
        return vec3(spot, float(textureSize(textures, 0).z) - SIGN_SLOTS + sign_here - 1.0);
    } else {
        return vec3(spot, texcoords.z);
    }
}

vec4 flecks_in(vec4 noise) {
    return smoothstep(vec4(FLECK_FROM), vec4(FLECK_TO), noise) - smoothstep(vec4(FLECK_FROM), vec4(FLECK_TO), -noise);
}

float grain_shade(float bias) {
    uint noise = word_of(noises[layer_here() / 4u], layer_here() % 4u);
    uint pattern = noise & ((1u << NOISE_PATTERN_BITS) - 1u);
    uint weights = noise >> NOISE_PATTERN_BITS;
    uint most = (1u << NOISE_WEIGHT_BITS) - 1u;
    vec4 gains = grain_gains * NOISE_WEIGHT_STEP * vec4(
        float(weights & most),
        float((weights >> NOISE_WEIGHT_BITS) & most),
        float((weights >> (2u * NOISE_WEIGHT_BITS)) & most),
        float((weights >> (3u * NOISE_WEIGHT_BITS)) & most)
    );
    float widened = exp2(bias);
    float seen = 1.0 - smoothstep(1.0, 4.0, TEXELS_PER_BLOCK * widened * max(fwidth(face_uv.x), fwidth(face_uv.y)));
    if (pattern == PATTERN_SPECKLED) {
        return SPARSE_GAIN * dot(gains, flecks_in(grain_octaves(bias)));
    } else if (pattern == PATTERN_VEINED) {
        return SPARSE_GAIN * seen * dot(gains, vec4(VEIN_MEAN) - (1.0 - smoothstep(vec4(0.0), vec4(VEIN_HALF), abs(grain_octaves(bias)))));
    } else if (pattern == PATTERN_PITTED) {
        return SPARSE_GAIN * seen * dot(gains, vec4(PIT_MEAN) - smoothstep(vec4(-PIT_FROM), vec4(-PIT_TO), -grain_octaves(bias)));
    } else if (pattern == PATTERN_LAYERED || pattern == PATTERN_STREAKED) {
        vec2 across = vec2(1.0, 0.0);
        if (is_across_upright() == (pattern == PATTERN_LAYERED)) {
            across = vec2(0.0, 1.0);
        }
        return STREAK_GAIN * dot(gains, streaks_along(subpixel_middle(), across, widened));
    } else {
        return dot(gains, grain_octaves(bias));
    }
}

vec3 surface_at(vec3 flat_color, float amplitude, float bias) {
    return decoded(clamp(encoded(flat_color) * (1.0 + amplitude * grain_shade(bias)), 0.0, 1.0));
}

vec2 sharp_spot() {
    vec2 texel = texcoords.xy * ATLAS_TEXELS;
    vec2 low = floor(texel - 0.5);
    vec2 widths = max(fwidth(texel), vec2(LEAST_SEEN));
    vec2 sharp = low + 0.5 + clamp((texel - 0.5 - low - 0.5) / min(widths, vec2(1.0)) + 0.5, 0.0, 1.0);
    vec2 window = vec2(float(uint(grain_tile.z) % uint(WINDOWS_PER_SIDE)), float(uint(grain_tile.z) / uint(WINDOWS_PER_SIDE)));
    if (distance(texcoords.xy * WINDOWS_PER_SIDE, window + face_uv) < WINDOW_SLACK) {
        sharp = clamp(sharp, window * TEXELS_PER_BLOCK + 0.5, (window + 1.0) * TEXELS_PER_BLOCK - 0.5);
    }
    return sharp / ATLAS_TEXELS;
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

vec3 kept_over(uint slot, float crossed) {
    return exp(-absorption_of(slot).rgb * crossed);
}

bool is_submerged() {
    return water != 0u && recolor.w < SURFACE_SLACK;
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

vec3 grid_here() {
    uint axis = uint(round(fract(sight_seed.x) / AXIS_SEED));
    float size = 1.0;
    if (exposed != 0u) {
        size = 2.0;
    }
    vec3 corner = vec3(step_along((axis + 1u) % 3u)) * face_uv.x + vec3(step_along((axis + 2u) % 3u)) * face_uv.y;
    return sight_seed.xyz - float(axis) * AXIS_SEED + corner * size;
}

float paired(vec3 waves) {
    return waves.x * waves.y + waves.y * waves.z + waves.z * waves.x;
}

float summed(vec3 waves) {
    return waves.x + waves.y + waves.z;
}

float wavering() {
    vec3 at = PI / CHUNK_CELLS * grid_here();
    vec2 bent = vec2(
        1.9 * paired(cos(3.0 * at)) + 1.3 * summed(cos(2.0 * at)) + 0.8 * paired(cos(5.0 * at)),
        1.7 * paired(cos(4.0 * at)) + 1.5 * summed(cos(3.0 * at)) + 0.9 * summed(cos(6.0 * at))
    );
    vec2 waves = sin(bent + WAVER_NOISE * noise_beside(vec2(0.0)).w + WAVER_RATES * warp_seconds);
    vec2 lines = 1.0 - sqrt(waves * waves + WAVER_ROUND * WAVER_ROUND);
    float bright = 0.5 * (lines.x + lines.y);
    return 1.0 + WAVER_STRENGTH * (bright * bright - WAVER_MEAN);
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

#if defined(SHEEN)
#if defined(GL_ES)
    uniform sampler2D through_input;
    #define LOAD_THROUGH texelFetch(through_input, ivec2(gl_FragCoord.xy), 0)
#else
    layout(input_attachment_index = 0, set = 0, binding = 2) uniform subpassInputMS through_input;
    #define LOAD_THROUGH subpassLoad(through_input, max(findLSB(gl_SampleMaskIn[0]), 0))
#endif

vec4 water_sheen() {
    vec4 at = on_hyperboloid(world_point);
    vec4 toward = toward_eye(at);
    vec4 still = sea_normal(at, face_normal);
    vec2 slope = ripple_slope();
    vec4 normal = (still - slope.x * across_face - slope.y * along_face) / sqrt(1.0 + dot(slope, slope));
    float facing = minkowski(toward, normal);
    float reflected = reflected_share(water, facing, water_side);
    vec3 glow = seen_color(water_glow(water));
    if (water_side > 0.0) {
        return vec4(glow * (vec3(1.0) - seen_share(kept_over(water, water_crossed(water, at))) * (1.0 - reflected)), 1.0 - reflected);
    } else {
        vec4 bounced = 2.0 * facing * normal - toward;
        float leaving = minkowski(bounced, still);
        if (leaving * minkowski(toward, still) < 0.0) {
            bounced -= 2.0 * leaving * still;
        }
        vec3 sky = sky_along(at, bounced);
        return vec4((1.0 - reflected) * glow * (vec3(1.0) - share_through(LOAD_THROUGH)) + reflected * seen_color(sky), 1.0 - reflected);
    }
}
#else
vec4 water_passed() {
    float crossed = water_crossed(water, on_hyperboloid(world_point));
    return water_side * vec4(absorption_of(water).rgb * crossed, 1.0);
}

void draw_solid() {
    vec4 texel = textureGrad(textures, drawn_from(sharp_spot()), dFdx(texcoords.xy), dFdy(texcoords.xy));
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
    vec3 tint = finish_tint();
    vec3 surface = surface_at(flat_color * tint, amplitude, 0.0);
    if (texture_sharpen != 0.0) {
        vec3 coarse = surface_at(texture(textures, drawn_from(texcoords.xy), texture_sharpen_scale).rgb * tint, amplitude, texture_sharpen_scale);
        surface = max(surface + texture_sharpen * (surface - coarse), vec3(0.0));
    }
    surface = max(surface + recolor.rgb, vec3(0.0));
    if (is_faceted()) {
        surface = cut_color(surface);
    }
    vec3 falling = light;
    if (is_submerged()) {
        falling *= wavering();
    }
    vec3 arriving = mix(falling, vec3(1.0), glow_here());
    vec3 leaving = drawn_in_dark(surface * arriving, arriving);
    through = vec4(0.0, 0.0, 0.0, SOLID_BALANCE);
    if (is_submerged()) {
        float crossed = water_crossed(water, on_hyperboloid(world_point));
        if (water_eye == water) {
            vec3 kept = kept_over(water, crossed);
            leaving = leaving * kept + water_glow(water) * (vec3(1.0) - kept);
        } else {
            through.rgb = absorption_of(water).rgb * crossed;
        }
    }
    vec3 lit = seen_color(leaving);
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
    color = vec4(lit, glow_here() * (1.0 - sight_seed.w));
}
#endif

void main() {
#if defined(SHEEN)
    if (water_side > 0.0 && water_eye != water) {
        discard;
    }
    color = water_sheen();
#else
    if (uint(clearing) == CLEAR_SOLID) {
        draw_solid();
    } else {
#if !defined(GL_ES)
        gl_SampleMask[0] = gl_SampleMaskIn[0];
#endif
        color = vec4(0.0);
        through = water_passed();
    }
#endif
    write_depth();
}
