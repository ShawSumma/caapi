#version 450

#include "target.h"
#include "common.h"
#include "depth.h"
#include "scene.h"
#include "face.h"

const float SHOWN_ALPHA = 0.5;

STAGE_LINK(0) in vec4 far_color;
STAGE_LINK(1) in vec3 far_light;
STAGE_LINK(2) in vec4 far_point;

layout(location = 0) out vec4 color;
layout(location = 1) out float glow;

bool is_loaded_at(vec4 point) {
    float cosine = -minkowski(point, eye) / sqrt(-minkowski(point, point) * -minkowski(eye, eye));
    return cosine < cosh(far_loaded);
}

void main() {
    if (far_color.a < SHOWN_ALPHA || is_loaded_at(far_point)) {
        discard;
    }
    write_depth();
    glow = 0.0;
    color = vec4(seen_color(far_color.rgb * far_light), glow);
}
