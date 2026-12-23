module client.spare;

import base.clock : Deadline, MILLISECONDS_PER_SECOND, nowMilliseconds;
import base.parallel : MAIN_WORKER;
import client.system : pauseFor;
import client.tasks : takeTask;
import client.world : Arrival, DISPLAY_FRAME_MILLISECONDS, LocalWorld;
import common.graph : Overlap;

enum double SPARE_MARGIN_MILLISECONDS = 1.0;
enum double SPARE_PAUSE_MILLISECONDS = 0.1;

void spendSpare(ref LocalWorld world) {
    double end = world.frameBegan + DISPLAY_FRAME_MILLISECONDS - SPARE_MARGIN_MILLISECONDS;
    while (world.arrival == Arrival.loading && world.graph.overlap == Overlap.pipelined && nowMilliseconds() < end) {
        world.loadFurther(Deadline.at(end));
        bool worked = world.streamer.pool.workAhead();
        if (!worked) {
            worked = takeTask(world.streamer.queues, MAIN_WORKER);
        }
        if (!worked) {
            pauseFor(SPARE_PAUSE_MILLISECONDS / MILLISECONDS_PER_SECOND);
        }
    }
}
