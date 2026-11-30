module client.graphics.base;

import bindings.platform : VK_ACCESS_COLOR_ATTACHMENT_READ_BIT, VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT, VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_READ_BIT, VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT, VK_ACCESS_INPUT_ATTACHMENT_READ_BIT, VK_ACCESS_SHADER_READ_BIT, VK_ATTACHMENT_LOAD_OP_CLEAR, VK_FORMAT_R8_UNORM, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL, VK_ATTACHMENT_STORE_OP_DONT_CARE, VK_ATTACHMENT_STORE_OP_STORE, VK_COLOR_SPACE_SRGB_NONLINEAR_KHR, VK_COMMAND_BUFFER_LEVEL_PRIMARY, VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT, VK_COMPOSITE_ALPHA_OPAQUE_BIT_KHR, VK_DEPENDENCY_BY_REGION_BIT, VK_FENCE_CREATE_SIGNALED_BIT, VK_FORMAT_B8G8R8A8_SRGB, VK_FORMAT_D32_SFLOAT, VK_FORMAT_R8G8B8A8_SRGB, VK_IMAGE_ASPECT_COLOR_BIT, VK_IMAGE_ASPECT_DEPTH_BIT, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL, VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL, VK_IMAGE_LAYOUT_DEPTH_STENCIL_READ_ONLY_OPTIMAL, VK_IMAGE_LAYOUT_PRESENT_SRC_KHR, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, VK_IMAGE_LAYOUT_UNDEFINED, VK_IMAGE_TILING_OPTIMAL, VK_IMAGE_TYPE_2D, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT, VK_IMAGE_USAGE_INPUT_ATTACHMENT_BIT, VK_IMAGE_USAGE_SAMPLED_BIT, VK_IMAGE_USAGE_TRANSFER_DST_BIT, VK_IMAGE_USAGE_TRANSFER_SRC_BIT, VK_IMAGE_VIEW_TYPE_2D, VK_PIPELINE_BIND_POINT_GRAPHICS, VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT, VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT, VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT, VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT, VK_PRESENT_MODE_FIFO_KHR,VK_SAMPLE_COUNT_1_BIT, VK_SHARING_MODE_EXCLUSIVE, VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, VK_STRUCTURE_TYPE_FENCE_CREATE_INFO, VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO, VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO, VK_STRUCTURE_TYPE_SEMAPHORE_CREATE_INFO, VK_STRUCTURE_TYPE_SWAPCHAIN_CREATE_INFO_KHR, VkAttachmentDescription, VkAttachmentReference, VkCommandBuffer, VkCommandBufferAllocateInfo, VkCommandPool, VkCommandPoolCreateInfo, VkDevice, VkDeviceMemory, VkExtent2D, VkExtent3D, VkFence, VkFenceCreateInfo, VkFormat, VkFramebuffer, VkFramebufferCreateInfo, VkImage, VkImageAspectFlags, VkImageCreateInfo, VkImageLayout, VkImageUsageFlags, VkImageView, VkImageViewCreateInfo, VkPhysicalDevice, VkRenderPass, VkRenderPassCreateInfo, VkSemaphore, VkSemaphoreCreateInfo, VkSubpassDependency, VkSubpassDescription, VkSurfaceCapabilitiesKHR, VkSurfaceFormatKHR, VkSurfaceKHR, VkSwapchainCreateInfoKHR, VkSwapchainKHR, vkAllocateCommandBuffers, vkCreateCommandPool, vkCreateFence, vkCreateFramebuffer, vkCreateImage, vkCreateImageView, vkCreateRenderPass, vkCreateSemaphore, vkCreateSwapchainKHR, vkDestroyCommandPool, vkDestroyFence, vkDestroyFramebuffer, vkDestroyImage, vkDestroyImageView, vkDestroyRenderPass, vkDestroySemaphore, vkDestroySwapchainKHR, vkDeviceWaitIdle, vkFreeMemory, vkGetPhysicalDeviceSurfaceCapabilitiesKHR, vkGetPhysicalDeviceSurfaceFormatsKHR,vkGetSwapchainImagesKHR;
import base.maybe : Maybe;
import base.numbers : clamped, higherOf;
import client.graphics.pipeline : SUBPASS_EXTERNAL, VULKAN_TRUE, bindDeviceLocalImage, expectSuccess;
import plugins.api.flags : Flags;

enum uint MAX_SWAPCHAIN_IMAGES = 8;
enum uint MAX_SURFACE_FORMATS = 64;
enum uint UNDEFINED_EXTENT = uint.max;
enum uint SCENE_DEPENDENCIES = 3;
enum uint MOST_SCENE_LEVELS = 11;
enum VkFormat SCENE_FORMAT = VK_FORMAT_R8G8B8A8_SRGB;

enum SwapchainMark : ubyte {
    offscreen,
    readable,
}

struct SwapchainState {
    VkImage[MAX_SWAPCHAIN_IMAGES] images;
    VkImageView[MAX_SWAPCHAIN_IMAGES] imageViews;
    VkPhysicalDevice physicalDevice;
    VkSurfaceKHR surface;
    VkSwapchainKHR swapchain;
    VkImage offscreenImage;
    VkDeviceMemory offscreenMemory;
    VkImage sceneImage;
    VkDeviceMemory sceneMemory;
    VkImageView sceneView;
    VkImageView sceneLevelsView;
    uint sceneLevels;
    VkImage depthImage;
    VkDeviceMemory depthMemory;
    VkImageView depthView;
    VkImage glowImage;
    VkDeviceMemory glowMemory;
    VkImageView glowView;
    VkFramebuffer sceneFramebuffer;
    VkRenderPass renderPass;
    VkCommandPool commandPool;
    VkCommandBuffer commandBuffer;
    VkSemaphore imageAvailableSemaphore;
    VkSemaphore[MAX_SWAPCHAIN_IMAGES] renderFinishedSemaphores;
    VkFence inFlightFence;
    VkExtent2D extent;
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
        offscreenImage = createImage(device, format, extent, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT);
        offscreenMemory = bindDeviceLocalImage(physicalDevice, device, offscreenImage);
        images[0] = offscreenImage;
        imageViews[0] = createImageView(device, offscreenImage, format, VK_IMAGE_ASPECT_COLOR_BIT);
        imageCount = 1;
        createSceneResources(device);
        createRenderPass(device);
        createFramebuffer(device);
        createCommandObjects(device, queueFamily);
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
        sceneLevels = levelsOf(extent);
        sceneImage = createImage(device, SCENE_FORMAT, extent, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_SAMPLED_BIT | VK_IMAGE_USAGE_TRANSFER_SRC_BIT | VK_IMAGE_USAGE_TRANSFER_DST_BIT, sceneLevels);
        sceneMemory = bindDeviceLocalImage(physicalDevice, device, sceneImage);
        sceneView = createImageView(device, sceneImage, SCENE_FORMAT, VK_IMAGE_ASPECT_COLOR_BIT);
        sceneLevelsView = createImageView(device, sceneImage, SCENE_FORMAT, VK_IMAGE_ASPECT_COLOR_BIT, sceneLevels);
        depthImage = createImage(device, VK_FORMAT_D32_SFLOAT, extent, VK_IMAGE_USAGE_DEPTH_STENCIL_ATTACHMENT_BIT | VK_IMAGE_USAGE_INPUT_ATTACHMENT_BIT);
        depthMemory = bindDeviceLocalImage(physicalDevice, device, depthImage);
        depthView = createImageView(device, depthImage, VK_FORMAT_D32_SFLOAT, VK_IMAGE_ASPECT_DEPTH_BIT);
        glowImage = createImage(device, VK_FORMAT_R8_UNORM, extent, VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT | VK_IMAGE_USAGE_INPUT_ATTACHMENT_BIT);
        glowMemory = bindDeviceLocalImage(physicalDevice, device, glowImage);
        glowView = createImageView(device, glowImage, VK_FORMAT_R8_UNORM, VK_IMAGE_ASPECT_COLOR_BIT);
    }

    void createFramebuffer(VkDevice device) {
        VkImageView[3] attachments = [
            sceneView,
            depthView,
            glowView,
        ];
        VkFramebufferCreateInfo framebufferInfo;
        framebufferInfo.sType = VK_STRUCTURE_TYPE_FRAMEBUFFER_CREATE_INFO;
        framebufferInfo.renderPass = renderPass;
        framebufferInfo.attachmentCount = attachments.length;
        framebufferInfo.pAttachments = attachments.ptr;
        framebufferInfo.width = extent.width;
        framebufferInfo.height = extent.height;
        framebufferInfo.layers = 1;
        expectSuccess(vkCreateFramebuffer(device, &framebufferInfo, null, &sceneFramebuffer));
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
        imageCount = MAX_SWAPCHAIN_IMAGES;
        expectSuccess(vkGetSwapchainImagesKHR(device, swapchain, &imageCount, images.ptr));
        foreach (i; 0 .. imageCount) {
            imageViews[i] = createImageView(device, images[i], format, VK_IMAGE_ASPECT_COLOR_BIT);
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
        VkAttachmentDescription[3] attachments;
        attachments[0].format = SCENE_FORMAT;
        attachments[0].samples = VK_SAMPLE_COUNT_1_BIT;
        attachments[0].loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR;
        attachments[0].storeOp = VK_ATTACHMENT_STORE_OP_STORE;
        attachments[0].initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        attachments[0].finalLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
        attachments[1].format = VK_FORMAT_D32_SFLOAT;
        attachments[1].samples = VK_SAMPLE_COUNT_1_BIT;
        attachments[1].loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR;
        attachments[1].storeOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
        attachments[1].initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        attachments[1].finalLayout = VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL;
        attachments[2].format = VK_FORMAT_R8_UNORM;
        attachments[2].samples = VK_SAMPLE_COUNT_1_BIT;
        attachments[2].loadOp = VK_ATTACHMENT_LOAD_OP_CLEAR;
        attachments[2].storeOp = VK_ATTACHMENT_STORE_OP_DONT_CARE;
        attachments[2].initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
        attachments[2].finalLayout = VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL;
        VkAttachmentReference colorReference = VkAttachmentReference(0, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL);
        VkAttachmentReference depthReference = VkAttachmentReference(1, VK_IMAGE_LAYOUT_DEPTH_STENCIL_ATTACHMENT_OPTIMAL);
        VkAttachmentReference[2] geometryColors = [
            colorReference,
            VkAttachmentReference(2, VK_IMAGE_LAYOUT_COLOR_ATTACHMENT_OPTIMAL),
        ];
        VkAttachmentReference[2] overlayInputs = [
            VkAttachmentReference(1, VK_IMAGE_LAYOUT_DEPTH_STENCIL_READ_ONLY_OPTIMAL),
            VkAttachmentReference(2, VK_IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL),
        ];
        VkSubpassDescription[2] subpasses;
        subpasses[0].pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
        subpasses[0].colorAttachmentCount = geometryColors.length;
        subpasses[0].pColorAttachments = geometryColors.ptr;
        subpasses[0].pDepthStencilAttachment = &depthReference;
        subpasses[1].pipelineBindPoint = VK_PIPELINE_BIND_POINT_GRAPHICS;
        subpasses[1].colorAttachmentCount = 1;
        subpasses[1].pColorAttachments = &colorReference;
        subpasses[1].inputAttachmentCount = overlayInputs.length;
        subpasses[1].pInputAttachments = overlayInputs.ptr;
        VkSubpassDependency[SCENE_DEPENDENCIES] dependencies;
        dependencies[0].srcSubpass = SUBPASS_EXTERNAL;
        dependencies[0].dstSubpass = 0;
        dependencies[0].srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT | VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
        dependencies[0].dstStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT | VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT;
        dependencies[0].dstAccessMask = VK_ACCESS_COLOR_ATTACHMENT_READ_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT | VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_READ_BIT | VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT;
        dependencies[1].srcSubpass = 0;
        dependencies[1].dstSubpass = 1;
        dependencies[1].srcStageMask = VK_PIPELINE_STAGE_EARLY_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_LATE_FRAGMENT_TESTS_BIT | VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        dependencies[1].dstStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
        dependencies[1].srcAccessMask = VK_ACCESS_DEPTH_STENCIL_ATTACHMENT_WRITE_BIT | VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
        dependencies[1].dstAccessMask = VK_ACCESS_INPUT_ATTACHMENT_READ_BIT;
        dependencies[1].dependencyFlags = VK_DEPENDENCY_BY_REGION_BIT;
        dependencies[2].srcSubpass = 1;
        dependencies[2].dstSubpass = SUBPASS_EXTERNAL;
        dependencies[2].srcStageMask = VK_PIPELINE_STAGE_COLOR_ATTACHMENT_OUTPUT_BIT;
        dependencies[2].dstStageMask = VK_PIPELINE_STAGE_FRAGMENT_SHADER_BIT;
        dependencies[2].srcAccessMask = VK_ACCESS_COLOR_ATTACHMENT_WRITE_BIT;
        dependencies[2].dstAccessMask = VK_ACCESS_SHADER_READ_BIT;
        VkRenderPassCreateInfo info;
        info.sType = VK_STRUCTURE_TYPE_RENDER_PASS_CREATE_INFO;
        info.attachmentCount = attachments.length;
        info.pAttachments = attachments.ptr;
        info.subpassCount = 2;
        info.pSubpasses = subpasses.ptr;
        info.dependencyCount = dependencies.length;
        info.pDependencies = dependencies.ptr;
        expectSuccess(vkCreateRenderPass(device, &info, null, &renderPass));
    }

    void destroySwapchainResources(VkDevice device) {
        foreach (i; 0 .. imageCount) {
            vkDestroyImageView(device, imageViews[i], null);
            imageViews[i] = null;
        }
        imageCount = 0;
        vkDestroyFramebuffer(device, sceneFramebuffer, null);
        vkDestroyImageView(device, sceneView, null);
        vkDestroyImageView(device, sceneLevelsView, null);
        vkDestroyImage(device, sceneImage, null);
        vkFreeMemory(device, sceneMemory, null);
        vkDestroyImageView(device, depthView, null);
        vkDestroyImage(device, depthImage, null);
        vkFreeMemory(device, depthMemory, null);
        vkDestroyImageView(device, glowView, null);
        vkDestroyImage(device, glowImage, null);
        vkFreeMemory(device, glowMemory, null);
        if (!isOffscreen) {
            vkDestroySwapchainKHR(device, swapchain, null);
        }
        vkDestroyImage(device, offscreenImage, null);
        vkFreeMemory(device, offscreenMemory, null);
        sceneFramebuffer = null;
        sceneView = null;
        sceneLevelsView = null;
        sceneImage = null;
        sceneMemory = null;
        depthView = null;
        depthImage = null;
        depthMemory = null;
        glowView = null;
        glowImage = null;
        glowMemory = null;
        swapchain = null;
        offscreenImage = null;
        offscreenMemory = null;
    }

    void cleanup(VkDevice device) {
        vkDestroyFence(device, inFlightFence, null);
        destroySemaphores(device);
        vkDestroyCommandPool(device, commandPool, null);
        destroySwapchainResources(device);
        vkDestroyRenderPass(device, renderPass, null);
    }
}

uint levelsOf(VkExtent2D extent) {
    uint longest = higherOf(extent.width, extent.height);
    uint levels = 1;
    while (levels < MOST_SCENE_LEVELS && (longest >> levels) > 0) {
        levels += 1;
    }
    return levels;
}

VkImage createImage(VkDevice device, VkFormat format, VkExtent2D extent, VkImageUsageFlags usage, uint levels = 1) {
    VkImageCreateInfo imageInfo;
    imageInfo.sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO;
    imageInfo.imageType = VK_IMAGE_TYPE_2D;
    imageInfo.format = format;
    imageInfo.extent = VkExtent3D(extent.width, extent.height, 1);
    imageInfo.mipLevels = levels;
    imageInfo.arrayLayers = 1;
    imageInfo.samples = VK_SAMPLE_COUNT_1_BIT;
    imageInfo.tiling = VK_IMAGE_TILING_OPTIMAL;
    imageInfo.usage = usage;
    imageInfo.sharingMode = VK_SHARING_MODE_EXCLUSIVE;
    imageInfo.initialLayout = VK_IMAGE_LAYOUT_UNDEFINED;
    VkImage image;
    expectSuccess(vkCreateImage(device, &imageInfo, null, &image));
    return image;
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

VkImageView createImageView(VkDevice device, VkImage image, VkFormat format, VkImageAspectFlags aspect, uint levels = 1) {
    VkImageViewCreateInfo info;
    info.sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO;
    info.image = image;
    info.viewType = VK_IMAGE_VIEW_TYPE_2D;
    info.format = format;
    info.subresourceRange.aspectMask = aspect;
    info.subresourceRange.levelCount = levels;
    info.subresourceRange.layerCount = 1;
    VkImageView result;
    expectSuccess(vkCreateImageView(device, &info, null, &result));
    return result;
}

bool isSrgbSurfaceFormat(VkSurfaceFormatKHR candidate) {
    return candidate.colorSpace == VK_COLOR_SPACE_SRGB_NONLINEAR_KHR && (candidate.format == VK_FORMAT_B8G8R8A8_SRGB || candidate.format == VK_FORMAT_R8G8B8A8_SRGB);
}

Maybe!VkSurfaceFormatKHR srgbSurfaceFormat(VkPhysicalDevice physicalDevice, VkSurfaceKHR surface) {
    VkSurfaceFormatKHR[MAX_SURFACE_FORMATS] formats;
    uint count = MAX_SURFACE_FORMATS;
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
