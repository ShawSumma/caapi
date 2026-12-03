#if !defined(DETAIL_H)
#define DETAIL_H

const uint DETAIL_WORDS = 6u;
const uint DETAIL_CORNERS = 4u;
const float DETAIL_HEIGHT_MOST = 4.0;
const float SNORM_WIDE_MOST = 32767.0;
const float SNORM_NARROW_MOST = 127.0;

#if defined(GL_ES)
    const uint DETAIL_ROW_SHIFT = 12u;
    const uint DETAIL_COLUMN_MASK = 4095u;
    const uint WORDS_PER_TEXEL = 4u;

    uniform usampler2D detail_texture;

    uint detail_word(uint index) {
        uint texel = index / WORDS_PER_TEXEL;
        return word_of(texelFetch(detail_texture, ivec2(texel & DETAIL_COLUMN_MASK, texel >> DETAIL_ROW_SHIFT), 0), index % WORDS_PER_TEXEL);
    }
#else
    BOUND(1, 3) readonly restrict buffer Details {
        uint detail_words[];
    };

    uint detail_word(uint index) {
        return detail_words[index];
    }
#endif

struct CornerDetail {
    vec4 normal;
    vec3 shapes;
    mat3 colors;
};

float wide_of(uint bits) {
    return float(int(bits << 16u) >> 16) / SNORM_WIDE_MOST;
}

float narrow_of(uint bits) {
    return float(int(bits << 24u) >> 24) / SNORM_NARROW_MOST;
}

CornerDetail load_corner_detail(uint face, uint corner) {
    uint first = (face * DETAIL_CORNERS + corner) * DETAIL_WORDS;
    uint normal_low = detail_word(first);
    uint normal_high = detail_word(first + 1u);
    uint heights_low = detail_word(first + 2u);
    uint mixed_word = detail_word(first + 3u);
    uint colors_low = detail_word(first + 4u);
    uint colors_high = detail_word(first + 5u);
    vec3 heights = vec3(wide_of(heights_low), wide_of(heights_low >> 16u), wide_of(mixed_word)) * DETAIL_HEIGHT_MOST;
    CornerDetail made;
    made.normal = vec4(wide_of(normal_low), wide_of(normal_low >> 16u), wide_of(normal_high), wide_of(normal_high >> 16u));
    made.shapes = vec3(heights.x, heights.y - heights.x, heights.z - heights.y);
    made.colors = mat3(
        narrow_of(mixed_word >> 16u), narrow_of(mixed_word >> 24u), narrow_of(colors_low),
        narrow_of(colors_low >> 8u), narrow_of(colors_low >> 16u), narrow_of(colors_low >> 24u),
        narrow_of(colors_high), narrow_of(colors_high >> 8u), narrow_of(colors_high >> 16u)
    );
    return made;
}

#endif
