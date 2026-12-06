#if !defined(COMMON_H)
#define COMMON_H

#include "target.h"
#include "pick.h"

const int LENS_CELLS = 16;
const int CELL_FACES = 6;
const int MAP_VECTORS = 7;
const int SET_VECTORS = 2;
const int SPECTRUM_BANDS = 5;

BOUND(0, 0) uniform Common {
    mat4 seeing;
    mat4 projection;
    mat4 camera_inverse;
    vec4 frustum_planes[5];
    vec4 fog_color;
    vec4 sun;
    vec4 eye;
    vec4 shape_bands;
    vec4 patch_bands;
    vec4 grain_gains;
    vec4 grain_scales;
    vec2 half_tangents;
    float depth_scale;
    float fog_reach;
    float fog_sharpness;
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
    float sun_away;
    float corner_power;
    float sought_hue_spread;
    float sought_hue_rate;
    float detail_shown;
    float shape_distance;
    float mark_rim;
    uvec4 lettered_materials[2];
    uvec4 hazy_materials[2];
    uvec4 clear_materials[2];
    uvec4 lens_only[SET_VECTORS];
    vec4 body_seeing[SPECTRUM_BANDS];
    vec4 lens_planes[LENS_CELLS * CELL_FACES];
    vec4 lens_maps[LENS_CELLS * MAP_VECTORS];
    uvec4 lens_reveals[LENS_CELLS * SET_VECTORS];
    uvec4 lens_elements[LENS_CELLS / 4];
    uint lens_count;
};

vec3 seen_color(vec3 linear) {
    return max(mat3(seeing) * linear, vec3(0.0));
}

#endif
