#if !defined(DAYLIGHT_H)
#define DAYLIGHT_H

#include "common.h"
#include "scene.h"
#include "air.h"
#include "table.h"

const float OPEN_DEPTH = 1.5;
const float GROUND_SHARE = 0.35;
const float HIGH_SHARE = 0.3;
const float DEEP_AROUND = 0.4;

#if defined(GL_ES)
    uint lit_ground(uint index) {
        return word_of(scene_texel(lit_rows_from + index / 4u), index % 4u);
    }
#else
    BOUND(1, 6) readonly restrict buffer LitRows {
        uint lit_rows[];
    };

    uint lit_ground(uint index) {
        return lit_rows[index];
    }
#endif

float light_beneath(float over, float upward) {
    float spread = cosh(clamp(over, 0.0, SKY_FARTHEST));
    return (1.0 - upward) / (spread * spread);
}

float upward_share(float along, vec4 normal, vec4 outward) {
    return 0.5 + 0.5 * clamp(minkowski(normal, outward) / sqrt(1.0 + along * along), -1.0, 1.0);
}

vec3 light_in_deep(vec3 deep, vec2 band, float height, float upward) {
    float above = clamp((band.y - height) / (band.y - band.x), 0.0, 1.0);
    float around = mix(1.0 - above, above, upward);
    return deep * mix(light_beneath(height - band.y, upward), mix(DEEP_AROUND, 1.0, around), clamp(band.y - height, 0.0, 1.0));
}

vec3 light_from(vec3 air, vec2 band, float height, float upward) {
    float under = clamp((band.y - height) / (band.y - band.x), 0.0, 1.0);
    float dip = tanh(max(height, 0.0));
    float buried = tanh(min(height - min(band.x, 0.0) + OPEN_DEPTH, 0.0));
    float sky = mix(upward, 1.0, HIGH_SHARE * dip * dip);
    float land = GROUND_SHARE * (1.0 - upward);
    return air * (under * (1.0 - buried * buried) * min(sky + land, 1.0) + (1.0 - under) * light_beneath(height - band.y, upward));
}

vec3 day_on(uvec2 lit, vec4 point, vec4 outward) {
    if (lit.y == 0u) {
        return vec3(1.0) - DARK_LIGHT;
    }
    float nearest = LAND_NONE;
    for (uint place = 0u; place < lit.y; place++) {
        nearest = min(nearest, abs(asinh(minkowski(lit_normal_of(lit_ground(lit.x + place)), point))));
    }
    vec3 sum = vec3(0.0);
    for (uint place = 0u; place < lit.y; place++) {
        uint plane = lit_ground(lit.x + place);
        vec4 normal = lit_normal_of(plane);
        float along = minkowski(normal, point);
        float height = asinh(along);
        float share = 1.0 - smoothstep(0.0, GROUNDS_BLEND, abs(height) - nearest);
        if (share > 0.0) {
            float upward = upward_share(along, normal, outward);
            vec4 band = lit_band_of(plane);
            if (band.y > band.x) {
                sum += overlapping(share * light_from(lit_air_of(plane).rgb, band.xy, height, upward));
            }
            if (band.w > band.z) {
                sum += overlapping(share * light_in_deep(lit_deep_of(plane).rgb, band.zw, height, upward));
            }
        }
    }
    return overlapped(sum);
}

#endif
