module client.graphics.voxels.meshes;

import core.stdc.string : memcpy;
import bindings.platform : VK_ACCESS_SHADER_READ_BIT, VK_ACCESS_TRANSFER_READ_BIT, VK_ACCESS_TRANSFER_WRITE_BIT, VK_BUFFER_USAGE_INDIRECT_BUFFER_BIT, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, VK_BUFFER_USAGE_TRANSFER_DST_BIT, VK_BUFFER_USAGE_TRANSFER_SRC_BIT, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_VERTEX_SHADER_BIT, VK_STRUCTURE_TYPE_MEMORY_BARRIER, VkBuffer, VkBufferCopy, VkBufferUsageFlags, VkCommandBuffer, VkDevice, VkDeviceSize, VkDrawIndirectCommand, VkMemoryBarrier, VkPhysicalDevice, vkCmdCopyBuffer, vkCmdPipelineBarrier;
import base.allocator : RangeAllocator;
import base.array : Array, grownCapacity;
import base.maybe : MaybeIndex;
import client.graphics.pipeline : GpuBuffer;
import client.graphics.voxels.drawlist : CubeFrame, DrawList, DrawableRecord, INITIAL_DETAIL_CAPACITY, INITIAL_FACE_CAPACITY, ListedNode, cubeFrameTable;
import client.meshing : Quad;
import common.detail : FaceDetail;
import common.traversal : NearbyScratch;
import contract.flags : Flags;
import geometry.honeycomb : CORNER_COUNT;
import geometry.lorentz : MATRIX_FLOATS, Vec4;

enum uint INITIAL_STAGING_FACES = 2 ^^ 16;
enum uint INITIAL_DRAWABLE_CAPACITY = 2 ^^ 14;
enum uint INITIAL_NODE_CAPACITY = 2 ^^ 16;

struct DrawTransform {
    float[MATRIX_FLOATS] transform;
    Vec4!float reversed;
    uint[4] lit;
}

enum Replaced : ubyte {
    faces,
    drawBuffers,
}

struct BufferCopy {
    VkBuffer source;
    VkBuffer destination;
    VkDeviceSize size;
}

enum DetailMemory : ubyte {
    absent,
    held,
}

struct DeviceArray(T) {
    GpuBuffer device;
    GpuBuffer staging;
    Array!VkBufferCopy uploads;
    uint staged;
    uint stagingCapacity;

    void hold(VkPhysicalDevice physicalDevice, VkDevice logical, uint capacity) {
        device = GpuBuffer.makeDeviceLocal(physicalDevice, logical, cast(VkDeviceSize) capacity * T.sizeof, faceUsage());
        staging = GpuBuffer.makeMapped(physicalDevice, logical, cast(VkDeviceSize) INITIAL_STAGING_FACES * T.sizeof, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        stagingCapacity = INITIAL_STAGING_FACES;
    }

    void begin() {
        uploads.clear();
        staged = 0;
    }

    void upload(const(T)[] made, uint deviceOffset) {
        memcpy(cast(T*) staging.mapped + staged, made.ptr, made.length * T.sizeof);
        uploads.append(VkBufferCopy(cast(VkDeviceSize) staged * T.sizeof, cast(VkDeviceSize) deviceOffset * T.sizeof, made.length * T.sizeof));
        staged += cast(uint) made.length;
    }

    void record(VkCommandBuffer commandBuffer) {
        if (uploads.length > 0) {
            vkCmdCopyBuffer(commandBuffer, staging.buffer, device.buffer, cast(uint) uploads.length, uploads.ptr);
        }
    }

    void destroy(VkDevice logical) {
        device.destroy(logical);
        staging.destroy(logical);
        uploads.release();
    }
}

struct ChunkMeshes {
    mixin DrawList;

    DeviceArray!Quad faces;
    DeviceArray!FaceDetail details;
    DetailMemory detailMemory;
    GpuBuffer cubeFrames;
    GpuBuffer nodes;
    GpuBuffer drawables;
    GpuBuffer transforms;
    GpuBuffer commands;
    GpuBuffer clearCommands;
    Array!BufferCopy growthCopies;
    Array!GpuBuffer retired;
    VkPhysicalDevice physicalDevice;
    VkDevice device;
    uint drawableCapacity;
    uint nodeCapacity;
    ubyte dimension;
    Flags!Replaced replaced;

    void setup(VkPhysicalDevice physical, VkDevice logical, ubyte chunkDimension) {
        physicalDevice = physical;
        device = logical;
        dimension = chunkDimension;
        CubeFrame[CORNER_COUNT] table = cubeFrameTable();
        cubeFrames = GpuBuffer.makeFilled(physicalDevice, device, table[], VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
        faces.hold(physicalDevice, device, INITIAL_FACE_CAPACITY);
        allocator.grow(INITIAL_FACE_CAPACITY);
        details.device = GpuBuffer.makeDeviceLocal(physicalDevice, device, FaceDetail.sizeof, faceUsage());
        growDrawBuffers(INITIAL_DRAWABLE_CAPACITY);
        replaceNodes(INITIAL_NODE_CAPACITY);
    }

    void growNodes(uint capacity) {
        nodes = replacedMapped(nodes, cast(VkDeviceSize) capacity * MATRIX_FLOATS * float.sizeof);
        nodeCapacity = capacity;
    }

    void storeNode(uint render, float[MATRIX_FLOATS] matrix) {
        (cast(float[MATRIX_FLOATS]*) nodes.mapped)[render] = matrix;
    }

    void storeDrawableNode(uint drawable, ListedNode node) {
        (cast(DrawableRecord*) drawables.mapped)[drawable].node = node;
    }

    void storeDrawable(uint drawable, DrawableRecord record) {
        (cast(DrawableRecord*) drawables.mapped)[drawable] = record;
    }

    void makeDrawableRoom() {
        if (drawableCount == drawableCapacity) {
            growDrawBuffers(drawableCapacity * 2);
        }
    }

    GpuBuffer replacedMapped(GpuBuffer old, VkDeviceSize size) {
        retired.append(old);
        replaced.set(Replaced.drawBuffers);
        return GpuBuffer.makeMapped(physicalDevice, device, size, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
    }

    void growDrawBuffers(uint capacity) {
        drawables = replacedMapped(drawables, cast(VkDeviceSize) capacity * DrawableRecord.sizeof);
        memcpy(drawables.mapped, drawableRecords.ptr, drawableRecords.length * DrawableRecord.sizeof);
        retired.append(transforms);
        retired.append(commands);
        retired.append(clearCommands);
        transforms = GpuBuffer.makeDeviceLocal(physicalDevice, device, cast(VkDeviceSize) capacity * DrawTransform.sizeof, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
        commands = GpuBuffer.makeDeviceLocal(physicalDevice, device, cast(VkDeviceSize) capacity * VkDrawIndirectCommand.sizeof, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | VK_BUFFER_USAGE_INDIRECT_BUFFER_BIT);
        clearCommands = GpuBuffer.makeDeviceLocal(physicalDevice, device, cast(VkDeviceSize) capacity * VkDrawIndirectCommand.sizeof, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | VK_BUFFER_USAGE_INDIRECT_BUFFER_BIT);
        drawableCapacity = capacity;
    }

    void beginFrame() {
        foreach (i; 0 .. retired.length) {
            retired.ptr[i].destroy(device);
        }
        retired.clear();
        faces.begin();
        details.begin();
        growthCopies.clear();
        replaced = Flags!Replaced.init;
    }

    void prepareDetails() {
        final switch (detailMemory) {
            case DetailMemory.absent:
                retired.append(details.device);
                details.hold(physicalDevice, device, INITIAL_DETAIL_CAPACITY);
                detailAllocator.grow(INITIAL_DETAIL_CAPACITY);
                detailMemory = DetailMemory.held;
                replaced.set(Replaced.faces);
                break;
            case DetailMemory.held:
                break;
        }
    }

    void grow(T)(ref DeviceArray!T array, ref RangeAllocator ranges, uint needed) {
        uint capacity = cast(uint) grownCapacity(ranges.capacity, ranges.capacity + needed);
        GpuBuffer larger = GpuBuffer.makeDeviceLocal(physicalDevice, device, cast(VkDeviceSize) capacity * T.sizeof, faceUsage());
        growthCopies.append(BufferCopy(array.device.buffer, larger.buffer, cast(VkDeviceSize) ranges.capacity * T.sizeof));
        retired.append(array.device);
        array.device = larger;
        ranges.grow(capacity);
        replaced.set(Replaced.faces);
    }

    void fitStaging(T)(ref DeviceArray!T array, size_t count) {
        if (count > array.stagingCapacity) {
            retired.append(array.staging);
            array.stagingCapacity = cast(uint) grownCapacity(array.stagingCapacity, count);
            array.staging = GpuBuffer.makeMapped(physicalDevice, device, cast(VkDeviceSize) array.stagingCapacity * T.sizeof, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        }
    }

    void growDetails(uint needed) {
        grow(details, detailAllocator, needed);
    }

    void uploadDetails(const(FaceDetail)[] made, uint deviceOffset) {
        details.upload(made, deviceOffset);
    }

    void applyBatch(ref const NearbyScratch nearby) {
        size_t batchFaces = 0;
        size_t batchDetails = 0;
        foreach (worker; batch.workers.slice()) {
            batchFaces += worker.faces.length;
            batchDetails += worker.details.length;
        }
        fitStaging(faces, batchFaces);
        fitStaging(details, batchDetails);
        applyRecords(nearby);
    }

    void uploadFaces(const(Quad)[] meshed, uint deviceOffset) {
        faces.upload(meshed, deviceOffset);
    }

    void growFaces(uint needed) {
        grow(faces, allocator, needed);
    }

    void recordUploads(VkCommandBuffer commandBuffer) {
        foreach (copy; growthCopies.slice()) {
            VkBufferCopy region = VkBufferCopy(0, 0, copy.size);
            vkCmdCopyBuffer(commandBuffer, copy.source, copy.destination, 1, &region);
            transferBarrier(commandBuffer, VK_ACCESS_TRANSFER_READ_BIT | VK_ACCESS_TRANSFER_WRITE_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT);
        }
        faces.record(commandBuffer);
        details.record(commandBuffer);
        if (faces.uploads.length > 0 || details.uploads.length > 0 || growthCopies.length > 0) {
            transferBarrier(commandBuffer, VK_ACCESS_SHADER_READ_BIT, VK_PIPELINE_STAGE_VERTEX_SHADER_BIT | VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT);
        }
    }

    void cleanup() {
        foreach (i; 0 .. retired.length) {
            retired.ptr[i].destroy(device);
        }
        faces.destroy(device);
        details.destroy(device);
        cubeFrames.destroy(device);
        nodes.destroy(device);
        drawables.destroy(device);
        transforms.destroy(device);
        commands.destroy(device);
        clearCommands.destroy(device);
        retired.release();
        growthCopies.release();
        releaseDrawList();
    }
}

VkBufferUsageFlags faceUsage() {
    return VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | VK_BUFFER_USAGE_TRANSFER_DST_BIT | VK_BUFFER_USAGE_TRANSFER_SRC_BIT;
}

void transferBarrier(VkCommandBuffer commandBuffer, uint destinationAccess, uint destinationStage) {
    VkMemoryBarrier barrier;
    barrier.sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER;
    barrier.srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
    barrier.dstAccessMask = destinationAccess;
    vkCmdPipelineBarrier(commandBuffer, VK_PIPELINE_STAGE_TRANSFER_BIT, destinationStage, 0, 1, &barrier, 0, null, 0, null);
}
