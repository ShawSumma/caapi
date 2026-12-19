module common.color;

import core.stdc.math : floorf, powf, sqrtf;
import base.numbers : higherOf;

enum uint COLOR_CHANNELS = 5;
enum uint SEEN_CHANNELS = 3;
enum float LEAST_LOOK_LENGTH = 1e-4f;

enum float SRGB_LINEAR_LIMIT = 0.04045f;
enum float SRGB_LINEAR_SLOPE = 12.92f;
enum float SRGB_OFFSET = 0.055f;
enum float SRGB_GAMMA = 2.4f;
immutable float[3] LUMA = [0.2126f, 0.7152f, 0.0722f];

alias Spectrum = float[COLOR_CHANNELS];
alias Seen = float[SEEN_CHANNELS];

struct Eye {
    Spectrum[SEEN_CHANNELS] looks = [[1, 0, 0, 0, 0], [0, 1, 0, 0, 0], [0, 0, 1, 0, 0]];
}

struct SpectralFilter {
    Spectrum gains = 1;
    Spectrum shifts = 0;

    Spectrum filtered(Spectrum color) const {
        Spectrum made = 0;
        foreach (band; 0 .. COLOR_CHANNELS) {
            float moved = band + shifts[band];
            float below = floorf(moved);
            float above = moved - below;
            addAt(made, cast(int) below, color[band] * gains[band] * (1 - above));
            addAt(made, cast(int) below + 1, color[band] * gains[band] * above);
        }
        return made;
    }
}

void addAt(ref Spectrum spectrum, int band, float amount) {
    if (band >= 0 && band < COLOR_CHANNELS) {
        spectrum[band] += amount;
    }
}

struct BandSeeing {
    Seen[COLOR_CHANNELS] columns;

    static BandSeeing of(ref const Eye eye, ref const SpectralFilter filter) {
        BandSeeing made;
        foreach (band; 0 .. COLOR_CHANNELS) {
            Spectrum alone = 0;
            alone[band] = 1;
            Spectrum color = filter.filtered(alone);
            foreach (receptor; 0 .. SEEN_CHANNELS) {
                made.columns[band][receptor] = dotOf(eye.looks[receptor], color);
            }
        }
        return made;
    }
}

struct SpectrumMap {
    Spectrum[COLOR_CHANNELS] columns = [[1, 0, 0, 0, 0], [0, 1, 0, 0, 0], [0, 0, 1, 0, 0], [0, 0, 0, 1, 0], [0, 0, 0, 0, 1]];

    static SpectrumMap of(ref const Eye eye, ref const SpectralFilter filter) {
        SpectrumMap made;
        foreach (band; 0 .. COLOR_CHANNELS) {
            Spectrum alone = 0;
            alone[band] = 1;
            Spectrum passed = filter.filtered(alone);
            made.columns[band] = passed;
            foreach (receptor; 0 .. SEEN_CHANNELS) {
                made.columns[band][receptor] = dotOf(eye.looks[receptor], passed);
            }
        }
        return made;
    }

    Spectrum mapped(Spectrum color) const {
        Spectrum made = 0;
        foreach (band; 0 .. COLOR_CHANNELS) {
            foreach (row; 0 .. COLOR_CHANNELS) {
                made[row] += columns[band][row] * color[band];
            }
        }
        return made;
    }
}

struct ColorMatrix {
    Seen[SEEN_CHANNELS] columns = [[1, 0, 0], [0, 1, 0], [0, 0, 1]];

    static ColorMatrix of(ref const Eye eye, ref const SpectralFilter filter) {
        BandSeeing bands = BandSeeing.of(eye, filter);
        ColorMatrix made;
        foreach (input; 0 .. SEEN_CHANNELS) {
            Seen alone = 0;
            alone[input] = 1;
            Spectrum color = spectrumOf(alone);
            foreach (receptor; 0 .. SEEN_CHANNELS) {
                float sum = 0;
                foreach (band; 0 .. COLOR_CHANNELS) {
                    sum += bands.columns[band][receptor] * color[band];
                }
                made.columns[input][receptor] = sum;
            }
        }
        return made;
    }

    Seen seen(Seen linear) const {
        Seen made;
        foreach (receptor; 0 .. SEEN_CHANNELS) {
            float sum = 0;
            foreach (input; 0 .. SEEN_CHANNELS) {
                sum += columns[input][receptor] * linear[input];
            }
            made[receptor] = higherOf(sum, 0.0f);
        }
        return made;
    }
}

Eye contracted(ref const Eye eye, Spectrum toward, float contraction) {
    Eye made;
    foreach (receptor, ref look; made.looks) {
        float white = 0;
        foreach (band; 0 .. COLOR_CHANNELS) {
            white += eye.looks[receptor][band];
        }
        foreach (band; 0 .. COLOR_CHANNELS) {
            look[band] = (1 - contraction) * eye.looks[receptor][band] + contraction * white * toward[band];
        }
    }
    return made;
}

float dotOf(Spectrum a, Spectrum b) {
    float sum = 0;
    foreach (channel; 0 .. COLOR_CHANNELS) {
        sum += a[channel] * b[channel];
    }
    return sum;
}

Spectrum directionOf(Spectrum toward) {
    float length = sqrtf(dotOf(toward, toward));
    Spectrum made = 0;
    if (length > LEAST_LOOK_LENGTH) {
        foreach (channel; 0 .. COLOR_CHANNELS) {
            made[channel] = toward[channel] / length;
        }
    }
    return made;
}

Spectrum spectrumOf(Seen linear) {
    float gray = (linear[0] + linear[1] + linear[2]) / SEEN_CHANNELS;
    return [linear[0], linear[1], linear[2], gray, gray];
}

float srgbToLinear(float encoded) {
    if (encoded > SRGB_LINEAR_LIMIT) {
        return powf((encoded + SRGB_OFFSET) / (1.0f + SRGB_OFFSET), SRGB_GAMMA);
    } else {
        return encoded / SRGB_LINEAR_SLOPE;
    }
}

float linearToSrgb(float linear) {
    if (linear > SRGB_LINEAR_LIMIT / SRGB_LINEAR_SLOPE) {
        return (1.0f + SRGB_OFFSET) * powf(linear, 1.0f / SRGB_GAMMA) - SRGB_OFFSET;
    } else {
        return linear * SRGB_LINEAR_SLOPE;
    }
}
