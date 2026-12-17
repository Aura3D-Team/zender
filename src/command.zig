//! Recording work: the encoder, its passes, and the arguments a GPU can write itself.

const render_pass = @import("command/render_pass.zig");

pub const Encoder = @import("command/encoder.zig").Encoder;
pub const ComputePass = @import("command/compute_pass.zig").ComputePass;
pub const RenderPass = render_pass.RenderPass;
pub const Viewport = render_pass.Viewport;
pub const Scissor = render_pass.Scissor;
pub const IndexFormat = render_pass.IndexFormat;
pub const IndirectDraws = render_pass.IndirectDraws;
pub const indirect = @import("command/indirect.zig");
