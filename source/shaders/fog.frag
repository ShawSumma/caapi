#version 450

#include "target.h"
#include "scene.h"
#include "face.h"
#include "dither.h"
#include "air.h"
#include "far.h"

STAGE_LINK(0) in vec2 screen;

layout(location = 0) out vec4 fog;

#if defined(GL_ES)
    uniform sampler2D depth_input;
    #define LOAD_INPUT(name) texelFetch(name, ivec2(gl_FragCoord.xy), 0)
    #define FAR_BEHIND(slope, radius) far_behind(slope, radius)
#else
    layout(input_attachment_index = 0, set = 0, binding = 1) uniform subpassInputMS depth_input;
    layout(input_attachment_index = 2, set = 0, binding = 3) uniform subpassInput far_input;
    #define LOAD_INPUT(name) subpassLoad(name, gl_SampleID)
    #define FAR_BEHIND(slope, radius) subpassLoad(far_input)
#endif

void main() {
    vec2 slope = (screen * 2.0 - 1.0) * half_tangents;
    float radius = voxel_radius(LOAD_INPUT(depth_input).x, slope);
    vec4 behind = FAR_BEHIND(slope, radius);
    float kept = 0.0;
    vec3 through = behind.rgb;
    if (radius < 1.0) {
        float apart = atanh(radius);
        kept = fog_kept(apart);
        through = seen_color(air_haze.rgb);
        if (behind.a > 0.0 && apart > behind.a - far_relief) {
            if (smoothstep(far_sub_pixel, far_sub_pixel + HALVING_DISTANCE, apart) > dither_threshold(uvec2(gl_FragCoord.xy))) {
                kept = 0.0;
                through = behind.rgb;
            }
        }
    }
    fog = vec4(through, kept);
}
