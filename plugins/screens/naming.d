module plugins.screens.naming;

enum size_t LABEL_CAPACITY = 48;

struct Label {
    char[LABEL_CAPACITY] text = 0;
    ubyte length;

    static Label of(const(char)[] text) {
        Label made;
        foreach (letter; text) {
            made.append(letter);
        }
        return made;
    }

    const(char)[] slice() const return {
        return text[0 .. length];
    }

    void append(char added) {
        if (length < LABEL_CAPACITY) {
            text[length] = added;
            length += 1;
        }
    }

    void erase() {
        if (length > 0) {
            length -= 1;
            text[length] = 0;
        }
    }
}

enum NameOwner : ubyte {
    mark,
    clone,
    search,
    program,
    sign,
}

struct Naming {
    Label text;
    uint id;
    NameOwner owner;
}
