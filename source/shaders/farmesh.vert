#version 450

#include "target.h"
#include "common.h"
#include "face.h"
#include "clip.h"
#include "warp.h"
#include "scene.h"
#include "air.h"

struct FarVertex {
    vec4 point;
    vec4 color;
    vec4 normal;
};

BOUND(1, 0) readonly restrict buffer FarVertices {
    FarVertex far_vertices[];
};

PUSH_BEGIN
    PUSHED mat4 mesh_to_world;
    PUSHED uint azimuths;
PUSH_END

const uint VERTICES_PER_QUAD = 6u;
const uvec2 QUAD_CORNERS[6] = uvec2[](uvec2(0u, 0u), uvec2(1u, 0u), uvec2(1u, 1u), uvec2(0u, 0u), uvec2(1u, 1u), uvec2(0u, 1u));

STAGE_LINK(0) out vec4 far_color;
STAGE_LINK(1) out vec3 far_light;
STAGE_LINK(2) out vec4 far_point;

void main() {
    uint quad = uint(VERTEX_INDEX) / VERTICES_PER_QUAD;
    uvec2 corner = QUAD_CORNERS[uint(VERTEX_INDEX) % VERTICES_PER_QUAD];
    uint ring = quad / azimuths + corner.y;
    uint around = (quad % azimuths + corner.x) % azimuths;
    FarVertex held = far_vertices[ring * azimuths + around];
    vec4 point = mesh_to_world * held.point;
    far_color = held.color;
    vec4 normal = mesh_to_world * held.normal;
    far_light = air_irradiance(point, vec4(normal.xyz, -normal.w)) + vec3(air_floor);
    far_point = point;
    place_clip(projection * warped(flattened(camera_inverse * point)));
}
