#version 450

#include "target.h"
#include "depth.h"

const float RIM = 0.2;

STAGE_LINK(0) in vec3 shade;
STAGE_LINK(1) flat in float sought;
STAGE_LINK(2) in vec3 local;
layout(location = 0) out vec4 color;
layout(location = 1) out float glow;

float middleOf(vec3 values) {
    return values.x + values.y + values.z - max(values.x, max(values.y, values.z)) - min(values.x, min(values.y, values.z));
}

void main() {
    if (sought > 0.5 && middleOf(abs(local)) < 1.0 - RIM) {
        discard;
    }
    color = vec4(shade, 1.0);
    glow = 1.0;
    write_depth();
}
