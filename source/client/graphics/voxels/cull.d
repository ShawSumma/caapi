module client.graphics.voxels.cull;

import bindings.platform : VK_ACCESS_INDIRECT_COMMAND_READ_BIT, VK_ACCESS_SHADER_READ_BIT, VK_ACCESS_SHADER_WRITE_BIT, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK_PIPELINE_BIND_POINT_COMPUTE, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, VK_PIPELINE_STAGE_DRAW_INDIRECT_BIT, VK_PIPELINE_STAGE_VERTEX_SHADER_BIT, VK_SHADER_STAGE_COMPUTE_BIT, VK_STRUCTURE_TYPE_MEMORY_BARRIER, VkBuffer, VkCommandBuffer, VkDescriptorBufferInfo, VkDescriptorPool, VkDescriptorPoolSize, VkDescriptorSet, VkDescriptorSetLayout, VkDescriptorSetLayoutBinding, VkDevice, VkMemoryBarrier, VkPipeline, VkPipelineLayout, VkPushConstantRange, VkShaderModule, VkWriteDescriptorSet, vkCmdBindDescriptorSets, vkCmdBindPipeline, vkCmdDispatch, vkCmdPipelineBarrier, vkCmdPushConstants, vkDestroyDescriptorPool, vkDestroyDescriptorSetLayout, vkDestroyPipeline, vkDestroyPipelineLayout, vkDestroyShaderModule, vkUpdateDescriptorSets;
import client.graphics.pipeline : WHOLE_SIZE, allocateSet, bufferWrite, createComputePipeline, createDescriptorPool, createPipelineLayout, createSetLayout, createShader, layoutBinding;
import client.graphics.voxels.meshes : ChunkMeshes;

enum string CULL_COMP_SPV = import("cull.comp.spv");
enum uint CULL_WORKGROUP = 64;
enum uint CULL_STORAGE_BINDINGS = 6;
enum uint COMMON_BINDING = 0;
enum uint FIRST_STORAGE_BINDING = COMMON_BINDING + 1;
enum uint SCENE_BINDING = FIRST_STORAGE_BINDING + CULL_STORAGE_BINDINGS;
enum uint LIT_ROWS_BINDING = SCENE_BINDING + 1;
enum uint CULL_BINDINGS = LIT_ROWS_BINDING + 1;

struct CullPipeline {
    VkDescriptorSetLayout setLayout;
    VkDescriptorPool pool;
    VkDescriptorSet set;
    VkPipelineLayout pipelineLayout;
    VkPipeline pipeline;

    void setup(VkDevice device, VkBuffer commonUbo) {
        VkDescriptorSetLayoutBinding[CULL_BINDINGS] bindings;
        bindings[COMMON_BINDING] = layoutBinding(COMMON_BINDING, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, VK_SHADER_STAGE_COMPUTE_BIT);
        foreach (i; FIRST_STORAGE_BINDING .. CULL_BINDINGS) {
            bindings[i] = layoutBinding(i, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_SHADER_STAGE_COMPUTE_BIT);
        }
        setLayout = createSetLayout(device, bindings[]);
        VkDescriptorPoolSize[2] sizes = [
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, 1),
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, CULL_BINDINGS - FIRST_STORAGE_BINDING),
        ];
        pool = createDescriptorPool(device, sizes[], 1);
        set = allocateSet(device, pool, setLayout);
        VkDescriptorBufferInfo commonInfo = VkDescriptorBufferInfo(commonUbo, 0, WHOLE_SIZE);
        VkWriteDescriptorSet write = bufferWrite(set, COMMON_BINDING, VK_DESCRIPTOR_TYPE_UNIFORM_BUFFER, &commonInfo);
        vkUpdateDescriptorSets(device, 1, &write, 0, null);
        VkShaderModule shader = createShader(device, CULL_COMP_SPV);
        VkDescriptorSetLayout[1] setLayouts = [
            setLayout,
        ];
        VkPushConstantRange[1] pushConstants = [
            VkPushConstantRange(VK_SHADER_STAGE_COMPUTE_BIT, 0, uint.sizeof),
        ];
        pipelineLayout = createPipelineLayout(device, setLayouts[], pushConstants[]);
        pipeline = createComputePipeline(device, shader, pipelineLayout);
        vkDestroyShaderModule(device, shader, null);
    }

    void bindBuffers(VkDevice device, ref ChunkMeshes meshes) {
        VkDescriptorBufferInfo[CULL_STORAGE_BINDINGS] infos = [
            VkDescriptorBufferInfo(meshes.cubeFrames.buffer, 0, WHOLE_SIZE),
            VkDescriptorBufferInfo(meshes.nodes.buffer, 0, WHOLE_SIZE),
            VkDescriptorBufferInfo(meshes.drawables.buffer, 0, WHOLE_SIZE),
            VkDescriptorBufferInfo(meshes.transforms.buffer, 0, WHOLE_SIZE),
            VkDescriptorBufferInfo(meshes.commands.buffer, 0, WHOLE_SIZE),
            VkDescriptorBufferInfo(meshes.clearCommands.buffer, 0, WHOLE_SIZE),
        ];
        VkWriteDescriptorSet[CULL_STORAGE_BINDINGS] writes;
        foreach (i; 0 .. CULL_STORAGE_BINDINGS) {
            writes[i] = bufferWrite(set, FIRST_STORAGE_BINDING + i, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, &infos[i]);
        }
        vkUpdateDescriptorSets(device, writes.length, writes.ptr, 0, null);
    }

    void bindScene(VkDevice device, VkBuffer sceneTable, VkBuffer litRows) {
        VkDescriptorBufferInfo tableInfo = VkDescriptorBufferInfo(sceneTable, 0, WHOLE_SIZE);
        VkDescriptorBufferInfo rowsInfo = VkDescriptorBufferInfo(litRows, 0, WHOLE_SIZE);
        VkWriteDescriptorSet[2] writes = [
            bufferWrite(set, SCENE_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, &tableInfo),
            bufferWrite(set, LIT_ROWS_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, &rowsInfo),
        ];
        vkUpdateDescriptorSets(device, writes.length, writes.ptr, 0, null);
    }

    void record(VkCommandBuffer commands, uint drawableCount) {
        vkCmdBindPipeline(commands, VK_PIPELINE_BIND_POINT_COMPUTE, pipeline);
        vkCmdBindDescriptorSets(commands, VK_PIPELINE_BIND_POINT_COMPUTE, pipelineLayout, 0, 1, &set, 0, null);
        vkCmdPushConstants(commands, pipelineLayout, VK_SHADER_STAGE_COMPUTE_BIT, 0, uint.sizeof, &drawableCount);
        vkCmdDispatch(commands, (drawableCount + CULL_WORKGROUP - 1) / CULL_WORKGROUP, 1, 1);
        VkMemoryBarrier barrier;
        barrier.sType = VK_STRUCTURE_TYPE_MEMORY_BARRIER;
        barrier.srcAccessMask = VK_ACCESS_SHADER_WRITE_BIT;
        barrier.dstAccessMask = VK_ACCESS_INDIRECT_COMMAND_READ_BIT | VK_ACCESS_SHADER_READ_BIT;
        vkCmdPipelineBarrier(commands, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, VK_PIPELINE_STAGE_DRAW_INDIRECT_BIT | VK_PIPELINE_STAGE_VERTEX_SHADER_BIT, 0, 1, &barrier, 0, null, 0, null);
    }

    void cleanup(VkDevice device) {
        vkDestroyPipeline(device, pipeline, null);
        vkDestroyPipelineLayout(device, pipelineLayout, null);
        vkDestroyDescriptorPool(device, pool, null);
        vkDestroyDescriptorSetLayout(device, setLayout, null);
    }
}
