module client.laws;

import base.array : Array;

enum string LAWS_FILE = "laws.txt";
enum string HELD_MARK = "held\t";
enum string FAILED_MARK = "failed\t";
enum char FIELD_END = '\t';

enum LawStanding : ubyte {
    unverified,
    verified,
}

struct Law {
    const(char)[] topic;
    const(char)[] text;
    LawStanding standing;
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

bool isMarked(const(char)[] line, const(char)[] mark) {
    return line.length > mark.length && line[0 .. mark.length] == mark;
}

Law lawIn(const(char)[] line) {
    Law law;
    size_t start = FAILED_MARK.length;
    if (isMarked(line, HELD_MARK)) {
        start = HELD_MARK.length;
        law.standing = LawStanding.verified;
    }
    if (isMarked(line, HELD_MARK) || isMarked(line, FAILED_MARK)) {
        size_t end = start;
        while (end < line.length && line[end] != FIELD_END) {
            end += 1;
        }
        if (end < line.length) {
            law.topic = line[start .. end];
            law.text = line[end + 1 .. $];
        }
    }
    return law;
}

Law nextLaw(ref size_t at) {
    const(char)[] text = keptLaws();
    Law law;
    while (law.text.length == 0 && at < text.length) {
        size_t end = at;
        while (end < text.length && text[end] != '\n') {
            end += 1;
        }
        law = lawIn(text[at .. end]);
        at = end + 1;
    }
    return law;
}

LawStanding standingOf(const(char)[] wanted) {
    size_t at = 0;
    Law law = nextLaw(at);
    while (law.text.length > 0 && law.text != wanted) {
        law = nextLaw(at);
    }
    return law.standing;
}
