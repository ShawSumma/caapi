#version 450

#include "target.h"

layout(location = 0) out vec4 color;
layout(location = 1) out vec4 kept;

BOUND(0, 0) uniform sampler2D scene;
BOUND(0, 1) uniform sampler2D previous;

PUSH_BEGIN
    PUSHED float afterimage;
PUSH_END

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    vec3 finest = texelFetch(scene, pixel, 0).rgb;
    vec3 seen = mix(finest, texelFetch(previous, pixel, 0).rgb, afterimage);
    color = vec4(seen, 1.0);
    kept = color;
}
