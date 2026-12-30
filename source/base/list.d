module base.list;

struct List(T, size_t capacity) {
    T[capacity] items;
    uint count;

    static List of(const(T)[] given...) {
        List made;
        foreach (ref item; given) {
            made.add(item);
        }
        return made;
    }

    void add(const T item) {
        assert(count < capacity);
        items[count] = item;
        count += 1;
    }

    const(T)[] slice() const return {
        return items[0 .. count];
    }
}
