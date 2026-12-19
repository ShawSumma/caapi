module client.graphics.fog;

import bindings.platform : VK_PIPELINE_BIND_POINT_GRAPHICS, VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, VK_SAMPLE_COUNT_1_BIT, VkCommandBuffer, VkDescriptorSet, VkDescriptorSetLayout, VkDevice, VkPipeline, VkPipelineLayout, VkRenderPass, VkShaderModule, vkCmdBindDescriptorSets, vkCmdBindPipeline, vkCmdDraw, vkDestroyPipeline, vkDestroyPipelineLayout, vkDestroyShaderModule;
import client.graphics.core : SCENE_SAMPLES;
import client.graphics.pipeline : Blend, Culling, Depth, Outputs, PipelineSettings, Shading, createGraphicsPipeline, createPipelineLayout, createShader;

enum string FULLSCREEN_VERT_SPV = import("fullscreen.vert.spv");
enum string FOG_FRAG_SPV = import("fog.frag.spv");
enum string FAR_FRAG_SPV = import("far.frag.spv");
enum uint FULLSCREEN_TRIANGLE_VERTICES = 3;
enum uint FAR_SUBPASS = 1;
enum uint FOG_SUBPASS = 2;

struct FogPipeline {
    VkPipelineLayout pipelineLayout;
    VkPipeline pipeline;
    VkPipeline farPipeline;

    void setup(VkDevice device, VkRenderPass renderPass, VkDescriptorSetLayout commonLayout, VkDescriptorSetLayout landLayout) {
        VkShaderModule vertexShader = createShader(device, FULLSCREEN_VERT_SPV);
        VkShaderModule fragmentShader = createShader(device, FOG_FRAG_SPV);
        VkShaderModule farShader = createShader(device, FAR_FRAG_SPV);
        VkDescriptorSetLayout[2] setLayouts = [
            commonLayout,
            landLayout,
        ];
        pipelineLayout = createPipelineLayout(device, setLayouts[], null);
        PipelineSettings settings = PipelineSettings(
            pipelineLayout,
            renderPass,
            vertexShader,
            fragmentShader,
            VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
            FOG_SUBPASS,
            Blend.transmittance,
            Depth.ignored,
            Culling.none,
            Outputs.color,
            SCENE_SAMPLES,
            Shading.perSample,
        );
        pipeline = createGraphicsPipeline(device, settings);
        PipelineSettings far = PipelineSettings(
            pipelineLayout,
            renderPass,
            vertexShader,
            farShader,
            VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
            FAR_SUBPASS,
            Blend.opaque,
            Depth.ignored,
            Culling.none,
            Outputs.color,
            VK_SAMPLE_COUNT_1_BIT,
            Shading.perPixel,
        );
        farPipeline = createGraphicsPipeline(device, far);
        vkDestroyShaderModule(device, vertexShader, null);
        vkDestroyShaderModule(device, fragmentShader, null);
        vkDestroyShaderModule(device, farShader, null);
    }

    void drawFar(VkCommandBuffer commands, VkDescriptorSet commonSet, VkDescriptorSet landSet) {
        drawWith(commands, farPipeline, commonSet, landSet);
    }

    void draw(VkCommandBuffer commands, VkDescriptorSet commonSet, VkDescriptorSet landSet) {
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
        vkDestroyPipeline(device, farPipeline, null);
        vkDestroyPipelineLayout(device, pipelineLayout, null);
    }
}
