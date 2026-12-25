module client.graphics.pipeline;

import core.stdc.stdlib : free, malloc;
import core.stdc.string : memcpy, memset;
import bindings.platform : VK_BLEND_FACTOR_ONE, VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA, VK_BLEND_FACTOR_SRC_ALPHA, VK_BLEND_FACTOR_SRC_COLOR, VK_BLEND_FACTOR_ZERO, VK_BLEND_OP_ADD, VK_COMPARE_OP_GREATER, VK_CULL_MODE_BACK_BIT, VK_CULL_MODE_NONE, VK_DYNAMIC_STATE_SCISSOR, VK_DYNAMIC_STATE_VIEWPORT, VK_FRONT_FACE_CLOCKWISE, VK_IMAGE_ASPECT_COLOR_BIT, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_TILING_OPTIMAL, VK_IMAGE_TYPE_2D, VK_IMAGE_VIEW_TYPE_2D, VK_IMAGE_VIEW_TYPE_2D_ARRAY, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT, VK_MEMORY_PROPERTY_HOST_CACHED_BIT, VK_MEMORY_PROPERTY_HOST_COHERENT_BIT, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT, VK_POLYGON_MODE_FILL, VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, VK_SAMPLE_COUNT_1_BIT, VK_SHADER_STAGE_COMPUTE_BIT, VK_SHADER_STAGE_FRAGMENT_BIT, VK_SHADER_STAGE_VERTEX_BIT, VK_SHARING_MODE_EXCLUSIVE, VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO, VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO, VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO, VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER, VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO, VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO, VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO, VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO, VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO, VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO, VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO, VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO, VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO, VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO, VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, VK_SUBPASS_CONTENTS_INLINE, VK_SUCCESS, VkBlendFactor, VkBuffer, VkBufferCreateInfo, VkBufferUsageFlags, VkClearValue, VkCommandBuffer, VkComputePipelineCreateInfo, VkCullModeFlags, VkDescriptorBufferInfo, VkDescriptorImageInfo, VkDescriptorPool, VkDescriptorPoolCreateInfo, VkDescriptorPoolSize, VkDescriptorSet, VkDescriptorSetAllocateInfo, VkDescriptorSetLayout, VkDescriptorSetLayoutBinding, VkDescriptorSetLayoutCreateInfo, VkDescriptorType, VkDevice, VkDeviceMemory, VkDeviceSize, VkDynamicState, VkExtent2D, VkExtent3D, VkFilter, VkFormat, VkFramebuffer, VkFramebufferCreateInfo, VkGraphicsPipelineCreateInfo, VkImage, VkImageAspectFlags, VkImageCreateInfo, VkImageLayout, VkImageMemoryBarrier, VkImageSubresourceRange, VkImageUsageFlags, VkImageView, VkImageViewCreateInfo, VkImageViewType, VkMemoryAllocateInfo, VkMemoryPropertyFlags, VkMemoryRequirements, VkPhysicalDevice, VkPhysicalDeviceMemoryProperties, VkPipeline, VkPipelineColorBlendAttachmentState, VkPipelineColorBlendStateCreateInfo, VkPipelineDepthStencilStateCreateInfo, VkPipelineDynamicStateCreateInfo, VkPipelineInputAssemblyStateCreateInfo, VkPipelineLayout, VkPipelineLayoutCreateInfo, VkPipelineMultisampleStateCreateInfo, VkPipelineRasterizationStateCreateInfo, VkPipelineShaderStageCreateInfo, VkPipelineVertexInputStateCreateInfo, VkPipelineViewportStateCreateInfo, VkPrimitiveTopology, VkPushConstantRange, VkRect2D, VkRenderPass, VkRenderPassBeginInfo, VkResult, VkSampleCountFlagBits, VkSampler, VkSamplerAddressMode, VkSamplerCreateInfo, VkSamplerMipmapMode, VkShaderModule, VkShaderModuleCreateInfo, VkShaderStageFlagBits, VkShaderStageFlags, VkViewport, VkWriteDescriptorSet, vkAllocateDescriptorSets, vkAllocateMemory, vkBindBufferMemory, vkBindImageMemory, vkCmdBeginRenderPass, vkCmdPipelineBarrier, vkCmdSetScissor, vkCmdSetViewport, vkCreateBuffer, vkCreateComputePipelines, vkCreateDescriptorPool, vkCreateDescriptorSetLayout, vkCreateFramebuffer, vkCreateGraphicsPipelines, vkCreateImage, vkCreateImageView, vkCreatePipelineLayout, vkCreateSampler, vkCreateShaderModule, vkDestroyBuffer, vkDestroyImage, vkDestroyImageView, vkDestroyShaderModule, vkFreeMemory, vkGetBufferMemoryRequirements, vkGetImageMemoryRequirements, vkGetPhysicalDeviceMemoryProperties, vkMapMemory;

enum uint COLOR_WRITE_RGB = 0x7;
enum uint COLOR_WRITE_RGBA = 0xf;
enum uint MOST_COLOR_ATTACHMENTS = 2;
enum ulong WHOLE_SIZE = ulong.max;
enum uint QUEUE_FAMILY_IGNORED = uint.max;
enum uint SUBPASS_EXTERNAL = uint.max;
enum uint VULKAN_TRUE = 1;
enum string FULLSCREEN_VERT_SPV = import("fullscreen.vert.spv");
enum uint FULLSCREEN_TRIANGLE_VERTICES = 3;

void expectSuccess(VkResult result) {
    if (result != VK_SUCCESS) {
        assert(false);
    }
}

struct GpuBuffer {
    VkBuffer buffer;
    VkDeviceMemory memory;
    VkDeviceSize size;
    void* mapped;

    static GpuBuffer make(VkPhysicalDevice physicalDevice, VkDevice device, VkDeviceSize size, VkBufferUsageFlags usage, VkMemoryPropertyFlags properties) {
        GpuBuffer result;
        result.size = size;
        VkBufferCreateInfo bufferInfo;
        bufferInfo.sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO;
        bufferInfo.size = size;
        bufferInfo.usage = usage;
        bufferInfo.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
        expectSuccess(vkCreateBuffer(device, &bufferInfo, null, &result.buffer));
        VkMemoryRequirements requirements;
        vkGetBufferMemoryRequirements(device, result.buffer, &requirements);
        result.memory = allocateMemory(physicalDevice, device, requirements, properties);
        expectSuccess(vkBindBufferMemory(device, result.buffer, result.memory, 0));
        return result;
    }

    static GpuBuffer makeDeviceLocal(VkPhysicalDevice physicalDevice, VkDevice device, VkDeviceSize size, VkBufferUsageFlags usage) {
        return make(physicalDevice, device, size, usage, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
    }

    static GpuBuffer makeMapped(VkPhysicalDevice physicalDevice, VkDevice device, VkDeviceSize size, VkBufferUsageFlags usage) {
        GpuBuffer result = make(physicalDevice, device, size, usage, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT);
        expectSuccess(vkMapMemory(device, result.memory, 0, size, 0, &result.mapped));
        memset(result.mapped, 0, size);
        return result;
    }

    static GpuBuffer makeReadable(VkPhysicalDevice physicalDevice, VkDevice device, VkDeviceSize size, VkBufferUsageFlags usage) {
        GpuBuffer result = make(physicalDevice, device, size, usage, VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT | VK_MEMORY_PROPERTY_HOST_CACHED_BIT);
        expectSuccess(vkMapMemory(device, result.memory, 0, size, 0, &result.mapped));
        return result;
    }

    static GpuBuffer makeFilled(VkPhysicalDevice physicalDevice, VkDevice device, const(void)[] data, VkBufferUsageFlags usage) {
        GpuBuffer result = makeMapped(physicalDevice, device, data.length, usage);
        memcpy(result.mapped, data.ptr, data.length);
        return result;
    }

    void destroy(VkDevice device) {
        vkDestroyBuffer(device, buffer, null);
        vkFreeMemory(device, memory, null);
        this = GpuBuffer.init;
    }
}

bool isMemoryTypeUsable(ref const VkPhysicalDeviceMemoryProperties properties, uint index, uint typeBits, VkMemoryPropertyFlags wanted) {
    return (typeBits & (1u << index)) != 0 && (properties.memoryTypes[index].propertyFlags & wanted) == wanted;
}

uint memoryTypeIndex(VkPhysicalDevice physicalDevice, uint typeBits, VkMemoryPropertyFlags wanted) {
    VkPhysicalDeviceMemoryProperties properties;
    vkGetPhysicalDeviceMemoryProperties(physicalDevice, &properties);
    uint index = 0;
    while (index < properties.memoryTypeCount && !isMemoryTypeUsable(properties, index, typeBits, wanted)) {
        index += 1;
    }
    assert(index < properties.memoryTypeCount);
    return index;
}

VkDeviceMemory allocateMemory(VkPhysicalDevice physicalDevice, VkDevice device, VkMemoryRequirements requirements, VkMemoryPropertyFlags properties) {
    VkMemoryAllocateInfo allocateInfo;
    allocateInfo.sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO;
    allocateInfo.allocationSize = requirements.size;
    allocateInfo.memoryTypeIndex = memoryTypeIndex(physicalDevice, requirements.memoryTypeBits, properties);
    VkDeviceMemory memory;
    expectSuccess(vkAllocateMemory(device, &allocateInfo, null, &memory));
    return memory;
}

VkDeviceMemory bindDeviceLocalImage(VkPhysicalDevice physicalDevice, VkDevice device, VkImage image) {
    VkMemoryRequirements requirements;
    vkGetImageMemoryRequirements(device, image, &requirements);
    VkDeviceMemory memory = allocateMemory(physicalDevice, device, requirements, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
    expectSuccess(vkBindImageMemory(device, image, memory, 0));
    return memory;
}

enum Blend : ubyte {
    opaque,
    transmittance,
    alpha,
    multiplied,
    added,
}

enum Depth : ubyte {
    ignored,
    tested,
    written,
}

enum Culling : ubyte {
    none,
    backFaces,
}

enum SampleShading : ubyte {
    perPixel,
    perSample,
}

enum Outputs : ubyte {
    color,
    colorAndThrough,
    colorAndHistory,
    colorKeepingThrough,
    throughAlone,
    colorOverUnkept,
}

struct PipelineSettings {
    VkPipelineLayout layout;
    VkRenderPass renderPass;
    VkShaderModule vertexShader;
    VkShaderModule fragmentShader;
    VkPrimitiveTopology topology;
    uint subpass;
    Blend blend;
    Depth depth;
    Culling culling;
    Outputs outputs;
    VkSampleCountFlagBits samples = VK_SAMPLE_COUNT_1_BIT;
    SampleShading shading;

    VkCullModeFlags cullMode() const {
        if (culling == Culling.backFaces) {
            return VK_CULL_MODE_BACK_BIT;
        } else {
            return VK_CULL_MODE_NONE;
        }
    }

    VkPipelineColorBlendAttachmentState blendAttachment() const {
        if (blend == Blend.opaque) {
            return opaqueAttachment();
        } else if (blend == Blend.transmittance) {
            return blendedAttachment(VK_BLEND_FACTOR_ONE, VK_BLEND_FACTOR_SRC_ALPHA);
        } else if (blend == Blend.multiplied) {
            return blendedAttachment(VK_BLEND_FACTOR_ZERO, VK_BLEND_FACTOR_SRC_COLOR);
        } else if (blend == Blend.added) {
            return blendedAttachment(VK_BLEND_FACTOR_ONE, VK_BLEND_FACTOR_ONE);
        } else {
            return blendedAttachment(VK_BLEND_FACTOR_SRC_ALPHA, VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA);
        }
    }

    VkPipelineColorBlendAttachmentState firstAttachment() const {
        if (outputs == Outputs.throughAlone) {
            return VkPipelineColorBlendAttachmentState.init;
        } else {
            return blendAttachment();
        }
    }

    uint colorAttachmentCount() const {
        if (outputs == Outputs.color) {
            return 1;
        } else {
            return MOST_COLOR_ATTACHMENTS;
        }
    }

    VkPipelineColorBlendAttachmentState secondAttachment() const {
        if (outputs == Outputs.colorAndHistory) {
            return opaqueAttachment();
        } else if (outputs == Outputs.colorAndThrough) {
            return blendAttachment();
        } else if (outputs == Outputs.throughAlone) {
            return summedAttachment();
        } else {
            return VkPipelineColorBlendAttachmentState.init;
        }
    }
}

VkPipelineColorBlendAttachmentState opaqueAttachment() {
    VkPipelineColorBlendAttachmentState attachment;
    attachment.colorWriteMask = COLOR_WRITE_RGBA;
    return attachment;
}

VkPipelineColorBlendAttachmentState blendedAttachment(VkBlendFactor sourceFactor, VkBlendFactor destinationFactor) {
    VkPipelineColorBlendAttachmentState attachment;
    attachment.blendEnable = VULKAN_TRUE;
    attachment.srcColorBlendFactor = sourceFactor;
    attachment.dstColorBlendFactor = destinationFactor;
    attachment.colorBlendOp = VK_BLEND_OP_ADD;
    attachment.alphaBlendOp = VK_BLEND_OP_ADD;
    attachment.colorWriteMask = COLOR_WRITE_RGB;
    return attachment;
}

VkPipelineColorBlendAttachmentState summedAttachment() {
    VkPipelineColorBlendAttachmentState attachment = blendedAttachment(VK_BLEND_FACTOR_ONE, VK_BLEND_FACTOR_ONE);
    attachment.srcAlphaBlendFactor = VK_BLEND_FACTOR_ONE;
    attachment.dstAlphaBlendFactor = VK_BLEND_FACTOR_ONE;
    attachment.colorWriteMask = COLOR_WRITE_RGBA;
    return attachment;
}

VkShaderModule createShader(VkDevice device, const(char)[] spirv) {
    uint* code = cast(uint*) malloc(spirv.length);
    memcpy(code, spirv.ptr, spirv.length);
    VkShaderModuleCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO;
    info.codeSize = spirv.length;
    info.pCode = code;
    VkShaderModule result;
    VkResult created = vkCreateShaderModule(device, &info, null, &result);
    free(code);
    expectSuccess(created);
    return result;
}

VkPipelineShaderStageCreateInfo shaderStage(VkShaderStageFlagBits stage, VkShaderModule shaderModule) {
    return VkPipelineShaderStageCreateInfo(VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, null, 0, stage, shaderModule, "main", null);
}

VkPipeline createGraphicsPipeline(VkDevice device, PipelineSettings settings) {
    VkPipelineShaderStageCreateInfo[2] stages = [
        shaderStage(VK_SHADER_STAGE_VERTEX_BIT, settings.vertexShader),
        shaderStage(VK_SHADER_STAGE_FRAGMENT_BIT, settings.fragmentShader),
    ];
    VkPipelineVertexInputStateCreateInfo vertexInput;
    vertexInput.sType = VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO;
    VkPipelineInputAssemblyStateCreateInfo inputAssembly;
    inputAssembly.sType = VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO;
    inputAssembly.topology = settings.topology;
    VkPipelineViewportStateCreateInfo viewport;
    viewport.sType = VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO;
    viewport.viewportCount = 1;
    viewport.scissorCount = 1;
    VkPipelineRasterizationStateCreateInfo rasterization;
    rasterization.sType = VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO;
    rasterization.polygonMode = VK_POLYGON_MODE_FILL;
    rasterization.cullMode = settings.cullMode();
    rasterization.frontFace = VK_FRONT_FACE_CLOCKWISE;
    rasterization.lineWidth = 1.0f;
    VkPipelineMultisampleStateCreateInfo multisample;
    multisample.sType = VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO;
    multisample.rasterizationSamples = settings.samples;
    if (settings.shading == SampleShading.perSample) {
        multisample.sampleShadingEnable = VULKAN_TRUE;
        multisample.minSampleShading = 1.0f;
    }
    VkPipelineDepthStencilStateCreateInfo depthStencil;
    depthStencil.sType = VK_STRUCTURE_TYPE_PIPELINE_DEPTH_STENCIL_STATE_CREATE_INFO;
    if (settings.depth != Depth.ignored) {
        depthStencil.depthTestEnable = VULKAN_TRUE;
    }
    if (settings.depth == Depth.written) {
        depthStencil.depthWriteEnable = VULKAN_TRUE;
    }
    depthStencil.depthCompareOp = VK_COMPARE_OP_GREATER;
    VkPipelineColorBlendAttachmentState[MOST_COLOR_ATTACHMENTS] blendAttachments = [
        settings.firstAttachment(),
        settings.secondAttachment(),
    ];
    VkPipelineColorBlendStateCreateInfo colorBlend;
    colorBlend.sType = VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO;
    colorBlend.attachmentCount = settings.colorAttachmentCount();
    colorBlend.pAttachments = blendAttachments.ptr;
    VkDynamicState[2] dynamicStates = [
        VK_DYNAMIC_STATE_VIEWPORT,
        VK_DYNAMIC_STATE_SCISSOR,
    ];
    VkPipelineDynamicStateCreateInfo dynamicState;
    dynamicState.sType = VK_STRUCTURE_TYPE_PIPELINE_DYNAMIC_STATE_CREATE_INFO;
    dynamicState.dynamicStateCount = 2;
    dynamicState.pDynamicStates = dynamicStates.ptr;
    VkGraphicsPipelineCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO;
    info.stageCount = 2;
    info.pStages = stages.ptr;
    info.pVertexInputState = &vertexInput;
    info.pInputAssemblyState = &inputAssembly;
    info.pViewportState = &viewport;
    info.pRasterizationState = &rasterization;
    info.pMultisampleState = &multisample;
    info.pDepthStencilState = &depthStencil;
    info.pColorBlendState = &colorBlend;
    info.pDynamicState = &dynamicState;
    info.layout = settings.layout;
    info.renderPass = settings.renderPass;
    info.subpass = settings.subpass;
    VkPipeline result;
    expectSuccess(vkCreateGraphicsPipelines(device, null, 1, &info, null, &result));
    return result;
}

VkPipeline createComputePipeline(VkDevice device, VkShaderModule shader, VkPipelineLayout layout) {
    VkComputePipelineCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO;
    info.stage = shaderStage(VK_SHADER_STAGE_COMPUTE_BIT, shader);
    info.layout = layout;
    VkPipeline result;
    expectSuccess(vkCreateComputePipelines(device, null, 1, &info, null, &result));
    return result;
}

VkWriteDescriptorSet bufferWrite(VkDescriptorSet set, uint binding, VkDescriptorType type, VkDescriptorBufferInfo* info) {
    VkWriteDescriptorSet write;
    write.sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET;
    write.dstSet = set;
    write.dstBinding = binding;
    write.descriptorCount = 1;
    write.descriptorType = type;
    write.pBufferInfo = info;
    return write;
}

VkWriteDescriptorSet imageWrite(VkDescriptorSet set, uint binding, VkDescriptorType type, VkDescriptorImageInfo* info) {
    VkWriteDescriptorSet write;
    write.sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET;
    write.dstSet = set;
    write.dstBinding = binding;
    write.descriptorCount = 1;
    write.descriptorType = type;
    write.pImageInfo = info;
    return write;
}

VkDescriptorSetLayoutBinding layoutBinding(uint binding, VkDescriptorType type, VkShaderStageFlags stages) {
    VkDescriptorSetLayoutBinding result;
    result.binding = binding;
    result.descriptorType = type;
    result.descriptorCount = 1;
    result.stageFlags = stages;
    return result;
}

VkDescriptorSetLayout createSetLayout(VkDevice device, VkDescriptorSetLayoutBinding[] bindings) {
    VkDescriptorSetLayoutCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO;
    info.bindingCount = cast(uint) bindings.length;
    info.pBindings = bindings.ptr;
    VkDescriptorSetLayout result;
    expectSuccess(vkCreateDescriptorSetLayout(device, &info, null, &result));
    return result;
}

VkPipelineLayout createPipelineLayout(VkDevice device, VkDescriptorSetLayout[] setLayouts, VkPushConstantRange[] pushConstants) {
    VkPipelineLayoutCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO;
    info.setLayoutCount = cast(uint) setLayouts.length;
    info.pSetLayouts = setLayouts.ptr;
    info.pushConstantRangeCount = cast(uint) pushConstants.length;
    info.pPushConstantRanges = pushConstants.ptr;
    VkPipelineLayout result;
    expectSuccess(vkCreatePipelineLayout(device, &info, null, &result));
    return result;
}

VkDescriptorPool createDescriptorPool(VkDevice device, VkDescriptorPoolSize[] sizes, uint sets) {
    VkDescriptorPoolCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO;
    info.maxSets = sets;
    info.poolSizeCount = cast(uint) sizes.length;
    info.pPoolSizes = sizes.ptr;
    VkDescriptorPool result;
    expectSuccess(vkCreateDescriptorPool(device, &info, null, &result));
    return result;
}

void allocateSets(VkDevice device, VkDescriptorPool pool, VkDescriptorSetLayout[] layouts, VkDescriptorSet[] sets) {
    assert(layouts.length == sets.length);
    VkDescriptorSetAllocateInfo info;
    info.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO;
    info.descriptorPool = pool;
    info.descriptorSetCount = cast(uint) layouts.length;
    info.pSetLayouts = layouts.ptr;
    expectSuccess(vkAllocateDescriptorSets(device, &info, sets.ptr));
}

VkDescriptorSet allocateSet(VkDevice device, VkDescriptorPool pool, VkDescriptorSetLayout layout) {
    VkDescriptorSet result;
    allocateSets(device, pool, (&layout)[0 .. 1], (&result)[0 .. 1]);
    return result;
}

VkSampler createSampler(VkDevice device, VkFilter filter, VkSamplerMipmapMode between, VkSamplerAddressMode edges, uint mips) {
    VkSamplerCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO;
    info.magFilter = filter;
    info.minFilter = filter;
    info.mipmapMode = between;
    info.addressModeU = edges;
    info.addressModeV = edges;
    info.addressModeW = edges;
    info.maxLod = mips;
    VkSampler result;
    expectSuccess(vkCreateSampler(device, &info, null, &result));
    return result;
}

VkImage createImage(VkDevice device, VkFormat format, VkExtent2D extent, VkImageUsageFlags usage, VkSampleCountFlagBits samples, uint mips, uint layers) {
    VkImageCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO;
    info.imageType = VK_IMAGE_TYPE_2D;
    info.format = format;
    info.extent = VkExtent3D(extent.width, extent.height, 1);
    info.mipLevels = mips;
    info.arrayLayers = layers;
    info.samples = samples;
    info.tiling = VK_IMAGE_TILING_OPTIMAL;
    info.usage = usage;
    info.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
    info.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
    VkImage result;
    expectSuccess(vkCreateImage(device, &info, null, &result));
    return result;
}

VkImageView createImageView(VkDevice device, VkImage image, VkFormat format, VkImageViewType type, VkImageSubresourceRange range) {
    VkImageViewCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO;
    info.image = image;
    info.viewType = type;
    info.format = format;
    info.subresourceRange = range;
    VkImageView result;
    expectSuccess(vkCreateImageView(device, &info, null, &result));
    return result;
}

VkImageSubresourceRange singleRange(VkImageAspectFlags aspect) {
    return VkImageSubresourceRange(aspect, 0, 1, 0, 1);
}

struct GpuImage {
    VkImage image;
    VkDeviceMemory memory;
    VkImageView view;

    static GpuImage make(VkPhysicalDevice physicalDevice, VkDevice device, VkFormat format, VkExtent2D extent, VkImageUsageFlags usage, VkSampleCountFlagBits samples, VkImageAspectFlags aspect) {
        GpuImage made;
        made.image = createImage(device, format, extent, usage, samples, 1, 1);
        made.memory = bindDeviceLocalImage(physicalDevice, device, made.image);
        made.view = createImageView(device, made.image, format, VK_IMAGE_VIEW_TYPE_2D, singleRange(aspect));
        return made;
    }

    static GpuImage makeArray(VkPhysicalDevice physicalDevice, VkDevice device, VkFormat format, VkExtent2D extent, VkImageUsageFlags usage, VkImageSubresourceRange range) {
        GpuImage made;
        made.image = createImage(device, format, extent, usage, VK_SAMPLE_COUNT_1_BIT, range.levelCount, range.layerCount);
        made.memory = bindDeviceLocalImage(physicalDevice, device, made.image);
        made.view = createImageView(device, made.image, format, VK_IMAGE_VIEW_TYPE_2D_ARRAY, range);
        return made;
    }

    void destroy(VkDevice device) {
        vkDestroyImageView(device, view, null);
        vkDestroyImage(device, image, null);
        vkFreeMemory(device, memory, null);
        this = GpuImage.init;
    }
}

void imageBarrier(VkCommandBuffer commands, VkImage image, VkImageSubresourceRange range, VkImageLayout from, VkImageLayout to, uint sourceAccess, uint destinationAccess, uint sourceStage, uint destinationStage) {
    VkImageMemoryBarrier barrier;
    barrier.sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER;
    barrier.srcAccessMask = sourceAccess;
    barrier.dstAccessMask = destinationAccess;
    barrier.oldLayout = from;
    barrier.newLayout = to;
    barrier.srcQueueFamilyIndex = QUEUE_FAMILY_IGNORED;
    barrier.dstQueueFamilyIndex = QUEUE_FAMILY_IGNORED;
    barrier.image = image;
    barrier.subresourceRange = range;
    vkCmdPipelineBarrier(commands, sourceStage, destinationStage, 0, 0, null, 0, null, 1, &barrier);
}

VkFramebuffer framebufferOf(VkDevice device, VkRenderPass pass, VkImageView[] attachments, VkExtent2D extent) {
    VkFramebufferCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO;
    info.renderPass = pass;
    info.attachmentCount = cast(uint) attachments.length;
    info.pAttachments = attachments.ptr;
    info.width = extent.width;
    info.height = extent.height;
    info.layers = 1;
    VkFramebuffer made;
    expectSuccess(vkCreateFramebuffer(device, &info, null, &made));
    return made;
}

void beginPass(VkCommandBuffer commands, VkRenderPass pass, VkFramebuffer framebuffer, VkExtent2D extent, VkClearValue[] clears) {
    VkRenderPassBeginInfo info;
    info.sType = VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO;
    info.renderPass = pass;
    info.framebuffer = framebuffer;
    info.renderArea.extent = extent;
    info.clearValueCount = cast(uint) clears.length;
    info.pClearValues = clears.ptr;
    vkCmdBeginRenderPass(commands, &info, VK_SUBPASS_CONTENTS_INLINE);
    VkViewport viewport = VkViewport(0, 0, cast(float) extent.width, cast(float) extent.height, 0, 1);
    vkCmdSetViewport(commands, 0, 1, &viewport);
    VkRect2D scissor;
    scissor.extent = extent;
    vkCmdSetScissor(commands, 0, 1, &scissor);
}

VkPipeline fullscreenPipeline(VkDevice device, VkPipelineLayout layout, VkRenderPass pass, const(char)[] fragment, uint subpass, Blend blend, Outputs outputs, VkSampleCountFlagBits samples, SampleShading shading) {
    VkShaderModule vertexShader = createShader(device, FULLSCREEN_VERT_SPV);
    VkShaderModule fragmentShader = createShader(device, fragment);
    PipelineSettings settings = PipelineSettings(
        layout,
        pass,
        vertexShader,
        fragmentShader,
        VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
        subpass,
        blend,
        Depth.ignored,
        Culling.none,
        outputs,
        samples,
        shading,
    );
    VkPipeline made = createGraphicsPipeline(device, settings);
    vkDestroyShaderModule(device, vertexShader, null);
    vkDestroyShaderModule(device, fragmentShader, null);
    return made;
}
