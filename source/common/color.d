module common.color;

import core.stdc.math : sqrtf;
import base.numbers : higherOf;

enum uint COLOR_CHANNELS = 5;
enum uint SEEN_CHANNELS = 3;
enum float LEAST_LOOK_LENGTH = 1e-4f;

alias Spectrum = float[COLOR_CHANNELS];
alias Seen = float[SEEN_CHANNELS];

struct Eye {
    Spectrum[SEEN_CHANNELS] looks = [[1, 0, 0, 0, 0], [0, 1, 0, 0, 0], [0, 0, 1, 0, 0]];
}

struct ColorMatrix {
    Seen[SEEN_CHANNELS] columns = [[1, 0, 0], [0, 1, 0], [0, 0, 1]];

    static ColorMatrix of(ref const Eye eye) {
        ColorMatrix made;
        foreach (input; 0 .. SEEN_CHANNELS) {
            Seen alone = 0;
            alone[input] = 1;
            Spectrum color = spectrumOf(alone);
            foreach (receptor; 0 .. SEEN_CHANNELS) {
                made.columns[input][receptor] = dotOf(eye.looks[receptor], color);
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
