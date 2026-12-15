#version 450

#include "target.h"
#include "common.h"
#include "depth.h"

STAGE_LINK(0) flat in vec3 lamp_light;

layout(location = 0) out vec4 color;
layout(location = 1) out float glow;

void main() {
    color = vec4(lamp_light, 1.0);
    glow = 1.0;
    write_depth();
}
