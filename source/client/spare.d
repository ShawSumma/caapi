module client.spare;

import base.clock : Deadline, MILLISECONDS_PER_SECOND, nowMilliseconds;
import base.parallel : WorkerIndex;
import client.system : pauseFor;
import client.tasks : takeTask;
import client.world : Arrival, LocalWorld;
import common.graph : Overlap;

enum double SPARE_MARGIN_MILLISECONDS = 1.0;
enum double SPARE_LEAST_MILLISECONDS = 0.5;
enum double SPARE_PAUSE_MILLISECONDS = 0.1;

void spendSpare(ref LocalWorld world, double frameMilliseconds) {
    double end = world.frameBegan + frameMilliseconds - SPARE_MARGIN_MILLISECONDS;
    while (world.graph.overlap == Overlap.pipelined && nowMilliseconds() < end - SPARE_LEAST_MILLISECONDS && !world.isWorldgenSettled()) {
        world.loadFurther(Deadline.at(end));
        bool worked = false;
        if (world.arrival == Arrival.loading) {
            worked = world.streamer.pool.workAhead();
        }
        if (!worked && nowMilliseconds() < end) {
            worked = takeTask(world.streamer.queues, WorkerIndex.main);
        }
        if (!worked) {
            pauseFor(SPARE_PAUSE_MILLISECONDS / MILLISECONDS_PER_SECOND);
        }
    }
}
