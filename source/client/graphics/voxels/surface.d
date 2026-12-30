module client.graphics.voxels.surface;

import core.stdc.stdlib : free;
import bindings.platform : VK_ACCESS_SHADER_READ_BIT, VK_ACCESS_TRANSFER_WRITE_BIT, VK_BUFFER_USAGE_TRANSFER_SRC_BIT, VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT, VK_COMMAND_BUFFER_LEVEL_PRIMARY, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK_FILTER_LINEAR, VK_FORMAT_R8G8B8A8_SRGB, VK_FORMAT_R8G8B8A8_UNORM, VK_IMAGE_ASPECT_COLOR_BIT, VK_IMAGE_LAYOUT_DEPTH_STENCIL_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_USAGE_SAMPLED_BIT, VK_IMAGE_USAGE_TRANSFER_DST_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, VK_SAMPLER_ADDRESS_MODE_MIRRORED_REPEAT, VK_SAMPLER_ADDRESS_MODE_REPEAT, VK_SAMPLER_MIPMAP_MODE_LINEAR, VK_SHADER_STAGE_FRAGMENT_BIT, VK_SHADER_STAGE_VERTEX_BIT, VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, VK_STRUCTURE_TYPE_SUBMIT_INFO, VkBuffer, VkBufferImageCopy, VkClearColorValue, VkCommandBuffer, VkCommandBufferAllocateInfo, VkCommandBufferBeginInfo, VkCommandPool, VkDescriptorBufferInfo, VkDescriptorImageInfo, VkDescriptorPool, VkDescriptorPoolSize, VkDescriptorSet, VkDescriptorSetLayout, VkDescriptorSetLayoutBinding, VkDevice, VkDeviceSize, VkExtent2D, VkExtent3D, VkFormat, VkImage, VkImageSubresourceLayers, VkImageSubresourceRange, VkImageView, VkPhysicalDevice, VkPipeline, VkPipelineLayout, VkPushConstantRange, VkQueue, VkRenderPass, VkSampler, VkShaderModule, VkSubmitInfo, VkWriteDescriptorSet, vkAllocateCommandBuffers, vkBeginCommandBuffer, vkCmdClearColorImage, vkCmdCopyBufferToImage, vkDestroyDescriptorPool, vkDestroyDescriptorSetLayout, vkDestroyPipeline, vkDestroyPipelineLayout, vkDestroySampler, vkDestroyShaderModule, vkEndCommandBuffer, vkFreeCommandBuffers, vkQueueSubmit, vkQueueWaitIdle, vkUpdateDescriptorSets;
import base.maybe : MaybeIndex;
import client.graphics.base : SURFACE_SUBPASS;
import client.graphics.core : SCENE_SAMPLES;
import client.graphics.pipeline : Blend, Culling, Depth, GpuBuffer, GpuImage, Outputs, PipelineSettings, WHOLE_SIZE, allocateSet, bufferWrite, createDescriptorPool, createGraphicsPipeline, createPipelineLayout, createSampler, createSetLayout, createShader, expectSuccess, imageBarrier, imageWrite, layoutBinding;
import client.graphics.uniforms : CommonUniforms;
import client.graphics.voxels.textures : SIGN_BYTES, SignPainter, TEXTURE_MIPS, makeGrainPixels, makeTexturePixels, materialLayers, textureLayers;
import client.texels : GRAIN_MIPS, GRAIN_SIDE, GRAIN_TILES, TEXEL_BYTES, TEXTURE_SIZE;
import common.material : MATERIAL_WORDS, Materials;
import common.signs : SignStore;

enum string VOXELS_VERT_SPV = import("voxels.vert.spv");
enum string VOXELS_FRAG_SPV = import("voxels.frag.spv");
enum string SHEEN_FRAG_SPV = import("sheen.frag.spv");
enum uint FACES_BINDING = 0;
enum uint TEXTURE_BINDING = 1;
enum uint TRANSFORMS_BINDING = 2;
enum uint DETAILS_BINDING = 3;
enum uint GRAIN_BINDING = 4;
enum uint STATIC_BINDINGS = 5;
enum uint COMMON_UBO_BINDING = 0;
enum uint DEPTH_INPUT_BINDING = 1;
enum uint THROUGH_INPUT_BINDING = 2;
enum uint FAR_INPUT_BINDING = 3;
enum uint SIGNS_PER_FRAME = 4;
enum uint MOST_MIPS = 16;
static assert(TEXTURE_MIPS <= MOST_MIPS);

struct LayoutPush {
    uint dimension;
    float cellRatio;
    uint[MATERIAL_WORDS] glowing;
    uint[MATERIAL_WORDS] unseen;
    uint[MATERIAL_WORDS] framed;
    uint clearPass;
}

struct SurfacePipeline {
    GpuBuffer commonUbo;
    VkDescriptorSetLayout commonLayout;
    VkDescriptorSetLayout staticLayout;
    VkDescriptorPool descriptorPool;
    VkDescriptorSet commonSet;
    VkDescriptorSet staticSet;
    VkPipelineLayout pipelineLayout;
    VkPipeline pipeline;
    VkPipeline absorbPipeline;
    VkPipeline sheenPipeline;
    GpuImage colors;
    GpuImage grain;
    VkSampler textureSampler;
    VkSampler grainSampler;
    SignPainter signPainter;
    GpuBuffer signStaging;
    uint[SIGNS_PER_FRAME] stagedSigns;
    uint stagedCount;
    uint firstSignLayer;

    void stageSigns(ref const Materials materials, ref const SignStore signs) {
        stagedCount = 0;
        MaybeIndex!uint slot = signPainter.next(signs);
        while (slot.exists && stagedCount < SIGNS_PER_FRAME) {
            ubyte[] pixels = (cast(ubyte*) signStaging.mapped)[stagedCount * SIGN_BYTES .. (stagedCount + 1) * SIGN_BYTES];
            signPainter.paint(materials, signs, slot.value, pixels);
            stagedSigns[stagedCount] = slot.value;
            stagedCount += 1;
            slot = signPainter.next(signs);
        }
    }

    void recordSigns(VkCommandBuffer commands) {
        foreach (index, slot; stagedSigns[0 .. stagedCount]) {
            VkImageSubresourceRange range = VkImageSubresourceRange(VK_IMAGE_ASPECT_COLOR_BIT, 0, TEXTURE_MIPS, firstSignLayer + slot, 1);
            imageBarrier(commands, colors.image, range, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK_ACCESS_SHADER_READ_BIT, VK_ACCESS_TRANSFER_WRITE_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT);
            copyMips(commands, signStaging.buffer, index * SIGN_BYTES, colors.image, TEXTURE_SIZE, range);
            imageBarrier(commands, colors.image, range, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_ACCESS_TRANSFER_WRITE_BIT, VK_ACCESS_SHADER_READ_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT);
        }
        stagedCount = 0;
    }

    void setup(ref const Materials materials, VkPhysicalDevice physicalDevice, VkDevice device, VkRenderPass renderPass, VkQueue queue, VkCommandPool commandPool, VkImageView depthView, VkImageView throughView, VkImageView farView) {
        VkDescriptorSetLayoutBinding[4] commonBindings = [
            layoutBinding(COMMON_UBO_BINDING, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK_SHADER_STAGE_VERTEX_BIT | VK_SHADER_STAGE_FRAGMENT_BIT),
            layoutBinding(DEPTH_INPUT_BINDING, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, VK_SHADER_STAGE_FRAGMENT_BIT),
            layoutBinding(THROUGH_INPUT_BINDING, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, VK_SHADER_STAGE_FRAGMENT_BIT),
            layoutBinding(FAR_INPUT_BINDING, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, VK_SHADER_STAGE_FRAGMENT_BIT),
        ];
        commonLayout = createSetLayout(device, commonBindings[]);
        VkDescriptorSetLayoutBinding[STATIC_BINDINGS] staticBindings = [
            layoutBinding(FACES_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_SHADER_STAGE_VERTEX_BIT),
            layoutBinding(TEXTURE_BINDING, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK_SHADER_STAGE_FRAGMENT_BIT),
            layoutBinding(TRANSFORMS_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_SHADER_STAGE_VERTEX_BIT),
            layoutBinding(DETAILS_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_SHADER_STAGE_VERTEX_BIT),
            layoutBinding(GRAIN_BINDING, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK_SHADER_STAGE_FRAGMENT_BIT),
        ];
        staticLayout = createSetLayout(device, staticBindings[]);
        makeSets(device);
        commonUbo = GpuBuffer.makeMapped(physicalDevice, device, CommonUniforms.sizeof, VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT);
        textureSampler = createSampler(device, VK_FILTER_LINEAR, VK_SAMPLER_MIPMAP_MODE_LINEAR, VK_SAMPLER_ADDRESS_MODE_REPEAT, TEXTURE_MIPS);
        grainSampler = createSampler(device, VK_FILTER_LINEAR, VK_SAMPLER_MIPMAP_MODE_LINEAR, VK_SAMPLER_ADDRESS_MODE_MIRRORED_REPEAT, GRAIN_MIPS);
        ubyte[] pixels = materials.makeTexturePixels();
        colors = createTextureArray(physicalDevice, device, queue, commandPool, pixels, VK_FORMAT_R8G8B8A8_SRGB, TEXTURE_SIZE, TEXTURE_MIPS, materials.materialLayers(), materials.textureLayers());
        free(pixels.ptr);
        ubyte[] noise = makeGrainPixels();
        grain = createTextureArray(physicalDevice, device, queue, commandPool, noise, VK_FORMAT_R8G8B8A8_UNORM, GRAIN_SIDE, GRAIN_MIPS, GRAIN_TILES, GRAIN_TILES);
        free(noise.ptr);
        firstSignLayer = materials.materialLayers();
        signStaging = GpuBuffer.makeMapped(physicalDevice, device, SIGNS_PER_FRAME * SIGN_BYTES, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        writeDescriptors(device, depthView, throughView, farView);
        createPipeline(device, renderPass);
    }

    void makeSets(VkDevice device) {
        VkDescriptorPoolSize[4] sizes = [
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, 1),
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 3),
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 2),
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, 3),
        ];
        descriptorPool = createDescriptorPool(device, sizes[], 2);
        commonSet = allocateSet(device, descriptorPool, commonLayout);
        staticSet = allocateSet(device, descriptorPool, staticLayout);
    }

    void writeDescriptors(VkDevice device, VkImageView depthView, VkImageView throughView, VkImageView farView) {
        VkDescriptorBufferInfo commonInfo = VkDescriptorBufferInfo(commonUbo.buffer, 0, WHOLE_SIZE);
        VkDescriptorImageInfo textureInfo = VkDescriptorImageInfo(textureSampler, colors.view, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        VkDescriptorImageInfo grainInfo = VkDescriptorImageInfo(grainSampler, grain.view, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        VkWriteDescriptorSet[3] writes = [
            bufferWrite(commonSet, COMMON_UBO_BINDING, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, &commonInfo),
            imageWrite(staticSet, TEXTURE_BINDING, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, &textureInfo),
            imageWrite(staticSet, GRAIN_BINDING, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, &grainInfo),
        ];
        vkUpdateDescriptorSets(device, writes.length, writes.ptr, 0, null);
        updateInputDescriptors(device, depthView, throughView, farView);
    }

    void bindStorage(VkDevice device, uint binding, VkBuffer buffer) {
        VkDescriptorBufferInfo info = VkDescriptorBufferInfo(buffer, 0, WHOLE_SIZE);
        VkWriteDescriptorSet write = bufferWrite(staticSet, binding, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, &info);
        vkUpdateDescriptorSets(device, 1, &write, 0, null);
    }

    void createPipeline(VkDevice device, VkRenderPass renderPass) {
        VkShaderModule vertexShader = createShader(device, VOXELS_VERT_SPV);
        VkShaderModule fragmentShader = createShader(device, VOXELS_FRAG_SPV);
        VkDescriptorSetLayout[2] setLayouts = [
            commonLayout,
            staticLayout,
        ];
        VkPushConstantRange[1] pushConstants = [
            VkPushConstantRange(VK_SHADER_STAGE_VERTEX_BIT, 0, LayoutPush.sizeof),
        ];
        pipelineLayout = createPipelineLayout(device, setLayouts[], pushConstants[]);
        PipelineSettings settings = PipelineSettings(
            pipelineLayout,
            renderPass,
            vertexShader,
            fragmentShader,
            VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
            0,
            Blend.opaque,
            Depth.written,
            Culling.backFaces,
            Outputs.colorAndThrough,
            SCENE_SAMPLES,
        );
        pipeline = createGraphicsPipeline(device, settings);
        settings.depth = Depth.tested;
        settings.outputs = Outputs.throughAlone;
        settings.culling = Culling.none;
        absorbPipeline = createGraphicsPipeline(device, settings);
        VkShaderModule sheenShader = createShader(device, SHEEN_FRAG_SPV);
        settings.fragmentShader = sheenShader;
        settings.subpass = SURFACE_SUBPASS;
        settings.outputs = Outputs.color;
        settings.blend = Blend.transmittance;
        sheenPipeline = createGraphicsPipeline(device, settings);
        vkDestroyShaderModule(device, sheenShader, null);
        vkDestroyShaderModule(device, vertexShader, null);
        vkDestroyShaderModule(device, fragmentShader, null);
    }

    GpuImage createTextureArray(VkPhysicalDevice physicalDevice, VkDevice device, VkQueue queue, VkCommandPool commandPool, const(ubyte)[] pixels, VkFormat format, uint size, uint mips, uint filled, uint layers) {
        GpuBuffer staging = GpuBuffer.makeFilled(physicalDevice, device, pixels, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        VkImageSubresourceRange range = VkImageSubresourceRange(VK_IMAGE_ASPECT_COLOR_BIT, 0, mips, 0, layers);
        GpuImage made = GpuImage.makeArray(physicalDevice, device, format, VkExtent2D(size, size), VK_IMAGE_USAGE_TRANSFER_DST_BIT | VK_IMAGE_USAGE_SAMPLED_BIT, range);
        uploadTexture(device, queue, commandPool, staging.buffer, made.image, size, range, filled);
        staging.destroy(device);
        return made;
    }

    void uploadTexture(VkDevice device, VkQueue queue, VkCommandPool commandPool, VkBuffer staging, VkImage image, uint size, VkImageSubresourceRange range, uint filled) {
        VkCommandBufferAllocateInfo commandInfo;
        commandInfo.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO;
        commandInfo.commandPool = commandPool;
        commandInfo.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
        commandInfo.commandBufferCount = 1;
        VkCommandBuffer commands;
        expectSuccess(vkAllocateCommandBuffers(device, &commandInfo, &commands));
        recordTextureUpload(commands, staging, image, size, range, filled);
        VkSubmitInfo submitInfo;
        submitInfo.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO;
        submitInfo.commandBufferCount = 1;
        submitInfo.pCommandBuffers = &commands;
        expectSuccess(vkQueueSubmit(queue, 1, &submitInfo, null));
        expectSuccess(vkQueueWaitIdle(queue));
        vkFreeCommandBuffers(device, commandPool, 1, &commands);
    }

    void copyMips(VkCommandBuffer commands, VkBuffer staging, VkDeviceSize start, VkImage image, uint size, VkImageSubresourceRange range) {
        assert(range.levelCount <= MOST_MIPS);
        VkBufferImageCopy[MOST_MIPS] regions;
        VkDeviceSize offset = start;
        foreach (mip; 0 .. range.levelCount) {
            regions[mip].bufferOffset = offset;
            regions[mip].imageSubresource = VkImageSubresourceLayers(VK_IMAGE_ASPECT_COLOR_BIT, mip, range.baseArrayLayer, range.layerCount);
            regions[mip].imageExtent = VkExtent3D(size >> mip, size >> mip, 1);
            offset += cast(VkDeviceSize)(size >> mip) * (size >> mip) * TEXEL_BYTES * range.layerCount;
        }
        vkCmdCopyBufferToImage(commands, staging, image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, range.levelCount, regions.ptr);
    }

    void recordTextureUpload(VkCommandBuffer commands, VkBuffer staging, VkImage image, uint size, VkImageSubresourceRange range, uint filled) {
        VkCommandBufferBeginInfo beginInfo;
        beginInfo.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO;
        vkBeginCommandBuffer(commands, &beginInfo);
        imageBarrier(commands, image, range, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 0, VK_ACCESS_TRANSFER_WRITE_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT);
        copyMips(commands, staging, 0, image, size, VkImageSubresourceRange(VK_IMAGE_ASPECT_COLOR_BIT, 0, range.levelCount, 0, filled));
        if (filled < range.layerCount) {
            VkImageSubresourceRange unfilled = VkImageSubresourceRange(VK_IMAGE_ASPECT_COLOR_BIT, 0, range.levelCount, filled, range.layerCount - filled);
            VkClearColorValue clear;
            clear.float32 = [0, 0, 0, 0];
            vkCmdClearColorImage(commands, image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, &clear, 1, &unfilled);
        }
        imageBarrier(commands, image, range, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_ACCESS_TRANSFER_WRITE_BIT, VK_ACCESS_SHADER_READ_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT);
        vkEndCommandBuffer(commands);
    }

    void updateInputDescriptors(VkDevice device, VkImageView depthView, VkImageView throughView, VkImageView farView) {
        VkDescriptorImageInfo depthInfo = VkDescriptorImageInfo(null, depthView, VK_IMAGE_LAYOUT_DEPTH_STENCIL_READ_ONLY_OPTIMAL);
        VkDescriptorImageInfo throughInfo = VkDescriptorImageInfo(null, throughView, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        VkDescriptorImageInfo farInfo = VkDescriptorImageInfo(null, farView, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        VkWriteDescriptorSet[3] writes = [
            imageWrite(commonSet, DEPTH_INPUT_BINDING, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, &depthInfo),
            imageWrite(commonSet, THROUGH_INPUT_BINDING, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, &throughInfo),
            imageWrite(commonSet, FAR_INPUT_BINDING, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, &farInfo),
        ];
        vkUpdateDescriptorSets(device, writes.length, writes.ptr, 0, null);
    }

    void updateCommonUbo(CommonUniforms uniforms) {
        *cast(CommonUniforms*) commonUbo.mapped = uniforms;
    }

    void cleanup(VkDevice device) {
        vkDestroyPipeline(device, pipeline, null);
        vkDestroyPipeline(device, absorbPipeline, null);
        vkDestroyPipeline(device, sheenPipeline, null);
        vkDestroyPipelineLayout(device, pipelineLayout, null);
        vkDestroyDescriptorPool(device, descriptorPool, null);
        vkDestroyDescriptorSetLayout(device, commonLayout, null);
        vkDestroyDescriptorSetLayout(device, staticLayout, null);
        vkDestroySampler(device, textureSampler, null);
        vkDestroySampler(device, grainSampler, null);
        colors.destroy(device);
        grain.destroy(device);
        commonUbo.destroy(device);
        signStaging.destroy(device);
        signPainter.release();
    }
}
