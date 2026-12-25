module client.graphics.base;

import bindings.platform : VK_ACCESS_COLOR_ATTACHMENT_READ_BIT, VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT, VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_READ_BIT, VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT, VK_ACCESS_INPUT_ATTACHMENT_READ_BIT, VK_ACCESS_SHADER_READ_BIT, VK_ATTACHMENT_LOAD_OP_CLEAR, VK_ATTACHMENT_LOAD_OP_DONT_CARE, VK_ATTACHMENT_STORE_OP_DONT_CARE, VK_ATTACHMENT_STORE_OP_STORE, VK_COLOR_SPACE_SRGB_NONLINEAR_KHR, VK_COMMAND_BUFFER_LEVEL_PRIMARY, VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT, VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR, VK_DEPENDENCY_BY_REGION_BIT, VK_FENCE_CREATE_SIGNALED_BIT, VK_FORMAT_B8G8R8A8_SRGB, VK_FORMAT_D32_SFLOAT, VK_FORMAT_R16G16B16A16_SFLOAT, VK_FORMAT_R8G8B8A8_SRGB, VK_IMAGE_ASPECT_COLOR_BIT, VK_IMAGE_ASPECT_DEPTH_BIT, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL, VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL, VK_IMAGE_LAYOUT_DEPTH_STENCIL_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_PRESENT_SRC_KHR, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT, VK_IMAGE_USAGE_INPUT_ATTACHMENT_BIT, VK_IMAGE_USAGE_SAMPLED_BIT, VK_IMAGE_USAGE_TRANSFER_SRC_BIT, VK_IMAGE_USAGE_TRANSIENT_ATTACHMENT_BIT, VK_IMAGE_VIEW_TYPE_2D, VK_PIPELINE_BIND_POINT_GRAPHICS, VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT, VK_PRESENT_MODE_FIFO_KHR, VK_SAMPLE_COUNT_1_BIT, VK_SHARING_MODE_EXCLUSIVE, VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, VK_STRUCTURE_TYPE_FENCE_CREATE_INFO, VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO, VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO, VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR, VkAttachmentDescription, VkAttachmentReference, VkCommandBuffer, VkCommandBufferAllocateInfo, VkCommandPool, VkCommandPoolCreateInfo, VkDevice, VkExtent2D, VkFence, VkFenceCreateInfo, VkFormat, VkFramebuffer, VkImage, VkImageLayout, VkImageView, VkPhysicalDevice, VkRenderPass, VkRenderPassCreateInfo, VkSemaphore, VkSemaphoreCreateInfo, VkSubpassDependency, VkSubpassDescription, VkSurfaceCapabilitiesKHR, VkSurfaceFormatKHR, VkSurfaceKHR, VkSwapchainCreateInfoKHR, VkSwapchainKHR, vkAllocateCommandBuffers, vkCreateCommandPool, vkCreateFence, vkCreateRenderPass, vkCreateSemaphore, vkCreateSwapchainKHR, vkDestroyCommandPool, vkDestroyFence, vkDestroyFramebuffer, vkDestroyImageView, vkDestroyRenderPass, vkDestroySemaphore, vkDestroySwapchainKHR, vkDeviceWaitIdle, vkGetPhysicalDeviceSurfaceCapabilitiesKHR, vkGetPhysicalDeviceSurfaceFormatsKHR, vkGetSwapchainImagesKHR;
import base.maybe : Maybe;
import base.numbers : clamped;
import client.drawing : sceneScaleFor;
import client.graphics.core : SCENE_SAMPLES;
import client.graphics.pipeline : GpuImage, SUBPASS_EXTERNAL, VULKAN_TRUE, createImageView, expectSuccess, framebufferOf, singleRange;
import contract.flags : Flags;

enum uint MOST_SWAPCHAIN_IMAGES = 8;
enum uint MOST_SURFACE_FORMATS = 64;
enum uint UNDEFINED_EXTENT = uint.max;
enum uint SCENE_DEPENDENCIES = 7;
enum uint SCENE_SUBPASSES = 4;
enum uint SURFACE_SUBPASS = 3;
enum VkFormat SCENE_FORMAT = VK_FORMAT_R16G16B16A16_SFLOAT;
enum VkFormat FAR_FORMAT = VK_FORMAT_R16G16B16A16_SFLOAT;
enum VkFormat THROUGH_FORMAT = VK_FORMAT_R16G16B16A16_SFLOAT;

enum SceneAttachment : uint {
    sampled,
    depth,
    through,
    scene,
    far,
}

enum uint SCENE_ATTACHMENTS = SceneAttachment.max + 1;

enum SwapchainMark : ubyte {
    offscreen,
    readable,
}

struct SwapchainState {
    VkImage[MOST_SWAPCHAIN_IMAGES] images;
    VkImageView[MOST_SWAPCHAIN_IMAGES] imageViews;
    VkPhysicalDevice physicalDevice;
    VkSurfaceKHR surface;
    VkSwapchainKHR swapchain;
    GpuImage offscreen;
    GpuImage scene;
    GpuImage sampled;
    GpuImage depth;
    GpuImage through;
    GpuImage far;
    VkFramebuffer sceneFramebuffer;
    VkRenderPass renderPass;
    VkCommandPool commandPool;
    VkCommandBuffer commandBuffer;
    VkSemaphore imageAvailableSemaphore;
    VkSemaphore[MOST_SWAPCHAIN_IMAGES] renderFinishedSemaphores;
    VkFence inFlightFence;
    VkExtent2D extent;
    VkExtent2D sceneExtent;
    float scaleSetting = 1;
    VkFormat format;
    uint imageCount;
    Flags!SwapchainMark marks;

    bool isOffscreen() const {
        return marks.has(SwapchainMark.offscreen);
    }

    bool isReadable() const {
        return marks.has(SwapchainMark.readable);
    }

    void setup(VkPhysicalDevice physical, VkDevice device, VkSurfaceKHR targetSurface, uint queueFamily) {
        physicalDevice = physical;
        surface = targetSurface;
        createSwapchainResources(device);
        createCommandObjects(device, queueFamily);
    }

    void setupOffscreen(VkPhysicalDevice physical, VkDevice device, uint queueFamily, VkExtent2D size) {
        physicalDevice = physical;
        marks.set(SwapchainMark.offscreen);
        extent = size;
        format = VK_FORMAT_R8G8B8A8_SRGB;
        offscreen = GpuImage.make(physicalDevice, device, format, extent, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT, VK_SAMPLE_COUNT_1_BIT, VK_IMAGE_ASPECT_COLOR_BIT);
        images[0] = offscreen.image;
        imageViews[0] = offscreen.view;
        imageCount = 1;
        createSceneResources(device);
        createRenderPass(device);
        createFramebuffer(device);
        createCommandObjects(device, queueFamily);
    }

    float renderedScale() const {
        return cast(float) sceneExtent.height / extent.height;
    }

    bool isMinimized() const {
        return extent.width == 0 || extent.height == 0;
    }

    void createCommandObjects(VkDevice device, uint queueFamily) {
        VkCommandPoolCreateInfo poolInfo;
        poolInfo.sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO;
        poolInfo.flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT;
        poolInfo.queueFamilyIndex = queueFamily;
        expectSuccess(vkCreateCommandPool(device, &poolInfo, null, &commandPool));
        VkCommandBufferAllocateInfo allocateInfo;
        allocateInfo.sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO;
        allocateInfo.commandPool = commandPool;
        allocateInfo.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
        allocateInfo.commandBufferCount = 1;
        expectSuccess(vkAllocateCommandBuffers(device, &allocateInfo, &commandBuffer));
        createSemaphores(device);
        VkFenceCreateInfo fenceInfo;
        fenceInfo.sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO;
        fenceInfo.flags = VK_FENCE_CREATE_SIGNALED_BIT;
        expectSuccess(vkCreateFence(device, &fenceInfo, null, &inFlightFence));
    }

    void createSemaphores(VkDevice device) {
        VkSemaphoreCreateInfo semaphoreInfo;
        semaphoreInfo.sType = VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO;
        expectSuccess(vkCreateSemaphore(device, &semaphoreInfo, null, &imageAvailableSemaphore));
        foreach (ref semaphore; renderFinishedSemaphores) {
            expectSuccess(vkCreateSemaphore(device, &semaphoreInfo, null, &semaphore));
        }
    }

    void destroySemaphores(VkDevice device) {
        vkDestroySemaphore(device, imageAvailableSemaphore, null);
        foreach (semaphore; renderFinishedSemaphores) {
            vkDestroySemaphore(device, semaphore, null);
        }
    }

    void recreate(VkDevice device) {
        vkDeviceWaitIdle(device);
        destroySwapchainResources(device);
        destroySemaphores(device);
        createSemaphores(device);
        createSwapchainResources(device);
    }

    void createSwapchainResources(VkDevice device) {
        VkSurfaceCapabilitiesKHR capabilities;
        expectSuccess(vkGetPhysicalDeviceSurfaceCapabilitiesKHR(physicalDevice, surface, &capabilities));
        extent = surfaceExtent(capabilities, extent);
        if (!isMinimized()) {
            createSwapchain(device, capabilities);
            createSceneResources(device);
            if (renderPass is null) {
                createRenderPass(device);
            }
            createFramebuffer(device);
        }
    }

    void createSceneResources(VkDevice device) {
        float scale = sceneScaleFor(scaleSetting, extent.width, extent.height);
        sceneExtent = VkExtent2D(cast(uint)(extent.width * scale + 0.5f), cast(uint)(extent.height * scale + 0.5f));
        scene = GpuImage.make(physicalDevice, device, SCENE_FORMAT, sceneExtent, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_SAMPLED_BIT, VK_SAMPLE_COUNT_1_BIT, VK_IMAGE_ASPECT_COLOR_BIT);
        sampled = GpuImage.make(physicalDevice, device, SCENE_FORMAT, sceneExtent, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSIENT_ATTACHMENT_BIT, SCENE_SAMPLES, VK_IMAGE_ASPECT_COLOR_BIT);
        depth = GpuImage.make(physicalDevice, device, VK_FORMAT_D32_SFLOAT, sceneExtent, VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | VK_IMAGE_USAGE_INPUT_ATTACHMENT_BIT, SCENE_SAMPLES, VK_IMAGE_ASPECT_DEPTH_BIT);
        through = GpuImage.make(physicalDevice, device, THROUGH_FORMAT,sceneExtent, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_INPUT_ATTACHMENT_BIT, SCENE_SAMPLES, VK_IMAGE_ASPECT_COLOR_BIT);
        far = GpuImage.make(physicalDevice, device, FAR_FORMAT, sceneExtent, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_INPUT_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSIENT_ATTACHMENT_BIT, VK_SAMPLE_COUNT_1_BIT, VK_IMAGE_ASPECT_COLOR_BIT);
    }

    void createFramebuffer(VkDevice device) {
        VkImageView[SCENE_ATTACHMENTS] attachments;
        attachments[SceneAttachment.sampled] = sampled.view;
        attachments[SceneAttachment.depth] = depth.view;
        attachments[SceneAttachment.through] = through.view;
        attachments[SceneAttachment.scene] = scene.view;
        attachments[SceneAttachment.far] = far.view;
        sceneFramebuffer = framebufferOf(device, renderPass, attachments[], sceneExtent);
    }

    void createSwapchain(VkDevice device, VkSurfaceCapabilitiesKHR capabilities) {
        Maybe!VkSurfaceFormatKHR chosen = srgbSurfaceFormat(physicalDevice, surface);
        assert(chosen.exists);
        VkSurfaceFormatKHR surfaceFormat = chosen.value;
        format = surfaceFormat.format;
        VkSwapchainCreateInfoKHR info;
        info.sType = VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR;
        info.surface = surface;
        info.minImageCount = wantedImageCount(capabilities);
        info.imageFormat = format;
        info.imageColorSpace = surfaceFormat.colorSpace;
        info.imageExtent = extent;
        info.imageArrayLayers = 1;
        marks.put(SwapchainMark.readable, (capabilities.supportedUsageFlags & VK_IMAGE_USAGE_TRANSFER_SRC_BIT) != 0);
        info.imageUsage = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT;
        if (isReadable) {
            info.imageUsage |= VK_IMAGE_USAGE_TRANSFER_SRC_BIT;
        }
        info.imageSharingMode = VK_SHARING_MODE_EXCLUSIVE;
        info.preTransform = capabilities.currentTransform;
        info.compositeAlpha = VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR;
        info.presentMode = VK_PRESENT_MODE_FIFO_KHR;
        info.clipped = VULKAN_TRUE;
        expectSuccess(vkCreateSwapchainKHR(device, &info, null, &swapchain));
        imageCount = MOST_SWAPCHAIN_IMAGES;
        expectSuccess(vkGetSwapchainImagesKHR(device, swapchain, &imageCount, images.ptr));
        foreach (i; 0 .. imageCount) {
            imageViews[i] = createImageView(device, images[i], format, VK_IMAGE_VIEW_TYPE_2D, singleRange(VK_IMAGE_ASPECT_COLOR_BIT));
        }
    }

    VkImageLayout colorFinalLayout() const {
        if (isOffscreen) {
            return VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL;
        } else {
            return VK_IMAGE_LAYOUT_PRESENT_SRC_KHR;
        }
    }

    void createRenderPass(VkDevice device) {
        VkAttachmentDescription[SCENE_ATTACHMENTS] attachments;
        attachments[SceneAttachment.far].format = FAR_FORMAT;
        attachments[SceneAttachment.far].samples = VK_SAMPLE_COUNT_1_BIT;
        attachments[SceneAttachment.far].loadOp = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
        attachments[SceneAttachment.far].storeOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
        attachments[SceneAttachment.far].initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        attachments[SceneAttachment.far].finalLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
        attachments[SceneAttachment.sampled].format = SCENE_FORMAT;
        attachments[SceneAttachment.sampled].samples = SCENE_SAMPLES;
        attachments[SceneAttachment.sampled].loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR;
        attachments[SceneAttachment.sampled].storeOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
        attachments[SceneAttachment.sampled].initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        attachments[SceneAttachment.sampled].finalLayout = VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL;
        attachments[SceneAttachment.scene].format = SCENE_FORMAT;
        attachments[SceneAttachment.scene].samples = VK_SAMPLE_COUNT_1_BIT;
        attachments[SceneAttachment.scene].loadOp = VK_ATTACHMENT_LOAD_OP_DONT_CARE;
        attachments[SceneAttachment.scene].storeOp = VK_ATTACHMENT_STORE_OP_STORE;
        attachments[SceneAttachment.scene].initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        attachments[SceneAttachment.scene].finalLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
        attachments[SceneAttachment.depth].format = VK_FORMAT_D32_SFLOAT;
        attachments[SceneAttachment.depth].samples = SCENE_SAMPLES;
        attachments[SceneAttachment.depth].loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR;
        attachments[SceneAttachment.depth].storeOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
        attachments[SceneAttachment.depth].initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        attachments[SceneAttachment.depth].finalLayout = VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL;
        attachments[SceneAttachment.through].format = THROUGH_FORMAT;
        attachments[SceneAttachment.through].samples = SCENE_SAMPLES;
        attachments[SceneAttachment.through].loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR;
        attachments[SceneAttachment.through].storeOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
        attachments[SceneAttachment.through].initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        attachments[SceneAttachment.through].finalLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
        VkAttachmentReference colorReference = VkAttachmentReference(SceneAttachment.sampled, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL);
        VkAttachmentReference depthReference = VkAttachmentReference(SceneAttachment.depth, VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL);
        VkAttachmentReference resolveReference = VkAttachmentReference(SceneAttachment.scene, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL);
        VkAttachmentReference[2] geometryColors = [
            colorReference,
            VkAttachmentReference(SceneAttachment.through, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL),
        ];
        VkAttachmentReference farReference = VkAttachmentReference(SceneAttachment.far, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL);
        VkAttachmentReference[3] overlayInputs = [
            VkAttachmentReference(SceneAttachment.depth, VK_IMAGE_LAYOUT_DEPTH_STENCIL_READ_ONLY_OPTIMAL),
            VkAttachmentReference(SceneAttachment.through, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL),
            VkAttachmentReference(SceneAttachment.far, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL),
        ];
        VkAttachmentReference farInput = VkAttachmentReference(SceneAttachment.depth, VK_IMAGE_LAYOUT_DEPTH_STENCIL_READ_ONLY_OPTIMAL);
        uint[2] keptThroughFar = [SceneAttachment.sampled, SceneAttachment.through];
        VkSubpassDescription[SCENE_SUBPASSES] subpasses;
        subpasses[0].pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
        subpasses[0].colorAttachmentCount = geometryColors.length;
        subpasses[0].pColorAttachments = geometryColors.ptr;
        subpasses[0].pDepthStencilAttachment = &depthReference;
        subpasses[1].pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
        subpasses[1].colorAttachmentCount = 1;
        subpasses[1].pColorAttachments = &farReference;
        subpasses[1].inputAttachmentCount = 1;
        subpasses[1].pInputAttachments = &farInput;
        subpasses[1].preserveAttachmentCount = keptThroughFar.length;
        subpasses[1].pPreserveAttachments = keptThroughFar.ptr;
        subpasses[2].pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
        subpasses[2].colorAttachmentCount = 1;
        subpasses[2].pColorAttachments = &colorReference;
        subpasses[2].inputAttachmentCount = overlayInputs.length;
        subpasses[2].pInputAttachments = overlayInputs.ptr;
        subpasses[SURFACE_SUBPASS].pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
        subpasses[SURFACE_SUBPASS].colorAttachmentCount = 1;
        subpasses[SURFACE_SUBPASS].pColorAttachments = &colorReference;
        subpasses[SURFACE_SUBPASS].pResolveAttachments = &resolveReference;
        subpasses[SURFACE_SUBPASS].pDepthStencilAttachment = &depthReference;
        subpasses[SURFACE_SUBPASS].inputAttachmentCount = 1;
        subpasses[SURFACE_SUBPASS].pInputAttachments = &overlayInputs[1];
        VkSubpassDependency[SCENE_DEPENDENCIES] dependencies;
        dependencies[0].srcSubpass = SUBPASS_EXTERNAL;
        dependencies[0].dstSubpass = 0;
        dependencies[0].srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT | VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
        dependencies[0].dstStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT | VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT;
        dependencies[0].dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_READ_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT | VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_READ_BIT | VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT;
        dependencies[1].srcSubpass = 0;
        dependencies[1].dstSubpass = 2;
        dependencies[1].srcStageMask = VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        dependencies[1].dstStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT | VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        dependencies[1].srcAccessMask = VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
        dependencies[1].dstAccessMask = VK_ACCESS_INPUT_ATTACHMENT_READ_BIT | VK_ACCESS_COLOR_ATTACHMENT_READ_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
        dependencies[1].dependencyFlags = VK_DEPENDENCY_BY_REGION_BIT;
        dependencies[2].srcSubpass = SURFACE_SUBPASS;
        dependencies[2].dstSubpass = SUBPASS_EXTERNAL;
        dependencies[2].srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        dependencies[2].dstStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT | VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT;
        dependencies[2].srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
        dependencies[2].dstAccessMask = VK_ACCESS_SHADER_READ_BIT;
        dependencies[3].srcSubpass = 0;
        dependencies[3].dstSubpass = 1;
        dependencies[3].srcStageMask = VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT;
        dependencies[3].dstStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
        dependencies[3].srcAccessMask = VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT;
        dependencies[3].dstAccessMask = VK_ACCESS_INPUT_ATTACHMENT_READ_BIT;
        dependencies[3].dependencyFlags = VK_DEPENDENCY_BY_REGION_BIT;
        dependencies[4].srcSubpass = 1;
        dependencies[4].dstSubpass = 2;
        dependencies[4].srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        dependencies[4].dstStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
        dependencies[4].srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
        dependencies[4].dstAccessMask = VK_ACCESS_INPUT_ATTACHMENT_READ_BIT;
        dependencies[4].dependencyFlags = VK_DEPENDENCY_BY_REGION_BIT;
        dependencies[5].srcSubpass = 2;
        dependencies[5].dstSubpass = SURFACE_SUBPASS;
        dependencies[5].srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT | VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
        dependencies[5].dstStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT | VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
        dependencies[5].srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT | VK_ACCESS_INPUT_ATTACHMENT_READ_BIT;
        dependencies[5].dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_READ_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT | VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_READ_BIT | VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT | VK_ACCESS_INPUT_ATTACHMENT_READ_BIT;
        dependencies[5].dependencyFlags = VK_DEPENDENCY_BY_REGION_BIT;
        dependencies[6].srcSubpass = 0;
        dependencies[6].dstSubpass = SURFACE_SUBPASS;
        dependencies[6].srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT | VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT;
        dependencies[6].dstStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT | VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT;
        dependencies[6].srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT | VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT;
        dependencies[6].dstAccessMask = VK_ACCESS_INPUT_ATTACHMENT_READ_BIT | VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_READ_BIT;
        dependencies[6].dependencyFlags = VK_DEPENDENCY_BY_REGION_BIT;
        VkRenderPassCreateInfo info;
        info.sType = VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO;
        info.attachmentCount = attachments.length;
        info.pAttachments = attachments.ptr;
        info.subpassCount = SCENE_SUBPASSES;
        info.pSubpasses = subpasses.ptr;
        info.dependencyCount = dependencies.length;
        info.pDependencies = dependencies.ptr;
        expectSuccess(vkCreateRenderPass(device, &info, null, &renderPass));
    }

    void destroySwapchainResources(VkDevice device) {
        if (isOffscreen) {
            offscreen.destroy(device);
            imageViews[0] = null;
        } else {
            foreach (i; 0 .. imageCount) {
                vkDestroyImageView(device, imageViews[i], null);
                imageViews[i] = null;
            }
            vkDestroySwapchainKHR(device, swapchain, null);
        }
        imageCount = 0;
        vkDestroyFramebuffer(device, sceneFramebuffer, null);
        scene.destroy(device);
        sampled.destroy(device);
        depth.destroy(device);
        through.destroy(device);
        far.destroy(device);
        sceneFramebuffer = null;
        swapchain = null;
    }

    void cleanup(VkDevice device) {
        vkDestroyFence(device, inFlightFence, null);
        destroySemaphores(device);
        vkDestroyCommandPool(device, commandPool, null);
        destroySwapchainResources(device);
        vkDestroyRenderPass(device, renderPass, null);
    }
}

VkExtent2D surfaceExtent(VkSurfaceCapabilitiesKHR capabilities, VkExtent2D previous) {
    if (capabilities.currentExtent.width == UNDEFINED_EXTENT) {
        return VkExtent2D(clamped(previous.width, capabilities.minImageExtent.width, capabilities.maxImageExtent.width), clamped(previous.height, capabilities.minImageExtent.height, capabilities.maxImageExtent.height));
    } else {
        return capabilities.currentExtent;
    }
}

uint wantedImageCount(VkSurfaceCapabilitiesKHR capabilities) {
    if (capabilities.maxImageCount > 0 && capabilities.minImageCount + 1 > capabilities.maxImageCount) {
        return capabilities.maxImageCount;
    } else {
        return capabilities.minImageCount + 1;
    }
}

bool isSrgbSurfaceFormat(VkSurfaceFormatKHR candidate) {
    return candidate.colorSpace == VK_COLOR_SPACE_SRGB_NONLINEAR_KHR && (candidate.format == VK_FORMAT_B8G8R8A8_SRGB || candidate.format == VK_FORMAT_R8G8B8A8_SRGB);
}

Maybe!VkSurfaceFormatKHR srgbSurfaceFormat(VkPhysicalDevice physicalDevice, VkSurfaceKHR surface) {
    VkSurfaceFormatKHR[MOST_SURFACE_FORMATS] formats;
    uint count = MOST_SURFACE_FORMATS;
    expectSuccess(vkGetPhysicalDeviceSurfaceFormatsKHR(physicalDevice, surface, &count, formats.ptr));
    uint index = 0;
    while (index < count && !isSrgbSurfaceFormat(formats[index])) {
        index += 1;
    }
    if (index < count) {
        return Maybe!VkSurfaceFormatKHR.of(formats[index]);
    } else {
        return Maybe!VkSurfaceFormatKHR.init;
    }
}
