#if !defined(LENS_H)
#define LENS_H

#include "common.h"
#include "materials.h"
#include "table.h"

const float LENS_BEYOND = 2.0;
const float LENS_ON_SURFACE = 0.999;
const uint WORD_BITS = 32u;

uint lens_texel(uint cell) {
    return lens_from + cell * lens_stride;
}

float lens_entry(uint cell, vec4 point) {
    float low = 0.0;
    float high = 1.0;
    for (uint face = 0u; face < CELL_FACES; face++) {
        vec4 plane = scene_vector(lens_texel(cell) + face);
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
    if (low < min(high, LENS_ON_SURFACE)) {
        return low;
    } else {
        return -1.0;
    }
}

uint lens_run(uint cell) {
    return scene_texel(lens_texel(cell) + LENS_HEAD).x;
}

bool is_revealed_by(uint material, uint cell) {
    uint word = material / WORD_BITS;
    return ((word_of(scene_texel(lens_texel(cell) + LENS_REVEALS + word / 4u), word % 4u) >> (material % WORD_BITS)) & 1u) != 0u;
}

bool is_lens_only(uint material) {
    return is_shown(material, SHOWN_LENS_ONLY);
}

bool is_lens_revealed(uint material, vec4 point) {
    bool revealed = false;
    for (uint cell = 0u; cell < lens_count; cell++) {
        if (is_revealed_by(material, cell) && lens_entry(cell, point) >= 0.0) {
            revealed = true;
        }
    }
    return revealed;
}

struct Passed {
    uint element;
    uint cell;
    float entry;
};

Passed next_passed(Passed last, vec4 point) {
    Passed next = Passed(0u, 0u, -1.0);
    uint element = 0u;
    while (element < lens_count) {
        uint run = lens_run(element);
        Passed found = Passed(element, element, -1.0);
        for (uint cell = element; cell < element + run; cell++) {
            float entry = lens_entry(cell, point);
            if (entry >= 0.0 && (found.entry < 0.0 || entry < found.entry)) {
                found.entry = entry;
                found.cell = cell;
            }
        }
        bool is_nearer = found.entry < last.entry || (found.entry == last.entry && element > last.element);
        if (found.entry >= 0.0 && is_nearer && found.entry > next.entry) {
            next = found;
        }
        element += run;
    }
    return next;
}

float[SPECTRUM_BANDS] mapped_by(uint cell, float bands[SPECTRUM_BANDS]) {
    float passed[SPECTRUM_BANDS];
    for (int row = 0; row < SPECTRUM_BANDS; row++) {
        float sum = 0.0;
        for (int band = 0; band < SPECTRUM_BANDS; band++) {
            uint index = uint(band * SPECTRUM_BANDS + row);
            sum += part_of(scene_vector(lens_texel(cell) + CELL_FACES + index / 4u), index % 4u) * bands[band];
        }
        passed[row] = sum;
    }
    return passed;
}

vec3 seen_through_lenses(vec3 linear, vec2 beyond, vec4 point) {
    float grey = grey_of(linear);
    float bands[SPECTRUM_BANDS] = float[SPECTRUM_BANDS](linear.r, linear.g, linear.b, grey + beyond.x, grey + beyond.y);
    Passed passed = next_passed(Passed(0u, 0u, LENS_BEYOND), point);
    while (passed.entry >= 0.0) {
        bands = mapped_by(passed.cell, bands);
        passed = next_passed(passed, point);
    }
    vec3 seen = vec3(0.0);
    for (int band = 0; band < SPECTRUM_BANDS; band++) {
        seen += body_seeing[band].xyz * bands[band];
    }
    return max(seen, vec3(0.0));
}

#endif
