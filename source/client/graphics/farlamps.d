module client.graphics.farlamps;

import core.stdc.string : memcpy;
import bindings.platform : VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_PIPELINE_BIND_POINT_GRAPHICS, VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, VK_SHADER_STAGE_VERTEX_BIT, VkCommandBuffer, VkDescriptorBufferInfo, VkDescriptorPool, VkDescriptorPoolSize, VkDescriptorSet, VkDescriptorSetLayout, VkDescriptorSetLayoutBinding, VkDevice, VkDeviceSize, VkPhysicalDevice, VkPipeline, VkPipelineLayout, VkPushConstantRange, VkRenderPass, VkShaderModule, VkWriteDescriptorSet, vkCmdBindDescriptorSets, vkCmdBindPipeline, vkCmdDraw, vkCmdPushConstants, vkDestroyDescriptorPool, vkDestroyDescriptorSetLayout, vkDestroyPipeline, vkDestroyPipelineLayout, vkDestroyShaderModule, vkUpdateDescriptorSets;
import client.farlamps : FarLamp, FarLampPush, FarLamps, MOST_FAR_LAMPS;
import client.graphics.core : SCENE_SAMPLES;
import client.graphics.pipeline : Blend, Culling, Depth, GpuBuffer, Outputs, PipelineSettings, WHOLE_SIZE, allocateSet, bufferWrite, createDescriptorPool, createGraphicsPipeline, createPipelineLayout, createSetLayout, createShader, layoutBinding;

enum string FARLAMP_VERT_SPV = import("farlamp.vert.spv");
enum string FARLAMP_FRAG_SPV = import("farlamp.frag.spv");
enum uint FARLAMP_SUBPASS = 0;
enum uint VERTICES_PER_LAMP = 6;
enum uint FAR_LAMPS_BINDING = 0;

struct FarLampPipeline {
    VkDescriptorSetLayout lampLayout;
    VkDescriptorPool pool;
    VkDescriptorSet lampSet;
    VkPipelineLayout pipelineLayout;
    VkPipeline pipeline;
    GpuBuffer lamps;
    uint count;
    FarLampPush push;

    void setup(VkPhysicalDevice physicalDevice, VkDevice device, VkRenderPass renderPass, VkDescriptorSetLayout commonLayout) {
        VkDescriptorSetLayoutBinding[1] bindings = [
            layoutBinding(FAR_LAMPS_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_SHADER_STAGE_VERTEX_BIT),
        ];
        lampLayout = createSetLayout(device, bindings[]);
        VkDescriptorPoolSize[1] sizes = [
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1),
        ];
        pool = createDescriptorPool(device, sizes[], 1);
        lampSet = allocateSet(device, pool, lampLayout);
        lamps = GpuBuffer.makeMapped(physicalDevice, device, cast(VkDeviceSize) MOST_FAR_LAMPS * FarLamp.sizeof, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
        VkDescriptorBufferInfo info = VkDescriptorBufferInfo(lamps.buffer, 0, WHOLE_SIZE);
        VkWriteDescriptorSet write = bufferWrite(lampSet, FAR_LAMPS_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, &info);
        vkUpdateDescriptorSets(device, 1, &write, 0, null);
        VkDescriptorSetLayout[2] setLayouts = [
            commonLayout,
            lampLayout,
        ];
        VkPushConstantRange[1] pushConstants = [
            VkPushConstantRange(VK_SHADER_STAGE_VERTEX_BIT, 0, FarLampPush.sizeof),
        ];
        pipelineLayout = createPipelineLayout(device, setLayouts[], pushConstants[]);
        VkShaderModule vertexShader = createShader(device, FARLAMP_VERT_SPV);
        VkShaderModule fragmentShader = createShader(device, FARLAMP_FRAG_SPV);
        PipelineSettings settings = PipelineSettings(
            pipelineLayout,
            renderPass,
            vertexShader,
            fragmentShader,
            VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
            FARLAMP_SUBPASS,
            Blend.opaque,
            Depth.written,
            Culling.none,
            Outputs.colorKeepingThrough,
            SCENE_SAMPLES,
        );
        pipeline = createGraphicsPipeline(device, settings);
        vkDestroyShaderModule(device, vertexShader, null);
        vkDestroyShaderModule(device, fragmentShader, null);
    }

    void upload(ref FarLamps far, float halfTangent, uint sceneTall) {
        size_t from = far.changedFrom;
        if (from < far.lamps.length) {
            memcpy(cast(FarLamp*) lamps.mapped + from, far.lamps.ptr + from, (far.lamps.length - from) * FarLamp.sizeof);
        }
        far.changedFrom = far.lamps.length;
        count = cast(uint) far.lamps.length;
        push = far.pushFor(halfTangent, sceneTall);
    }

    void draw(VkCommandBuffer commands, VkDescriptorSet commonSet) {
        if (count > 0) {
            vkCmdBindPipeline(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline);
            VkDescriptorSet[2] sets = [
                commonSet,
                lampSet,
            ];
            vkCmdBindDescriptorSets(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, pipelineLayout, 0, sets.length, sets.ptr, 0, null);
            vkCmdPushConstants(commands, pipelineLayout, VK_SHADER_STAGE_VERTEX_BIT, 0, FarLampPush.sizeof, &push);
            vkCmdDraw(commands, count * VERTICES_PER_LAMP, 1, 0, 0);
        }
    }

    void cleanup(VkDevice device) {
        lamps.destroy(device);
        vkDestroyPipeline(device, pipeline, null);
        vkDestroyPipelineLayout(device, pipelineLayout, null);
        vkDestroyDescriptorPool(device, pool, null);
        vkDestroyDescriptorSetLayout(device, lampLayout, null);
    }
}
