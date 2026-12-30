module plugins.vaults.vaults;

import core.stdc.math : cosh, fabs, floor, pow, sinh, sqrt;
import base.list : List;
import common.look : Look, Sky;
import common.material : Material;
import common.worldgen.api : Api, Declare, dataOf;
import common.worldgen.grounds : GroundKind, Heights, HorosphereForm, Risen;
import common.worldgen.site : Site, SitePart, Span;
import common.worldgen.world : Entered, World;
import plugins.carve.carve : Cell3, Choice, Slab, emit;
import plugins.carve.geometry : Folded, Point, QUARTER, Space, UPPER_COLUMN_REACH, acrossOf, columnPointOf, foldedOf, fromUpper, layerOf, signedGrid, spaceOf, upperColumn;
import plugins.connector.connector : Connection, connect, footTile;
import plugins.connector.settings : ConnectorMaterials = Materials, Routing, Style;
import plugins.turtle.turtle : FACES_AROUND, FACE_CORNERS, PORT, TREAD_DEPTH, Turtle, Way, along, clamped, cornersOf, facesAround, floorMod, higherOf, lowerOf, ownerAround, probeTaken, roll, signedKleinOf, upright;
import plugins.vaults.tags : VAULTS;

enum int FLOOR = -1;
enum int TOP = 21;
enum double CENTER = 12;
enum double WALL = 2;
enum double BAND = 4;
enum double INNER_WALL = 1;
enum double KEYSTONE = 1.5;
enum double RING_WIDTH = 2;
enum double RING_FROM = 6;
enum double SPOKE = 0.5;
enum double LAMP = 0.7;
enum double ARCADE_BELOW_GALLERY = 2;
enum double FINIAL_ABOVE_GALLERY = 3;
enum double VAULT_ABOVE_GALLERY = 3;
enum double WALL_SPREAD = 2;
enum double SHELL = 2;
enum double CROWN = TOP + 1 - SHELL;
enum double RIB_DEPTH = 1;
enum double NICHE_LAMP = 2;
enum double DOOR_HALF = 2.5;
enum double DOOR_HEIGHT = 4.5;
enum double ARCADE_HALF = 4.5;
enum double NICHE_PERIOD = 6;
enum double NICHE_HALF = 1.4;
enum double NICHE_HEIGHT = 4;
enum int STAIR_START = 4;
enum double SPIRE_RADIUS = 4.2;
enum double SPIRE_PLINTH = 1.4;
enum double SPIRE_TAPER = 0.72;
enum double SPIRE_CURVE = 1.5;
enum double SPIRE_TIER = 2;
enum double RIB = 0.85;
enum double RIB_OUT = 0.8;
enum double AMALAKA = 2.3;
enum double FINIAL = 0.9;
enum double STRETCH = 2.5;
enum ulong WALL_SALT = 0x57414C4C;
enum ulong PALETTE_SALT = 0x50414C45;
enum ulong SPIRE_SALT = 0x53504952;
enum ulong DOOR_SALT = 0x444F4F52;
enum size_t MOST_PALETTES = 16;
enum double CLEAR = 8;
enum int RIM_GAP = 3;
enum double RISING_SHARE = 1;
enum Heights RISING_HEIGHTS = Heights(0.6, double.infinity, 1.4);
enum int CRYPT_DEPTH = 7;
enum int FOUNDATION = 16;
enum int CRYPT_BELOW = CRYPT_DEPTH + 2 + FOUNDATION;
enum int CRYPT_WALL = 4;
enum int CRYPT_STAIR = 3;
enum int CRYPT_HEADROOM = 3;
enum int CRYPT_NICHE_EVERY = 4;
enum uint CRYPT_QUARTER = 2;
enum ulong CRYPT_SALT = 0x43525950;
enum ulong PASSAGE_SALT = 0x50415353;
enum int PASSAGE_FLOOR = 8;
enum int GALLERY = PASSAGE_FLOOR + 1;
enum int PASSAGE_HEIGHT = 4;
enum double PASSAGE_HALF = 2;
enum int LEDGE = 2;
enum double CISTERN_PATH = 1.5;
enum int COLUMN_EVERY = 4;
enum int COLUMN_AT = 2;
enum double DAIS = 3;
enum double BRAZIER = 1;
enum double SPAWN_BEFORE = 1;
enum double SPAWN_FROM_WALL = BAND + 1;
enum uint SPAWN_EDGE = 2;
enum uint DOOR_ROUNDS = 64;
enum uint GRID_ROUNDS = 64;
enum double SEARCHED_GRID = 4 * QUARTER;

struct Palette {
    Material floor;
    Material inlay;
    Material wall;
    Material vault;
    Material rib;
    Material accent;
}

struct Materials {
    Material lamp;
    Material water;
    Material brazier;
    Material runner;
    List!(Palette, MOST_PALETTES) palettes;
}

struct Tuning {
    double doorOdds = 0.55;
    double arcadeOdds = 0.75;
    double spireOdds = 0.45;
    double portShare = 0.05;
    double cryptOdds = 0.33;
    double cisternOdds = 0.34;
    double passageOdds = 0.7;
}

struct Vaults {
    Materials materials;
    Tuning tuning;
    ConnectorMaterials connector;
}

struct VaultsWorld {
    const(Vaults)* vaults;
    World under;
}

Look vaultsLook() {
    return Sky.init.look();
}

const(Vaults)* vaultsIn(const(void)* data) {
    return dataOf!(const(Vaults)*)(data);
}

enum Wall : ubyte {
    door,
    arcade,
    closed,
}

enum Clearing : ubyte {
    built,
    clear,
    port,
}

double portShare(const(void)* data) {
    return vaultsIn(data).tuning.portShare;
}

bool portAt(const(Api)* api, Site vertex, double rolled, const(void)* data) {
    ulong[FACE_CORNERS] hashes;
    foreach (index, around; cornersOf(ownerAround(Turtle(api, vertex)))) {
        hashes[index] = around.probeHash(SitePart.vertex);
    }
    return drifted(hashes, SPIRE_SALT) > vaultsIn(data).tuning.spireOdds;
}

void foot(const(Api)* api, Site site, const(Risen)* risen, const(void)* data) {
    connect(Turtle(api, site), *risen, risen.tag, Connection.rolled(&vaultsIn(data).connector));
}

Clearing clearingAt(Turtle corner, ref const Risen risen) {
    if (probeTaken(corner, risen)) {
        return Clearing.clear;
    } else {
        bool port = corner.probePort();
        if (port) {
            return Clearing.port;
        } else {
            return Clearing.built;
        }
    }
}

enum Spire : ubyte {
    none,
    shikhara,
}

enum Passage : ubyte {
    closed,
    open,
}

struct Room {
    Palette palette;
    Wall[FACE_CORNERS] walls;
    Passage[FACE_CORNERS] passages;
    double wallTop = 0;
    double span = 0;
    uint stair;
    Spire spire;
    Under under;
    const(Materials)* materials;
}

enum Under : ubyte {
    crypt,
    cistern,
    undercroft,
}

struct Side {
    double from = 0;
    double start = 0;
    uint edge;
}

struct Place {
    Side[2] sides;
    double along = 0;
    double wall = 0;
    double rise = 0;
    double radius = 0;
    double u = 0;
    double v = 0;
    int level;
    uint edge;
}

enum double EDGE_GRID = 2 * QUARTER;

Place placeOf(ref const Space space, Point p, uint quarter) {
    double k = space.klein;
    double a = p.x / p.t;
    double b = p.y / p.t;
    double scale = 1 / sqrt(1 - a * a - b * b);
    Folded foot = foldedOf(space, a * scale, b * scale, scale, quarter);
    double fromX = -acrossOf(space, foot.x, foot.t);
    double fromY = -acrossOf(space, foot.y, foot.t);
    double center = (foot.t - k * foot.x - k * foot.y) / sqrt(1 - 2 * k * k);
    Place place;
    place.sides[0] = Side(signedGrid(space, foot.x), startOf(alongOf(space, fromY), foot.flips % 2 == 1), foot.edgeA);
    place.sides[1] = Side(signedGrid(space, foot.y), startOf(alongOf(space, fromX), foot.flips % 2 == 0), foot.edgeB);
    Side near = place.sides[0];
    if (place.sides[1].from < near.from) {
        near = place.sides[1];
    }
    place.wall = near.from;
    place.edge = near.edge;
    place.along = lowerOf(near.start, EDGE_GRID - near.start);
    place.rise = signedGrid(space, p.z);
    place.level = layerOf(space, p);
    place.u = signedGrid(space, fromX);
    place.v = signedGrid(space, fromY);
    place.radius = signedGrid(space, sqrt(higherOf(center * center - 1, 0.0)));
    return place;
}

double alongOf(ref const Space space, double offset) {
    double k = space.klein;
    return signedGrid(space, (k * sqrt(1 + offset * offset) - offset) / sqrt(1 - k * k));
}

double startOf(double along, bool fromFirst) {
    if (fromFirst) {
        return along;
    } else {
        return EDGE_GRID - along;
    }
}

Side sideOn(ref const Place place, uint edge) {
    if (place.sides[0].edge == edge) {
        return place.sides[0];
    } else if (place.sides[1].edge == edge) {
        return place.sides[1];
    } else {
        return Side(double.infinity, double.infinity, edge);
    }
}

double drifted(ref const ulong[FACE_CORNERS] corners, ulong salt) {
    double total = 0;
    foreach (hash; corners) {
        total += roll(hash, salt);
    }
    return clamped(0.5 + (total / FACE_CORNERS - 0.5) * STRETCH, 0.0, 1.0);
}

uint pickOf(double share, size_t count) {
    uint index = cast(uint)(share * count);
    if (index >= count) {
        return cast(uint) count - 1;
    } else {
        return index;
    }
}

Wall wallOf(ulong edge, ref const Tuning tuning) {
    double rolled = roll(edge, DOOR_SALT);
    if (rolled < tuning.doorOdds) {
        return Wall.door;
    } else if (rolled < tuning.arcadeOdds) {
        return Wall.arcade;
    } else {
        return Wall.closed;
    }
}

Room roomOf(ref const Turtle[FACE_CORNERS] corners, ref const Space space, ref const Vaults vaults) {
    const(Materials)* materials = &vaults.materials;
    const(Tuning)* tuning = &vaults.tuning;
    ulong[FACE_CORNERS] hashes;
    Room room;
    room.materials = materials;
    foreach (index, corner; corners) {
        hashes[index] = corner.probeHash(SitePart.vertex);
        ulong edge = along(upright(corner), Way.xPlus).probeHash(SitePart.edge);
        room.walls[index] = wallOf(edge, *tuning);
        room.passages[index] = passageOf(edge, *tuning);
    }
    room.stair = stairEdgeOf(room, corners);
    room.walls[room.stair] = Wall.closed;
    room.passages[room.stair] = Passage.closed;
    room.wallTop = GALLERY + VAULT_ABOVE_GALLERY + floor(WALL_SPREAD * drifted(hashes, WALL_SALT) + 0.5);
    room.span = space.apothem - WALL;
    room.palette = materials.palettes.items[pickOf(drifted(hashes, PALETTE_SALT), materials.palettes.count)];
    if (drifted(hashes, SPIRE_SALT) > tuning.spireOdds) {
        room.spire = Spire.shikhara;
    }
    double under = roll(hashes[0] ^ hashes[1], CRYPT_SALT);
    if (under < tuning.cryptOdds) {
        room.under = Under.crypt;
    } else if (under < tuning.cryptOdds + tuning.cisternOdds) {
        room.under = Under.cistern;
    } else {
        room.under = Under.undercroft;
    }
    return room;
}

enum uint WHOLE_FOOT_FIT = 4;
enum uint CLOSED_PASSAGE_FIT = 2;
enum uint CLOSED_WALL_FIT = 1;

uint stairFit(ref const Room room, uint edge, Turtle foot) {
    uint fit = 0;
    if (!foot.probePort()) {
        fit += WHOLE_FOOT_FIT;
    }
    if (room.passages[edge] == Passage.closed) {
        fit += CLOSED_PASSAGE_FIT;
    }
    if (room.walls[edge] == Wall.closed) {
        fit += CLOSED_WALL_FIT;
    }
    return fit;
}

uint stairEdgeOf(ref const Room room, ref const Turtle[FACE_CORNERS] corners) {
    uint best = 0;
    uint most = stairFit(room, 0, corners[0]);
    foreach (edge; 1 .. FACE_CORNERS) {
        uint fit = stairFit(room, edge, corners[edge]);
        if (fit > most) {
            most = fit;
            best = edge;
        }
    }
    return best;
}

Passage passageOf(ulong edge, ref const Tuning tuning) {
    if (roll(edge, PASSAGE_SALT) < tuning.passageOdds) {
        return Passage.open;
    } else {
        return Passage.closed;
    }
}

bool isPassage(ref const Room room, ref const Place place) {
    return room.passages[place.edge] == Passage.open && CENTER - place.along < PASSAGE_HALF && place.level >= PASSAGE_FLOOR && place.level <= PASSAGE_FLOOR + PASSAGE_HEIGHT;
}

double archOver(double half, double offset) {
    double squared = half * half - offset * offset;
    if (squared > 0) {
        return sqrt(squared);
    } else {
        return 0;
    }
}

bool isOpening(ref const Room room, ref const Place place) {
    double offset = CENTER - place.along;
    final switch (room.walls[place.edge]) {
        case Wall.door:
            return offset < DOOR_HALF && place.rise < DOOR_HEIGHT + archOver(DOOR_HALF, offset);
        case Wall.arcade:
            double springing = GALLERY - ARCADE_BELOW_GALLERY - ARCADE_HALF;
            return offset < ARCADE_HALF && place.rise < springing + archOver(ARCADE_HALF, offset);
        case Wall.closed:
            return false;
    }
}

double nicheOffset(ref const Room room, ref const Place place) {
    double reach = CENTER - DOOR_HALF - 1;
    if (room.walls[place.edge] == Wall.arcade) {
        reach = CENTER - ARCADE_HALF - 1;
    } else if (room.walls[place.edge] == Wall.closed) {
        reach = CENTER;
    }
    double index = floor(place.along / NICHE_PERIOD);
    double center = (index + 0.5) * NICHE_PERIOD;
    if (center + NICHE_HALF < reach) {
        return fabs(place.along - center);
    } else {
        return double.infinity;
    }
}

bool isNiche(ref const Room room, ref const Place place) {
    double offset = nicheOffset(room, place);
    return offset < NICHE_HALF && place.rise < NICHE_HEIGHT + archOver(NICHE_HALF, offset);
}

bool isNicheLamp(ref const Room room, ref const Place place) {
    return nicheOffset(room, place) < LAMP && place.rise >= NICHE_LAMP && place.rise < NICHE_LAMP + 1;
}

bool isOnRib(ref const Place place) {
    return place.u < RIB || place.v < RIB || fabs(place.u - place.v) < RIB;
}

double vaultAt(ref const Room room, double wall) {
    double rest = 1 - clamped((wall - WALL) / room.span, 0.0, 1.0);
    return room.wallTop + (CROWN - room.wallTop) * sqrt(1 - rest * rest);
}

double spireRadius(ref const Room room, ref const Place place) {
    double top = GALLERY + 1;
    double stepped = floor(place.rise / SPIRE_TIER) * SPIRE_TIER;
    double rib = 0;
    if (isOnRib(place)) {
        rib = RIB_OUT;
    }
    if (place.level == 0) {
        return SPIRE_RADIUS + SPIRE_PLINTH;
    } else if (place.rise < top) {
        return SPIRE_RADIUS * (1 - SPIRE_TAPER * pow(stepped / top, SPIRE_CURVE)) + rib;
    } else if (place.rise < top + 1) {
        return AMALAKA + rib;
    } else if (place.rise < top + 3) {
        return FINIAL;
    } else {
        return 0;
    }
}

Choice floorChoice(ref const Room room, ref const Place place) {
    Palette palette = room.palette;
    if (place.wall < BAND) {
        return Choice.of(palette.inlay);
    } else if (fabs(place.u - place.v) < SPOKE || place.u < SPOKE || place.v < SPOKE) {
        return Choice.of(palette.inlay);
    } else if (place.radius >= RING_FROM && place.radius < RING_FROM + RING_WIDTH) {
        return Choice.of(palette.inlay);
    } else {
        return Choice.of(palette.floor);
    }
}

int acrossA(ref const Place place) {
    return cast(int) floor(place.sides[0].from);
}

int acrossB(ref const Place place) {
    return cast(int) floor(place.sides[1].from);
}

bool isInPort(ref const Place place) {
    return place.sides[0].from < PORT && place.sides[1].from < PORT;
}

bool isRim(ref const Place place) {
    int x = acrossA(place);
    int y = acrossB(place);
    return (x == PORT || y == PORT) && x <= PORT && y <= PORT && (x + y) % RIM_GAP != 0;
}

bool isRubble(ref const Place place) {
    int x = acrossA(place);
    int y = acrossB(place);
    return (x == PORT + 1 && y == 1) || (x == 1 && y == PORT + 2) || (x == PORT + 2 && y == PORT + 1);
}

Side cryptSide(ref const Room room, ref const Place place) {
    return sideOn(place, (room.stair + CRYPT_QUARTER) % FACE_CORNERS);
}

bool isCryptStair(ref const Room room, ref const Place place) {
    Side side = cryptSide(room, place);
    return side.from >= BAND && side.from < BAND + 2 && side.start >= CRYPT_STAIR && side.start < CRYPT_STAIR + TREAD_DEPTH * CRYPT_DEPTH;
}

int cryptStepOf(ref const Room room, ref const Place place) {
    return (cast(int) floor(cryptSide(room, place).start) - CRYPT_STAIR) / TREAD_DEPTH;
}

Choice underChoice(ref const Room room, ref const Place place, Clearing clearing) {
    Palette palette = room.palette;
    int bottom = FLOOR - CRYPT_DEPTH - 1;
    if (clearing == Clearing.port) {
        return Choice.keep();
    } else if (place.level < bottom || clearing == Clearing.clear) {
        return Choice.dress(palette.wall);
    } else if (place.level == bottom) {
        return floorChoice(room, place);
    } else if (isCryptStair(room, place)) {
        if (place.level <= FLOOR - 1 - cryptStepOf(room, place)) {
            return Choice.of(palette.inlay);
        } else {
            return Choice.of(Material.none);
        }
    } else {
        final switch (room.under) {
            case Under.crypt:
                return cryptChoice(room, place);
            case Under.cistern:
                return cisternChoice(room, place);
            case Under.undercroft:
                return undercroftChoice(room, place);
        }
    }
}

Choice cryptChoice(ref const Room room, ref const Place place) {
    Palette palette = room.palette;
    int bottom = FLOOR - CRYPT_DEPTH - 1;
    bool niche = floorMod(cast(int) floor(place.along), CRYPT_NICHE_EVERY) >= 1 && floorMod(cast(int) floor(place.along), CRYPT_NICHE_EVERY) <= 2 && place.level >= bottom + 2 && place.level <= bottom + 4;
    if (place.wall >= CRYPT_WALL + 1) {
        if (place.radius < 1 && place.level == FLOOR - 1) {
            return Choice.of(room.materials.lamp);
        } else {
            return Choice.of(Material.none);
        }
    } else if (place.wall >= CRYPT_WALL - 1 && niche) {
        return Choice.of(Material.none);
    } else if (place.wall >= CRYPT_WALL - 1) {
        return Choice.of(palette.wall);
    } else {
        return Choice.keep();
    }
}

bool isColumn(ref const Place place) {
    return floorMod(acrossA(place), COLUMN_EVERY) == COLUMN_AT && floorMod(acrossB(place), COLUMN_EVERY) == COLUMN_AT;
}

Choice cisternChoice(ref const Room room, ref const Place place) {
    Palette palette = room.palette;
    int water = FLOOR - CRYPT_DEPTH;
    bool path = place.wall < CRYPT_WALL + 1 + LEDGE || place.u < CISTERN_PATH || place.v < CISTERN_PATH;
    if (place.wall >= CRYPT_WALL + 1 + LEDGE && isColumn(place)) {
        if (place.level == FLOOR - 1) {
            return Choice.of(room.materials.lamp);
        } else {
            return Choice.of(palette.accent);
        }
    } else if (place.wall >= CRYPT_WALL + 1 && place.level == water && path) {
        return Choice.of(palette.inlay);
    } else if (place.wall >= CRYPT_WALL + 1 && place.level == water) {
        return Choice.of(room.materials.water);
    } else if (place.wall >= CRYPT_WALL + 1) {
        return Choice.of(Material.none);
    } else if (place.wall >= CRYPT_WALL - 1) {
        return Choice.of(palette.wall);
    } else {
        return Choice.keep();
    }
}

Choice undercroftChoice(ref const Room room, ref const Place place) {
    Palette palette = room.palette;
    int bottom = FLOOR - CRYPT_DEPTH - 1;
    if (place.wall >= CRYPT_WALL + 1 + LEDGE && isColumn(place)) {
        if (place.level == FLOOR - 1) {
            return Choice.of(room.materials.lamp);
        } else {
            return Choice.of(palette.rib);
        }
    } else if (place.radius < BRAZIER && place.level == bottom + 2) {
        return Choice.of(room.materials.brazier);
    } else if (place.radius < DAIS && place.level == bottom + 1) {
        return Choice.of(palette.accent);
    } else if (place.wall >= CRYPT_WALL + 1) {
        return Choice.of(Material.none);
    } else if (place.wall >= CRYPT_WALL - 1) {
        return Choice.of(palette.wall);
    } else {
        return Choice.keep();
    }
}

Choice shellChoice(ref const Room room, Place place) {
    Palette palette = room.palette;
    if (place.wall < WALL && isPassage(room, place)) {
        if (place.level == PASSAGE_FLOOR) {
            return Choice.of(room.materials.runner);
        } else {
            return Choice.of(Material.none);
        }
    } else if (room.spire == Spire.shikhara && place.radius < spireRadius(room, place)) {
        if (place.rise >= GALLERY + FINIAL_ABOVE_GALLERY) {
            return Choice.of(room.materials.lamp);
        } else {
            return Choice.of(palette.accent);
        }
    } else if (place.rise >= room.wallTop) {
        return vaultChoice(room, place);
    } else if (place.wall < WALL) {
        if (isOpening(room, place)) {
            return Choice.of(Material.none);
        } else if (place.wall >= INNER_WALL && isNiche(room, place)) {
            return Choice.of(Material.none);
        } else if (place.wall < INNER_WALL && isNicheLamp(room, place)) {
            return Choice.of(room.materials.lamp);
        } else if (place.wall >= INNER_WALL && isOnRib(place) && place.rise >= room.wallTop - 1) {
            return Choice.of(room.materials.lamp);
        } else if (place.level == 0 || place.level == GALLERY - 1) {
            return Choice.of(palette.inlay);
        } else {
            return Choice.of(palette.wall);
        }
    } else {
        return Choice.of(Material.none);
    }
}

Choice vaultChoice(ref const Room room, ref const Place place) {
    Palette palette = room.palette;
    double surface = vaultAt(room, place.wall);
    if (place.rise >= TOP + 1) {
        return Choice.keep();
    } else if (isOnRib(place) && place.rise >= surface - RIB_DEPTH) {
        if (place.radius < KEYSTONE && place.rise < surface) {
            return Choice.of(room.materials.lamp);
        } else {
            return Choice.of(palette.rib);
        }
    } else if (place.rise >= surface) {
        return Choice.of(palette.vault);
    } else {
        return Choice.of(Material.none);
    }
}

int treadsOf() {
    return GALLERY - 1;
}

int stairOf(ref const Room room, ref const Place place) {
    return cast(int) floor(sideOn(place, room.stair).start);
}

bool isOnStair(ref const Room room, ref const Place place) {
    Side side = sideOn(place, room.stair);
    return side.from >= WALL && side.from < BAND && side.start >= STAIR_START && side.start < STAIR_START + TREAD_DEPTH * treadsOf() && place.level < GALLERY;
}

Choice stairChoice(ref const Room room, ref const Place place) {
    if (place.level <= (stairOf(room, place) - STAIR_START) / TREAD_DEPTH) {
        return Choice.of(room.palette.inlay);
    } else {
        return Choice.of(Material.none);
    }
}

bool isLedge(ref const Place place) {
    return place.level == GALLERY - 1 && place.wall >= WALL && place.wall < BAND;
}

Place placeFrom(ref const Place first, uint quarter) {
    Place place = first;
    place.edge = (first.edge + quarter) % FACE_CORNERS;
    foreach (ref side; place.sides) {
        side.edge = (side.edge + quarter) % FACE_CORNERS;
    }
    return place;
}

Choice hallChoice(ref const Room room, ref const Space space, ref const Place place, Clearing clearing, Point point) {
    if (place.level < FLOOR) {
        return underChoice(room, place, clearing);
    } else {
        return roomChoice(room, space, place, clearing, point);
    }
}

Choice roomChoice(ref const Room room, ref const Space space, ref const Place place, Clearing clearing, Point point) {
    Palette palette = room.palette;
    if (clearing == Clearing.port && place.level == FLOOR && isInPort(place)) {
        return Choice.keep();
    } else if (place.level == FLOOR && clearing == Clearing.built && isCryptStair(room, place) && cryptStepOf(room, place) < CRYPT_HEADROOM) {
        return Choice.of(Material.none);
    } else if (place.level == FLOOR) {
        return floorChoice(room, place);
    } else if (clearing == Clearing.port && place.level == 0 && isRim(place)) {
        return Choice.of(palette.inlay);
    } else if (clearing == Clearing.port && place.level == 0 && isRubble(place)) {
        return Choice.of(palette.wall);
    } else if (isOnStair(room, place)) {
        return stairChoice(room, place);
    } else if (clearing == Clearing.clear && isCourt(space, point)) {
        return Choice.keep();
    } else if (isLedge(place)) {
        return Choice.of(palette.inlay);
    } else {
        return shellChoice(room, place);
    }
}

Point ownColumn(ref const Space space, Point point) {
    return point;
}

struct Column(int low, int high) {
    Choice[QUARTER * QUARTER * (high - low + 1)][FACE_CORNERS] choices;

    static size_t indexOf(int x, int y, int z) {
        return ((z - low) * QUARTER + y) * QUARTER + x;
    }

    void choose(alias placed)(ref const Room room, ref const Space space, ref const Clearing[FACE_CORNERS] clearings) {
        foreach (z; low .. high + 1) {
            foreach (y; 0 .. QUARTER) {
                foreach (x; 0 .. QUARTER) {
                    Point point = placed(space, columnPointOf(space, x, y, z));
                    Place first = placeOf(space, point, 0);
                    foreach (quarter; 0 .. FACE_CORNERS) {
                        Place place = placeFrom(first, quarter);
                        choices[quarter][indexOf(x, y, z)] = hallChoice(room, space, place, clearings[quarter], point);
                    }
                }
            }
        }
    }

    void lay(Turtle frame, size_t quarter) const {
        Choice chosen(Cell3 cell) {
            return choices[quarter][indexOf(cell.x, cell.y, cell.z)];
        }
        emit!chosen(Slab(frame, Span(0, QUARTER - 1), Span(0, QUARTER - 1), Span(low, high)));
    }
}

bool isCourt(ref const Space space, Point p) {
    double a = p.x / p.t;
    double b = p.y / p.t;
    double scale = 1 / sqrt(1 - a * a - b * b);
    return signedGrid(space, a * scale) < CLEAR && signedGrid(space, b * scale) < CLEAR;
}

void hall(const(Api)* api, Site face, const(Risen)* risen, const(void)* data) {
    Turtle[FACE_CORNERS] corners = cornersOf(Turtle(api, face));
    Space space = spaceOf(corners[0]);
    Room made = roomOf(corners, space, *vaultsIn(data));
    Clearing[FACE_CORNERS] clearings;
    foreach (index, corner; corners) {
        clearings[index] = clearingAt(corner, *risen);
    }
    Column!(FLOOR - CRYPT_DEPTH - 1 - FOUNDATION, TOP) lower;
    Column!(0, 2 * QUARTER - 1) upper;
    lower.choose!ownColumn(made, space, clearings);
    upper.choose!fromUpper(made, space, clearings);
    foreach (index, corner; corners) {
        lower.lay(upright(corner), index);
        upper.lay(upperColumn(corner), index);
    }
}

void stopAlong(Turtle first, Turtle second, float along, float stand) {
    if (along < QUARTER) {
        first.stop(along, BAND - 1, stand);
    } else {
        second.stop(BAND - 1, 2 * QUARTER - along, stand);
    }
}

void route(ref const Turtle[FACE_CORNERS] corners, ref const Room made) {
    Turtle first = upright(corners[made.stair]);
    Turtle second = upright(corners[(made.stair + 1) % FACE_CORNERS]);
    int treads = treadsOf();
    float gallery = GALLERY;
    int corner = 2 * QUARTER - cast(int) BAND;
    first.stop(STAIR_START - 1.5f, BAND - 1, 0);
    foreach (tread; 0 .. treads) {
        stopAlong(first, second, STAIR_START + TREAD_DEPTH * tread + 1, tread + 1);
    }
    int ledge = STAIR_START + TREAD_DEPTH * treads;
    while (ledge < corner) {
        stopAlong(first, second, ledge + 0.5f, gallery);
        ledge += TREAD_DEPTH;
    }
    if (STAIR_START + TREAD_DEPTH * treads <= corner) {
        second.stop(BAND - 1, BAND - 1, gallery);
    }
    immutable float[3] onward = [5.5f, 8.5f, 11];
    foreach (spot; onward) {
        second.stop(spot, BAND - 1, gallery);
    }
}

void addVaults(const(Declare)* declare, const(Vaults)* vaults) {
    GroundKind kind = {tag: VAULTS, form: HorosphereForm.solid, tile: &hall, data: &vaults, size: vaults.sizeof};
    declare.horosphere(declare, &kind);
    declare.look(declare, VAULTS, vaultsLook());
    declare.tileReach(declare, VAULTS, UPPER_COLUMN_REACH, CRYPT_BELOW);
}

void world(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(VaultsWorld)* state = cast(const(VaultsWorld)*) entered.state;
    const(Vaults)* vaults = state.vaults;
    addVaults(declare, vaults);
    declare.rooted(declare, VAULTS);
    declare.portRule(declare, VAULTS, vaults.tuning.portShare, &portAt, &vaults, vaults.sizeof);
    declare.worldLook(declare, vaultsLook());
    declare.build(declare, &state.under, site);
    Turtle[FACE_CORNERS] corners = cornersOf(Turtle(&declare.api, site));
    Space space = spaceOf(corners[0]);
    Room made = roomOf(corners, space, *vaults);
    route(corners, made);
    Turtle facing = upright(startingCorner(Turtle(&declare.api, site), space, *vaults)).rollLeft();
    Flat door = doorBefore(Flat(facing.gridKlein(SPAWN_FROM_WALL), -space.klein));
    facing.entrance(cast(float) gridAt(facing, door.x), cast(float) gridAt(facing, door.y), 0);
}

Turtle startingCorner(Turtle start, ref const Space space, ref const Vaults vaults) {
    Turtle[FACES_AROUND] halls = facesAround(start);
    size_t index = 0;
    Turtle[FACE_CORNERS] corners = cornersOf(halls[index]);
    Room room = roomOf(corners, space, vaults);
    while (room.spire != Spire.none && index + 1 < halls.length) {
        index += 1;
        corners = cornersOf(halls[index]);
        room = roomOf(corners, space, vaults);
    }
    return corners[(room.stair + SPAWN_EDGE) % FACE_CORNERS];
}

struct Flat {
    double x = 0;
    double y = 0;
}

Flat hyperboloidOf(Flat klein) {
    double scale = 1 / sqrt(1 - klein.x * klein.x - klein.y * klein.y);
    return Flat(klein.x * scale, klein.y * scale);
}

Flat kleinOf(Flat spatial) {
    double scale = 1 / sqrt(1 + spatial.x * spatial.x + spatial.y * spatial.y);
    return Flat(spatial.x * scale, spatial.y * scale);
}

Flat spawnFrom(Flat door) {
    double sinhReach = sqrt(door.x * door.x + door.y * door.y);
    double nx = door.x / sinhReach;
    double ny = door.y / sinhReach;
    double coshReach = sqrt(1 + sinhReach * sinhReach);
    double qx = -sinh(SPAWN_BEFORE);
    double qt = cosh(SPAWN_BEFORE);
    double along = qx * nx;
    double moved = coshReach * along + sinhReach * qt;
    return Flat(moved * nx + qx - along * nx, moved * ny - along * ny);
}

Flat doorBefore(Flat spawn) {
    Flat wanted = hyperboloidOf(spawn);
    Flat door = wanted;
    foreach (_; 0 .. DOOR_ROUNDS) {
        Flat reached = spawnFrom(door);
        door = Flat(door.x + wanted.x - reached.x, door.y + wanted.y - reached.y);
    }
    return kleinOf(door);
}

double gridAt(Turtle frame, double klein) {
    double low = -SEARCHED_GRID;
    double high = SEARCHED_GRID;
    foreach (_; 0 .. GRID_ROUNDS) {
        double middle = (low + high) / 2;
        if (signedKleinOf(frame, middle) < klein) {
            low = middle;
        } else {
            high = middle;
        }
    }
    return (low + high) / 2;
}

enum uint RIG_EDGES = 2;

void risenVaults(const(Declare)* declare, Site site, const(Entered)* entered) {
    const(Vaults)* vaults = cast(const(Vaults)*) entered.state;
    Connection routed = Connection.forced(Style.hidden, Routing.routed, &vaults.connector);
    addVaults(declare, vaults);
    declare.foot(declare, VAULTS, &footTile, &routed, Connection.sizeof, 0);
    declare.openHorosphere(declare, site, VAULTS, RIG_EDGES);
}
