#version 450

#include "target.h"

const int GATHER = 0;
const int CORE_ACROSS = 1;
const int CORE_DOWN = 2;
const int TAIL_ACROSS = 3;
const float CORE_SPREAD = 0.002;
const float TAIL_SPREAD = 0.008;
const float SPREAD_REACH = 3.0;

layout(location = 0) out vec4 glare;

BOUND(0, 0) uniform sampler2D glare_input;

PUSH_BEGIN
    PUSHED int glare_stage;
    PUSHED int glare_cell;
PUSH_END

vec3 gathered(ivec2 cell) {
    ivec2 size = textureSize(glare_input, 0);
    vec3 light = vec3(0.0);
    for (int y = 0; y < glare_cell; y++) {
        for (int x = 0; x < glare_cell; x++) {
            vec4 lit = texelFetch(glare_input, min(cell * glare_cell + ivec2(x, y), size - 1), 0);
            light += lit.rgb * lit.a;
        }
    }
    return light / float(glare_cell * glare_cell);
}

vec3 blurred(ivec2 at, ivec2 step, float spread) {
    ivec2 size = textureSize(glare_input, 0);
    float sigma = spread * float(size.y);
    int reach = int(ceil(SPREAD_REACH * sigma));
    vec3 light = vec3(0.0);
    float weights = 0.0;
    for (int offset = -reach; offset <= reach; offset++) {
        float weight = exp(-0.5 * float(offset * offset) / (sigma * sigma));
        light += weight * texelFetch(glare_input, clamp(at + offset * step, ivec2(0), size - 1), 0).rgb;
        weights += weight;
    }
    return light / weights;
}

void main() {
    ivec2 at = ivec2(gl_FragCoord.xy);
    vec3 light = vec3(0.0);
    if (glare_stage == GATHER) {
        light = gathered(at);
    } else if (glare_stage == CORE_ACROSS) {
        light = blurred(at, ivec2(1, 0), CORE_SPREAD);
    } else if (glare_stage == CORE_DOWN) {
        light = blurred(at, ivec2(0, 1), CORE_SPREAD);
    } else if (glare_stage == TAIL_ACROSS) {
        light = blurred(at, ivec2(1, 0), TAIL_SPREAD);
    } else {
        light = blurred(at, ivec2(0, 1), TAIL_SPREAD);
    }
    glare = vec4(light, 1.0);
}
