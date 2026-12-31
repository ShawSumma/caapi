#version 450

#include "target.h"
#include "common.h"
#include "scene.h"
#include "depth.h"
#include "srgb.h"
#include "hash.h"
#include "lens.h"
#include "dither.h"
#include "air.h"
#include "water.h"

const float CLEAR_ALPHA = 0.5;
const float GRAIN_ALPHA_SPAN = 127.0;
const float BYTE_MOST = 255.0;
const int LAST_MIP = 8;
const float SEED_STEPS = 256.0;
const float CELL_SEED = 7.0;
const uint FIRST_SOLID_MATERIAL = 1u;
const float HAZE_CLEAR = 0.5;
const int SCENE_SAMPLES = 4;
const uint EXPOSED_COLUMNS = 4u;
const uint EXPOSED_PER_WORD = 2u;
const uint EXPOSED_BITS = 16u;
const uint EXPOSED_MASK = 0xFFFFu;
const uint DYE_SHIFT = 8u;
const uint MAKE_MASK = 0xFFu;
const uint CLEAR_SOLID = 0u;
const float SURFACE_SLACK = -0.02;
const float FRESNEL_POWER = 5.0;
const float GRAIN_TEXEL = 1.0 / 17.0;
const float TEXELS_PER_BLOCK = 16.0;
const vec2 RIPPLE_HEIGHTS = vec2(0.012, 0.006);
const vec2 RIPPLE_RATES = vec2(1.4, 2.3);
const float RIPPLES_FADE_FROM = 0.2;
const float RIPPLES_FADE_TO = 0.8;
const float CHUNK_CELLS = 12.0;
const vec2 WAVER_RATES = vec2(0.5, -0.35);
const float WAVER_ROUND = 0.03;
const float WAVER_MEAN = 0.18;
const float WAVER_STRENGTH = 0.55;
const float ATLAS_TEXELS = 256.0;
const float WINDOWS_PER_SIDE = 16.0;
const float WINDOW_SLACK = 1e-3;
const float TURNED_GLOW = 2.0;
const float LEVEL_GLOW = 4.0;
const uint NOISE_PATTERN_BITS = 3u;
const uint NOISE_WEIGHT_BITS = 6u;
const float NOISE_WEIGHT_STEP = 1.0 / 16.0;
const uint PATTERN_CLOUDY = 0u;
const uint PATTERN_SPECKLED = 1u;
const uint PATTERN_VEINED = 2u;
const uint PATTERN_PITTED = 3u;
const uint PATTERN_LAYERED = 4u;
const uint PATTERN_STREAKED = 5u;
const uint PATTERN_PLANKED = 6u;
const uint PATTERN_BARKED = 7u;
const uint GROWN_MASK = 3u;
const uint GROWN_UNKNOWN = 3u;
const float BOARDS_PER_BLOCK = 4.0;
const float BOARD_BLOCKS = 2.0;
const float BOARD_TONE = 1.0;
const float SEAM_DARK = 2.0;
const float SPARSE_GAIN = 2.6;
const float FLECK_GAIN = 0.9;
const float STREAK_GAIN = 0.85;
const float STREAK_BLOCKS = 1.0;
const float LONG_STREAK_BLOCKS = 3.0;
const float FLECK_FROM = 0.0;
const float FLECK_TO = 0.5;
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
STAGE_LINK(8) flat in uvec2 exposed;
STAGE_LINK(9) flat in uvec3 water_sign_finish;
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
BOUND(1, 5) uniform sampler2DArray sign_textures;

float hashed(vec3 seed) {
    return lattice_roll(ivec3(round(seed * SEED_STEPS)), 0u);
}

uint layer_here() {
    return uint(round(texcoords.z));
}

uint water_here() {
    return water_sign_finish.x;
}

bool is_hazy() {
    return is_shown(layer_here() + FIRST_SOLID_MATERIAL, SHOWN_HAZY);
}

bool is_faceted() {
    return is_shown(layer_here() + FIRST_SOLID_MATERIAL, SHOWN_FACETED);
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

struct Slopes {
    vec2 right;
    vec2 down;
};

Slopes slopes_here() {
    return Slopes(dFdx(face_uv), dFdy(face_uv));
}

uint face_axis() {
    return uint(round(fract(sight_seed.x) / AXIS_SEED));
}

float face_blocks() {
    if (exposed != uvec2(0u)) {
        return 2.0;
    } else {
        return 1.0;
    }
}

vec4 grain_at(vec2 middle, float scale, float widened, Slopes slopes) {
    float stretch = TEXELS_PER_BLOCK * GRAIN_TEXEL * scale * widened;
    return textureGrad(grain_noise, vec3(middle * scale, grain_tile.z), slopes.right * stretch, slopes.down * stretch);
}

vec4 grain_octaves(vec2 across, float widened, Slopes slopes) {
    vec2 middle = grain_spot(across);
    if (grain_scales == vec4(1.0)) {
        return grain_at(middle, 1.0, widened, slopes) * 2.0 - 1.0;
    } else {
        vec4 made = vec4(
            grain_at(middle, grain_scales.x, widened, slopes).x,
            grain_at(middle, grain_scales.y, widened, slopes).y,
            grain_at(middle, grain_scales.z, widened, slopes).z,
            grain_at(middle, grain_scales.w, widened, slopes).w
        );
        return made * 2.0 - 1.0;
    }
}

bool is_across_upright() {
    return mod(glowing, LEVEL_GLOW) >= TURNED_GLOW;
}

bool is_level() {
    return glowing >= LEVEL_GLOW;
}

float tone_at(vec3 key) {
    return 2.0 * hashed(key) - 1.0;
}

float streak_tone(float line, float along, float depth, float pixels) {
    float whole = max(round(pixels), 1.0);
    float shift = floor(hashed(vec3(line, depth, whole)) * whole);
    return tone_at(vec3(line, floor((along + shift) / whole), depth + whole * CELL_SEED));
}

float board_shade(float line, float along, float depth, float blocks_line, float blocks_along) {
    float width = max(floor(blocks_line / BOARDS_PER_BLOCK), 1.0);
    float board = floor(line / width);
    float whole = BOARD_BLOCKS * blocks_along;
    float start = along + floor(hashed(vec3(board, depth, whole)) * whole);
    float shade = BOARD_TONE * tone_at(vec3(board, floor(start / whole), depth));
    if (width > 1.0 && mod(line, width) >= width - 1.0) {
        shade -= SEAM_DARK;
    }
    return shade;
}

float lined_shade(uint pattern, vec4 gains, vec2 counts, vec2 pixel) {
    uint axis = face_axis();
    vec3 corner = sight_seed.xyz - float(axis) * AXIS_SEED;
    float depth = round(corner[axis]);
    vec2 per_block = counts / face_blocks();
    vec2 place = round(vec2(corner[(axis + 1u) % 3u], corner[(axis + 2u) % 3u])) * per_block + pixel;
    float speck = tone_at(vec3(place, depth));
    uint grown = uint(grain_tile.z) & GROWN_MASK;
    bool is_ended = pattern == PATTERN_BARKED && is_level();
    bool is_run_across = is_across_upright() == (pattern == PATTERN_STREAKED || pattern == PATTERN_BARKED);
    if (pattern == PATTERN_BARKED && grown != GROWN_UNKNOWN) {
        is_ended = grown == axis;
        is_run_across = grown == (axis + 1u) % 3u;
    }
    float line = place.x;
    float along = place.y;
    vec2 blocks = per_block;
    if (is_run_across) {
        line = place.y;
        along = place.x;
        blocks = per_block.yx;
    }
    if (is_ended) {
        return STREAK_GAIN * (gains.x + gains.y) * speck;
    } else if (pattern == PATTERN_LAYERED) {
        if (is_level()) {
            line = depth * blocks.x;
        }
        float stone = float(layer_here());
        return STREAK_GAIN * dot(gains, vec4(
            speck,
            tone_at(vec3(line, 0.0, stone)),
            tone_at(vec3(floor(line / 2.0), 1.0, stone)),
            tone_at(vec3(floor(line / blocks.x), 2.0, stone))
        ));
    } else {
        float shade = STREAK_GAIN * dot(gains, vec4(
            speck,
            streak_tone(line, along, depth, STREAK_BLOCKS * blocks.y / grain_scales.y),
            streak_tone(line, along, depth, LONG_STREAK_BLOCKS * blocks.y / grain_scales.z),
            tone_at(vec3(floor(line / 2.0), 3.0, depth))
        ));
        if (pattern == PATTERN_PLANKED) {
            shade += board_shade(line, along, depth, blocks.x, blocks.y);
        }
        return shade;
    }
}

float glow_here() {
    return mod(glowing, TURNED_GLOW);
}

Tint finish_tint() {
    uint finish = water_sign_finish.z;
    if (finish != 0u) {
        Tint make = tint_at(makes_from, finish & MAKE_MASK);
        Tint dye = tint_at(dyes_from, finish >> DYE_SHIFT);
        return Tint(make.seen * dye.seen, make.beyond * dye.beyond);
    } else {
        return Tint(vec3(1.0), vec2(1.0));
    }
}

vec4 drawn_at(vec2 spot, float widened) {
    vec2 right = widened * dFdx(texcoords.xy);
    vec2 down = widened * dFdy(texcoords.xy);
    uint sign_here = water_sign_finish.y;
    if (sign_here != 0u) {
        return textureGrad(sign_textures, vec3(spot, float(sign_here) - 1.0), right, down);
    } else {
        return textureGrad(textures, vec3(spot, texcoords.z), right, down);
    }
}

vec4 flecks_in(vec4 noise) {
    return smoothstep(vec4(FLECK_FROM), vec4(FLECK_TO), noise) - smoothstep(vec4(FLECK_FROM), vec4(FLECK_TO), -noise);
}

float noise_shade(uint pattern, vec4 gains, vec2 across, float widened, float seen, Slopes slopes) {
    vec4 noise = grain_octaves(across, widened, slopes);
    if (pattern == PATTERN_SPECKLED) {
        return FLECK_GAIN * dot(gains, flecks_in(noise));
    } else if (pattern == PATTERN_VEINED) {
        return SPARSE_GAIN * seen * dot(gains, vec4(VEIN_MEAN) - (1.0 - smoothstep(vec4(0.0), vec4(VEIN_HALF), abs(noise))));
    } else if (pattern == PATTERN_PITTED) {
        return SPARSE_GAIN * seen * dot(gains, vec4(PIT_MEAN) - smoothstep(vec4(-PIT_FROM), vec4(-PIT_TO), -noise));
    } else {
        return dot(gains, noise);
    }
}

float grain_shade(float bias) {
    uint noise = material_noise(layer_here() + FIRST_SOLID_MATERIAL);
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
    Slopes slopes = slopes_here();
    vec2 spread = abs(slopes.right) + abs(slopes.down);
    float seen = 1.0 - smoothstep(1.0, 4.0, TEXELS_PER_BLOCK * widened * max(spread.x, spread.y));
    bool is_lined = pattern >= PATTERN_LAYERED;
    vec2 counts = grain_tile.xy;
    if (counts.x == 0.0 && is_lined) {
        counts = vec2(TEXELS_PER_BLOCK * face_blocks());
    }
    vec2 widths = spread * counts;
    float width = max(widths.x, widths.y);
    if (!is_lined && (counts.x == 0.0 || width >= 1.0)) {
        return noise_shade(pattern, gains, face_uv, widened, seen, slopes);
    }
    vec2 at = face_uv * counts - 0.5;
    vec2 low = floor(at);
    vec2 beyond = clamp((at - low - 0.5) / max(widths, vec2(LEAST_SEEN)) + 0.5, 0.0, 1.0);
    float shade = 0.0;
    for (int place = 0; place < 4; place += 1) {
        vec2 step_on = vec2(float(place & 1), float(place >> 1));
        vec2 shares = mix(1.0 - beyond, beyond, step_on);
        float share = shares.x * shares.y;
        if (share > 0.0) {
            vec2 pixel = clamp(low + step_on, vec2(0.0), counts - 1.0);
            if (is_lined) {
                shade += share * lined_shade(pattern, gains, counts, pixel);
            } else {
                shade += share * noise_shade(pattern, gains, (pixel + 0.5) / counts, widened, seen, slopes);
            }
        }
    }
    if (is_lined) {
        shade *= 1.0 - smoothstep(1.0, 3.0, widened * width);
    }
    return shade;
}

vec3 surface_at(vec3 flat_color, float amplitude, float bias) {
    vec3 plain = encoded(flat_color);
    float shade = amplitude * grain_shade(bias);
    if (shade < 0.0) {
        return decoded(max(plain + dot(plain, LUMA) * shade, vec3(0.0)));
    } else {
        float brightest = max(max(plain.r, plain.g), max(plain.b, LEAST_SEEN));
        return decoded(clamp(plain * min(1.0 + shade, max(1.0 / brightest, 1.0)), 0.0, 1.0));
    }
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
    return liquid_absorption(slot);
}

vec3 water_glow(uint slot) {
    return liquid_color(slot).rgb * light;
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
    return water_here() != 0u && recolor.w < SURFACE_SLACK;
}

float reflected_share(uint slot, float facing, float side) {
    float cosine = min(abs(facing), 1.0);
    float index = liquid_color(slot).w;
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

vec3 grid_here() {
    uint axis = face_axis();
    vec3 corner = vec3(step_along((axis + 1u) % 3u)) * face_uv.x + vec3(step_along((axis + 2u) % 3u)) * face_uv.y;
    return sight_seed.xyz - float(axis) * AXIS_SEED + corner * face_blocks();
}

float paired(vec3 waves) {
    return waves.x * waves.y + waves.y * waves.z + waves.z * waves.x;
}

float summed(vec3 waves) {
    return waves.x + waves.y + waves.z;
}

vec3 wave_slope(vec3 at, float slow, float quick, float swing) {
    vec3 broad = cos(slow * at);
    vec3 fine = cos(quick * at);
    float phase = 2.0 * summed(broad) + 1.5 * paired(fine) + swing;
    vec3 rising = -2.0 * slow * sin(slow * at) - 1.5 * quick * sin(quick * at) * (vec3(summed(fine)) - fine);
    return cos(phase) * rising;
}

vec2 ripple_slope(Slopes slopes) {
    vec3 at = PI / CHUNK_CELLS * grid_here();
    vec3 slope = RIPPLE_HEIGHTS.x * wave_slope(at, 4.0, 7.0, RIPPLE_RATES.x * warp_seconds) + RIPPLE_HEIGHTS.y * wave_slope(at, 6.0, 11.0, RIPPLE_RATES.y * warp_seconds);
    vec2 spread = face_blocks() * (abs(slopes.right) + abs(slopes.down));
    float seen = 1.0 - smoothstep(RIPPLES_FADE_FROM, RIPPLES_FADE_TO, max(spread.x, spread.y));
    uint axis = face_axis();
    return seen * PI / CHUNK_CELLS * vec2(slope[(axis + 1u) % 3u], slope[(axis + 2u) % 3u]);
}

float wavering() {
    vec3 at = PI / CHUNK_CELLS * grid_here();
    vec2 bent = vec2(
        1.9 * paired(cos(3.0 * at)) + 1.3 * summed(cos(2.0 * at)) + 0.8 * paired(cos(5.0 * at)),
        1.7 * paired(cos(4.0 * at)) + 1.5 * summed(cos(3.0 * at)) + 0.9 * summed(cos(6.0 * at))
    );
    vec2 waves = sin(bent + WAVER_RATES * warp_seconds);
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

vec4 laid_along(vec4 way, vec4 still) {
    return way - still * minkowski(way, still);
}

vec4 water_sheen() {
    uint water = water_here();
    vec4 at = on_hyperboloid(world_point);
    vec4 toward = toward_eye(at);
    vec4 still = sea_normal(at, face_normal);
    vec2 slope = ripple_slope(slopes_here());
    vec4 tilted = still - slope.x * laid_along(across_face, still) - slope.y * laid_along(along_face, still);
    vec4 normal = tilted / sqrt(max(minkowski(tilted, tilted), LEAST_LEAD));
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
    uint water = water_here();
    float crossed = water_crossed(water, on_hyperboloid(world_point));
    return water_side * vec4(absorption_of(water).rgb * crossed, 1.0);
}

void draw_solid() {
    vec4 texel = drawn_at(sharp_spot(), 1.0);
#if defined(GL_ES)
    bool is_dropped = texel.a < CLEAR_ALPHA || (is_hazy() && dither_threshold(uvec2(gl_FragCoord.xy)) < HAZE_CLEAR);
#else
    float covered = clamp((texel.a - CLEAR_ALPHA) / max(fwidth(texel.a), 1e-4) + 0.5, 0.0, 1.0);
    if (is_hazy()) {
        covered *= 1.0 - HAZE_CLEAR;
    }
    int kept = int(round(covered * float(SCENE_SAMPLES)));
    bool is_dropped = kept == 0;
    gl_SampleMask[0] = gl_SampleMaskIn[0] & ((1 << kept) - 1);
#endif
    float amplitude = (1.0 - texelFetch(textures, ivec3(0, 0, int(layer_here())), LAST_MIP).a) * BYTE_MOST / GRAIN_ALPHA_SPAN;
    vec3 flat_color = texel.rgb;
    vec2 flat_beyond = material_beyond(layer_here() + FIRST_SOLID_MATERIAL);
    if (exposed != uvec2(0u)) {
        vec3 sum = vec3(0.0);
        vec2 sum_beyond = vec2(0.0);
        float count = 0.0;
        for (uint column = 0u; column < EXPOSED_COLUMNS; column += 1u) {
            uint part = (exposed[column / EXPOSED_PER_WORD] >> (EXPOSED_BITS * (column % EXPOSED_PER_WORD))) & EXPOSED_MASK;
            if (part != 0u) {
                sum += texelFetch(textures, ivec3(0, 0, int(part - FIRST_SOLID_MATERIAL)), LAST_MIP).rgb;
                sum_beyond += material_beyond(part);
                count += 1.0;
            }
        }
        flat_color = sum / count;
        flat_beyond = sum_beyond / count;
    }
    Tint tint = finish_tint();
    vec3 surface = surface_at(flat_color * tint.seen, amplitude, 0.0);
    if (texture_sharpen != 0.0) {
        vec3 coarse = surface_at(drawn_at(texcoords.xy, exp2(texture_sharpen_scale)).rgb * tint.seen,amplitude, texture_sharpen_scale);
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
    float shaded = grey_of(surface) / max(grey_of(flat_color * tint.seen), LEAST_SEEN);
    vec2 beyond = (shaded * tint.beyond * (vec2(grey_of(flat_color)) + flat_beyond) - vec2(grey_of(surface))) * grey_of(arriving);
    through = vec4(0.0, 0.0, 0.0, SOLID_BALANCE);
    if (is_submerged()) {
        uint water = water_here();
        float crossed = water_crossed(water, on_hyperboloid(world_point));
        if (water_eye == water) {
            vec3 kept = kept_over(water, crossed);
            leaving = leaving * kept + water_glow(water) * (vec3(1.0) - kept);
            beyond *= grey_of(kept);
        } else {
            through.rgb = absorption_of(water).rgb * crossed;
        }
    }
    if (is_dropped) {
        discard;
    }
    vec3 lit = seen_beyond(leaving, beyond);
    if (lens_count > 0u) {
        uint material = layer_here() + FIRST_SOLID_MATERIAL;
        if (is_lens_only(material) && !is_lens_revealed(material, world_point)) {
            discard;
        }
        lit = seen_through_lenses(leaving, beyond, world_point);
    }
    if (sight_seed.w > 0.0) {
        lit = seen_with_sight(lit);
    }
    color = vec4(lit, glow_here() * (1.0 - sight_seed.w));
}
#endif

void main() {
#if defined(SHEEN)
    if (water_side > 0.0 && water_eye != water_here()) {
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
