#version 450

#include "target.h"
#include "fractal.h"

layout(location = 0) out vec4 color;
layout(location = 1) out vec4 kept;

BOUND(0, 0) uniform sampler2D scene;
BOUND(0, 1) uniform sampler2D previous;

PUSH_BEGIN
    PUSHED float afterimage;
    PUSHED float fractal_gains[FRACTAL_BANDS];
PUSH_END

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    vec3 drawn = amplified(scene, gl_FragCoord.xy / vec2(textureSize(scene, 0)), fractal_gains);
    vec3 seen = mix(drawn, texelFetch(previous, pixel, 0).rgb, afterimage);
    color = vec4(seen, 1.0);
    kept = color;
}
