module app.scripts.drives;

import app.drive : CAPTURE_DIRECTORY, DriveAction, DriveKey, NamedDrive, Toggle, captureTo, framesOf, holdKey, logging, moveBy, releaseKey, summaryOf, tapKey, watching;

enum uint LOAD_FRAMES = 300;
enum uint STILL_FRAMES = 30;
enum double TURN_COUNTS = 300;
enum uint TURN_FRAMES = 60;
enum uint FLY_FRAMES = 180;
enum double WALK_COUNTS = 1500;
enum uint WALK_FRAMES = 300;

immutable DriveAction[] FLY = [
    framesOf(LOAD_FRAMES),
    summaryOf("loading"),
    tapKey(DriveKey.n),
    holdKey(DriveKey.w),
    logging(Toggle.on),
    framesOf(FLY_FRAMES),
    logging(Toggle.off),
    releaseKey(DriveKey.w),
    summaryOf("flying forward in noclip"),
];

immutable DriveAction[] TURN = [
    framesOf(LOAD_FRAMES),
    summaryOf("loading"),
    watching(Toggle.on),
    captureTo(CAPTURE_DIRECTORY ~ "/drivestill1.png"),
    framesOf(STILL_FRAMES),
    summaryOf("standing still"),
    moveBy(TURN_COUNTS, 0, TURN_FRAMES),
    summaryOf("turning by mouse"),
    captureTo(CAPTURE_DIRECTORY ~ "/driveturned1.png"),
    framesOf(1),
    tapKey(DriveKey.n),
    holdKey(DriveKey.w),
    framesOf(FLY_FRAMES),
    releaseKey(DriveKey.w),
    summaryOf("flying forward in noclip"),
    captureTo(CAPTURE_DIRECTORY ~ "/driveflown1.png"),
    framesOf(1),
];

immutable DriveAction[] WALK = [
    framesOf(LOAD_FRAMES),
    summaryOf("loading"),
    logging(Toggle.on),
    watching(Toggle.on),
    holdKey(DriveKey.w),
    moveBy(WALK_COUNTS, 0, WALK_FRAMES),
    releaseKey(DriveKey.w),
    logging(Toggle.off),
    summaryOf("walking and turning"),
];

immutable NamedDrive[] DRIVES = [
    NamedDrive("walk", WALK),
    NamedDrive("fly", FLY),
    NamedDrive("turn", TURN),
];
