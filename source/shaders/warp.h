#if !defined(WARP_H)
#define WARP_H

#include "common.h"

vec4 warped(vec4 camera_point) {
    float reach = length(camera_point.xyz);
    if (warp_strength == 0.0 || reach == 0.0) {
        return camera_point;
    } else {
        vec3 direction = camera_point.xyz / reach;
        float off_axis = length(direction.xy);
        vec2 sway = vec2(sin(warp_frequency * direction.y + warp_seconds * warp_rate_up), sin(warp_frequency * direction.x - warp_seconds * warp_rate_across));
        vec3 moved = normalize(direction + vec3(sway * (warp_strength * off_axis), 0.0));
        return vec4(moved * reach, camera_point.w);
    }
}

#endif
