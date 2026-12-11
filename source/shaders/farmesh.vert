#version 450

#include "target.h"
#include "common.h"
#include "face.h"
#include "clip.h"
#include "warp.h"
#include "scene.h"

struct FarVertex {
    vec4 point;
    vec4 color;
    vec4 normal;
};

BOUND(1, 0) readonly restrict buffer FarVertices {
    FarVertex far_vertices[];
};

PUSH_BEGIN
    PUSHED uint azimuths;
PUSH_END

const uint VERTICES_PER_QUAD = 6u;
const uvec2 QUAD_CORNERS[6] = uvec2[](uvec2(0u, 0u), uvec2(1u, 0u), uvec2(1u, 1u), uvec2(0u, 0u), uvec2(1u, 1u), uvec2(0u, 1u));

STAGE_LINK(0) out vec4 far_color;
STAGE_LINK(1) out float far_shade;
STAGE_LINK(2) out vec4 far_point;

void main() {
    uint quad = uint(VERTEX_INDEX) / VERTICES_PER_QUAD;
    uvec2 corner = QUAD_CORNERS[uint(VERTEX_INDEX) % VERTICES_PER_QUAD];
    uint ring = quad / azimuths + corner.y;
    uint around = (quad % azimuths + corner.x) % azimuths;
    FarVertex held = far_vertices[ring * azimuths + around];
    mat4 to_world = motion_inverse(far_from_world);
    vec4 point = to_world * held.point;
    far_color = held.color;
    far_shade = shade_facing(point, to_world * held.normal);
    far_point = point;
    place_clip(projection * warped(flattened(camera_inverse * point)));
}
