module client.graphics.post;

import bindings.platform : VK_ACCESS_COLOR_ATTACHMENT_READ_BIT, VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT, VK_ACCESS_SHADER_READ_BIT, VK_ACCESS_TRANSFER_READ_BIT, VK_ATTACHMENT_LOAD_OP_DONT_CARE, VK_ATTACHMENT_STORE_OP_STORE, VK_DEPENDENCY_BY_REGION_BIT, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK_FILTER_LINEAR, VK_IMAGE_ASPECT_COLOR_BIT, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, VK_IMAGE_USAGE_SAMPLED_BIT, VK_PIPELINE_BIND_POINT_GRAPHICS, VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST, VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE, VK_SAMPLE_COUNT_1_BIT, VK_SHADER_STAGE_FRAGMENT_BIT, VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO, VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO, VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO, VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO, VK_SUBPASS_CONTENTS_INLINE, VkAttachmentDescription, VkAttachmentReference, VkCommandBuffer, VkDescriptorImageInfo, VkDescriptorPool, VkDescriptorPoolCreateInfo, VkDescriptorPoolSize, VkDescriptorSet, VkDescriptorSetAllocateInfo, VkDescriptorSetLayout, VkDescriptorSetLayoutBinding, VkDevice, VkDeviceMemory, VkExtent2D, VkFramebuffer, VkFramebufferCreateInfo, VkImage, VkImageView, VkPhysicalDevice, VkPipeline, VkPipelineLayout, VkPushConstantRange, VkRect2D, VkRenderPass, VkRenderPassBeginInfo, VkRenderPassCreateInfo, VkSampler, VkSamplerCreateInfo, VkShaderModule, VkSubpassDependency, VkSubpassDescription, VkViewport, VkWriteDescriptorSet, vkAllocateDescriptorSets, vkCmdBeginRenderPass, vkCmdBindDescriptorSets, vkCmdBindPipeline, vkCmdDraw, vkCmdEndRenderPass, vkCmdPushConstants, vkCmdSetScissor, vkCmdSetViewport, vkCreateDescriptorPool, vkCreateFramebuffer, vkCreateRenderPass, vkCreateSampler, vkDestroyDescriptorPool, vkDestroyDescriptorSetLayout, vkDestroyFramebuffer, vkDestroyImage, vkDestroyImageView, vkDestroyPipeline, vkDestroyPipelineLayout, vkDestroyRenderPass, vkDestroySampler, vkDestroyShaderModule, vkFreeMemory, vkUpdateDescriptorSets;
import bindings.platform : VkFormat;
import base.numbers : higherOf;
import client.graphics.base : FAR_FORMAT, MAX_SWAPCHAIN_IMAGES, SwapchainState, createImage, createImageView;
import client.graphics.fog : FULLSCREEN_TRIANGLE_VERTICES, FULLSCREEN_VERT_SPV;
import client.graphics.pipeline : Blend, Culling, Depth, Outputs, PipelineSettings, SUBPASS_EXTERNAL, bindDeviceLocalImage, createGraphicsPipeline, createPipelineLayout, createSetLayout, createShader, expectSuccess, imageWrite, layoutBinding;
import client.graphics.renderer : imageBarrier;
import client.graphics.uniforms : PostSettings;

enum string POST_FRAG_SPV = import("post.frag.spv");
enum string GLARE_FRAG_SPV = import("glare.frag.spv");
enum uint HISTORY_COUNT = 2;
enum VkFormat HISTORY_FORMAT = FAR_FORMAT;
enum uint SCENE_BINDING = 0;
enum uint PREVIOUS_BINDING = 1;
enum uint GLARE_CORE_BINDING = 2;
enum uint POST_SAMPLERS = 4;
enum uint SAMPLER_DESCRIPTORS = HISTORY_COUNT * POST_SAMPLERS;
enum uint POST_SETS = HISTORY_COUNT;
enum uint GLARE_ROWS = 540;
enum uint GLARE_STAGES = GlareStage.max + 1;
enum uint GLARE_INPUT_BINDING = 0;
enum uint GLARE_DEPENDENCIES = 2;
enum uint PRESENTING_COMPOSITE_DEPENDENCIES = 3;
enum uint OFFSCREEN_COMPOSITE_DEPENDENCIES = 4;

enum History : ubyte {
    fresh,
    kept,
}

enum GlareStage : int {
    gather,
    coreAcross,
    coreDown,
    tailAcross,
    tailDown,
}

struct GlarePush {
    GlareStage stage;
    int cell;
}

struct Target {
    VkImage image;
    VkDeviceMemory memory;
    VkImageView view;
    VkExtent2D extent;

    static Target make(VkPhysicalDevice physicalDevice, VkDevice device, VkExtent2D extent) {
        Target made;
        made.extent = extent;
        made.image = createImage(device, HISTORY_FORMAT, extent, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_SAMPLED_BIT, VK_SAMPLE_COUNT_1_BIT);
        made.memory = bindDeviceLocalImage(physicalDevice, device, made.image);
        made.view = createImageView(device, made.image, HISTORY_FORMAT, VK_IMAGE_ASPECT_COLOR_BIT);
        return made;
    }

    void destroy(VkDevice device) {
        vkDestroyImageView(device, view, null);
        vkDestroyImage(device, image, null);
        vkFreeMemory(device, memory, null);
        this = Target.init;
    }
}

struct PostChain {
    Target[HISTORY_COUNT] histories;
    VkFramebuffer[MAX_SWAPCHAIN_IMAGES * HISTORY_COUNT] compositeFramebuffers;
    VkDescriptorSet[HISTORY_COUNT] postSets;
    VkRenderPass compositePass;
    VkDescriptorSetLayout postLayout;
    VkDescriptorPool pool;
    VkPipelineLayout postPipelineLayout;
    VkPipeline postPipeline;
    VkSampler sampler;
    Target[GLARE_STAGES] glares;
    VkFramebuffer[GLARE_STAGES] glareFramebuffers;
    VkDescriptorSet[GLARE_STAGES] glareSets;
    VkExtent2D glareExtent;
    uint glareCell;
    VkRenderPass glarePass;
    VkDescriptorSetLayout glareLayout;
    VkPipelineLayout glarePipelineLayout;
    VkPipeline glarePipeline;
    uint current;
    History history;

    void setup(VkPhysicalDevice physicalDevice, VkDevice device, ref SwapchainState swapchain) {
        createSampler(device);
        VkDescriptorSetLayoutBinding[POST_SAMPLERS] postBindings;
        foreach (binding; 0 .. POST_SAMPLERS) {
            postBindings[binding] = layoutBinding(binding, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK_SHADER_STAGE_FRAGMENT_BIT);
        }
        postLayout = createSetLayout(device, postBindings[]);
        VkDescriptorSetLayoutBinding[1] glareBindings = [
            layoutBinding(GLARE_INPUT_BINDING, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, VK_SHADER_STAGE_FRAGMENT_BIT),
        ];
        glareLayout = createSetLayout(device, glareBindings[]);
        allocateSets(device);
        glarePass = createGlarePass(device);
        VkDescriptorSetLayout[1] glareLayouts = [
            glareLayout,
        ];
        VkPushConstantRange[1] glarePushes = [
            VkPushConstantRange(VK_SHADER_STAGE_FRAGMENT_BIT, 0, GlarePush.sizeof),
        ];
        glarePipelineLayout = createPipelineLayout(device, glareLayouts[], glarePushes[]);
        glarePipeline = fullscreenPipeline(device, glarePipelineLayout, glarePass, GLARE_FRAG_SPV, Outputs.color);
        compositePass = createCompositePass(device, swapchain);
        VkDescriptorSetLayout[1] postLayouts = [
            postLayout,
        ];
        VkPushConstantRange[1] pushConstants = [
            VkPushConstantRange(VK_SHADER_STAGE_FRAGMENT_BIT, 0, PostSettings.sizeof),
        ];
        postPipelineLayout = createPipelineLayout(device, postLayouts[], pushConstants[]);
        postPipeline = fullscreenPipeline(device, postPipelineLayout, compositePass, POST_FRAG_SPV, Outputs.colorAndHistory);
        rebuild(physicalDevice, device, swapchain);
    }

    void createSampler(VkDevice device) {
        VkSamplerCreateInfo info;
        info.sType = VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO;
        info.magFilter = VK_FILTER_LINEAR;
        info.minFilter = VK_FILTER_LINEAR;
        info.addressModeU = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
        info.addressModeV = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
        info.addressModeW = VK_SAMPLER_ADDRESS_MODE_CLAMP_TO_EDGE;
        expectSuccess(vkCreateSampler(device, &info, null, &sampler));
    }

    void allocateSets(VkDevice device) {
        VkDescriptorPoolSize[1] sizes = [
            VkDescriptorPoolSize(VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, SAMPLER_DESCRIPTORS + GLARE_STAGES),
        ];
        VkDescriptorPoolCreateInfo poolInfo;
        poolInfo.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO;
        poolInfo.maxSets = POST_SETS + GLARE_STAGES;
        poolInfo.poolSizeCount = sizes.length;
        poolInfo.pPoolSizes = sizes.ptr;
        expectSuccess(vkCreateDescriptorPool(device, &poolInfo, null, &pool));
        VkDescriptorSetLayout[POST_SETS] setLayouts = postLayout;
        VkDescriptorSetAllocateInfo allocateInfo;
        allocateInfo.sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO;
        allocateInfo.descriptorPool = pool;
        allocateInfo.descriptorSetCount = setLayouts.length;
        allocateInfo.pSetLayouts = setLayouts.ptr;
        expectSuccess(vkAllocateDescriptorSets(device, &allocateInfo, postSets.ptr));
        VkDescriptorSetLayout[GLARE_STAGES] glareLayouts = glareLayout;
        allocateInfo.descriptorSetCount = glareLayouts.length;
        allocateInfo.pSetLayouts = glareLayouts.ptr;
        expectSuccess(vkAllocateDescriptorSets(device, &allocateInfo, glareSets.ptr));
    }

    void rebuild(VkPhysicalDevice physicalDevice, VkDevice device, ref SwapchainState swapchain) {
        destroySized(device);
        if (!swapchain.isMinimized()) {
            createSized(physicalDevice, device, swapchain);
        }
    }

    void createSized(VkPhysicalDevice physicalDevice, VkDevice device, ref SwapchainState swapchain) {
        foreach (index; 0 .. HISTORY_COUNT) {
            histories[index] = Target.make(physicalDevice, device, swapchain.extent);
        }
        foreach (image; 0 .. swapchain.imageCount) {
            foreach (index; 0 .. HISTORY_COUNT) {
                VkImageView[2] attachments = [
                    swapchain.imageViews[image],
                    histories[index].view,
                ];
                compositeFramebuffers[image * HISTORY_COUNT + index] = framebufferOf(device, compositePass, attachments[], swapchain.extent);
            }
        }
        glareCell = higherOf(1u, swapchain.sceneExtent.height / GLARE_ROWS);
        glareExtent = VkExtent2D((swapchain.sceneExtent.width + glareCell - 1) / glareCell, (swapchain.sceneExtent.height + glareCell - 1) / glareCell);
        foreach (stage; 0 .. GLARE_STAGES) {
            glares[stage] = Target.make(physicalDevice, device, glareExtent);
            VkImageView[1] attachments = [
                glares[stage].view,
            ];
            glareFramebuffers[stage] = framebufferOf(device, glarePass, attachments[], glareExtent);
        }
        writeSets(device, swapchain.sceneView);
        current = 0;
        history = History.fresh;
    }

    VkDescriptorImageInfo sampled(VkImageView view) {
        return VkDescriptorImageInfo(sampler, view, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL);
    }

    void writeSets(VkDevice device, VkImageView sceneView) {
        VkDescriptorImageInfo[SAMPLER_DESCRIPTORS + GLARE_STAGES] infos;
        VkWriteDescriptorSet[SAMPLER_DESCRIPTORS + GLARE_STAGES] writes;
        uint count = 0;
        foreach (index; 0 .. HISTORY_COUNT) {
            foreach (binding; 0 .. POST_SAMPLERS) {
                infos[count] = sampled(postInput(binding, index, sceneView));
                writes[count] = imageWrite(postSets[index], binding, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, &infos[count]);
                count += 1;
            }
        }
        foreach (stage; 0 .. GLARE_STAGES) {
            infos[count] = sampled(glareInputOf(cast(GlareStage) stage, sceneView));
            writes[count] = imageWrite(glareSets[stage], GLARE_INPUT_BINDING, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, &infos[count]);
            count += 1;
        }
        vkUpdateDescriptorSets(device, count, writes.ptr, 0, null);
    }

    VkImageView glareInputOf(GlareStage stage, VkImageView sceneView) {
        final switch (stage) {
            case GlareStage.gather:
                return sceneView;
            case GlareStage.coreAcross:
                return glares[GlareStage.gather].view;
            case GlareStage.coreDown:
                return glares[GlareStage.coreAcross].view;
            case GlareStage.tailAcross:
                return glares[GlareStage.gather].view;
            case GlareStage.tailDown:
                return glares[GlareStage.tailAcross].view;
        }
    }

    void recordGlare(VkCommandBuffer commands) {
        foreach (stage; 0 .. GLARE_STAGES) {
            beginPass(commands, glarePass, glareFramebuffers[stage], glareExtent);
            vkCmdBindPipeline(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, glarePipeline);
            vkCmdBindDescriptorSets(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, glarePipelineLayout, 0, 1, &glareSets[stage], 0, null);
            GlarePush push = GlarePush(cast(GlareStage) stage, cast(int) glareCell);
            vkCmdPushConstants(commands, glarePipelineLayout, VK_SHADER_STAGE_FRAGMENT_BIT, 0, GlarePush.sizeof, &push);
            vkCmdDraw(commands, FULLSCREEN_TRIANGLE_VERTICES, 1, 0, 0);
            vkCmdEndRenderPass(commands);
        }
    }

    VkImageView postInput(uint binding, uint index, VkImageView sceneView) {
        if (binding == SCENE_BINDING) {
            return sceneView;
        } else if (binding == PREVIOUS_BINDING) {
            return histories[(index + 1) % HISTORY_COUNT].view;
        } else if (binding == GLARE_CORE_BINDING) {
            return glares[GlareStage.coreDown].view;
        } else {
            return glares[GlareStage.tailDown].view;
        }
    }

    void beginComposite(VkCommandBuffer commands, uint imageIndex, VkExtent2D extent, PostSettings settings) {
        PostSettings pushed = settings;
        if (history == History.fresh) {
            imageBarrier(commands, histories[(current + 1) % HISTORY_COUNT].image, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, 0, VK_ACCESS_SHADER_READ_BIT, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT);
            pushed.afterimage = 0;
        }
        beginPass(commands, compositePass, compositeFramebuffers[imageIndex * HISTORY_COUNT + current], extent);
        vkCmdBindPipeline(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, postPipeline);
        vkCmdBindDescriptorSets(commands, VK_PIPELINE_BIND_POINT_GRAPHICS, postPipelineLayout, 0, 1, &postSets[current], 0, null);
        vkCmdPushConstants(commands, postPipelineLayout, VK_SHADER_STAGE_FRAGMENT_BIT, 0, PostSettings.sizeof, &pushed);
        vkCmdDraw(commands, FULLSCREEN_TRIANGLE_VERTICES, 1, 0, 0);
    }

    void advance() {
        current = (current + 1) % HISTORY_COUNT;
        history = History.kept;
    }

    void destroySized(VkDevice device) {
        foreach (ref framebuffer; compositeFramebuffers) {
            vkDestroyFramebuffer(device, framebuffer, null);
            framebuffer = null;
        }
        foreach (ref kept; histories) {
            kept.destroy(device);
        }
        foreach (ref framebuffer; glareFramebuffers) {
            vkDestroyFramebuffer(device, framebuffer, null);
            framebuffer = null;
        }
        foreach (ref glare; glares) {
            glare.destroy(device);
        }
    }

    void cleanup(VkDevice device) {
        destroySized(device);
        vkDestroyPipeline(device, glarePipeline, null);
        vkDestroyPipelineLayout(device, glarePipelineLayout, null);
        vkDestroyDescriptorSetLayout(device, glareLayout, null);
        vkDestroyRenderPass(device, glarePass, null);
        vkDestroyPipeline(device, postPipeline, null);
        vkDestroyPipelineLayout(device, postPipelineLayout, null);
        vkDestroyDescriptorPool(device, pool, null);
        vkDestroyDescriptorSetLayout(device, postLayout, null);
        vkDestroyRenderPass(device, compositePass, null);
        vkDestroySampler(device, sampler, null);
    }
}

void beginPass(VkCommandBuffer commands, VkRenderPass pass, VkFramebuffer framebuffer, VkExtent2D extent) {
    VkRenderPassBeginInfo info;
    info.sType = VK_STRUCTURE_TYPE_RENDER_PASS_BEGIN_INFO;
    info.renderPass = pass;
    info.framebuffer = framebuffer;
    info.renderArea.extent = extent;
    vkCmdBeginRenderPass(commands, &info, VK_SUBPASS_CONTENTS_INLINE);
    VkViewport viewport = VkViewport(0, 0, cast(float) extent.width, cast(float) extent.height, 0, 1);
    vkCmdSetViewport(commands, 0, 1, &viewport);
    VkRect2D scissor;
    scissor.extent = extent;
    vkCmdSetScissor(commands, 0, 1, &scissor);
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

VkPipeline fullscreenPipeline(VkDevice device, VkPipelineLayout layout, VkRenderPass pass, const(char)[] fragment, Outputs outputs) {
    VkShaderModule vertexShader = createShader(device, FULLSCREEN_VERT_SPV);
    VkShaderModule fragmentShader = createShader(device, fragment);
    PipelineSettings settings = PipelineSettings(
        layout,
        pass,
        vertexShader,
        fragmentShader,
        VK_PRIMITIVE_TOPOLOGY_TRIANGLE_LIST,
        0,
        Blend.opaque,
        Depth.ignored,
        Culling.none,
        outputs,
    );
    VkPipeline made = createGraphicsPipeline(device, settings);
    vkDestroyShaderModule(device, vertexShader, null);
    vkDestroyShaderModule(device, fragmentShader, null);
    return made;
}

VkAttachmentDescription sampledTarget(VkAttachmentDescription described) {
    VkAttachmentDescription made = described;
    made.samples = VK_SAMPLE_COUNT_1_BIT;
    made.loadOp = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
    made.storeOp = VK_ATTACHMENT_STORE_OP_STORE;
    made.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
    return made;
}

VkSubpassDependency writtenForSampling(uint subpass) {
    VkSubpassDependency dependency;
    dependency.srcSubpass = subpass;
    dependency.dstSubpass = SUBPASS_EXTERNAL;
    dependency.srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
    dependency.dstStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
    dependency.srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
    dependency.dstAccessMask = VK_ACCESS_SHADER_READ_BIT;
    return dependency;
}

VkSubpassDependency afterSampling() {
    VkSubpassDependency dependency;
    dependency.srcSubpass = SUBPASS_EXTERNAL;
    dependency.dstSubpass = 0;
    dependency.srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT | VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
    dependency.dstStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
    dependency.dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
    return dependency;
}

uint compositeDependencyCount(ref const SwapchainState swapchain) {
    if (swapchain.isOffscreen) {
        return OFFSCREEN_COMPOSITE_DEPENDENCIES;
    } else {
        return PRESENTING_COMPOSITE_DEPENDENCIES;
    }
}

VkRenderPass createCompositePass(VkDevice device, ref const SwapchainState swapchain) {
    VkAttachmentDescription display;
    display.format = swapchain.format;
    display.finalLayout = swapchain.colorFinalLayout();
    VkAttachmentDescription kept;
    kept.format = HISTORY_FORMAT;
    kept.finalLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
    VkAttachmentDescription[2] attachments = [
        sampledTarget(display),
        sampledTarget(kept),
    ];
    VkAttachmentReference[2] postColors = [
        VkAttachmentReference(0, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL),
        VkAttachmentReference(1, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL),
    ];
    VkSubpassDescription[2] subpasses;
    subpasses[0].pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
    subpasses[0].colorAttachmentCount = postColors.length;
    subpasses[0].pColorAttachments = postColors.ptr;
    subpasses[1].pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
    subpasses[1].colorAttachmentCount = 1;
    subpasses[1].pColorAttachments = postColors.ptr;
    VkSubpassDependency overlay;
    overlay.srcSubpass = 0;
    overlay.dstSubpass = 1;
    overlay.srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
    overlay.dstStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
    overlay.srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
    overlay.dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_READ_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
    overlay.dependencyFlags = VK_DEPENDENCY_BY_REGION_BIT;
    VkSubpassDependency readback;
    readback.srcSubpass = 1;
    readback.dstSubpass = SUBPASS_EXTERNAL;
    readback.srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
    readback.dstStageMask = VK_PIPELINE_STAGE_TRANSFER_BIT;
    readback.srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
    readback.dstAccessMask = VK_ACCESS_TRANSFER_READ_BIT;
    VkSubpassDependency[OFFSCREEN_COMPOSITE_DEPENDENCIES] dependencies = [
        afterSampling(),
        overlay,
        writtenForSampling(0),
        readback,
    ];
    VkRenderPassCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO;
    info.attachmentCount = attachments.length;
    info.pAttachments = attachments.ptr;
    info.subpassCount = subpasses.length;
    info.pSubpasses = subpasses.ptr;
    info.dependencyCount = compositeDependencyCount(swapchain);
    info.pDependencies = dependencies.ptr;
    VkRenderPass made;
    expectSuccess(vkCreateRenderPass(device, &info, null, &made));
    return made;
}

VkRenderPass createGlarePass(VkDevice device) {
    VkAttachmentDescription glare;
    glare.format = HISTORY_FORMAT;
    glare.finalLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
    VkAttachmentDescription[1] attachments = [
        sampledTarget(glare),
    ];
    VkAttachmentReference[1] colors = [
        VkAttachmentReference(0, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL),
    ];
    VkSubpassDescription subpass;
    subpass.pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
    subpass.colorAttachmentCount = colors.length;
    subpass.pColorAttachments = colors.ptr;
    VkSubpassDependency[GLARE_DEPENDENCIES] dependencies = [
        afterSampling(),
        writtenForSampling(0),
    ];
    VkRenderPassCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO;
    info.attachmentCount = attachments.length;
    info.pAttachments = attachments.ptr;
    info.subpassCount = 1;
    info.pSubpasses = &subpass;
    info.dependencyCount = dependencies.length;
    info.pDependencies = dependencies.ptr;
    VkRenderPass made;
    expectSuccess(vkCreateRenderPass(device, &info, null, &made));
    return made;
}
