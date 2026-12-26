#if !defined(SCENE_H)
#define SCENE_H

#include "common.h"

const float LEAST_LEAD = 1e-30;
const float PI = 3.14159265358979;
const float AXIS_SEED = 0.37;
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

vec4 view_ray(vec2 slope) {
    return motion_inverse(camera_inverse) * vec4(normalize(vec3(slope.x, SCREEN_Y(-slope.y), -1.0)), 0.0);
}

vec4 flattened(vec4 seen) {
    vec3 up = vec3(up_x, up_y, up_z);
    vec3 klein = seen.xyz / seen.w;
    return vec4((klein - up * (dot(klein, up) * flatten_share)) * seen.w, seen.w);
}

#endif
