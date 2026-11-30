#if !defined(SRGB_H)
#define SRGB_H

const float SRGB_LINEAR_LIMIT = 0.0031308;
const float SRGB_ENCODED_LIMIT = 0.04045;
const float SRGB_LINEAR_SLOPE = 12.92;
const float SRGB_OFFSET = 0.055;
const float SRGB_GAMMA = 2.4;

vec3 encoded(vec3 linear) {
    vec3 low = linear * SRGB_LINEAR_SLOPE;
    vec3 high = (1.0 + SRGB_OFFSET) * pow(linear, vec3(1.0 / SRGB_GAMMA)) - SRGB_OFFSET;
    return mix(high, low, vec3(lessThanEqual(linear, vec3(SRGB_LINEAR_LIMIT))));
}

vec3 decoded(vec3 written) {
    vec3 low = written / SRGB_LINEAR_SLOPE;
    vec3 high = pow((written + SRGB_OFFSET) / (1.0 + SRGB_OFFSET), vec3(SRGB_GAMMA));
    return mix(high, low, vec3(lessThanEqual(written, vec3(SRGB_ENCODED_LIMIT))));
}

#endif
