module client.graphics.farmesh;

import core.stdc.string : memcpy;
import bindings.platform : VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_PIPELINE_BIND_POINT_GRAPHICS, VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, VK_SHADER_STAGE_VERTEX_BIT, VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, VkCommandBuffer, VkDescriptorBufferInfo, VkDescriptorPool, VkDescriptorPoolCreateInfo, VkDescriptorPoolSize, VkDescriptorSet, VkDescriptorSetAllocateInfo, VkDescriptorSetLayout, VkDescriptorSetLayoutBinding, VkDevice, VkDeviceSize, VkPhysicalDevice, VkPipeline, VkPipelineLayout, VkPushConstantRange, VkRenderPass, VkShaderModule, VkWriteDescriptorSet, vkAllocateDescriptorSets, vkCmdBindDescriptorSets, vkCmdBindPipeline, vkCmdDraw, vkCmdPushConstants, vkCreateDescriptorPool, vkDestroyDescriptorPool, vkDestroyDescriptorSetLayout, vkDestroyPipeline, vkDestroyPipelineLayout, vkDestroyShaderModule, vkUpdateDescriptorSets;
import client.graphics.core : SCENE_SAMPLES;
import client.graphics.pipeline : Blend, Culling, Depth, GpuBuffer, Outputs, PipelineSettings, WHOLE_SIZE, bufferWrite, createGraphicsPipeline, createPipelineLayout, createSetLayout, createShader, expectSuccess, layoutBinding;
import common.worldgen.farmap : FarMesh, FarVertex;
import base.maybe : Maybe;
import client.graphics.matrices : MATRIX_FLOATS, flatten;
import common.graph : NodeId;
import geometry.lorentz : Motion;

enum string FARMESH_VERT_SPV = import("farmesh.vert.spv");
enum string FARMESH_FRAG_SPV = import("farmesh.frag.spv");
enum uint FARMESH_SUBPASS = 0;
enum uint VERTICES_PER_QUAD = 6;
enum uint FAR_VERTICES_BINDING = 0;

struct FarPush {
    float[MATRIX_FLOATS] toWorld;
    uint azimuths;
}

struct FarMeshPipeline {
    VkDescriptorSetLayout meshLayout;
    VkDescriptorPool pool;
    VkDescriptorSet meshSet;
    VkPipelineLayout pipelineLayout;
    VkPipeline pipeline;
    GpuBuffer vertices;
    NodeId node;
    Maybe!(Motion!float) toWorld;
    uint azimuths;
    uint ringsPerSurface;
    uint surfaces;

    void setup(VkDevice device, VkRenderPass renderPass, VkDescriptorSetLayout commonLayout) {
        VkDescriptorSetLayoutBinding[1] bindings = [
            layoutBinding(FAR_VERTICES_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_SHADER_STAGE_VERTEX_BIT),
        ];
        meshLayout = createSetLayout(device, bindings[]);
        VkDescriptorPoolSize[1] sizes = [
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1),
        ];
        VkDescriptorPoolCreateInfo poolInfo;
        poolInfo.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO;
        poolInfo.maxSets = 1;
        poolInfo.poolSizeCount = sizes.length;
        poolInfo.pPoolSizes = sizes.ptr;
        expectSuccess(vkCreateDescriptorPool(device, &poolInfo, null, &pool));
        VkDescriptorSetAllocateInfo allocateInfo;
        allocateInfo.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO;
        allocateInfo.descriptorPool = pool;
        allocateInfo.descriptorSetCount = 1;
        allocateInfo.pSetLayouts = &meshLayout;
        expectSuccess(vkAllocateDescriptorSets(device, &allocateInfo, &meshSet));
        VkDescriptorSetLayout[2] setLayouts = [
            commonLayout,
            meshLayout,
        ];
        VkPushConstantRange[1] pushConstants = [
            VkPushConstantRange(VK_SHADER_STAGE_VERTEX_BIT, 0, FarPush.sizeof),
        ];
        pipelineLayout = createPipelineLayout(device, setLayouts[], pushConstants[]);
        VkShaderModule vertexShader = createShader(device, FARMESH_VERT_SPV);
        VkShaderModule fragmentShader = createShader(device, FARMESH_FRAG_SPV);
        PipelineSettings settings = PipelineSettings(
            pipelineLayout,
            renderPass,
            vertexShader,
            fragmentShader,
            VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
            FARMESH_SUBPASS,
            Blend.opaque,
            Depth.written,
            Culling.none,
            Outputs.colorAndGlow,
            SCENE_SAMPLES,
        );
        pipeline = createGraphicsPipeline(device, settings);
        vkDestroyShaderModule(device, vertexShader, null);
        vkDestroyShaderModule(device, fragmentShader, null);
    }

    void upload(VkPhysicalDevice physicalDevice, VkDevice device, ref const FarMesh mesh, uint surfaceCount) {
        VkDeviceSize size = cast(VkDeviceSize) mesh.vertices.length * FarVertex.sizeof;
        if (vertices.size < size) {
            vertices.destroy(device);
            vertices = GpuBuffer.makeMapped(physicalDevice, device, size, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
            VkDescriptorBufferInfo info = VkDescriptorBufferInfo(vertices.buffer, 0, WHOLE_SIZE);
            VkWriteDescriptorSet write = bufferWrite(meshSet, FAR_VERTICES_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, &info);
            vkUpdateDescriptorSets(device, 1, &write, 0, null);
        }
        memcpy(vertices.mapped, mesh.vertices.ptr, cast(size_t) size);
        node = mesh.node;
        azimuths = mesh.azimuths;
        surfaces = surfaceCount;
        ringsPerSurface = mesh.rings / surfaceCount;
    }

    void place(Maybe!(Motion!float) meshToWorld) {
        toWorld = meshToWorld;
    }

    void clear() {
        surfaces = 0;
    }

    void draw(VkCommandBuffer commands, VkDescriptorSet commonSet) {
        if (surfaces > 0 && toWorld.exists) {
            vkCmdBindPipeline(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, pipeline);
            VkDescriptorSet[2] sets = [
                commonSet,
                meshSet,
            ];
            vkCmdBindDescriptorSets(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, pipelineLayout, 0, sets.length, sets.ptr, 0, null);
            FarPush push = FarPush(flatten(toWorld.value.m), azimuths);
            vkCmdPushConstants(commands, pipelineLayout, VK_SHADER_STAGE_VERTEX_BIT, 0, FarPush.sizeof, &push);
            uint quads = (ringsPerSurface - 1) * azimuths;
            foreach (surface; 0 .. surfaces) {
                vkCmdDraw(commands, quads * VERTICES_PER_QUAD, 1, surface * ringsPerSurface * azimuths * VERTICES_PER_QUAD, 0);
            }
        }
    }

    void cleanup(VkDevice device) {
        vertices.destroy(device);
        vkDestroyPipeline(device, pipeline, null);
        vkDestroyPipelineLayout(device, pipelineLayout, null);
        vkDestroyDescriptorPool(device, pool, null);
        vkDestroyDescriptorSetLayout(device, meshLayout, null);
    }
}
