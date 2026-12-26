//! The texture formats both tiers have, and what code needs to know about each. Every backend has its own table to its
//! API's names.

const std = @import("std");
const alignment = @import("Capabilities.zig").alignment;

/// BC formats are for desktop GPUs, ASTC for mobile ones: ask `gpu.supportsFormat`.
pub const TextureFormat = enum {
    r8_unorm,
    rg8_unorm,
    rgba8_unorm,
    rgba8_srgb,
    bgra8_unorm,
    bgra8_srgb,
    rgb10a2_unorm,
    rg11b10_float,
    r16_float,
    rg16_float,
    rgba16_float,
    r32_uint,
    r32_float,
    rg32_float,
    rgba32_float,
    depth32_float,
    bc1_unorm,
    bc1_srgb,
    bc4_unorm,
    bc5_unorm,
    bc6h_float,
    bc7_unorm,
    bc7_srgb,
    astc_4x4_unorm,
    astc_4x4_srgb,

    /// What a GPU may do with a format, or not: see `gpu.supportsFormat`.
    pub const Use = enum { sampled, storage, target };

    /// Texels per side of a block. 1 when the format is not compressed.
    pub fn blockSize(format: TextureFormat) u32 {
        return switch (format) {
            .bc1_unorm, .bc1_srgb, .bc4_unorm, .bc5_unorm, .bc6h_float, .bc7_unorm, .bc7_srgb => 4,
            .astc_4x4_unorm, .astc_4x4_srgb => 4,
            else => 1,
        };
    }

    /// A block is one texel, or 4x4 of them in compressed formats.
    pub fn bytesPerBlock(format: TextureFormat) u32 {
        return switch (format) {
            .r8_unorm => 1,
            .rg8_unorm, .r16_float => 2,
            .rgba8_unorm, .rgba8_srgb, .bgra8_unorm, .bgra8_srgb, .rgb10a2_unorm, .rg11b10_float => 4,
            .rg16_float, .r32_uint, .r32_float, .depth32_float => 4,
            .rgba16_float, .rg32_float, .bc1_unorm, .bc1_srgb, .bc4_unorm => 8,
            .rgba32_float, .bc5_unorm, .bc6h_float, .bc7_unorm, .bc7_srgb, .astc_4x4_unorm, .astc_4x4_srgb => 16,
        };
    }

    /// Whether it holds depth, for `DepthAttachment` and shadow maps.
    pub fn isDepth(format: TextureFormat) bool {
        return format == .depth32_float;
    }

    /// Whether the GPU converts to linear color when it reads, and back when it writes.
    pub fn isSrgb(format: TextureFormat) bool {
        return std.mem.endsWith(u8, @tagName(format), "_srgb");
    }

    /// How `width` x `height` texels lie in a buffer, with each row padded to `Capabilities.alignment`.
    pub fn rows(format: TextureFormat, width: u32, height: u32) Rows {
        const block = format.blockSize();
        const bytes = (width + block - 1) / block * format.bytesPerBlock();
        return .{ .bytes = bytes, .pitch = std.mem.alignForward(
            u32,
            bytes,
            alignment,
        ), .count = (height + block - 1) / block };
    }
};

/// The layout of one image in a buffer.
pub const Rows = struct {
    /// Of texels, in one row.
    bytes: u32,
    /// From one row to the next.
    pitch: u32,
    /// Of blocks.
    count: u32,
};
