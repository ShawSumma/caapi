#version 450

#include "target.h"
#include "srgb.h"

STAGE_LINK(0) in vec2 screen;

layout(location = 0) out vec4 color;

uniform sampler2D image;

void main() {
    color = vec4(encoded(texelFetch(image, ivec2(gl_FragCoord.xy), 0).rgb), 1.0);
}
