module plugins.game.title;

import base.clock : FrameClock, MILLISECONDS_PER_SECOND;
import base.names : ENUM_NAMES;
import base.stdio : snprintf;
import plugins.game.bindings : Rules;
import plugins.game.game : Game;
import plugins.game.names : NAME_CAPACITY, shownName, worldNameOf;

enum double STATUS_INTERVAL_SECONDS = 1.0;
enum size_t STATUS_CAPACITY = 256;

enum MouseCapture : ubyte {
    released,
    captured,
}

struct FrameMeter {
    double last = 0;
    float fps = 0;
    float worstFrameMs = 0;
    uint frames;

    static FrameMeter startingAt(double now) {
        FrameMeter meter;
        meter.last = now;
        return meter;
    }

    bool tick(double now, ref FrameClock clock) {
        frames += 1;
        bool refreshed = now - last >= STATUS_INTERVAL_SECONDS;
        if (refreshed) {
            fps = cast(float)(frames / (now - last));
            worstFrameMs = cast(float)(clock.worst * MILLISECONDS_PER_SECOND);
            clock.worst = 0;
            frames = 0;
            last = now;
        }
        return refreshed;
    }
}

char[STATUS_CAPACITY] statusLine(ref const Game game, MouseCapture mouse, ref const FrameMeter meter) {
    char[STATUS_CAPACITY] text;
    char[NAME_CAPACITY] named;
    const(char)[] world = shownName(worldNameOf(game.world.graph.worldgen, game.loaded.palette), named[]);
    string rules = ENUM_NAMES!Rules[game.rules];
    final switch (mouse) {
        case MouseCapture.captured:
            snprintf(text.ptr, text.length, "caapi - %.*s - %.*s - Esc opens the menu - %.0f fps",cast(int) world.length, world.ptr, cast(int) rules.length, rules.ptr, cast(double) meter.fps);
            break;
        case MouseCapture.released:
            snprintf(text.ptr, text.length, "caapi - %.*s - %.*s - click to play - %.0f fps", cast(int) world.length, world.ptr, cast(int) rules.length, rules.ptr, cast(double) meter.fps);
            break;
    }
    return text;
}
