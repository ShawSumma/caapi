#if !defined(DITHER_H)
#define DITHER_H

const uint DITHER_LEVELS = 2u;

float dither_threshold(uvec2 pixel) {
    uint order = 0u;
    for (uint level = 0u; level < DITHER_LEVELS; level++) {
        uint x = (pixel.x >> level) & 1u;
        uint y = (pixel.y >> level) & 1u;
        order = order * 4u + 2u * (x ^ y) + y;
    }
    return (float(order) + 0.5) / float(1u << (2u * DITHER_LEVELS));
}

#endif
