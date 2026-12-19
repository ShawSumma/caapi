module client.graphics.voxels.surface;

import core.stdc.stdlib : free;
import bindings.platform : VK_ACCESS_SHADER_READ_BIT, VK_ACCESS_TRANSFER_WRITE_BIT, VK_BUFFER_USAGE_TRANSFER_SRC_BIT, VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT, VK_COMMAND_BUFFER_LEVEL_PRIMARY, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK_FILTER_LINEAR, VK_FORMAT_R8G8B8A8_SRGB, VK_FORMAT_R8G8B8A8_UNORM,VK_IMAGE_ASPECT_COLOR_BIT, VK_IMAGE_LAYOUT_DEPTH_STENCIL_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_TILING_OPTIMAL, VK_IMAGE_TYPE_2D, VK_IMAGE_USAGE_SAMPLED_BIT, VK_IMAGE_USAGE_TRANSFER_DST_BIT, VK_IMAGE_VIEW_TYPE_2D_ARRAY, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, VK_SAMPLER_ADDRESS_MODE_REPEAT, VK_SAMPLER_MIPMAP_MODE_LINEAR, VK_SAMPLE_COUNT_1_BIT, VK_SHADER_STAGE_FRAGMENT_BIT, VK_SHADER_STAGE_VERTEX_BIT, VK_SHARING_MODE_EXCLUSIVE, VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER, VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO, VK_STRUCTURE_TYPE_SUBMIT_INFO, VkBuffer, VkBufferImageCopy, VkCommandBuffer, VkCommandBufferAllocateInfo, VkCommandBufferBeginInfo, VkCommandPool, VkDescriptorBufferInfo, VkDescriptorImageInfo, VkDescriptorPool, VkDescriptorPoolCreateInfo, VkDescriptorPoolSize, VkDescriptorSet, VkDescriptorSetAllocateInfo, VkDescriptorSetLayout, VkDescriptorSetLayoutBinding, VkDevice, VkDeviceMemory, VkDeviceSize, VkExtent3D, VkFormat, VkImage,VkImageCreateInfo, VkImageMemoryBarrier, VkImageSubresourceLayers, VkImageSubresourceRange, VkImageView, VkImageViewCreateInfo, VkPhysicalDevice, VkPipeline, VkPipelineLayout, VkPushConstantRange, VkQueue, VkRenderPass, VkSampler, VkSamplerCreateInfo, VkShaderModule, VkSubmitInfo, VkWriteDescriptorSet, vkAllocateCommandBuffers, vkAllocateDescriptorSets, vkBeginCommandBuffer, vkCmdCopyBufferToImage, vkCmdPipelineBarrier, vkCreateDescriptorPool, vkCreateImage, vkCreateImageView, vkCreateSampler, vkDestroyDescriptorPool, vkDestroyDescriptorSetLayout, vkDestroyImage, vkDestroyImageView, vkDestroyPipeline, vkDestroyPipelineLayout, vkDestroySampler, vkDestroyShaderModule, vkEndCommandBuffer, vkFreeCommandBuffers, vkFreeMemory, vkQueueSubmit, vkQueueWaitIdle, vkUpdateDescriptorSets;
import client.graphics.pipeline : Blend, Culling, Depth, GpuBuffer, Outputs, PipelineSettings, QUEUE_FAMILY_IGNORED, WHOLE_SIZE, bindDeviceLocalImage, bufferWrite, createGraphicsPipeline, createPipelineLayout, createSetLayout, createShader, expectSuccess, imageWrite, layoutBinding;
import client.graphics.uniforms : CommonUniforms;
import client.graphics.core : SCENE_SAMPLES;
import common.material : MATERIAL_WORDS;
import client.graphics.voxels.textures : TEXTURE_MIPS, makeGrainPixels, makeTexturePixels, textureLayers;
import client.texels : GRAIN_MIPS, GRAIN_SIDE, GRAIN_TILES, TEXEL_BYTES, TEXTURE_SIZE;
import bindings.platform : VK_SAMPLER_ADDRESS_MODE_MIRRORED_REPEAT, VkSamplerAddressMode;

enum string VOXELS_VERT_SPV = import("voxels.vert.spv");
enum string VOXELS_FRAG_SPV = import("voxels.frag.spv");
enum uint FACES_BINDING = 0;
enum uint TEXTURE_BINDING = 1;
enum uint TRANSFORMS_BINDING = 2;
enum uint DETAILS_BINDING = 3;
enum uint GRAIN_BINDING = 4;
enum uint STATIC_BINDINGS = 5;
enum uint COMMON_UBO_BINDING = 0;
enum uint DEPTH_INPUT_BINDING = 1;
enum uint GLOW_INPUT_BINDING = 2;
enum uint FAR_INPUT_BINDING = 3;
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

struct SampledArray {
    VkImage image;
    VkDeviceMemory memory;
    VkImageView view;

    void destroy(VkDevice device) {
        vkDestroyImageView(device, view, null);
        vkDestroyImage(device, image, null);
        vkFreeMemory(device, memory, null);
    }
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
    SampledArray colors;
    SampledArray grain;
    VkSampler textureSampler;
    VkSampler grainSampler;

    void setup(VkPhysicalDevice physicalDevice, VkDevice device, VkRenderPass renderPass, VkQueue queue, VkCommandPool commandPool, VkImageView depthView, VkImageView glowView, VkImageView farView) {
        VkDescriptorSetLayoutBinding[4] commonBindings = [
            layoutBinding(COMMON_UBO_BINDING, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK_SHADER_STAGE_VERTEX_BIT | VK_SHADER_STAGE_FRAGMENT_BIT),
            layoutBinding(DEPTH_INPUT_BINDING, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, VK_SHADER_STAGE_FRAGMENT_BIT),
            layoutBinding(GLOW_INPUT_BINDING, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, VK_SHADER_STAGE_FRAGMENT_BIT),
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
        allocateSets(device);
        commonUbo = GpuBuffer.makeMapped(physicalDevice, device, CommonUniforms.sizeof, VK_BUFFER_USAGE_UNIFORM_BUFFER_BIT);
        textureSampler = createSampler(device, VK_SAMPLER_ADDRESS_MODE_REPEAT, TEXTURE_MIPS);
        grainSampler = createSampler(device, VK_SAMPLER_ADDRESS_MODE_MIRRORED_REPEAT, GRAIN_MIPS);
        ubyte[] pixels = makeTexturePixels();
        colors = createTextureArray(physicalDevice, device, queue, commandPool, pixels, VK_FORMAT_R8G8B8A8_SRGB, TEXTURE_SIZE, TEXTURE_MIPS, textureLayers());
        free(pixels.ptr);
        ubyte[] noise = makeGrainPixels();
        grain = createTextureArray(physicalDevice, device, queue, commandPool, noise, VK_FORMAT_R8G8B8A8_UNORM, GRAIN_SIDE, GRAIN_MIPS, GRAIN_TILES);
        free(noise.ptr);
        writeDescriptors(device, depthView, glowView, farView);
        createPipeline(device, renderPass);
    }

    void allocateSets(VkDevice device) {
        VkDescriptorPoolSize[4] sizes = [
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, 1),
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 3),
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 2),
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, 3),
        ];
        VkDescriptorPoolCreateInfo poolInfo;
        poolInfo.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO;
        poolInfo.maxSets = 2;
        poolInfo.poolSizeCount = sizes.length;
        poolInfo.pPoolSizes = sizes.ptr;
        expectSuccess(vkCreateDescriptorPool(device, &poolInfo, null, &descriptorPool));
        VkDescriptorSetLayout[2] setLayouts = [
            commonLayout,
            staticLayout,
        ];
        VkDescriptorSetAllocateInfo allocateInfo;
        allocateInfo.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO;
        allocateInfo.descriptorPool = descriptorPool;
        allocateInfo.descriptorSetCount = setLayouts.length;
        allocateInfo.pSetLayouts = setLayouts.ptr;
        VkDescriptorSet[2] allocated;
        expectSuccess(vkAllocateDescriptorSets(device, &allocateInfo, allocated.ptr));
        commonSet = allocated[0];
        staticSet = allocated[1];
    }

    void writeDescriptors(VkDevice device, VkImageView depthView, VkImageView glowView, VkImageView farView) {
        VkDescriptorBufferInfo commonInfo = VkDescriptorBufferInfo(commonUbo.buffer, 0, WHOLE_SIZE);
        VkDescriptorImageInfo textureInfo = VkDescriptorImageInfo(textureSampler, colors.view, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        VkDescriptorImageInfo grainInfo = VkDescriptorImageInfo(grainSampler, grain.view, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        VkWriteDescriptorSet[3] writes = [
            bufferWrite(commonSet, COMMON_UBO_BINDING, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, &commonInfo),
            imageWrite(staticSet, TEXTURE_BINDING, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, &textureInfo),
            imageWrite(staticSet, GRAIN_BINDING, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, &grainInfo),
        ];
        vkUpdateDescriptorSets(device, writes.length, writes.ptr, 0, null);
        updateInputDescriptors(device, depthView, glowView, farView);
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
            Outputs.colorAndGlow,
            SCENE_SAMPLES,
        );
        pipeline = createGraphicsPipeline(device, settings);
        settings.depth = Depth.tested;
        settings.outputs = Outputs.colorKeepingGlow;
        settings.blend = Blend.multiplied;
        settings.culling = Culling.none;
        absorbPipeline = createGraphicsPipeline(device, settings);
        settings.blend = Blend.added;
        sheenPipeline = createGraphicsPipeline(device, settings);
        vkDestroyShaderModule(device, vertexShader, null);
        vkDestroyShaderModule(device, fragmentShader, null);
    }

    SampledArray createTextureArray(VkPhysicalDevice physicalDevice, VkDevice device, VkQueue queue, VkCommandPool commandPool, const(ubyte)[] pixels, VkFormat format, uint size, uint mips, uint layers) {
        SampledArray made;
        GpuBuffer staging = GpuBuffer.makeFilled(physicalDevice, device, pixels, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        VkImageSubresourceRange range = VkImageSubresourceRange(VK_IMAGE_ASPECT_COLOR_BIT, 0, mips, 0, layers);
        createTextureImage(physicalDevice, device, format, size, range, made);
        uploadTexture(device, queue, commandPool, staging.buffer, made.image, size, range);
        staging.destroy(device);
        VkImageViewCreateInfo viewInfo;
        viewInfo.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO;
        viewInfo.image = made.image;
        viewInfo.viewType = VK_IMAGE_VIEW_TYPE_2D_ARRAY;
        viewInfo.format = format;
        viewInfo.subresourceRange = range;
        expectSuccess(vkCreateImageView(device, &viewInfo, null, &made.view));
        return made;
    }

    VkSampler createSampler(VkDevice device, VkSamplerAddressMode edges, uint mips) {
        VkSamplerCreateInfo samplerInfo;
        samplerInfo.sType = VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO;
        samplerInfo.magFilter = VK_FILTER_LINEAR;
        samplerInfo.minFilter = VK_FILTER_LINEAR;
        samplerInfo.mipmapMode = VK_SAMPLER_MIPMAP_MODE_LINEAR;
        samplerInfo.addressModeU = edges;
        samplerInfo.addressModeV = edges;
        samplerInfo.addressModeW = edges;
        samplerInfo.maxLod = mips;
        VkSampler made;
        expectSuccess(vkCreateSampler(device, &samplerInfo, null, &made));
        return made;
    }

    void createTextureImage(VkPhysicalDevice physicalDevice, VkDevice device, VkFormat format, uint size, VkImageSubresourceRange range, ref SampledArray made) {
        VkImageCreateInfo imageInfo;
        imageInfo.sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO;
        imageInfo.imageType = VK_IMAGE_TYPE_2D;
        imageInfo.format = format;
        imageInfo.extent = VkExtent3D(size, size, 1);
        imageInfo.mipLevels = range.levelCount;
        imageInfo.arrayLayers = range.layerCount;
        imageInfo.samples = VK_SAMPLE_COUNT_1_BIT;
        imageInfo.tiling = VK_IMAGE_TILING_OPTIMAL;
        imageInfo.usage = VK_IMAGE_USAGE_TRANSFER_DST_BIT | VK_IMAGE_USAGE_SAMPLED_BIT;
        imageInfo.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
        imageInfo.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        expectSuccess(vkCreateImage(device, &imageInfo, null, &made.image));
        made.memory = bindDeviceLocalImage(physicalDevice, device, made.image);
    }

    void uploadTexture(VkDevice device, VkQueue queue, VkCommandPool commandPool, VkBuffer staging, VkImage image, uint size, VkImageSubresourceRange range) {
        VkCommandBufferAllocateInfo commandInfo;
        commandInfo.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO;
        commandInfo.commandPool = commandPool;
        commandInfo.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
        commandInfo.commandBufferCount = 1;
        VkCommandBuffer commands;
        expectSuccess(vkAllocateCommandBuffers(device, &commandInfo, &commands));
        recordTextureUpload(commands, staging, image, size, range);
        VkSubmitInfo submitInfo;
        submitInfo.sType = VK_STRUCTURE_TYPE_SUBMIT_INFO;
        submitInfo.commandBufferCount = 1;
        submitInfo.pCommandBuffers = &commands;
        expectSuccess(vkQueueSubmit(queue, 1, &submitInfo, null));
        expectSuccess(vkQueueWaitIdle(queue));
        vkFreeCommandBuffers(device, commandPool, 1, &commands);
    }

    void recordTextureUpload(VkCommandBuffer commands, VkBuffer staging, VkImage image, uint size, VkImageSubresourceRange range) {
        VkCommandBufferBeginInfo beginInfo;
        beginInfo.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO;
        vkBeginCommandBuffer(commands, &beginInfo);
        VkImageMemoryBarrier barrier;
        barrier.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER;
        barrier.dstAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
        barrier.oldLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        barrier.newLayout = VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
        barrier.srcQueueFamilyIndex = QUEUE_FAMILY_IGNORED;
        barrier.dstQueueFamilyIndex = QUEUE_FAMILY_IGNORED;
        barrier.image = image;
        barrier.subresourceRange = range;
        vkCmdPipelineBarrier(commands, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, null, 0, null, 1, &barrier);
        assert(range.levelCount <= MOST_MIPS);
        VkBufferImageCopy[MOST_MIPS] regions;
        VkDeviceSize offset = 0;
        foreach (mip; 0 .. range.levelCount) {
            regions[mip].bufferOffset = offset;
            regions[mip].imageSubresource = VkImageSubresourceLayers(VK_IMAGE_ASPECT_COLOR_BIT, mip, 0, range.layerCount);
            regions[mip].imageExtent = VkExtent3D(size >> mip, size >> mip, 1);
            offset += cast(VkDeviceSize)(size >> mip) * (size >> mip) * TEXEL_BYTES * range.layerCount;
        }
        vkCmdCopyBufferToImage(commands, staging, image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, range.levelCount, regions.ptr);
        barrier.srcAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT;
        barrier.dstAccessMask = VK_ACCESS_SHADER_READ_BIT;
        barrier.oldLayout = VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL;
        barrier.newLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
        vkCmdPipelineBarrier(commands, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, 0, 0, null, 0, null, 1, &barrier);
        vkEndCommandBuffer(commands);
    }

    void updateInputDescriptors(VkDevice device, VkImageView depthView, VkImageView glowView, VkImageView farView) {
        VkDescriptorImageInfo depthInfo = VkDescriptorImageInfo(null, depthView, VK_IMAGE_LAYOUT_DEPTH_STENCIL_READ_ONLY_OPTIMAL);
        VkDescriptorImageInfo glowInfo = VkDescriptorImageInfo(null, glowView, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        VkDescriptorImageInfo farInfo = VkDescriptorImageInfo(null, farView, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        VkWriteDescriptorSet[3] writes = [
            imageWrite(commonSet, DEPTH_INPUT_BINDING, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, &depthInfo),
            imageWrite(commonSet, GLOW_INPUT_BINDING, VK_DESCRIPTOR_TYPE_INPUT_ATTACHMENT, &glowInfo),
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
    }
}
