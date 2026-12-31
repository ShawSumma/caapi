module plugins.journal.chat;

import core.stdc.string : memcpy;
import base.numbers : lowerOf;
import base.units : Time;
import plugins.journal.notes : NOTE_CAPACITY, Note, NoteKind, describe;
import plugins.screens.hud : LINE_CAPACITY;
import plugins.session.game : Game;
import plugins.session.save : Reader, Section, Writer, putText, takeText;

void writeChat(ref const Game game, ref Writer writer) {
    uint count = cast(uint) game.chat.length;
    writer.put(count);
    foreach (ref note; game.chat.slice()) {
        char[LINE_CAPACITY] buffer;
        writer.put(note.at);
        writer.putText(describe(game, note, buffer[]));
    }
}

void readChat(ref Game game, const(ubyte)[] bytes) {
    Reader reader = Reader(bytes);
    uint count;
    bool whole = reader.take(count);
    uint taken = 0;
    while (whole && taken < count) {
        Time at;
        const(char)[] text;
        whole = reader.take(at) && reader.takeText(text);
        if (whole) {
            Note kept = {kind: NoteKind.written, at: at, length: cast(ubyte) lowerOf(text.length, NOTE_CAPACITY)};
            memcpy(kept.text.ptr, text.ptr, kept.length);
            game.chat.append(kept);
        }
        taken += 1;
    }
}

immutable Section CHAT = Section(&writeChat, &readChat);
