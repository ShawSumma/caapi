module client.marks;

import core.stdc.math : fabsf, sqrtf;
import base.numbers : lowerOf;
import common.material : Mark;

enum uint MARK_SIDES = 4;
enum uint MARK_JOINS = 1 << MARK_SIDES;
enum uint MARK_AXIS_JOINS = 4;
enum float THIN_HALF = 1.5f;
enum float THICK_HALF = 3.5f;
enum float DOUBLE_INNER = 1.5f;
enum float DOUBLE_OUTER = 3.5f;
enum float CORE_HALF = 1;
enum float SHEATH_INNER = 2.5f;
enum float SHEATH_OUTER = 4;
enum float DOT_HALF = 1.5f;
enum float DOT_PERIOD = 4;

enum MarkSide : ubyte {
    firstLow,
    firstHigh,
    secondLow,
    secondHigh,
}

immutable uint[MARK_AXIS_JOINS] RANK_OF_JOINS = [0, 3, 1, 2];
immutable uint[MARK_AXIS_JOINS] JOINS_OF_RANK = [0, 2, 3, 1];

uint columnOfJoins(uint joins) {
    return joins / MARK_AXIS_JOINS * MARK_AXIS_JOINS + RANK_OF_JOINS[joins % MARK_AXIS_JOINS];
}

uint joinsOfColumn(uint column) {
    return column / MARK_AXIS_JOINS * MARK_AXIS_JOINS + JOINS_OF_RANK[column % MARK_AXIS_JOINS];
}

bool joins(uint joined, MarkSide side) {
    return (joined & (1u << side)) != 0;
}

bool isArmAt(uint joined, float along, MarkSide low, MarkSide high) {
    return (along <= 0 && joins(joined, low)) || (along >= 0 && joins(joined, high));
}

bool isMarked(Mark mark, uint joined, float x, float y) {
    float away = sqrtf(x * x + y * y);
    float along = 0;
    if (isArmAt(joined, x, MarkSide.firstLow, MarkSide.firstHigh) && fabsf(y) < away) {
        away = fabsf(y);
        along = fabsf(x);
    }
    if (isArmAt(joined, y, MarkSide.secondLow, MarkSide.secondHigh) && fabsf(x) < away) {
        away = fabsf(x);
        along = fabsf(y);
    }
    final switch (mark) {
        case Mark.none:
            return false;
        case Mark.thin:
            return away < THIN_HALF;
        case Mark.thick:
            return away < THICK_HALF;
        case Mark.double_:
            return away > DOUBLE_INNER && away < DOUBLE_OUTER;
        case Mark.dotted:
            float past = along - DOT_PERIOD * cast(uint)(along / DOT_PERIOD);
            return away < DOT_HALF && lowerOf(past, DOT_PERIOD - past) < DOT_PERIOD / 4;
        case Mark.cored:
            return away < CORE_HALF || (away > SHEATH_INNER && away < SHEATH_OUTER);
    }
}
