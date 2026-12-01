#version 450

#include "target.h"
#include "common.h"
#include "depth.h"
#include "lens.h"

const uint LOOK_BLOCK = 1u;
const uint LOOK_EDGES = 2u;
const uint LOOK_SOUGHT = 3u;
const uint LOOK_LENSED = 4u;

STAGE_LINK(0) in vec3 shade;
STAGE_LINK(1) flat in uint look;
STAGE_LINK(2) in vec3 local;
STAGE_LINK(3) in float brightness;
STAGE_LINK(4) flat in uint material;
STAGE_LINK(5) in vec4 world_point;
layout(location = 0) out vec4 color;
layout(location = 1) out float glow;

float middleOf(vec3 values) {
    return values.x + values.y + values.z - max(values.x, max(values.y, values.z)) - min(values.x, min(values.y, values.z));
}

void main() {
    if ((look == LOOK_EDGES || look == LOOK_SOUGHT) && middleOf(abs(local)) < 1.0 - mark_rim) {
        discard;
    }
    if (look == LOOK_LENSED && !is_lens_revealed(material, world_point)) {
        discard;
    }
    color = vec4(shade * brightness, 1.0);
    glow = float(look != LOOK_BLOCK);
    write_depth();
}
