// Draws zui's `draw.List.Instance`s: one quad per instance, rounded and bordered by a distance function.
// https://iquilezles.org/articles/distfunctions2d/

struct Instance {
    rect: vec4f, // left, top, right, bottom, in pixels
    clip: vec4f,
    fill: vec2u, // four f16 each: linear, premultiplied
    border: vec2u,
    radii: vec2u, // top left, top right, bottom right, bottom left
    border_width: f32,
    unused: u32,
}

struct Painted {
    size: vec2f, // of the target, in pixels
    instances: array<Instance>,
}

@group(0) @binding(0) var<storage, read> painted: Painted;

struct Varyings {
    @builtin(position) position: vec4f,
    @location(0) pixel: vec2f,
    @location(1) @interpolate(flat) index: u32,
}

@vertex
fn vs_main(@builtin(vertex_index) vertex: u32, @builtin(instance_index) index: u32) -> Varyings {
    let instance = painted.instances[index];
    // Only what the clip lets through. An empty one makes a quad without area.
    let low = max(instance.rect.xy, instance.clip.xy);
    let high = max(low, min(instance.rect.zw, instance.clip.zw));
    // A strip: (0, 0) (1, 0) (0, 1) (1, 1).
    let corner = vec2f(f32(vertex & 1u), f32(vertex >> 1u));
    let pixel = mix(low, high, corner);
    let clip = pixel / painted.size * vec2f(2.0, -2.0) + vec2f(-1.0, 1.0);
    return Varyings(vec4f(clip, 0.0, 1.0), pixel, index);
}

fn half4(pair: vec2u) -> vec4f {
    return vec4f(unpack2x16float(pair.x), unpack2x16float(pair.y));
}

// Negative inside. `radii` per corner, with y pointing down.
fn roundedBox(point: vec2f, half_size: vec2f, radii: vec4f) -> f32 {
    let side = select(radii.wz, radii.xy, point.y < 0.0);
    let radius = select(side.x, side.y, point.x > 0.0);
    let q = abs(point) - half_size + radius;
    return min(max(q.x, q.y), 0.0) + length(max(q, vec2f(0.0))) - radius;
}

@fragment
fn fs_main(in: Varyings) -> @location(0) vec4f {
    let instance = painted.instances[in.index];
    let center = (instance.rect.xy + instance.rect.zw) * 0.5;
    let distance = roundedBox(in.pixel - center, (instance.rect.zw - instance.rect.xy) * 0.5, half4(instance.radii));
    // About one pixel of soft edge.
    let outside = clamp(0.5 - distance, 0.0, 1.0);
    let inside = clamp(0.5 - distance - instance.border_width, 0.0, 1.0);
    return half4(instance.fill) * inside + half4(instance.border) * (outside - inside);
}
