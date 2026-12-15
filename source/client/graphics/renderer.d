module client.graphics.renderer;

import core.stdc.math : tanf;
import core.stdc.string : memcpy;
import bindings.platform : VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT, VK_ACCESS_HOST_READ_BIT, VK_ACCESS_TRANSFER_READ_BIT, VK_ACCESS_TRANSFER_WRITE_BIT, VK_BUFFER_USAGE_TRANSFER_DST_BIT, VK_ERROR_OUT_OF_DATE_KHR, VK_FORMAT_B8G8R8A8_SRGB, VK_IMAGE_ASPECT_COLOR_BIT, VK_IMAGE_LAYOUT_PRESENT_SRC_KHR, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, VK_IMAGE_LAYOUT_UNDEFINED, VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER, VK_STRUCTURE_TYPE_PRESENT_ID_KHR, VkPresentIdKHR, VkImage, VkImageLayout, VkImageMemoryBarrier, VkImageSubresourceRange, VK_PIPELINE_BIND_POINT_GRAPHICS, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, VK_PIPELINE_STAGE_HOST_BIT, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_QUERY_RESULT_64_BIT, VK_QUERY_TYPE_TIMESTAMP, VK_SHADER_STAGE_VERTEX_BIT, VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, VK_STRUCTURE_TYPE_MEMORY_BARRIER, VK_STRUCTURE_TYPE_PRESENT_INFO_KHR, VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO, VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO, VK_STRUCTURE_TYPE_SUBMIT_INFO, VK_NOT_READY, VK_SUBOPTIMAL_KHR, VK_SUBPASS_CONTENTS_INLINE, VK_SUCCESS, VkBuffer, VkBufferImageCopy, VkClearValue, VkCommandBuffer, VkCommandBufferBeginInfo, VkDescriptorSet, VkDevice, VkDeviceSize, VkDrawIndirectCommand, VkExtent2D, VkExtent3D, VkImageSubresourceLayers, VkMemoryBarrier, VkPhysicalDevice, VkPhysicalDeviceProperties, VkPipeline, VkPipelineStageFlags, VkPresentInfoKHR, VkQueryPool, VkQueryPoolCreateInfo, VkRect2D, VkRenderPassBeginInfo, VkResult, VkSubmitInfo, VkViewport, vkAcquireNextImageKHR, vkBeginCommandBuffer, vkCmdBeginRenderPass, vkCmdBindDescriptorSets, vkCmdBindPipeline, vkCmdCopyImageToBuffer, vkCmdDrawIndirect, vkCmdEndRenderPass, vkCmdNextSubpass, vkCmdPipelineBarrier, vkCmdPushConstants, vkCmdResetQueryPool, vkCmdSetScissor, vkCmdSetViewport, vkCmdWriteTimestamp, vkCreateQueryPool, vkDestroyQueryPool, vkDeviceWaitIdle, vkEndCommandBuffer, vkGetPhysicalDeviceProperties, vkGetQueryPoolResults, vkQueuePresentKHR, vkQueueSubmit, vkResetCommandBuffer, vkResetFences, vkWaitForFences;
import base.array : Array;
import base.clock : Deadline, NANOSECONDS_PER_MILLISECOND, nowMilliseconds;
import base.maybe : Maybe, MaybeIndex;
import base.numbers : lowerOf;
import base.parallel : Help;
import base.units : Speed, Time;
import client.graphics.base : SwapchainState;
import client.graphics.core : SurfaceSource, VulkanCore;
import client.graphics.crosshair : CrosshairPipeline;
import client.graphics.fog : FogPipeline;
import client.graphics.farmesh : FarMeshPipeline;
import client.graphics.farlamps : FarLampPipeline;
import client.farlamps : FarLamps, isInBlocks;
import client.airlight : AirTables, LitAirs, airUniformsOf, lightAtEye, shadeHaze, upShare;
import geometry.lorentz : Motion, Vec4;
import client.farview : FAR_VIEW_SURFACES, FarView, farMillisecondsFor, meshToWorld;
import common.worldgen.farmap : FarMesh;
import client.graphics.highlight : HighlightPipeline;
import client.graphics.overlay : HudPipeline, MarkerPipeline;
import client.graphics.post : PostChain;
import client.drawing : HudVertex, Marker;
import client.text : GlyphAtlas;
import client.graphics.pipeline : GpuBuffer, QUEUE_FAMILY_IGNORED, VULKAN_TRUE, expectSuccess;
import client.graphics.uniforms : HALF_VERTICAL_FOV;
import client.graphics.uniforms : CommonUniforms, HighlightTarget, LinearColor, PostSettings, adaptEye, commonUniforms, findHighlightTarget, perceivedFog, postSettings, unseenMaterials;
import common.material : MaterialSet, glowing, seeThrough;
import client.graphics.voxels.cull : CullPipeline;
import client.graphics.voxels.meshes : ChunkMeshes, Replaced;
import client.graphics.voxels.surface : DETAILS_BINDING, FACES_BINDING, LayoutPush, SurfacePipeline, TRANSFORMS_BINDING;
import client.images : PixelOrder;
import client.farfield : ShellColors;
import client.meshing : MeshStage, Mesher;
import client.world : Ahead, Arrival, LocalWorld, Rider;
import common.graph : Graph, NodeId;
import common.node : ChunkLayout, ChunkSlot, ChunkState;
import geometry.honeycomb : Corner;
import plugins.api.api : Material;
import plugins.api.flags : Flags;

enum float CLEAR_DEPTH = 0.0f;
enum float CLEAR_GLOW = 0.0f;
enum ulong NO_TIMEOUT = ulong.max;
enum double MESH_BUDGET_MILLISECONDS = 2.0;
enum double MESH_PASS_MILLISECONDS = 1000.0 / 60;
enum uint PIXEL_BYTES = 4;
enum uint OFFSCREEN_IMAGE = 0;
enum uint TIMESTAMP_COUNT = 9;
enum uint FRAME_START_STAMP = 0;
enum uint CULL_END_STAMP = 1;
enum uint SCENE_END_STAMP = 2;
enum uint FAR_END_STAMP = 3;
enum uint FOG_END_STAMP = 4;
enum uint POST_END_STAMP = 5;
enum uint FRAME_END_STAMP = 6;
enum uint FAR_MESH_START_STAMP = 7;
enum uint FAR_MESH_END_STAMP = 8;
enum ulong PRESENTS_AHEAD = 1;
enum ulong PRESENT_WAIT_NANOSECONDS = 100_000_000;

enum CaptureMark : ubyte {
    wanted,
    copying,
    ready,
}

enum SubmitKind : ubyte {
    offscreen,
    presenting,
}

enum Scene : ubyte {
    world,
    none,
}

enum RenderPace : ubyte {
    paced,
    whole,
}

struct GpuTimes {
    double frameMs = 0;
    double cullMs = 0;
    double sceneMs = 0;
    double farMs = 0;
    double fogMs = 0;
    double postMs = 0;
    double readbackMs = 0;
    double farMeshMs = 0;
}

struct FrameTimes {
    GpuTimes gpu;
    double fenceWaitMs = 0;
    double chunkUpdateMs = 0;
    double farViewMs = 0;
    double acquireMs = 0;
    double presentMs = 0;
}

struct GpuTimer {
    VkQueryPool pool;
    double millisecondsPerTick = 0;
    bool isRecorded;

    void setup(VkPhysicalDevice physicalDevice, VkDevice device) {
        VkPhysicalDeviceProperties properties;
        vkGetPhysicalDeviceProperties(physicalDevice, &properties);
        millisecondsPerTick = properties.limits.timestampPeriod / NANOSECONDS_PER_MILLISECOND;
        VkQueryPoolCreateInfo info;
        info.sType = VK_STRUCTURE_TYPE_QUERY_POOL_CREATE_INFO;
        info.queryType = VK_QUERY_TYPE_TIMESTAMP;
        info.queryCount = TIMESTAMP_COUNT;
        expectSuccess(vkCreateQueryPool(device, &info, null, &pool));
    }

    void begin(VkCommandBuffer commands) {
        vkCmdResetQueryPool(commands, pool, 0, TIMESTAMP_COUNT);
        vkCmdWriteTimestamp(commands, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, pool, FRAME_START_STAMP);
    }

    void markCullEnd(VkCommandBuffer commands) {
        vkCmdWriteTimestamp(commands, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, pool, CULL_END_STAMP);
    }

    void mark(VkCommandBuffer commands, uint stamp) {
        vkCmdWriteTimestamp(commands, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, pool, stamp);
    }

    void end(VkCommandBuffer commands) {
        vkCmdWriteTimestamp(commands, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT, pool, FRAME_END_STAMP);
        isRecorded = true;
    }

    GpuTimes read(VkDevice device, GpuTimes previous) {
        ulong[TIMESTAMP_COUNT] stamps;
        VkResult result = VK_NOT_READY;
        if (isRecorded) {
            result = vkGetQueryPoolResults(device, pool, 0, TIMESTAMP_COUNT, stamps.sizeof, stamps.ptr, ulong.sizeof, VK_QUERY_RESULT_64_BIT);
        }
        if (result == VK_SUCCESS) {
            return GpuTimes((stamps[FRAME_END_STAMP] - stamps[FRAME_START_STAMP]) * millisecondsPerTick, (stamps[CULL_END_STAMP] - stamps[FRAME_START_STAMP]) * millisecondsPerTick, (stamps[SCENE_END_STAMP] - stamps[CULL_END_STAMP]) * millisecondsPerTick, (stamps[FAR_END_STAMP] - stamps[SCENE_END_STAMP]) * millisecondsPerTick, (stamps[FOG_END_STAMP] - stamps[FAR_END_STAMP]) * millisecondsPerTick, (stamps[POST_END_STAMP] - stamps[FOG_END_STAMP]) * millisecondsPerTick, (stamps[FRAME_END_STAMP] - stamps[POST_END_STAMP]) * millisecondsPerTick, (stamps[FAR_MESH_END_STAMP] - stamps[FAR_MESH_START_STAMP]) * millisecondsPerTick);
        } else {
            return previous;
        }
    }

    void cleanup(VkDevice device) {
        vkDestroyQueryPool(device, pool, null);
    }
}

struct Renderer {
    VulkanCore core;
    SwapchainState swapchain;
    SurfacePipeline voxels;
    ChunkMeshes meshes;
    CullPipeline cull;
    FogPipeline fog;
    FarMeshPipeline farMesh;
    FarView farView;
    FarLampPipeline farLampPipeline;
    FarLamps farLamps;
    Mesher eyeMesher;
    AirTables airTables;
    float hazeOpen = 0;
    Maybe!uint farEpoch;
    RenderPace pace;
    HighlightPipeline highlight;
    CrosshairPipeline crosshair;
    HudPipeline hud;
    MarkerPipeline marker;
    const(HudVertex)[] hudVertices;
    const(Marker)[] markers;
    const(GlyphAtlas)* atlas;
    GpuTimer timer;
    FrameTimes frameTimes;
    GpuBuffer readback;
    Array!ubyte captured;
    VkExtent2D capturedExtent;
    VkExtent2D copiedExtent;
    LinearColor fogLinear = LinearColor(0, 0, 0, 1);
    ChunkLayout layout;
    MaterialSet unseen;
    PostChain post;
    Maybe!uint worldEpoch;
    ShellColors shellColors;
    MaybeIndex!uint acquiredImage;
    ubyte dimension;
    uint backlog;
    ulong presentCount;
    Flags!CaptureMark captureMarks;

    const(char)* setup(SurfaceSource source, ubyte chunkDimension) {
        prepare(chunkDimension);
        const(char)* problem = core.setup(source);
        if (problem is null) {
            swapchain.setup(core.physicalDevice, core.device, core.surface, core.graphicsQueueFamily);
            ensureReadback();
            setupPipelines();
        }
        return problem;
    }

    void ensureReadback() {
        VkDeviceSize size = cast(VkDeviceSize) swapchain.extent.width * swapchain.extent.height * PIXEL_BYTES;
        if (swapchain.isReadable && readback.size != size) {
            readback.destroy(core.device);
            readback = GpuBuffer.makeReadable(core.physicalDevice, core.device, size, VK_BUFFER_USAGE_TRANSFER_DST_BIT);
        }
    }

    const(ubyte)[] capturedImage() const {
        if (captureMarks.has(CaptureMark.ready)) {
            return captured.slice();
        } else {
            return null;
        }
    }

    PixelOrder capturedOrder() const {
        if (swapchain.format == VK_FORMAT_B8G8R8A8_SRGB) {
            return PixelOrder.bgra;
        } else {
            return PixelOrder.rgba;
        }
    }

    const(char)* setupOffscreen(VkExtent2D extent, ubyte chunkDimension) {
        prepare(chunkDimension);
        const(char)* problem = core.setupOffscreen();
        if (problem is null) {
            swapchain.setupOffscreen(core.physicalDevice, core.device, core.graphicsQueueFamily, extent);
            readback = GpuBuffer.makeReadable(core.physicalDevice, core.device, cast(VkDeviceSize) extent.width * extent.height * PIXEL_BYTES, VK_BUFFER_USAGE_TRANSFER_DST_BIT);
            setupPipelines();
        }
        return problem;
    }

    void prepare(ubyte chunkDimension) {
        dimension = chunkDimension;
        eyeMesher.setup(chunkDimension);
        farLamps = FarLamps.make();
    }

    void setupPipelines() {
        meshes.setup(core.physicalDevice, core.device, dimension);
        voxels.setup(core.physicalDevice, core.device, swapchain.renderPass, core.graphicsQueue, swapchain.commandPool, swapchain.depthView, swapchain.glowView, swapchain.farView);
        cull.setup(core.device, voxels.commonUbo.buffer);
        bindMeshBuffers();
        fog.setup(core.device, swapchain.renderPass, voxels.commonLayout);
        farMesh.setup(core.device, swapchain.renderPass, voxels.commonLayout);
        farLampPipeline.setup(core.physicalDevice, core.device, swapchain.renderPass, voxels.commonLayout);
        highlight.setup(core.device, swapchain.renderPass, voxels.commonLayout);
        post.setup(core.physicalDevice, core.device, swapchain);
        crosshair.setup(core.device, post.compositePass);
        hud.setup(core.physicalDevice, core.device, post.compositePass);
        marker.setup(core.device, swapchain.renderPass, voxels.commonLayout);
        timer.setup(core.physicalDevice, core.device);
    }

    void bindMeshBuffers() {
        voxels.bindStorage(core.device, FACES_BINDING, meshes.faces.buffer);
        voxels.bindStorage(core.device, TRANSFORMS_BINDING, meshes.transforms.buffer);
        voxels.bindStorage(core.device, DETAILS_BINDING, meshes.details.buffer);
        cull.bindBuffers(core.device, meshes);
    }

    void beginFrame() {
        double waitStart = nowMilliseconds();
        expectSuccess(vkWaitForFences(core.device, 1, &swapchain.inFlightFence, VULKAN_TRUE, NO_TIMEOUT));
        double acquireStart = nowMilliseconds();
        frameTimes.fenceWaitMs = acquireStart - waitStart;
        if (swapchain.isMinimized()) {
            recreateSwapchain();
        }
        if (!swapchain.isOffscreen && !swapchain.isMinimized()) {
            uint imageIndex;
            VkResult acquired = vkAcquireNextImageKHR(core.device, swapchain.swapchain, NO_TIMEOUT, swapchain.imageAvailableSemaphore, null, &imageIndex);
            if (acquired == VK_ERROR_OUT_OF_DATE_KHR) {
                recreateSwapchain();
            } else {
                expectAcquired(acquired);
                acquiredImage = MaybeIndex!uint.of(imageIndex);
            }
        }
        frameTimes.acquireMs = nowMilliseconds() - acquireStart;
    }

    void render(ref LocalWorld world, Speed walkSpeed, Time elapsed) {
        captureMarks.clear(CaptureMark.ready);
        if (!swapchain.isMinimized()) {
            renderFrame(world, walkSpeed, elapsed);
        }
        acquiredImage = MaybeIndex!uint.init;
    }

    void renderHudOnly() {
        captureMarks.clear(CaptureMark.ready);
        if (!swapchain.isMinimized()) {
            frameTimes.gpu = timer.read(core.device, frameTimes.gpu);
            if (captureMarks.has(CaptureMark.copying)) {
                takeCopy();
            }
            hud.upload(hudVertices);
            submitFrame(Maybe!HighlightTarget.init, PostSettings.init, Scene.none);
        }
        acquiredImage = MaybeIndex!uint.init;
    }

    uint meshBacklog() const {
        return backlog;
    }

    void renderFrame(ref LocalWorld world, Speed walkSpeed, Time elapsed) {
        layout = world.graph.layout;
        world.lenses.refresh(world.graph.edits);
        fogLinear = perceivedFog(world);
        double updateStart = nowMilliseconds();
        frameTimes.gpu = timer.read(core.device, frameTimes.gpu);
        if (captureMarks.has(CaptureMark.copying)) {
            takeCopy();
        }
        hud.upload(hudVertices);
        size_t unloadedCount = world.unloaded.length;
        updateChunks(world);
        double farStart = nowMilliseconds();
        if (farEpoch != Maybe!uint.of(world.epoch)) {
            world.evictor.releaseHeld();
            farView.release();
            farView = FarView.init;
            farView.begin(world, swapchain.extent.height, HALF_VERTICAL_FOV.value, farLamps.surfaces);
            farMesh.clear();
            farEpoch = Maybe!uint.of(world.epoch);
        }
        farView.advance(world, farDeadline(world));
        if (farView.hasMesh()) {
            FarMesh built = farView.takeMesh();
            farMesh.upload(core.physicalDevice, core.device, built, FAR_VIEW_SURFACES);
            built.release();
        }
        farMesh.place(meshToWorld(world, farMesh.node));
        frameTimes.farViewMs = nowMilliseconds() - farStart;
        float halfTangent = tanf(HALF_VERTICAL_FOV.value) * world.view.fieldTangentScale.value;
        farLamps.advance(world, halfTangent, swapchain.extent.height, walkSpeed);
        if (unloadedCount > 0 || world.listVersion != farLamps.shownVersion) {
            farLamps.showUndrawn(world.listVersion, (NodeId id, Corner corner) => isInBlocks(world.graph, meshes, id, corner));
        }
        farLamps.settleShown((NodeId id, Corner corner) => isInBlocks(world.graph, meshes, id, corner));
        farLampPipeline.upload(farLamps, halfTangent, swapchain.sceneExtent.height);
        if (world.graph.structures.blueprint.shell.exists) {
            shellColors.settle(world.graph.structures.blueprint.shell, world.epoch);
        }
        CommonUniforms uniforms = commonUniforms(world, fogLinear, swapchain.extent.width, swapchain.extent.height, swapchain.renderedScale(), meshes.detailFill.stage, shellColors);
        LitAirs lit = meshes.settleAirs(world);
        uniforms.airs = airUniformsOf(airTables, lit);
        Maybe!float open = upShare(world, world.cameraPosition, eyeMesher);
        if (open.exists) {
            hazeOpen = open.value;
            world.adaptEye(lightAtEye(lit, uniforms.airs, uniforms.eye.v.as!double(), hazeOpen), elapsed);
        }
        shadeHaze(uniforms.airs, hazeOpen, world.fogColor);
        voxels.updateCommonUbo(uniforms);
        unseen = unseenMaterials(world, uniforms);
        frameTimes.chunkUpdateMs = nowMilliseconds() - updateStart;
        world.planAhead();
        if (world.ahead == Ahead.started) {
            meshes.batch.tally.paintOpen += 1;
        }
        farLamps.rideAhead(world);
        passMeshes(world);
        Maybe!HighlightTarget target = findHighlightTarget(world);
        submitFrame(target, postSettings(world, elapsed), Scene.world);
    }

    Deadline farDeadline(ref const LocalWorld world) const {
        final switch (pace) {
            case RenderPace.paced:
                return Deadline.at(nowMilliseconds() + farMillisecondsFor(world));
            case RenderPace.whole:
                return Deadline.init;
        }
    }

    void submitFrame(Maybe!HighlightTarget target, PostSettings settings, Scene scene) {
        if (swapchain.isOffscreen) {
            expectSuccess(vkResetFences(core.device, 1, &swapchain.inFlightFence));
            recordCommands(OFFSCREEN_IMAGE, target, settings, scene);
            submit(SubmitKind.offscreen, OFFSCREEN_IMAGE);
        } else if (acquiredImage.exists) {
            double presentStart = nowMilliseconds();
            expectSuccess(vkResetFences(core.device, 1, &swapchain.inFlightFence));
            recordCommands(acquiredImage.value, target, settings, scene);
            submit(SubmitKind.presenting, acquiredImage.value);
            present(acquiredImage.value);
            frameTimes.presentMs = nowMilliseconds() - presentStart;
        }
    }

    void updateChunks(ref LocalWorld world) {
        if (!worldEpoch.exists || world.epoch != worldEpoch.value) {
            meshes.forgetWorld();
            worldEpoch = Maybe!uint.of(world.epoch);
        }
        meshes.beginFrame();
        meshes.forget(world.unloaded.slice());
        world.unloaded.clear();
        meshes.list(world.nearby[world.published], world.listVersion);
        meshes.settleDetail(world);
        meshes.settleLight(world, swapchain.extent.height);
        meshChanged(world);
        if (meshes.replaced.has(Replaced.faces) || meshes.replaced.has(Replaced.drawBuffers)) {
            bindMeshBuffers();
        }
    }

    void meshChanged(ref LocalWorld world) {
        uint meshedBefore = meshes.meshedChunks;
        bool backlogged = meshes.batch.stage == MeshStage.joined || world.graph.chunks.hasChanges();
        applyMeshes(world);
        if (world.graph.chunks.hasChanges() && !isMeshedAcross(world)) {
            meshes.batch.begin(world, world.streamer.workerCount + 1, meshes.dimension, Deadline.at(nowMilliseconds() + world.meshMilliseconds(MESH_BUDGET_MILLISECONDS)), Help.given);
            world.streamer.runParallel(&meshes.batch.job);
            meshes.batch.tally.join.add(nowMilliseconds() - meshes.batch.began);
            meshes.batch.settle(world.graph, world.streamer, world.listVersion);
            applyMeshes(world);
        }
        meshes.batch.tally.frames += 1;
        if (backlogged) {
            meshes.batch.tally.backlogged += 1;
            meshes.batch.tally.appliedBacklogged += meshes.meshedChunks - meshedBefore;
        }
        backlog = cast(uint) world.graph.chunks.pending().length;
        world.settleMeshing(backlog);
    }

    void applyMeshes(ref LocalWorld world) {
        if (meshes.batch.stage == MeshStage.joined) {
            meshes.applyJoined(world.nearby[world.published]);
            foreach (worker; meshes.batch.workers.slice()) {
                foreach (record; worker.records.slice()) {
                    if (record.block.exists) {
                        farLamps.hideIfDrawn(world.graph.idAt(record.slot.slot), record.slot.corner, (NodeId id, Corner corner) => isInBlocks(world.graph, meshes, id, corner));
                    }
                }
            }
        }
    }

    bool isMeshedAcross(ref const LocalWorld world) const {
        return pace == RenderPace.paced && world.meshing == Arrival.settled && world.streamer.workerCount > 0;
    }

    void passMeshes(ref LocalWorld world) {
        if (world.graph.chunks.hasChanges() && isMeshedAcross(world)) {
            meshes.batch.begin(world, world.streamer.workerCount + 1, meshes.dimension, Deadline.at(nowMilliseconds() + MESH_PASS_MILLISECONDS), Help.withheld);
            world.passMeshes(Rider(&meshes.batch.job, &settleMeshPass, &this), meshes.batch.began + MESH_BUDGET_MILLISECONDS);
        }
    }

    void recordCommands(uint imageIndex, Maybe!HighlightTarget target, PostSettings settings, Scene scene) {
        VkCommandBuffer commands = swapchain.commandBuffer;
        vkResetCommandBuffer(commands, 0);
        VkCommandBufferBeginInfo beginInfo;
        beginInfo.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO;
        vkBeginCommandBuffer(commands, &beginInfo);
        timer.begin(commands);
        if (scene == Scene.world) {
            meshes.recordUploads(commands);
            cull.record(commands, meshes.drawableCount);
        }
        timer.markCullEnd(commands);
        if (atlas !is null) {
            hud.recordAtlasUpload(commands, *atlas);
        }
        VkClearValue[3] clears;
        clears[0].color.float32 = [fogLinear.red, fogLinear.green, fogLinear.blue, CLEAR_GLOW];
        clears[1].depthStencil.depth = CLEAR_DEPTH;
        VkRenderPassBeginInfo passInfo;
        passInfo.sType = VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO;
        passInfo.renderPass = swapchain.renderPass;
        passInfo.framebuffer = swapchain.sceneFramebuffer;
        passInfo.renderArea.extent = swapchain.sceneExtent;
        passInfo.clearValueCount = clears.length;
        passInfo.pClearValues = clears.ptr;
        vkCmdBeginRenderPass(commands, &passInfo, VK_SUBPASS_CONTENTS_INLINE);
        VkViewport viewport = VkViewport(0, 0, cast(float) swapchain.sceneExtent.width, cast(float) swapchain.sceneExtent.height, 0, 1);
        vkCmdSetViewport(commands, 0, 1, &viewport);
        VkRect2D scissor;
        scissor.extent = swapchain.sceneExtent;
        vkCmdSetScissor(commands, 0, 1, &scissor);
        if (scene == Scene.world) {
            recordScene(commands, target);
        } else {
            timer.mark(commands, FAR_MESH_START_STAMP);
            timer.mark(commands, FAR_MESH_END_STAMP);
        }
        timer.mark(commands, SCENE_END_STAMP);
        vkCmdNextSubpass(commands, VK_SUBPASS_CONTENTS_INLINE);
        if (scene == Scene.world) {
            fog.drawFar(commands, voxels.commonSet);
        }
        timer.mark(commands, FAR_END_STAMP);
        vkCmdNextSubpass(commands, VK_SUBPASS_CONTENTS_INLINE);
        if (scene == Scene.world) {
            fog.draw(commands, voxels.commonSet);
        }
        timer.mark(commands, FOG_END_STAMP);
        vkCmdEndRenderPass(commands);
        post.recordGlare(commands);
        post.beginComposite(commands, imageIndex, swapchain.extent, settings);
        vkCmdNextSubpass(commands, VK_SUBPASS_CONTENTS_INLINE);
        if (scene == Scene.world) {
            crosshair.draw(commands, cast(float) swapchain.extent.width / cast(float) swapchain.extent.height);
        }
        hud.draw(commands);
        vkCmdEndRenderPass(commands);
        timer.mark(commands, POST_END_STAMP);
        post.advance();
        if (swapchain.isOffscreen) {
            recordReadback(commands, swapchain.offscreenImage);
        } else if (captureMarks.has(CaptureMark.wanted) && swapchain.isReadable) {
            recordPresentedReadback(commands, swapchain.images[imageIndex]);
            captureMarks.set(CaptureMark.copying);
            copiedExtent = swapchain.extent;
        }
        timer.end(commands);
        vkEndCommandBuffer(commands);
    }

    void recordVoxels(VkCommandBuffer commands, VkPipeline pipeline, uint clearPass, VkBuffer draws) {
        vkCmdBindPipeline(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline);
        VkDescriptorSet[2] sets = [
            voxels.commonSet,
            voxels.staticSet,
        ];
        vkCmdBindDescriptorSets(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, voxels.pipelineLayout, 0, sets.length, sets.ptr, 0, null);
        LayoutPush layoutPush = LayoutPush(layout.dimension, layout.cellRatio, glowing.words, unseen.words, seeThrough.words, clearPass);
        vkCmdPushConstants(commands, voxels.pipelineLayout, VK_SHADER_STAGE_VERTEX_BIT, 0, LayoutPush.sizeof, &layoutPush);
        uint drawn = 0;
        while (drawn < meshes.drawableCount) {
            uint batch = lowerOf(meshes.drawableCount - drawn, core.maxDrawIndirectCount);
            vkCmdDrawIndirect(commands, draws, cast(VkDeviceSize) drawn * VkDrawIndirectCommand.sizeof, batch, VkDrawIndirectCommand.sizeof);
            drawn += batch;
        }
    }

    void recordScene(VkCommandBuffer commands, Maybe!HighlightTarget target) {
        recordVoxels(commands, voxels.pipeline, 0, meshes.commands.buffer);
        timer.mark(commands, FAR_MESH_START_STAMP);
        farMesh.draw(commands, voxels.commonSet);
        timer.mark(commands, FAR_MESH_END_STAMP);
        farLampPipeline.draw(commands, voxels.commonSet);
        if (target.exists) {
            highlight.draw(commands, voxels.commonSet, target.value.model, target.value.low, target.value.high);
        }
        marker.draw(commands, voxels.commonSet, markers);
        recordVoxels(commands, voxels.clearPipeline, 1, meshes.clearCommands.buffer);
    }

    void takeCopy() {
        size_t bytes = cast(size_t) copiedExtent.width * copiedExtent.height * PIXEL_BYTES;
        captured.resize(bytes);
        memcpy(captured.ptr, readback.mapped, bytes);
        capturedExtent = copiedExtent;
        captureMarks.set(CaptureMark.ready);
        captureMarks.clear(CaptureMark.copying);
    }

    void recordPresentedReadback(VkCommandBuffer commands, VkImage image) {
        imageBarrier(commands, image, VK_IMAGE_LAYOUT_PRESENT_SRC_KHR, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT, VK_ACCESS_TRANSFER_READ_BIT, VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT);
        recordReadback(commands, image);
        imageBarrier(commands, image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, VK_IMAGE_LAYOUT_PRESENT_SRC_KHR, VK_ACCESS_TRANSFER_READ_BIT, 0, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_BOTTOM_OF_PIPE_BIT);
    }

    void recordReadback(VkCommandBuffer commands, VkImage image) {
        VkBufferImageCopy region;
        region.imageSubresource = VkImageSubresourceLayers(VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1);
        region.imageExtent = VkExtent3D(swapchain.extent.width, swapchain.extent.height, 1);
        vkCmdCopyImageToBuffer(commands, image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, readback.buffer, 1, &region);
        VkMemoryBarrier barrier;
        barrier.sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER;
        barrier.srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
        barrier.dstAccessMask = VK_ACCESS_HOST_READ_BIT;
        vkCmdPipelineBarrier(commands, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_HOST_BIT, 0, 1, &barrier, 0, null, 0, null);
    }

    void submit(SubmitKind kind, uint imageIndex) {
        VkPipelineStageFlags waitStage = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        VkSubmitInfo submitInfo;
        submitInfo.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO;
        submitInfo.commandBufferCount = 1;
        submitInfo.pCommandBuffers = &swapchain.commandBuffer;
        if (kind == SubmitKind.presenting) {
            submitInfo.waitSemaphoreCount = 1;
            submitInfo.pWaitSemaphores = &swapchain.imageAvailableSemaphore;
            submitInfo.pWaitDstStageMask = &waitStage;
            submitInfo.signalSemaphoreCount = 1;
            submitInfo.pSignalSemaphores = &swapchain.renderFinishedSemaphores[imageIndex];
        }
        expectSuccess(vkQueueSubmit(core.graphicsQueue, 1, &submitInfo, swapchain.inFlightFence));
    }

    void present(uint imageIndex) {
        VkPresentInfoKHR presentInfo;
        presentInfo.sType = VK_STRUCTURE_TYPE_PRESENT_INFO_KHR;
        presentInfo.waitSemaphoreCount = 1;
        presentInfo.pWaitSemaphores = &swapchain.renderFinishedSemaphores[imageIndex];
        presentInfo.swapchainCount = 1;
        presentInfo.pSwapchains = &swapchain.swapchain;
        presentInfo.pImageIndices = &imageIndex;
        ulong presentId = presentCount + 1;
        VkPresentIdKHR ids;
        ids.sType = VK_STRUCTURE_TYPE_PRESENT_ID_KHR;
        ids.swapchainCount = 1;
        ids.pPresentIds = &presentId;
        if (core.isPresentWaitable()) {
            presentInfo.pNext = &ids;
        }
        VkResult presented = vkQueuePresentKHR(core.graphicsQueue, &presentInfo);
        presentCount = presentId;
        if (presented == VK_ERROR_OUT_OF_DATE_KHR || presented == VK_SUBOPTIMAL_KHR) {
            recreateSwapchain();
        } else {
            expectSuccess(presented);
        }
    }

    const(ubyte)[] capture() {
        expectSuccess(vkWaitForFences(core.device, 1, &swapchain.inFlightFence, VULKAN_TRUE, NO_TIMEOUT));
        return (cast(const(ubyte)*) readback.mapped)[0 .. readback.size];
    }

    void waitForDisplay() {
        if (core.isPresentWaitable() && presentCount > PRESENTS_AHEAD) {
            core.waitForPresent(core.device, swapchain.swapchain, presentCount - PRESENTS_AHEAD, PRESENT_WAIT_NANOSECONDS);
        }
    }

    void rescale(float scale) {
        if (scale != swapchain.scaleSetting) {
            swapchain.scaleSetting = scale;
            recreateSwapchain();
        }
    }

    void recreateSwapchain() {
        swapchain.recreate(core.device);
        post.rebuild(core.physicalDevice, core.device, swapchain);
        presentCount = 0;
        captureMarks.clear(CaptureMark.copying);
        if (!swapchain.isMinimized()) {
            ensureReadback();
            voxels.updateInputDescriptors(core.device, swapchain.depthView, swapchain.glowView, swapchain.farView);
        }
    }

    void cleanup() {
        vkDeviceWaitIdle(core.device);
        timer.cleanup(core.device);
        marker.cleanup(core.device);
        hud.cleanup(core.device);
        crosshair.cleanup(core.device);
        post.cleanup(core.device);
        highlight.cleanup(core.device);
        fog.cleanup(core.device);
        farMesh.cleanup(core.device);
        farLampPipeline.cleanup(core.device);
        farLamps.release();
        farView.release();
        eyeMesher.release();
        cull.cleanup(core.device);
        voxels.cleanup(core.device);
        meshes.cleanup();
        readback.destroy(core.device);
        captured.release();
        swapchain.cleanup(core.device);
        core.cleanup();
    }
}

void settleMeshPass(void* context, ref LocalWorld world) {
    Renderer* renderer = cast(Renderer*) context;
    renderer.meshes.batch.tally.join.add(nowMilliseconds() - world.meshJoined);
    renderer.meshes.batch.tallyTail(world.meshStopped);
    renderer.meshes.batch.settle(world.graph, world.streamer, world.listVersion);
}

void imageBarrier(VkCommandBuffer commands, VkImage image, VkImageLayout from, VkImageLayout to, uint sourceAccess, uint destinationAccess, uint sourceStage, uint destinationStage) {
    VkImageMemoryBarrier barrier;
    barrier.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER;
    barrier.srcAccessMask = sourceAccess;
    barrier.dstAccessMask = destinationAccess;
    barrier.oldLayout = from;
    barrier.newLayout = to;
    barrier.srcQueueFamilyIndex = QUEUE_FAMILY_IGNORED;
    barrier.dstQueueFamilyIndex = QUEUE_FAMILY_IGNORED;
    barrier.image = image;
    barrier.subresourceRange = VkImageSubresourceRange(VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1);
    vkCmdPipelineBarrier(commands, sourceStage, destinationStage, 0, 0, null, 0, null, 1, &barrier);
}

void expectAcquired(VkResult acquired) {
    if (acquired != VK_SUBOPTIMAL_KHR) {
        expectSuccess(acquired);
    }
}
