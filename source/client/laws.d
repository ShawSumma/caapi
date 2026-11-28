module client.laws;

import base.array : Array;

enum string LAWS_FILE = "laws.txt";
enum string HELD_MARK = "held\t";
enum string FAILED_MARK = "failed\t";

enum LawStanding : ubyte {
    unverified,
    verified,
}

__gshared Array!char lawLines;

void keepLaws(const(char)[] written) {
    lawLines.clear();
    if (written.length > 0) {
        lawLines.appendAll(written);
    }
}

const(char)[] keptLaws() {
    return lawLines.slice();
}

bool isHeldLine(const(char)[] line, const(char)[] law) {
    return line.length == HELD_MARK.length + law.length && line[0 .. HELD_MARK.length] == HELD_MARK && line[HELD_MARK.length .. $] == law;
}

LawStanding standingOf(const(char)[] law) {
    const(char)[] text = keptLaws();
    size_t start = 0;
    while (start < text.length) {
        size_t end = start;
        while (end < text.length && text[end] != '\n') {
            end += 1;
        }
        if (isHeldLine(text[start .. end], law)) {
            return LawStanding.verified;
        }
        start = end + 1;
    }
    return LawStanding.unverified;
}
