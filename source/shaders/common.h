#if !defined(COMMON_H)
#define COMMON_H

#include "target.h"
#include "pick.h"

const int LENS_CELLS = 16;
const int CELL_FACES = 6;
const int MAP_VECTORS = 7;
const int SET_VECTORS = 2;
const int SPECTRUM_BANDS = 5;
const uint NOISE_VECTORS = 64u;
const uint MAKE_BITS = 5u;
const uint MAKE_SLOTS = 32u;
const uint DYE_SLOTS = 8u;
const uint FINISHES_FROM = 256u;
const uint LIT_PLANES = 64u;
const uint LIT_PER_CHUNK = 8u;
const uint LIT_NONE = 255u;
const uint STAR_FRAMES = 8u;

BOUND(0, 0) uniform Common {
    mat4 seeing;
    mat4 projection;
    mat4 camera_inverse;
    vec4 frustum_planes[5];
    vec4 eye;
    vec4 shape_bands;
    vec4 patch_bands;
    vec4 grain_gains;
    vec4 grain_scales;
    vec4 dark_look;
    vec2 half_tangents;
    float depth_scale;
    float view_parity;
    float cull_sinh_radius;
    float warp_strength;
    float warp_seconds;
    float warp_frequency;
    float warp_rate_up;
    float warp_rate_across;
    float sight;
    float sight_grey;
    float star_odds;
    float star_cells;
    float texture_sharpen;
    float texture_sharpen_scale;
    float flatten_share;
    float up_x;
    float up_y;
    float up_z;
    float corner_power;
    float sought_hue_spread;
    float sought_hue_rate;
    float detail_shown;
    float shape_distance;
    float mark_rim;
    float dark_sight;
    float subpixels;
    uint subpixel_fit;
    float cube_scale;
    uvec4 hazy_materials[2];
    uvec4 clear_materials[2];
    uvec4 faceted_materials[2];
    uvec4 lens_only[SET_VECTORS];
    vec4 body_seeing[SPECTRUM_BANDS];
    vec4 lens_planes[LENS_CELLS * CELL_FACES];
    vec4 lens_maps[LENS_CELLS * MAP_VECTORS];
    uvec4 lens_reveals[LENS_CELLS * SET_VECTORS];
    uvec4 lens_elements[LENS_CELLS / 4];
    uint lens_count;
    mat4 far_from_world;
    vec4 far_directions[16];
    vec4 far_colors[16];
    vec4 far_spreads[16];
    float far_cosh_radius;
    float far_warp;
    float far_warp_frequency;
    float far_warp_gain;
    float far_noise_variance;
    uint far_octaves;
    uint far_regions;
    float far_sub_pixel;
    float far_cell;
    float far_wall_share;
    float far_relief;
    uint far_maze_levels;
    float far_relief_amplitude;
    float far_relief_frequency;
    float far_render_scale;
    float far_wall_aspect;
    vec4 far_floor_color;
    vec4 far_floor_spread;
    vec4 far_stone_color;
    float far_loaded;
    float far_hedge_height;
    vec4 clear_absorptions[7];
    vec4 clear_colors[7];
    uint water_eye;
    vec4 land_normals[8];
    vec4 land_bottoms[8];
    vec4 land_unders[8];
    mat4 land_maps[8];
    vec4 land_map_ranges[8];
    vec4 land_airs[8];
    vec4 land_bands[8];
    vec4 land_deeps[8];
    vec4 land_deep_bands[8];
    vec4 land_vapors[8];
    vec4 land_reaches[8];
    mat4 star_frames[STAR_FRAMES];
    vec4 star_shares[2];
    uvec4 star_seeds[2];
    uvec4 land_waters[2];
    uint land_mapped;
    uint land_map_rings;
    uint land_map_azimuths;
    float land_map_step;
    vec4 lit_normals[LIT_PLANES];
    vec4 lit_airs[LIT_PLANES];
    vec4 lit_deeps[LIT_PLANES];
    vec4 lit_bands[LIT_PLANES];
    uvec4 noises[NOISE_VECTORS];
    vec4 make_tints[MAKE_SLOTS];
    vec4 dye_tints[DYE_SLOTS];
};

vec3 seen_color(vec3 linear) {
    return max(mat3(seeing) * linear, vec3(0.0));
}

#endif
