module plugins.game.chat;

import core.stdc.string : memcpy;
import base.numbers : lowerOf;
import base.units : Time;
import plugins.game.game : Game;
import plugins.game.hud : LINE_CAPACITY;
import plugins.game.notes : NOTE_CAPACITY, Note, NoteKind, describe;
import plugins.game.save : Reader, Remap, Section, Writer, putName, takeName;

enum string CHAT_SECTION = "game:chat";

void writeChat(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.chat.length;
    writer.put(count);
    foreach (ref note; game.chat.slice()) {
        char[LINE_CAPACITY] buffer;
        writer.put(note.at);
        writer.putName(describe(game, note, buffer[]));
    }
}

void readChat(ref Game game, const(ubyte)[] bytes, ref const Remap remap) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        Time at;
        const(char)[] text;
        whole = reader.take(at) && reader.takeName(text);
        if (whole) {
            Note kept = {kind: NoteKind.written, at: at, length: cast(ubyte) lowerOf(text.length, NOTE_CAPACITY)};
            memcpy(kept.text.ptr, text.ptr, kept.length);
            game.chat.append(kept);
        }
        taken += 1;
    }
}

immutable Section CHAT = Section(CHAT_SECTION, &writeChat, &readChat);
