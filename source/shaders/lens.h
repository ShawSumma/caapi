#if !defined(LENS_H)
#define LENS_H

#include "common.h"

bool is_in_set(uvec4 low, uvec4 high, uint material) {
    uvec4 words = low;
    if (material >= 128u) {
        words = high;
    }
    return ((word_of(words, (material % 128u) / 32u) >>(material % 32u)) & 1u) != 0u;
}

float lens_entry(int cell, vec4 point) {
    float low = 0.0;
    float high = 1.0;
    for (int face = 0; face < CELL_FACES; face++) {
        vec4 plane = lens_planes[cell * CELL_FACES + face];
        float from = dot(plane, eye);
        float to = dot(plane, point);
        if (from < 0.0 && to < 0.0) {
            high = -1.0;
        } else if (from < 0.0) {
            low = max(low, from / (from - to));
        } else if (to < 0.0) {
            high = min(high, from / (from - to));
        }
    }
    if (low < high) {
        return low;
    } else {
        return -1.0;
    }
}

float lens_map_at(int cell, int index) {
    return part_of(lens_maps[cell * MAP_VECTORS + index / 4], uint(index % 4));
}

bool is_lens_only(uint material) {
    return is_in_set(lens_only[0], lens_only[1], material);
}

bool is_lens_revealed(uint material, vec4 point) {
    bool revealed = false;
    for (int cell = 0; cell < int(lens_count); cell++) {
        if (is_in_set(lens_reveals[cell * SET_VECTORS], lens_reveals[cell * SET_VECTORS + 1], material) && lens_entry(cell, point) >= 0.0) {
            revealed = true;
        }
    }
    return revealed;
}

vec3 seen_through_lenses(vec3 linear, vec4 point) {
    float entries[LENS_CELLS];
    int chosen[LENS_CELLS];
    for (int element = 0; element < LENS_CELLS; element++) {
        entries[element] = -1.0;
        chosen[element] = 0;
    }
    int count = int(lens_count);
    for (int cell = 0; cell < count; cell++) {
        float entry = lens_entry(cell, point);
        int element = int(word_of(lens_elements[cell / 4], uint(cell % 4)));
        if (entry >= 0.0 && (entries[element] < 0.0 || entry < entries[element])) {
            entries[element] = entry;
            chosen[element] = cell;
        }
    }
    float grey = (linear.r + linear.g + linear.b) / 3.0;
    float bands[SPECTRUM_BANDS] = float[SPECTRUM_BANDS](linear.r, linear.g, linear.b, grey, grey);
    int far = 0;
    while (far >= 0) {
        far = -1;
        for (int element = 0; element < count; element++) {
            if (entries[element] >= 0.0 && (far < 0 || entries[element] > entries[far])) {
                far = element;
            }
        }
        if (far >= 0) {
            int cell = chosen[far];
            float passed[SPECTRUM_BANDS];
            for (int row = 0; row < SPECTRUM_BANDS; row++) {
                float sum = 0.0;
                for (int band = 0; band < SPECTRUM_BANDS; band++) {
                    sum += lens_map_at(cell, band * SPECTRUM_BANDS + row) * bands[band];
                }
                passed[row] = sum;
            }
            bands = passed;
            entries[far] = -1.0;
        }
    }
    vec3 seen = vec3(0.0);
    for (int band = 0; band < SPECTRUM_BANDS; band++) {
        seen += body_seeing[band].xyz * bands[band];
    }
    return max(seen, vec3(0.0));
}

#endif
