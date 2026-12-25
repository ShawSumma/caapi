module client.graphics.compose;

import bindings.platform : VK_PIPELINE_BIND_POINT_GRAPHICS, VK_SAMPLE_COUNT_1_BIT, VkCommandBuffer, VkDescriptorSet, VkDescriptorSetLayout, VkDevice, VkPipeline, VkPipelineLayout, VkRenderPass, vkCmdBindDescriptorSets, vkCmdBindPipeline, vkCmdDraw, vkDestroyPipeline, vkDestroyPipelineLayout;
import client.graphics.core : SCENE_SAMPLES;
import client.graphics.pipeline : Blend, FULLSCREEN_TRIANGLE_VERTICES, Outputs, SampleShading, createPipelineLayout, fullscreenPipeline;

enum string COMPOSE_FRAG_SPV = import("compose.frag.spv");
enum string VEIL_FRAG_SPV = import("veil.frag.spv");
enum string FAR_FRAG_SPV = import("far.frag.spv");
enum uint FAR_SUBPASS = 1;
enum uint COMPOSE_SUBPASS = 2;

struct ComposePipeline {
    VkPipelineLayout pipelineLayout;
    VkPipeline pipeline;
    VkPipeline veilPipeline;
    VkPipeline farPipeline;

    void setup(VkDevice device, VkRenderPass renderPass, VkDescriptorSetLayout commonLayout, VkDescriptorSetLayout landLayout) {
        VkDescriptorSetLayout[2] setLayouts = [
            commonLayout,
            landLayout,
        ];
        pipelineLayout = createPipelineLayout(device, setLayouts[], null);
        pipeline = fullscreenPipeline(device, pipelineLayout, renderPass, COMPOSE_FRAG_SPV, COMPOSE_SUBPASS, Blend.transmittance, Outputs.color, SCENE_SAMPLES, SampleShading.perSample);
        veilPipeline = fullscreenPipeline(device, pipelineLayout, renderPass, VEIL_FRAG_SPV, COMPOSE_SUBPASS, Blend.multiplied, Outputs.color, SCENE_SAMPLES, SampleShading.perSample);
        farPipeline = fullscreenPipeline(device, pipelineLayout, renderPass, FAR_FRAG_SPV, FAR_SUBPASS, Blend.opaque, Outputs.color, VK_SAMPLE_COUNT_1_BIT, SampleShading.perPixel);
    }

    void drawFar(VkCommandBuffer commands, VkDescriptorSet commonSet, VkDescriptorSet landSet) {
        drawWith(commands, farPipeline, commonSet, landSet);
    }

    void draw(VkCommandBuffer commands, VkDescriptorSet commonSet, VkDescriptorSet landSet) {
        drawWith(commands, veilPipeline, commonSet, landSet);
        drawWith(commands, pipeline, commonSet, landSet);
    }

    void drawWith(VkCommandBuffer commands, VkPipeline chosen, VkDescriptorSet commonSet, VkDescriptorSet landSet) {
        vkCmdBindPipeline(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, chosen);
        VkDescriptorSet[2] sets = [
            commonSet,
            landSet,
        ];
        vkCmdBindDescriptorSets(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, pipelineLayout, 0, sets.length, sets.ptr, 0, null);
        vkCmdDraw(commands, FULLSCREEN_TRIANGLE_VERTICES, 1, 0, 0);
    }

    void cleanup(VkDevice device) {
        vkDestroyPipeline(device, pipeline, null);
        vkDestroyPipeline(device, veilPipeline, null);
        vkDestroyPipeline(device, farPipeline, null);
        vkDestroyPipelineLayout(device, pipelineLayout, null);
    }
}
