#version 450

#include "target.h"
#include "scene.h"
#include "face.h"
#include "air.h"
#include "far.h"

STAGE_LINK(0) in vec2 screen;

layout(input_attachment_index = 0, set = 0, binding = 1) uniform subpassInputMS depth_input;

layout(location = 0) out vec4 far_out;

const int SCENE_SAMPLE_COUNT = 4;

void main() {
    vec2 slope = (screen * 2.0 - 1.0) * half_tangents;
    float farthest = 0.0;
    for (int sample_index = 0; sample_index < SCENE_SAMPLE_COUNT; sample_index++) {
        farthest = max(farthest, voxel_radius(subpassLoad(depth_input, sample_index).x, slope));
    }
    far_out = far_behind(slope, farthest);
}
