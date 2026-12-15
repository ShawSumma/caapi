#if !defined(AIR_H)
#define AIR_H

#include "common.h"

const uint MOST_AIR_CROSSINGS = 4u;
const float LEAST_LEAD = 1e-30;
const uint AIR_FACING_SAMPLES = 8u;
const uint AIR_LEVELS = 12u;
const float AIR_ABOVE = 0.5;
const float AIR_SHELL = 1.5;
const uint AIR_SURFACE_LEVEL = 2u;
const float AIR_NO_CEILING = 1e30;
const float AIR_NO_ENTRY = 1e4;

float air_height(float along, float rising, float time) {
    return along * cosh(time) + rising * sinh(time);
}

uint air_crossings(float along, float rising, float level, inout float times[4], uint count) {
    float lead = along + rising;
    float trail = along - rising;
    float square = level * level - along * along + rising * rising;
    uint found = count;
    if (abs(lead) < LEAST_LEAD) {
        if (level != 0.0 && trail / (2.0 * level) > 1.0) {
            times[found] = log(trail / (2.0 * level));
            found += 1u;
        }
    } else if (!(square < 0.0)) {
        float kept = level + sqrt(square);
        if (level < 0.0) {
            kept = level - sqrt(square);
        }
        float first = kept / lead;
        if (first > 1.0) {
            times[found] = log(first);
            found += 1u;
        }
        if (kept != 0.0 && trail / kept > 1.0) {
            times[found] = log(trail / kept);
            found += 1u;
        }
    }
    return found;
}

uint air_cuts(float along, float rising, float bottom, float top, out float cuts[5]) {
    float found[4];
    uint count = air_crossings(along, rising, bottom, found, 0u);
    count = air_crossings(along, rising, top, found, count);
    cuts[0] = 0.0;
    for (uint index = 0u; index < count; index++) {
        uint at = index + 1u;
        while (at > 1u && cuts[at - 1u] > found[index]) {
            cuts[at] = cuts[at - 1u];
            at -= 1u;
        }
        cuts[at] = found[index];
    }
    return count;
}

float air_entry(float along, float rising, float bottom, float top) {
    float cuts[5];
    uint count = air_cuts(along, rising, bottom, top, cuts);
    float entry = AIR_NO_ENTRY;
    for (uint index = 0u; index < count; index++) {
        float middle = air_height(along, rising, 0.5 * (cuts[index] + cuts[index + 1u]));
        if (entry == AIR_NO_ENTRY && !(middle < bottom) && !(middle > top)) {
            entry = cuts[index];
        }
    }
    return entry;
}

float air_path(float along, float rising, float bottom, float top) {
    float cuts[5];
    uint count = air_cuts(along, rising, bottom, top, cuts);
    float inside = 0.0;
    for (uint index = 0u; index < count; index++) {
        float middle = air_height(along, rising, 0.5 * (cuts[index] + cuts[index + 1u]));
        if (!(middle < bottom) && !(middle > top)) {
            inside += cuts[index + 1u] - cuts[index];
        }
    }
    return inside;
}

bool is_shell_air(uint index) {
    return air_bounds[index].z > AIR_SHELL;
}

float air_level(uint index, float over) {
    if (is_shell_air(index)) {
        return -acosh(max(-over, 1.0));
    }
    return asinh(over);
}

bool is_ground_air(uint index) {
    return air_bounds[index].z > AIR_ABOVE && air_bounds[index].z < AIR_SHELL;
}

float air_share(uint index, vec4 at, float over) {
    if (!is_ground_air(index)) {
        return 1.0;
    }
    if (over < 0.0) {
        return 0.0;
    }
    float height = asinh(over);
    float ceiling = AIR_NO_CEILING;
    for (uint other = 0u; other < air_count; other++) {
        if (other != index && !is_shell_air(other)) {
            float apart = asinh(minkowski(air_normals[other], at));
            if (abs(apart) <= height) {
                return 0.0;
            }
            if (apart < 0.0) {
                ceiling = min(ceiling, -apart);
            }
        }
    }
    float bottom = asinh(air_bounds[index].x);
    float top = asinh(air_bounds[index].y);
    return clamp((min(top, 0.5 * (height + ceiling)) - bottom) / (top - bottom), 0.0, 1.0);
}

vec3 air_irradiance(vec4 point, vec4 plane) {
    vec4 facing = plane / sqrt(max(dot(plane.xyz, plane.xyz) - plane.w * plane.w, LEAST_LEAD));
    if (dot(facing, eye) < 0.0) {
        facing = -facing;
    }
    vec4 at = point / sqrt(max(-minkowski(point, point), LEAST_LEAD));
    vec3 made = vec3(0.0);
    for (uint index = 0u; index < air_count; index++) {
        vec4 normal = air_normals[index];
        float over = minkowski(normal, at);
        float share = air_share(index, at, over);
        if (share > 0.0) {
            vec4 up = normal + at * over;
            up = up / sqrt(max(minkowski(up, up), LEAST_LEAD));
            float tilt = acos(clamp(dot(facing, up), -1.0, 1.0)) / radians(180.0) * float(AIR_FACING_SAMPLES - 1u);
            uint below = min(uint(tilt), AIR_FACING_SAMPLES - 2u);
            float surface = air_bounds[index].w;
            float high = 2.0 * air_level(index, air_bounds[index].y) - air_level(index, air_bounds[index].x);
            float step = (high - surface) / float(AIR_LEVELS - 1u - AIR_SURFACE_LEVEL);
            float low = surface - float(AIR_SURFACE_LEVEL) * step;
            float place = max((air_level(index, over) - low) / step, 0.0);
            uint lower = min(uint(place), AIR_LEVELS - 2u);
            uint first = (index * AIR_LEVELS + lower) * AIR_FACING_SAMPLES + below;
            uint second = first + AIR_FACING_SAMPLES;
            vec3 under = mix(air_facing[first].rgb, air_facing[first + 1u].rgb, tilt - float(below));
            vec3 over_level = mix(air_facing[second].rgb, air_facing[second + 1u].rgb, tilt - float(below));
            float between = place - float(lower);
            vec3 level_light = mix(under, over_level, min(between, 1.0));
            if (!is_shell_air(index) && low + float(lower) * step >= air_level(index, air_bounds[index].y)) {
                vec3 decaying = under * pow(max(over_level, vec3(LEAST_LEAD)) / max(under, vec3(LEAST_LEAD)), vec3(between));
                level_light = mix(level_light, decaying, vec3(greaterThan(min(under, over_level), vec3(0.0))));
            }
            made += share * level_light;
        }
    }
    return made * air_white.rgb;
}

#endif
