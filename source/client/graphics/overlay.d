module client.graphics.overlay;

import core.stdc.string : memcpy;
import bindings.platform : VK_ACCESS_SHADER_READ_BIT, VK_ACCESS_TRANSFER_WRITE_BIT, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, VK_BUFFER_USAGE_TRANSFER_SRC_BIT, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_FILTER_NEAREST, VK_FORMAT_R8_UNORM, VK_IMAGE_ASPECT_COLOR_BIT, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_USAGE_SAMPLED_BIT, VK_IMAGE_USAGE_TRANSFER_DST_BIT, VK_PIPELINE_BIND_POINT_GRAPHICS, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE, VK_SAMPLER_MIPMAP_MODE_NEAREST, VK_SAMPLE_COUNT_1_BIT, VK_SHADER_STAGE_FRAGMENT_BIT, VK_SHADER_STAGE_VERTEX_BIT, VkBufferImageCopy, VkCommandBuffer, VkDescriptorBufferInfo, VkDescriptorImageInfo, VkDescriptorPool, VkDescriptorPoolSize, VkDescriptorSet, VkDescriptorSetLayout, VkDescriptorSetLayoutBinding, VkDevice, VkExtent2D, VkExtent3D, VkImageSubresourceLayers, VkImageSubresourceRange, VkPhysicalDevice, VkPipeline, VkPipelineLayout, VkPushConstantRange, VkRenderPass, VkSampler, VkShaderModule, VkWriteDescriptorSet, vkCmdBindDescriptorSets, vkCmdBindPipeline, vkCmdCopyBufferToImage, vkCmdDraw, vkCmdPushConstants, vkDestroyDescriptorPool, vkDestroyDescriptorSetLayout, vkDestroyPipeline, vkDestroyPipelineLayout, vkDestroySampler, vkDestroyShaderModule, vkUpdateDescriptorSets;
import base.maybe : Maybe;
import client.graphics.base : SURFACE_SUBPASS;
import client.graphics.core : SCENE_SAMPLES;
import client.graphics.pipeline : Blend, Culling, Depth, GpuBuffer, GpuImage, Outputs, PipelineSettings, WHOLE_SIZE, allocateSet, bufferWrite, createDescriptorPool, createGraphicsPipeline, createPipelineLayout, createSampler, createSetLayout, createShader, imageBarrier, imageWrite, layoutBinding, singleRange;
import client.drawing : CUBE_VERTICES, HudVertex, MOST_VERTICES, Marker;
import client.text : ATLAS_HEIGHT, ATLAS_WIDTH, GlyphAtlas;

enum string HUD_VERT_SPV = import("hud.vert.spv");
enum string HUD_FRAG_SPV = import("hud.frag.spv");
enum string MARKER_VERT_SPV = import("marker.vert.spv");
enum string MARKER_FRAG_SPV = import("marker.frag.spv");
enum uint HUD_SUBPASS = 1;
enum uint HUD_VERTICES_BINDING = 0;
enum uint HUD_ATLAS_BINDING = 1;

struct HudPipeline {
    GpuBuffer vertexBuffer;
    GpuBuffer atlasStaging;
    VkDescriptorSetLayout setLayout;
    VkDescriptorPool pool;
    VkDescriptorSet set;
    VkPipelineLayout pipelineLayout;
    VkPipeline pipeline;
    GpuImage atlasImage;
    VkSampler atlasSampler;
    Maybe!uint uploadedRevision;
    uint vertexCount;

    void setup(VkPhysicalDevice physicalDevice, VkDevice device, VkRenderPass renderPass) {
        vertexBuffer = GpuBuffer.makeMapped(physicalDevice, device, MOST_VERTICES * HudVertex.sizeof, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
        atlasStaging = GpuBuffer.makeMapped(physicalDevice, device, cast(size_t) ATLAS_WIDTH * ATLAS_HEIGHT, VK_BUFFER_USAGE_TRANSFER_SRC_BIT);
        atlasImage = GpuImage.make(physicalDevice, device, VK_FORMAT_R8_UNORM, VkExtent2D(ATLAS_WIDTH, ATLAS_HEIGHT), VK_IMAGE_USAGE_TRANSFER_DST_BIT | VK_IMAGE_USAGE_SAMPLED_BIT, VK_SAMPLE_COUNT_1_BIT, VK_IMAGE_ASPECT_COLOR_BIT);
        atlasSampler = createSampler(device, VK_FILTER_NEAREST, VK_SAMPLER_MIPMAP_MODE_NEAREST, VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE, 0);
        VkDescriptorSetLayoutBinding[2] bindings = [
            layoutBinding(HUD_VERTICES_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_SHADER_STAGE_VERTEX_BIT),
            layoutBinding(HUD_ATLAS_BINDING, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK_SHADER_STAGE_FRAGMENT_BIT),
        ];
        setLayout = createSetLayout(device, bindings[]);
        VkDescriptorPoolSize[2] sizes = [
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1),
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 1),
        ];
        pool = createDescriptorPool(device, sizes[], 1);
        set = allocateSet(device, pool, setLayout);
        VkDescriptorBufferInfo info = VkDescriptorBufferInfo(vertexBuffer.buffer, 0, WHOLE_SIZE);
        VkDescriptorImageInfo atlasInfo = VkDescriptorImageInfo(atlasSampler, atlasImage.view, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
        VkWriteDescriptorSet[2] writes = [
            bufferWrite(set, HUD_VERTICES_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, &info),
            imageWrite(set, HUD_ATLAS_BINDING, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, &atlasInfo),
        ];
        vkUpdateDescriptorSets(device, writes.length, writes.ptr, 0, null);
        VkShaderModule vertexShader = createShader(device, HUD_VERT_SPV);
        VkShaderModule fragmentShader = createShader(device, HUD_FRAG_SPV);
        VkDescriptorSetLayout[1] setLayouts = [
            setLayout,
        ];
        pipelineLayout = createPipelineLayout(device, setLayouts[], null);
        PipelineSettings settings = PipelineSettings(
            pipelineLayout,
            renderPass,
            vertexShader,
            fragmentShader,
            VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
            HUD_SUBPASS,
            Blend.alpha,
            Depth.ignored,
            Culling.none,
            Outputs.color,
        );
        pipeline = createGraphicsPipeline(device, settings);
        vkDestroyShaderModule(device, vertexShader, null);
        vkDestroyShaderModule(device, fragmentShader, null);
    }

    void upload(const(HudVertex)[] vertices) {
        vertexCount = cast(uint) vertices.length;
        memcpy(vertexBuffer.mapped, vertices.ptr, vertices.length * HudVertex.sizeof);
    }

    void recordAtlasUpload(VkCommandBuffer commands, ref const GlyphAtlas atlas) {
        if (uploadedRevision != Maybe!uint.of(atlas.revision)) {
            memcpy(atlasStaging.mapped, atlas.pixels.ptr, atlas.pixels.length);
            VkImageSubresourceRange range = singleRange(VK_IMAGE_ASPECT_COLOR_BIT);
            imageBarrier(commands, atlasImage.image, range, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK_ACCESS_SHADER_READ_BIT, VK_ACCESS_TRANSFER_WRITE_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT);
            VkBufferImageCopy region;
            region.imageSubresource = VkImageSubresourceLayers(VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1);
            region.imageExtent = VkExtent3D(ATLAS_WIDTH, ATLAS_HEIGHT, 1);
            vkCmdCopyBufferToImage(commands, atlasStaging.buffer, atlasImage.image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, 1, &region);
            imageBarrier(commands, atlasImage.image, range, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_ACCESS_TRANSFER_WRITE_BIT, VK_ACCESS_SHADER_READ_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT);
            uploadedRevision = Maybe!uint.of(atlas.revision);
        }
    }

    void draw(VkCommandBuffer commands) {
        if (vertexCount > 0) {
            vkCmdBindPipeline(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline);
            vkCmdBindDescriptorSets(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, pipelineLayout, 0, 1, &set, 0, null);
            vkCmdDraw(commands, vertexCount, 1, 0, 0);
        }
    }

    void cleanup(VkDevice device) {
        vkDestroyPipeline(device, pipeline, null);
        vkDestroyPipelineLayout(device, pipelineLayout, null);
        vkDestroyDescriptorPool(device, pool, null);
        vkDestroyDescriptorSetLayout(device, setLayout, null);
        vkDestroySampler(device, atlasSampler, null);
        atlasImage.destroy(device);
        atlasStaging.destroy(device);
        vertexBuffer.destroy(device);
    }
}

struct MarkerPipeline {
    VkPipelineLayout pipelineLayout;
    VkPipeline pipeline;

    void setup(VkDevice device, VkRenderPass renderPass, VkDescriptorSetLayout commonLayout) {
        VkShaderModule vertexShader = createShader(device, MARKER_VERT_SPV);
        VkShaderModule fragmentShader = createShader(device, MARKER_FRAG_SPV);
        VkDescriptorSetLayout[1] setLayouts = [
            commonLayout,
        ];
        VkPushConstantRange[1] pushConstants = [
            VkPushConstantRange(VK_SHADER_STAGE_VERTEX_BIT, 0, Marker.sizeof),
        ];
        pipelineLayout = createPipelineLayout(device, setLayouts[], pushConstants[]);
        PipelineSettings settings = PipelineSettings(
            pipelineLayout,
            renderPass,
            vertexShader,
            fragmentShader,
            VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
            SURFACE_SUBPASS,
            Blend.opaque,
            Depth.written,
            Culling.none,
            Outputs.color,
            SCENE_SAMPLES,
        );
        pipeline = createGraphicsPipeline(device, settings);
        vkDestroyShaderModule(device, vertexShader, null);
        vkDestroyShaderModule(device, fragmentShader, null);
    }

    void draw(VkCommandBuffer commands, VkDescriptorSet commonSet, const(Marker)[] markers) {
        if (markers.length > 0) {
            vkCmdBindPipeline(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline);
            vkCmdBindDescriptorSets(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, pipelineLayout, 0, 1, &commonSet, 0, null);
            foreach (ref marker; markers) {
                vkCmdPushConstants(commands, pipelineLayout, VK_SHADER_STAGE_VERTEX_BIT, 0, Marker.sizeof, &marker);
                vkCmdDraw(commands, CUBE_VERTICES, 1, 0, 0);
            }
        }
    }

    void cleanup(VkDevice device) {
        vkDestroyPipeline(device, pipeline, null);
        vkDestroyPipelineLayout(device, pipelineLayout, null);
    }
}
