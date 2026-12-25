module base.sorting;

import base.array : Array;
import base.numbers : lowerOf;

void merge(alias isBefore, T)(const(T)[] first, const(T)[] second, T[] into) {
    size_t left = 0;
    size_t right = 0;
    foreach (ref made; into) {
        if (left < first.length && (right == second.length || !isBefore(second[right], first[left]))) {
            made = first[left];
            left += 1;
        } else {
            made = second[right];
            right += 1;
        }
    }
}

void sortStable(alias isBefore, T)(ref Array!T items, ref Array!T spare) {
    size_t length = items.length;
    size_t width = 1;
    spare.resize(length);
    while (width < length) {
        size_t start = 0;
        while (start < length) {
            size_t middle = lowerOf(start + width, length);
            size_t end = lowerOf(middle + width, length);
            merge!isBefore(items.slice()[start .. middle], items.slice()[middle .. end], spare.slice()[start .. end]);
            start = end;
        }
        Array!T sorted = spare;
        spare = items;
        items = sorted;
        width *= 2;
    }
}
