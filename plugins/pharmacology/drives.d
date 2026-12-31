module plugins.pharmacology.drives;

import core.stdc.math : fabsf;
import base.array : Array;
import base.maybe : Maybe;
import base.numbers : higherOf;
import base.units : Ratio;
import common.perception : Channel, Perception, Sense, leveled, levelOf;
import plugins.earth.blocks : Families;
import plugins.pharmacology.genome : Receptor;
import plugins.pharmacology.organism : ReceptorHalf;
import plugins.pharmacology.signaling : SIGNAL_COUNT;

enum float FELT_THRESHOLD = 0.2f;

enum Signal : ubyte {
    mist,
    sway,
    lift,
}

static assert(Signal.max + 1 == SIGNAL_COUNT);

immutable string[SIGNAL_COUNT] SIGNAL_NAMES = [Signal.mist: "mist", Signal.sway: "sway", Signal.lift: "lift"];

struct SignalDrive {
    Signal signal;
    Maybe!Signal also;
    Sense sense;
    float gain;

    Ratio heard(const(Ratio)[] signals) const {
        if (also.exists && signals[also.value] < signals[signal]) {
            return signals[also.value];
        } else {
            return signals[signal];
        }
    }
}

struct ReceptorDrive {
    ReceptorHalf first;
    ReceptorHalf second;
    Sense sense;
    float gain;

    bool isOn(ref const Receptor receptor) const {
        return (receptor.firstHalf == first && receptor.secondHalf == second) || (receptor.firstHalf == second && receptor.secondHalf == first);
    }
}

struct CatalystDrive {
    ReceptorHalf first;
    ReceptorHalf second;
    float gain;
    float half;
    float reach;

    bool isOn(ref const Receptor receptor) const {
        return (receptor.firstHalf == first && receptor.secondHalf == second) || (receptor.firstHalf == second && receptor.secondHalf == first);
    }
}

struct HarmDrive {
    Sense sense;
    float gain;
}

struct Drives {
    Array!SignalDrive signals;
    Array!ReceptorDrive receptors;
    Array!CatalystDrive catalysts;
    Array!HarmDrive harms;

    void release() {
        signals.release();
        receptors.release();
        catalysts.release();
        harms.release();
    }
}

ReceptorDrive driving(ReceptorHalf first, ReceptorHalf second, Channel channel, float gain) {
    return ReceptorDrive(first, second, Sense.of(channel), gain);
}

immutable ReceptorDrive[] RECEPTOR_DRIVES = [
    driving(ReceptorHalf.a, ReceptorHalf.b, Channel.fieldOfView, 0.8f),
    driving(ReceptorHalf.a, ReceptorHalf.b, Channel.nightSight, 1),
    driving(ReceptorHalf.a, ReceptorHalf.b, Channel.darkColor, 1),
    driving(ReceptorHalf.a, ReceptorHalf.c, Channel.shapeGain, -1),
    driving(ReceptorHalf.a, ReceptorHalf.c, Channel.shapeWidth, 2),
    driving(ReceptorHalf.b, ReceptorHalf.c, Channel.flatten, 0.85f),
    driving(ReceptorHalf.b, ReceptorHalf.b, Channel.shapeFrequency, -1),
    driving(ReceptorHalf.b, ReceptorHalf.b, Channel.shapeReach, 2),
    driving(ReceptorHalf.b, ReceptorHalf.b, Channel.shapeDistance, 1),
    driving(ReceptorHalf.a, ReceptorHalf.a, Channel.secondEyeFourth, 1),
    driving(ReceptorHalf.f, ReceptorHalf.f, Channel.firstEyeGreen, 1),
    driving(ReceptorHalf.a, ReceptorHalf.d, Channel.walkSpeed, 0.6f),
    driving(ReceptorHalf.b, ReceptorHalf.d, Channel.walkSpeed, -0.6f),
    driving(ReceptorHalf.a, ReceptorHalf.e, Channel.eyeOffset, 1.5f),
    driving(ReceptorHalf.b, ReceptorHalf.e, Channel.thirdEyeRed, 1),
    driving(ReceptorHalf.c, ReceptorHalf.e, Channel.firstEyeFourth, 1),
    driving(ReceptorHalf.d, ReceptorHalf.d, Channel.secondEyeGreen, 1),
    driving(ReceptorHalf.e, ReceptorHalf.e, Channel.thirdEyeGreen, 1),
    driving(ReceptorHalf.g, ReceptorHalf.i, Channel.oreSight, 1.5f),
    driving(ReceptorHalf.a, ReceptorHalf.f, Channel.gravity, 0.6f),
    driving(ReceptorHalf.b, ReceptorHalf.f, Channel.jumpHeight, -0.6f),
    driving(ReceptorHalf.c, ReceptorHalf.f, Channel.afterimage, 1),
    driving(ReceptorHalf.d, ReceptorHalf.f, Channel.warp, 0.1f),
    driving(ReceptorHalf.e, ReceptorHalf.f, Channel.textureSharpen, -1),
    driving(ReceptorHalf.c, ReceptorHalf.d, Channel.fieldOfView, -0.6f),
    driving(ReceptorHalf.b, ReceptorHalf.g, Channel.warpFrequency, 1.5f),
    driving(ReceptorHalf.c, ReceptorHalf.g, Channel.warpSpeed, 1.5f),
    driving(ReceptorHalf.d, ReceptorHalf.g, Channel.firstEyeRed, 1),
    driving(ReceptorHalf.e, ReceptorHalf.g, Channel.firstEyeBlue, 1),
    driving(ReceptorHalf.f, ReceptorHalf.g, Channel.firstEyeFifth, 1),
    driving(ReceptorHalf.g, ReceptorHalf.g, Channel.secondEyeRed, 1),
    driving(ReceptorHalf.a, ReceptorHalf.h, Channel.secondEyeBlue, 1),
    driving(ReceptorHalf.b, ReceptorHalf.h, Channel.secondEyeFifth, 1),
    driving(ReceptorHalf.c, ReceptorHalf.h, Channel.thirdEyeBlue, 1),
    driving(ReceptorHalf.d, ReceptorHalf.h, Channel.thirdEyeFourth, 1),
    driving(ReceptorHalf.e, ReceptorHalf.h, Channel.thirdEyeFifth, 1),
    driving(ReceptorHalf.f, ReceptorHalf.h, Channel.textureSharpenScale, 2),
    driving(ReceptorHalf.g, ReceptorHalf.h, Channel.patchGain, 3),
    driving(ReceptorHalf.g, ReceptorHalf.h, Channel.patchWidth, 1),
    driving(ReceptorHalf.h, ReceptorHalf.h, Channel.patchFrequency, -1),
    driving(ReceptorHalf.h, ReceptorHalf.h, Channel.patchDistance, 1),
    driving(ReceptorHalf.a, ReceptorHalf.i, Channel.spectrumGain, -1),
    driving(ReceptorHalf.a, ReceptorHalf.i, Channel.spectrumBand, 2),
    driving(ReceptorHalf.b, ReceptorHalf.i, Channel.spectrumShift, 2),
    driving(ReceptorHalf.b, ReceptorHalf.i, Channel.spectrumWidth, 2),
    driving(ReceptorHalf.c, ReceptorHalf.i, Channel.grainGain, 3),
    driving(ReceptorHalf.c, ReceptorHalf.i, Channel.grainWidth, 2),
    driving(ReceptorHalf.d, ReceptorHalf.i, Channel.grainShift, -2),
    driving(ReceptorHalf.d, ReceptorHalf.i, Channel.grainFrequency, 2),
    driving(ReceptorHalf.e, ReceptorHalf.i, Channel.soughtHueSpread, 2),
    driving(ReceptorHalf.e, ReceptorHalf.i, Channel.soughtHueRate, 2),
    driving(ReceptorHalf.e, ReceptorHalf.i, Channel.markRim, 2),
    driving(ReceptorHalf.f, ReceptorHalf.i, Channel.cornerShading, 2),
    driving(ReceptorHalf.d, ReceptorHalf.e, Channel.oreSightGrey, -1),
    driving(ReceptorHalf.h, ReceptorHalf.i, Channel.starCount, 0.3f),
    driving(ReceptorHalf.i, ReceptorHalf.i, Channel.starSize, 1.5f),
];

void addDrives(ref Drives made, Families families) {
    made.signals.append(SignalDrive(Signal.mist, Maybe!Signal.init, Sense.ofFamily(families.mist), 2));
    made.signals.append(SignalDrive(Signal.mist, Maybe!Signal.init, Sense.ofFamily(families.tide), -2.2f));
    made.signals.append(SignalDrive(Signal.mist, Maybe!Signal.of(Signal.lift), Sense.ofFamily(families.ember), 1));
    made.signals.append(SignalDrive(Signal.sway, Maybe!Signal.init, Sense.of(Channel.warp), 0.15f));
    made.receptors.appendAll(RECEPTOR_DRIVES[]);
    made.catalysts.append(CatalystDrive(ReceptorHalf.a, ReceptorHalf.d, 4, 0.1f, 8));
    made.harms.append(HarmDrive(Sense.of(Channel.walkSpeed), -1.2f));
    made.harms.append(HarmDrive(Sense.of(Channel.fieldOfView), -0.5f));
}

float shownResponse(float response) {
    if (response > FELT_THRESHOLD) {
        return (response - FELT_THRESHOLD) / (1 - FELT_THRESHOLD);
    } else if (response < -FELT_THRESHOLD) {
        return (response + FELT_THRESHOLD) / (1 - FELT_THRESHOLD);
    } else {
        return 0;
    }
}

Perception feltThrough(ref const Drives drives, Perception base, const(Receptor)[] receptors, const(Ratio)[] activity) {
    Perception made = base;
    foreach (ref drive; drives.receptors.slice()) {
        foreach (index, ref receptor; receptors) {
            if (drive.isOn(receptor)) {
                made = made.leveled(drive.sense, made.levelOf(drive.sense) + Ratio(shownResponse(activity[index].value) * drive.gain));
            }
        }
    }
    return made;
}

Perception lingering(ref const Drives drives, Perception base, const(Receptor)[] receptors, const(Ratio)[] lasting) {
    Perception made = base;
    foreach (ref drive; drives.receptors.slice()) {
        foreach (index, ref receptor; receptors) {
            if (drive.isOn(receptor)) {
                made = made.leveled(drive.sense, made.levelOf(drive.sense) - Ratio(lasting[index].value * drive.gain));
            }
        }
    }
    return made;
}

float saturated(float shown, float half) {
    if (shown == 0) {
        return 0;
    } else {
        return (1 + half) * shown / (fabsf(shown) + half);
    }
}

float exhaledAt(ref const Drives drives, const(Receptor)[] receptors, const(Ratio)[] activity, float blocksAway) {
    float catalysis = 0;
    foreach (ref drive; drives.catalysts.slice()) {
        if (blocksAway < drive.reach) {
            foreach (index, ref receptor; receptors) {
                if (drive.isOn(receptor)) {
                    catalysis += saturated(shownResponse(activity[index].value), drive.half) * drive.gain * (1 - blocksAway / drive.reach);
                }
            }
        }
    }
    return higherOf(catalysis, 0.0f);
}

float exhaledReach(ref const Drives drives) {
    float reach = 0;
    foreach (ref drive; drives.catalysts.slice()) {
        reach = higherOf(reach, drive.reach);
    }
    return reach;
}

Perception ailing(ref const Drives drives, Perception base, Ratio harm) {
    Perception made = base;
    foreach (ref drive; drives.harms.slice()) {
        made = made.leveled(drive.sense, made.levelOf(drive.sense) + Ratio(harm.value * drive.gain));
    }
    return made;
}

Perception felt(ref const Drives drives, Perception base, const(Ratio)[] signals) {
    Perception made = base;
    foreach (drive; drives.signals.slice()) {
        made = made.leveled(drive.sense, made.levelOf(drive.sense) + drive.heard(signals) * drive.gain);
    }
    return made;
}
