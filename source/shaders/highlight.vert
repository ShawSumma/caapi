#version 450

#include "target.h"
#include "common.h"
#include "clip.h"
#include "warp.h"
#include "scene.h"

const int EDGES[24] = int[](
    0, 1, 1, 3, 3, 2, 2, 0,
    4, 5, 5, 7, 7, 6, 6, 4,
    0, 4, 1, 5, 3, 7, 2, 6
);

const float OUTLINE_SCALE = 1.01;

PUSH_BEGIN
    PUSHED vec4 corners[8];
PUSH_END

void main() {
    vec4 center = (corners[0] + corners[1] + corners[2] + corners[3] + corners[4] + corners[5] + corners[6] + corners[7]) / 8.0;
    place_clip(projection * warped(flattened(camera_inverse * mix(center, corners[EDGES[VERTEX_INDEX]], OUTLINE_SCALE))));
}
