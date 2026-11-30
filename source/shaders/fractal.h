#if !defined(FRACTAL_H)
#define FRACTAL_H

const int FRACTAL_BANDS = 6;
const float FRACTAL_ROWS = 512.0;

vec3 smoothed_level(sampler2D image, vec2 at, float level) {
    if (level <= 0.0) {
        return textureLod(image, at, 0.0).rgb;
    }
    vec2 texel = exp2(level) / vec2(textureSize(image, 0));
    vec3 sum = vec3(0.0);
    for (int x = -1; x <= 1; x++) {
        for (int y = -1; y <= 1; y++) {
            float weight = float((2 - abs(x)) * (2 - abs(y))) / 16.0;
            sum += weight * textureLod(image, at + texel * vec2(x, y), level).rgb;
        }
    }
    return sum;
}

bool is_amplifying(float gains[FRACTAL_BANDS]) {
    float most = 0.0;
    for (int band = 0; band < FRACTAL_BANDS; band++) {
        most = max(most, abs(gains[band]));
    }
    return most > 0.0;
}

vec3 amplified(sampler2D image, vec2 at, float gains[FRACTAL_BANDS]) {
    float finest = max(log2(float(textureSize(image, 0).y) / FRACTAL_ROWS), 0.0);
    vec3 made = textureLod(image, at, 0.0).rgb;
    if (!is_amplifying(gains)) {
        return made;
    }
    vec3 finer = smoothed_level(image, at, finest);
    for (int band = 0; band < FRACTAL_BANDS; band++) {
        vec3 broader = smoothed_level(image, at, finest + float(band + 1));
        made += gains[band] * (finer - broader);
        finer = broader;
    }
    return max(made, vec3(0.0));
}

#endif
