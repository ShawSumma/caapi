#if !defined(SCENE_H)
#define SCENE_H

#include "common.h"

const float SHADE_FACING_SUN = 1.0;
const mat4 LORENTZ_SIGNS = mat4(1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, -1.0);

mat4 motion_inverse(mat4 motion) {
    return LORENTZ_SIGNS * transpose(motion) * LORENTZ_SIGNS;
}

vec4 cross4(vec4 a, vec4 b, vec4 c) {
    return vec4(
        dot(a.yzw, cross(b.yzw, c.yzw)),
        -dot(a.xzw, cross(b.xzw, c.xzw)),
        dot(a.xyw, cross(b.xyw, c.xyw)),
        -dot(a.xyz, cross(b.xyz, c.xyz))
    );
}

float minkowski(vec4 a, vec4 b) {
    return dot(a.xyz, b.xyz) - a.w * b.w;
}

float facing_sun_scaled(vec4 point, vec4 plane, float scale) {
    if (dot(plane, eye) < 0.0) {
        plane = -plane;
    }
    float toward = -minkowski(sun, point);
    if (toward <= 0.0) {
        return 0.0;
    }
    return clamp(dot(plane, sun) * scale / toward, -1.0, 1.0);
}

float facing_sun(vec4 point, vec4 plane) {
    float plane_norm = dot(plane.xyz, plane.xyz) - plane.w * plane.w;
    float point_norm = -minkowski(point, point);
    if (plane_norm <= 0.0 || point_norm <= 0.0) {
        return 0.0;
    }
    return facing_sun_scaled(point, plane, sqrt(point_norm / plane_norm));
}

float shade_of(float facing) {
    return mix(sun_away, SHADE_FACING_SUN, 0.5 + 0.5 * facing);
}

float shade_facing(vec4 point, vec4 plane) {
    return shade_of(facing_sun(point, plane));
}

vec4 flattened(vec4 seen) {
    vec3 up = vec3(up_x, up_y, up_z);
    vec3 klein = seen.xyz / seen.w;
    return vec4((klein - up * (dot(klein, up) * flatten_share)) * seen.w, seen.w);
}

#endif
