#include <metal_stdlib>
using namespace metal;

// Lets a view blow away like smoke, or gather from it. For `SmokeWipe` in Swift.

static float smokeHash(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

static float smokeNoise(float2 p) {
    float2 cell = floor(p);
    float2 f = p - cell;
    f = f * f * (3.0 - 2.0 * f);
    float top = mix(smokeHash(cell), smokeHash(cell + float2(1.0, 0.0)), f.x);
    float bottom = mix(smokeHash(cell + float2(0.0, 1.0)), smokeHash(cell + float2(1.0, 1.0)), f.x);
    return mix(top, bottom, f.y);
}

// `gone` runs from 0, all there, to 1. The thin places go first, a little earlier on the left,
// and the edge of what is left glows for a moment.
[[ stitchable ]] half4 smokeWipe(float2 position, half4 color, float4 bounds, float gone) {
    float2 p = position / 34.0 - float2(gone * 0.8, 0.0);
    float cloud = smokeNoise(p) * 0.55 + smokeNoise(p * 2.3 + 7.0) * 0.28 + smokeNoise(p * 5.1 + 3.0) * 0.17;
    float along = clamp((position.x - bounds.x) / max(bounds.z, 1.0), 0.0, 1.0);
    float thickness = cloud * 0.72 + along * 0.28;
    // The noise is mostly of middling thickness, so the middle is walked through slowly.
    float s = gone * 2.0 - 1.0;
    float cut = 0.5 + 0.6 * mix(s, s * s * s, 0.6);
    float left = smoothstep(cut, cut + 0.1, thickness);
    float edge = (1.0 - smoothstep(cut + 0.06, cut + 0.24, thickness)) * clamp(gone * 6.0, 0.0, 1.0);
    half3 glow = half3(1.0h, 0.45h, 0.17h) * color.a;
    return half4(mix(color.rgb, glow, half(edge * 0.75)) * half(left), color.a * half(left));
}
