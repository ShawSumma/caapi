#version 450

#include "target.h"
#include "water.h"

layout(location = 0) out vec4 veiled;

#if defined(GL_ES)
    uniform sampler2D through_input;
    #define LOAD_THROUGH texelFetch(through_input, ivec2(gl_FragCoord.xy), 0)
#else
    layout(input_attachment_index = 1, set = 0, binding = 2) uniform subpassInputMS through_input;
    #define LOAD_THROUGH subpassLoad(through_input, gl_SampleID)
#endif

void main() {
    veiled = vec4(share_through(LOAD_THROUGH), 1.0);
}
