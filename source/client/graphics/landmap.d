module client.graphics.landmap;

import core.stdc.string : memcpy;
import bindings.platform : VK_BUFFER_USAGE_STORAGE_BUFFER_BIT, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_SHADER_STAGE_FRAGMENT_BIT, VkDescriptorBufferInfo, VkDescriptorPool, VkDescriptorPoolSize, VkDescriptorSet, VkDescriptorSetLayout, VkDescriptorSetLayoutBinding, VkDevice, VkDeviceSize, VkPhysicalDevice, VkWriteDescriptorSet, vkDestroyDescriptorPool, vkDestroyDescriptorSetLayout, vkUpdateDescriptorSets;
import client.graphics.pipeline : GpuBuffer, WHOLE_SIZE, allocateSet, bufferWrite, createDescriptorPool, createSetLayout, layoutBinding;

enum uint LAND_TEXELS_BINDING = 0;
enum uint LAND_TEXEL_BYTES = 4 * float.sizeof;

struct LandMapBuffer {
    VkDescriptorSetLayout layout;
    VkDescriptorPool pool;
    VkDescriptorSet set;
    GpuBuffer texels;

    void setup(VkPhysicalDevice physicalDevice, VkDevice device) {
        VkDescriptorSetLayoutBinding[1] bindings = [
            layoutBinding(LAND_TEXELS_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, VK_SHADER_STAGE_FRAGMENT_BIT),
        ];
        layout = createSetLayout(device, bindings[]);
        VkDescriptorPoolSize[1] sizes = [
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1),
        ];
        pool = createDescriptorPool(device, sizes[], 1);
        set = allocateSet(device, pool, layout);
        ensureRoom(physicalDevice, device, LAND_TEXEL_BYTES);
    }

    void ensureRoom(VkPhysicalDevice physicalDevice, VkDevice device, VkDeviceSize size) {
        if (texels.size < size) {
            texels.destroy(device);
            texels = GpuBuffer.makeMapped(physicalDevice, device, size, VK_BUFFER_USAGE_STORAGE_BUFFER_BIT);
            VkDescriptorBufferInfo info = VkDescriptorBufferInfo(texels.buffer, 0, WHOLE_SIZE);
            VkWriteDescriptorSet write = bufferWrite(set, LAND_TEXELS_BINDING, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, &info);
            vkUpdateDescriptorSets(device, 1, &write, 0, null);
        }
    }

    void upload(VkPhysicalDevice physicalDevice, VkDevice device, const(float[4])[] shown) {
        VkDeviceSize size = cast(VkDeviceSize) shown.length * LAND_TEXEL_BYTES;
        ensureRoom(physicalDevice, device, size);
        memcpy(texels.mapped, shown.ptr, cast(size_t) size);
    }

    void cleanup(VkDevice device) {
        texels.destroy(device);
        vkDestroyDescriptorPool(device, pool, null);
        vkDestroyDescriptorSetLayout(device, layout, null);
    }
}
