module plugins.pharmacology.drives;

import core.stdc.math : fabsf;
import base.array : Array;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : higherOf;
import base.units : Ratio;
import common.content.graph : ContentGraph, targetOf;
import common.perception : Perception, Sense, leveled, levelOf, reportUnread, senseNamed;
import plugins.api.content : ContentRef, Holder;
import plugins.pharmacology.genome : Receptor;
import plugins.pharmacology.organism : halfNodes;
import plugins.pharmacology.signaling : SIGNAL_COUNT;

enum float FELT_THRESHOLD = 0.2f;
enum string DRIVE_KIND = "signal-drive";
enum string RECEPTOR_DRIVE_KIND = "receptor-drive";
enum string HARM_DRIVE_KIND = "harm-drive";
enum string CATALYST_DRIVE_KIND = "catalyst-drive";

immutable string[SIGNAL_COUNT] SIGNAL_NAMES = ["mist", "sway", "lift"];

struct SignalDrive {
    uint signal;
    MaybeIndex!uint also;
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

__gshared Array!SignalDrive drives;

struct ReceptorDrive {
    uint first;
    uint second;
    Sense sense;
    float gain;

    bool isOn(ref const Receptor receptor) const {
        return (receptor.firstHalf == first && receptor.secondHalf == second) || (receptor.firstHalf == second && receptor.secondHalf == first);
    }
}

__gshared Array!ReceptorDrive receptorDrives;

uint halfIndexOf(uint node) {
    uint index = 0;
    while (index < halfNodes.length && halfNodes.ptr[index] != node) {
        index += 1;
    }
    return index;
}

void buildReceptorDrives(ref ContentGraph graph) {
    receptorDrives.clear();
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, RECEPTOR_DRIVE_KIND)) {
            ContentRef at = ContentRef(node, Holder.node);
            const(char)[] target = graph.nameOf(targetOf(graph, node, "drives").value);
            Maybe!Sense sense = senseNamed(target);
            if (!sense.exists) {
                reportUnread(graph, graph.nodes.ptr[node].owner, target);
            } else {
                receptorDrives.append(ReceptorDrive(halfIndexOf(targetOf(graph, node, "first").value), halfIndexOf(targetOf(graph, node, "second").value), sense.value, graph.number(at, "gain")));
            }
        }
    }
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

Perception feltThrough(Perception base, const(Receptor)[] receptors, const(Ratio)[] activity) {
    Perception made = base;
    foreach (ref drive; receptorDrives.slice()) {
        foreach (index, ref receptor; receptors) {
            if (drive.isOn(receptor)) {
                made = made.leveled(drive.sense, made.levelOf(drive.sense) + Ratio(shownResponse(activity[index].value) * drive.gain));
            }
        }
    }
    return made;
}

Perception lingering(Perception base, const(Receptor)[] receptors, const(Ratio)[] lasting) {
    Perception made = base;
    foreach (ref drive; receptorDrives.slice()) {
        foreach (index, ref receptor; receptors) {
            if (drive.isOn(receptor)) {
                made = made.leveled(drive.sense, made.levelOf(drive.sense) - Ratio(lasting[index].value * drive.gain));
            }
        }
    }
    return made;
}

struct CatalystDrive {
    uint first;
    uint second;
    float gain;
    float half;
    float reach;

    bool isOn(ref const Receptor receptor) const {
        return (receptor.firstHalf == first && receptor.secondHalf == second) || (receptor.firstHalf == second && receptor.secondHalf == first);
    }
}

__gshared Array!CatalystDrive catalystDrives;

void buildCatalystDrives(ref ContentGraph graph) {
    catalystDrives.clear();
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, CATALYST_DRIVE_KIND)) {
            ContentRef at = ContentRef(node, Holder.node);
            catalystDrives.append(CatalystDrive(halfIndexOf(targetOf(graph, node, "first").value), halfIndexOf(targetOf(graph, node, "second").value), graph.number(at, "gain"), graph.number(at, "half"), graph.number(at, "reach")));
        }
    }
}

float saturated(float shown, float half) {
    if (shown == 0) {
        return 0;
    } else {
        return (1 + half) * shown / (fabsf(shown) + half);
    }
}

float exhaledAt(const(Receptor)[] receptors, const(Ratio)[] activity, float blocksAway) {
    float catalysis = 0;
    foreach (ref drive; catalystDrives.slice()) {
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

float exhaledReach() {
    float reach = 0;
    foreach (ref drive; catalystDrives.slice()) {
        reach = higherOf(reach, drive.reach);
    }
    return reach;
}

struct HarmDrive {
    Sense sense;
    float gain;
}

__gshared Array!HarmDrive harmDrives;

void buildHarmDrives(ref ContentGraph graph) {
    harmDrives.clear();
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, HARM_DRIVE_KIND)) {
            ContentRef at = ContentRef(node, Holder.node);
            const(char)[] target = graph.nameOf(targetOf(graph, node, "drives").value);
            Maybe!Sense sense = senseNamed(target);
            if (!sense.exists) {
                reportUnread(graph, graph.nodes.ptr[node].owner, target);
            } else {
                harmDrives.append(HarmDrive(sense.value, graph.number(at, "gain")));
            }
        }
    }
}

Perception ailing(Perception base, Ratio harm) {
    Perception made = base;
    foreach (ref drive; harmDrives.slice()) {
        made = made.leveled(drive.sense, made.levelOf(drive.sense) + Ratio(harm.value * drive.gain));
    }
    return made;
}

uint signalNamed(const(char)[] name) {
    uint index = 0;
    while (index < SIGNAL_NAMES.length && SIGNAL_NAMES[index] != name) {
        index += 1;
    }
    return index;
}

MaybeIndex!uint secondSignal(const(char)[] name) {
    if (name is null) {
        return MaybeIndex!uint.init;
    } else {
        return MaybeIndex!uint.of(signalNamed(name));
    }
}

void buildDrives(ref ContentGraph graph) {
    drives.clear();
    foreach (node; 0 .. cast(uint) graph.nodes.length) {
        if (graph.isKind(node, DRIVE_KIND)) {
            ContentRef at = ContentRef(node, Holder.node);
            const(char)[] target = graph.nameOf(targetOf(graph, node, "drives").value);
            Maybe!Sense sense = senseNamed(target);
            if (!sense.exists) {
                reportUnread(graph, graph.nodes.ptr[node].owner, target);
            } else {
                drives.append(SignalDrive(signalNamed(graph.textAt(at, "signal")), secondSignal(graph.textAt(at, "also")), sense.value, graph.number(at, "gain")));
            }
        }
    }
}

Perception felt(Perception base, const(Ratio)[] signals) {
    Perception made = base;
    foreach (drive; drives.slice()) {
        made = made.leveled(drive.sense, made.levelOf(drive.sense) + drive.heard(signals) * drive.gain);
    }
    return made;
}
