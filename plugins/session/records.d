module plugins.session.records;

import common.edits : RecordTag;

enum Record : ubyte {
    beacon,
    collector,
    planted,
    placedLiving,
    spool,
    cut,
    picked,
    mending,
    tap,
}

enum RecordTag BEACON_RECORD = RecordTag(Record.beacon);
enum RecordTag COLLECTOR_RECORD = RecordTag(Record.collector);
enum RecordTag PLANTED_RECORD = RecordTag(Record.planted);
enum RecordTag PLACED_LIVING_RECORD = RecordTag(Record.placedLiving);
enum RecordTag SPOOL_RECORD = RecordTag(Record.spool);
enum RecordTag CUT_RECORD = RecordTag(Record.cut);
enum RecordTag PICKED_RECORD = RecordTag(Record.picked);
enum RecordTag MENDING_RECORD = RecordTag(Record.mending);
enum RecordTag TAP_RECORD = RecordTag(Record.tap);
