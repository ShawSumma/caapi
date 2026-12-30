module plugins.backrooms.levels;

import base.list : List;
import common.material : Material;
import common.worldgen.tags : RoomTag;

enum size_t MOST_ROOM_FLOORS = 8;
enum size_t MOST_BIOMES = 8;
enum size_t MOST_LEVELS = 8;
enum size_t MOST_RARE = 8;
enum size_t MOST_USES = 8;
enum size_t MOST_PLANS = 8;

enum HallLayout : ubyte {
    none,
    grid,
    streets,
}

enum Vents : ubyte {
    none,
    some,
}

enum LevelKind : ubyte {
    rooms,
    maze,
}

enum Field : ubyte {
    grandeur,
    wetness,
    age,
    darkness,
}

enum uint FIELD_COUNT = Field.max + 1;

struct Bounds {
    double above = 0;
    double below = 1;
}

enum Opening : ubyte {
    rooms,
    pillars,
    pool,
    court,
}

struct PlanRow {
    Opening plan;
    double weight = 0;
    int pillarEvery = 4;
}

struct Use {
    Material material;
    double odds = 0;
    int height = 1;
}

struct Biome {
    Material wall;
    Material floor;
    Material ceiling;
    Material light;
    Material trim;
    Material damp;
    Material stair;
    Material shelf;
    Material boxes;
    List!(Material, MOST_ROOM_FLOORS) roomFloors;
    List!(Use, MOST_USES) uses;
    List!(PlanRow, MOST_PLANS) plans;
    double big = 0.25;
    double open = 0;
    double hallDoors = 0.35;
    double boxOdds = 0;
    double nowhere = 0;
    double well = 0;
    Bounds grandeur;
    Bounds wetness;
    Bounds age;
    Bounds darkness;
    double weight = 1;
    int boxHeight;
    Vents vents;

    Bounds boundsOf(Field field) const {
        final switch (field) {
            case Field.grandeur:
                return grandeur;
            case Field.wetness:
                return wetness;
            case Field.age:
                return age;
            case Field.darkness:
                return darkness;
        }
    }
}

enum Rarity : ubyte {
    rings,
    chapel,
    pillars,
    pool,
    court,
}

struct Rare {
    Rarity plan;
    int oneIn = 27;
}

struct Hall {
    Material floor;
    Material ceiling;
    Material light;
}

struct Level {
    HallLayout halls;
    int hallWidth;
    int room = 4;
    LevelKind kind;
    double solid = 0;
    double missing = 0;
    double rings = 0;
    double chapel = 0;
    double stairs = 0;
    Hall hall;
    List!(Biome, MOST_BIOMES) biomes;
    List!(Rare, MOST_RARE) rare;
    RoomTag area;

    bool isMaze() const {
        return kind == LevelKind.maze;
    }
}

struct Rooms {
    int groundLevel;
    Material vent;
    Material roof;
    Material window;
    Material sunlight;
    Material mural;
    Material muralLine;
    Material water;
    Material lawn;
    Material trunk;
    Material leaves;
    Material sign;
    List!(Level, MOST_LEVELS) levels;
}

struct Tuning {
    double ventOdds = 0.15;
    double dampOdds = 0.3;
    double skirtingOdds = 0.5;
    double mazeLoopOdds = 0.1;
    double mazeRoomOdds = 0.25;
    double mazeLightOdds = 0.15;
    double gridDropped = 0.12;
    double secondPassageOdds = 0.5;
    double droppedStreet = 0.5;
    double island = 0.05;
}
