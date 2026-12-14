//! Backend for Vulkan through zvkpu. The modern tier: everything zender can do, this one does.
//!
//! Holds: zvkpu's `Instance`, `Device`, `Queue`, `memory.Heap`, `descriptor.Heap` and `Swapchain`.
//!
//! What maps to what
//! - Buffer -> `zvkpu.memory.Buffer`. The GPU pointer is its `address`.
//! - Texture -> `zvkpu.memory.Image`, plus an index in `zvkpu.descriptor.Heap`.
//! - Root pointer -> push data or a push constant. zvkpu chooses.
//! - Barriers -> the presets in `zvkpu.sync`.
//! - Surface -> this file creates the `vk.SurfaceKHR` from the native window that `surface.zig` describes, so the app
//!   never touches Vulkan. zvkpu only receives the finished surface.
//!
//! Rules
//! - This is the only file in zender that imports zvkpu.
//! - Keep it thin. Code that would help any Vulkan user belongs in zvkpu.
//! - Choices between new and fallback Vulkan features happen inside zvkpu, never here.
//!
//! In Aura3D (C++ 0.13)
//! - `engine/src/Renderer/Vulkan/VulkanBackend.cpp`, `VulkanDraw.cpp`, `VulkanResources.cpp`. Everything in
//!   `engine/include/aura/Renderer/Vulkan/VkAura/` is what zvkpu becomes; this file is what remains of `VulkanBackend`
//!   once zvkpu exists.
//!
//! Tools
//! - zvkpu, which brings vulkan-zig. Nothing else.
//!
//! Links
//! - zvkpu: https://github.com/Aura3D-Team/zvkpu
//! - Vulkan Guide: https://docs.vulkan.org/guide/latest/index.html
