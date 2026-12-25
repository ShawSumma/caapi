#if !defined(WATER_H)
#define WATER_H

#include "common.h"

const float LEAST_SEEN = 1e-6;
const float SOLID_BALANCE = 64.0;
const float LEFT_OPEN = -0.5;

vec3 seen_share(vec3 kept) {
    return seen_color(kept) / max(seen_color(vec3(1.0)), vec3(LEAST_SEEN));
}

vec3 share_through(vec4 crossed) {
    if (crossed.w < LEFT_OPEN) {
        return vec3(0.0);
    } else {
        return seen_share(exp(-max(crossed.rgb, vec3(0.0))));
    }
}

#endif
