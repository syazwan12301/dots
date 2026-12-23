// The entry points. All of the look is in BoardCore.h.

#include "BoardCore.h"

constexpr sampler linearSampler(filter::linear, address::clamp_to_edge);

struct FrameVertex {
    float4 position [[position]];
    float2 uv;
};

/// One triangle that covers the screen. `uv` runs from the top left.
vertex FrameVertex frameVertex(uint id [[vertex_id]]) {
    float2 corner = float2(float((id << 1) & 2), float(id & 2));
    FrameVertex out;
    out.position = float4(corner * 2.0 - 1.0, 0.0, 1.0);
    out.uv = float2(corner.x, 1.0 - corner.y);
    return out;
}

fragment float4 sceneFragment(
    FrameVertex in [[stage_in]],
    constant BoardUniforms &U [[buffer(0)]],
    texture2d<float> cellA [[texture(0)]],
    texture2d<float> cellB [[texture(1)]],
    texture2d<float> groundMap [[texture(2)]])
{
    float3 color = shadeBoard(in.position.xy, BOARD_PASS);
    // One bad pixel would spread through the bloom.
    return float4(min(max(color, float3(0.0)), float3(1000.0)), 1.0);
}

static float2 texelSize(texture2d<float> image) {
    return 1.0 / float2(float(image.get_width()), float(image.get_height()));
}

fragment float4 prefilterFragment(FrameVertex in [[stage_in]], texture2d<float> image [[texture(0)]]) {
    return float4(bloomPrefilter(in.uv, texelSize(image), image, linearSampler), 1.0);
}

fragment float4 downFragment(FrameVertex in [[stage_in]], texture2d<float> image [[texture(0)]]) {
    return float4(bloomDown(in.uv, texelSize(image), image, linearSampler), 1.0);
}

fragment float4 upFragment(FrameVertex in [[stage_in]], texture2d<float> image [[texture(0)]]) {
    return float4(bloomUp(in.uv, texelSize(image), image, linearSampler), 1.0);
}

/// The same memory layout as `FinishUniforms` in BoardRenderer.swift.
struct FinishUniforms {
    float4 lens;
    float4 time;
    float4 access;
    /// x is how dark the frame is, from 0 to 1.
    float4 fade;
};

fragment float4 finishFragment(
    FrameVertex in [[stage_in]],
    constant FinishUniforms &finish [[buffer(0)]],
    texture2d<float> scene [[texture(0)]],
    texture2d<float> bloom [[texture(1)]])
{
    float3 color = finishFrame(
        scene.sample(linearSampler, in.uv).rgb, bloom.sample(linearSampler, in.uv).rgb,
        in.uv, finish.lens, finish.time, finish.access);
    return float4(color * (1.0 - finish.fade.x), 1.0);
}
