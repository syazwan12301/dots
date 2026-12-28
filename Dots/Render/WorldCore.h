// The whole look of the game: one file that is valid Metal and valid GLSL ES 3.00.
// Shaders.metal includes it for the app, tools/lookdev for pictures on any computer.
//
// To stay valid in both languages: build vectors explicitly, keep decimal points in
// floats, assign struct fields one by one, and use no arrays, no mutable globals and
// no `mod`.

#ifndef WORLD_CORE_H
#define WORLD_CORE_H

#ifdef __METAL_VERSION__

#include <metal_stdlib>
using namespace metal;

#define FN static
#define CONST constant
#define OUT(type) thread type &
#define INOUT(type) thread type &
#define ATAN2(y, x) atan2(y, x)

#define WORLD_ARGS \
    constant BoardUniforms &U, texture2d<float> cellA, texture2d<float> cellB, texture2d<float> groundMap, \
    depth2d<float> shadowMap, sampler shadowSampler, texture2d<float> skyMap
#define WORLD_PASS U, cellA, cellB, groundMap, shadowMap, shadowSampler, skyMap
#define SURFACE_ARGS \
    WORLD_ARGS, texture2d<float> colorMap, texture2d<float> normalMap, texture2d<float> ormMap, \
    sampler surfaceSampler
#define SURFACE_PASS WORLD_PASS, colorMap, normalMap, ormMap, surfaceSampler
#define GROUND_ARGS \
    SURFACE_ARGS, texture2d<float> mudColor, texture2d<float> mudNormal, texture2d<float> mudOrm, \
    texture2d<float> linkMap, texture2d<float> markMap
#define GROUND_PASS SURFACE_PASS, mudColor, mudNormal, mudOrm, linkMap, markMap
#define SKIN_ARGS WORLD_ARGS, texture2d<float> skinMap
#define SKIN_PASS WORLD_PASS, skinMap

#define CELL_A(cell) cellA.read(uint2((cell) & 127))
#define CELL_B(cell) cellB.read(uint2((cell) & 127))
#define GROUND(cell) groundMap.read(uint2((cell) & 127))
#define LINKS(cell) linkMap.read(uint2((cell) & 127))
#define MARK(cell) markMap.read(uint2((cell) & 127))
#define SKIN(texel) skinMap.read(uint2(texel))
#define SAMPLE(name, uv) name.sample(surfaceSampler, uv)
#define SHADOW(p) shadowMap.sample_compare(shadowSampler, (p).xy, (p).z, level(0))

// Needs a sampler with linear filtering, clamped to the edge.
#define IMAGE_ARGS texture2d<float> image, sampler imageSampler
#define IMAGE_AT(uv) image.sample(imageSampler, uv).rgb

#else

precision highp float;
precision highp int;
precision highp sampler2D;
precision highp sampler2DShadow;

#define float2 vec2
#define float3 vec3
#define float4 vec4
#define float4x4 mat4
#define int2 ivec2
#define int4 ivec4
#define FN
#define CONST const
#define OUT(type) out type
#define INOUT(type) inout type
#define ATAN2(y, x) atan(y, x)

// Uniforms and textures are globals here, so the argument lists only hold a placeholder.
#define WORLD_ARGS int unused
#define WORLD_PASS 0
#define SURFACE_ARGS int unused
#define SURFACE_PASS 0
#define GROUND_ARGS int unused
#define GROUND_PASS 0
#define SKIN_ARGS int unused
#define SKIN_PASS 0

#define CELL_A(cell) texelFetch(cellA, (cell) & 127, 0)
#define CELL_B(cell) texelFetch(cellB, (cell) & 127, 0)
#define GROUND(cell) texelFetch(groundMap, (cell) & 127, 0)
#define LINKS(cell) texelFetch(linkMap, (cell) & 127, 0)
#define MARK(cell) texelFetch(markMap, (cell) & 127, 0)
#define SKIN(texel) texelFetch(skinMap, texel, 0)
#define SAMPLE(name, uv) texture(name, uv)
#define SHADOW(p) texture(shadowMap, p)

#define IMAGE_ARGS sampler2D image
#define IMAGE_AT(uv) texture(image, uv).rgb

#endif

// The same memory layout as `BoardUniforms` in Swift. docs/DESIGN.md says what each means.
struct BoardUniforms {
    float4x4 cameraToWorld;
    float4 lens;
    float4x4 viewProjection;
    float4x4 shadowMatrix;
    float4 time;
    float4 turn;
    float4 pulse;
    float4 twist;
    float4 mood;
    float4 mood2;
    float4 sun;
    float4 hero;
    float4 access;
    float4 capture;
    float4 pool;
    float4 dim;
    float4 lamp0;
    float4 lamp1;
    float4 lamp2;
    float4 lamp3;
    float4 lamp4;
    float4 lamp5;
    float4 tint0;
    float4 tint1;
    float4 tint2;
    float4 tint3;
    float4 tint4;
    float4 tint5;
    float4 place;
    float4 place2;
    float4 place3;
    float4 place4;
    float4 place5;
    float4 place6;
};

#ifndef __METAL_VERSION__
uniform BoardUniforms U;
uniform sampler2D cellA;
uniform sampler2D cellB;
uniform sampler2D groundMap;
uniform sampler2DShadow shadowMap;
uniform sampler2D skyMap;
uniform sampler2D colorMap;
uniform sampler2D normalMap;
uniform sampler2D ormMap;
uniform sampler2D mudColor;
uniform sampler2D mudNormal;
uniform sampler2D mudOrm;
uniform sampler2D linkMap;
uniform sampler2D markMap;
uniform sampler2D skinMap;
#endif

// What the vertex stage hands to the fragment stage for fighters, walls and props.
struct UnitPoint {
    float4 clip;
    float3 world;
    float3 normal;
    // w is the side the bitangent lies on.
    float4 tangent;
    float2 uv;
    // In the model's own space, after posing.
    float3 local;
    // Light from the fighters around this one.
    float3 glow;
    float4 state;
    float4 look;
};

struct GroundPoint {
    float4 clip;
    float3 world;
};

struct SparkPoint {
    float4 clip;
    // -1…1 across the quad.
    float2 corner;
    float4 color;
    // x 0 flake or spark, 1 soft glow.
    float4 kind;
};

// MARK: - Look

// Linear colours of the two forces.
CONST float3 CORONA = float3(1.0, 0.78, 0.50);
// Lines and rings of that light: deeper, because they are drawn brighter than white.
CONST float3 GILT = float3(1.0, 0.60, 0.26);
CONST float3 EMBER = float3(1.0, 0.17, 0.022);

// MARK: - Noise

FN float hash1(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * 0.1031);
    q += dot(q, float3(q.y, q.z, q.x) + 33.33);
    return fract((q.x + q.y) * q.z);
}

FN float2 hash2(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * float3(0.1031, 0.1030, 0.0973));
    q += dot(q, float3(q.y, q.z, q.x) + 33.33);
    return fract(float2(q.x + q.y, q.x + q.z) * float2(q.z, q.y));
}

// Value noise with its slope: x value 0…1, yz slope.
FN float3 slopeNoise(float2 p) {
    float2 i = floor(p);
    float2 f = p - i;
    float2 u = f * f * (float2(3.0) - 2.0 * f);
    float2 du = 6.0 * f * (float2(1.0) - f);
    float a = hash1(i);
    float b = hash1(i + float2(1.0, 0.0));
    float c = hash1(i + float2(0.0, 1.0));
    float d = hash1(i + float2(1.0, 1.0));
    float k = a - b - c + d;
    return float3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y,
                  du.x * (b - a + k * u.y), du.y * (c - a + k * u.x));
}

FN float noise2(float2 p) {
    return slopeNoise(p).x;
}

FN float noise3(float3 p) {
    float layer = floor(p.y);
    float f = p.y - layer;
    float below = slopeNoise(float2(p.x, p.z) + layer * float2(37.0, 17.0)).x;
    float above = slopeNoise(float2(p.x, p.z) + (layer + 1.0) * float2(37.0, 17.0)).x;
    return mix(below, above, f * f * (3.0 - 2.0 * f));
}

// MARK: - Shared shapes

FN float2 turned(float2 p, float angle) {
    float s = sin(angle);
    float c = cos(angle);
    return float2(p.x * c - p.y * s, p.x * s + p.y * c);
}

FN bool isInTwist(float2 spot, WORLD_ARGS) {
    float2 away = abs(spot - U.twist.xy);
    return U.twist.w > 0.5 && max(away.x, away.y) < 1.5;
}

// The travelling crest of a shockwave: 1 on the crest, 0 away from it.
FN float crest(float2 spot, WORLD_ARGS) {
    if (U.pulse.z < 0.0 || U.pulse.z > 1.6 || U.time.z > 0.5) { return 0.0; }
    float age = U.pulse.z;
    float reach = 7.5 * (1.0 - exp(-age * 1.9));
    float away = (length(spot - U.pulse.xy) - reach) / (0.13 + 0.30 * age);
    return exp(-away * away) * exp(-age * 2.6);
}

// Molten colour from red heat (0) to white heat (1).
FN float3 molten(float heat) {
    float h = max(heat, 0.0);
    return EMBER * (0.30 * h + 1.9 * h * h) + float3(1.6, 0.85, 0.20) * h * h * h * h * h;
}

FN float3 column(float4x4 m, int i) {
    return float3(m[i].x, m[i].y, m[i].z);
}

FN float3 eye(WORLD_ARGS) {
    return column(U.cameraToWorld, 3);
}

// Where the middle of the view meets the ground.
FN float2 focusPoint(WORLD_ARGS) {
    float3 ro = eye(WORLD_PASS);
    float3 back = column(U.cameraToWorld, 2);
    float reach = min(ro.y / max(back.y, 0.05), 60.0);
    return ro.xz - back.xz * reach;
}

// Position on the screen, -1…1, y up.
FN float2 screenPlace(float3 world, WORLD_ARGS) {
    float3 to = world - eye(WORLD_PASS);
    float ahead = max(-dot(to, column(U.cameraToWorld, 2)), 0.01);
    return float2(dot(to, column(U.cameraToWorld, 0)) / U.lens.y, dot(to, column(U.cameraToWorld, 1))) / (ahead * U.lens.x);
}

// MARK: - The field and its edge

// Whether nothing stands here: a pit, or the abyss beyond the edge.
FN bool isVoid(int2 cell, WORLD_ARGS) {
    return U.place3.z > 0.5 && int(CELL_A(cell).x + 0.5) == 4;
}

FN bool isIce(WORLD_ARGS) {
    return U.place3.z > 0.5 && U.place2.x > 0.5 && U.place2.x < 1.5;
}

// Whether the abyss is a surface that mirrors: still water or the sea.
FN bool isWater(WORLD_ARGS) {
    return (U.place2.y > 0.5 && U.place2.y < 1.5) || U.place2.y > 3.5;
}

// How far outside the field's box a point lies.
FN float beyondField(float2 at, WORLD_ARGS) {
    if (U.place3.z < 0.5) { return 99.0; }
    float2 out2 = abs(at - U.place6.xy) - U.place6.zw;
    return max(out2.x, out2.y);
}

FN void nearLip(float2 to, INOUT(float) best, INOUT(float2) way) {
    float away = length(to);
    if (away < best) {
        best = away;
        way = to / max(away, 0.0001);
    }
}

// The nearest edge of the ground from a place in a square, -0.5 to 0.5: x how far, yz which way.
// `mask` holds the neighbours that are missing: E S W N, then SE SW NW NE.
FN float3 lipOf(float2 f, int mask) {
    float best = 9.0;
    float2 way = float2(0.0, 1.0);
    if (mask == 0) { return float3(best, way); }
    float2 low = f + 0.5;
    float2 high = 0.5 - f;
    if ((mask & 1) != 0) { nearLip(float2(high.x, 0.0) + float2(0.0001, 0.0), best, way); }
    if ((mask & 2) != 0) { nearLip(float2(0.0, high.y) + float2(0.0, 0.0001), best, way); }
    if ((mask & 4) != 0) { nearLip(float2(-low.x, 0.0) - float2(0.0001, 0.0), best, way); }
    if ((mask & 8) != 0) { nearLip(float2(0.0, -low.y) - float2(0.0, 0.0001), best, way); }
    if ((mask & 16) != 0) { nearLip(float2(high.x, high.y), best, way); }
    if ((mask & 32) != 0) { nearLip(float2(-low.x, high.y), best, way); }
    if ((mask & 64) != 0) { nearLip(float2(-low.x, -low.y), best, way); }
    if ((mask & 128) != 0) { nearLip(float2(high.x, -low.y), best, way); }
    return float3(best, way);
}

// How much has broken off the lip here.
FN float chipped(float2 p) {
    float big = noise2(p * 2.3 + 40.0);
    return 0.015 + 0.17 * big * big + 0.07 * noise2(p * 9.0) * noise2(p * 3.1);
}

// MARK: - Sky and air

// How far the battle has its own light, 0…1: a pool round the fighters, and dark beyond.
// Increase Contrast keeps the even daylight.
FN float battle(WORLD_ARGS) {
    return clamp(U.hero.w, 0.0, 1.0) * (1.0 - U.access.x);
}

FN float3 sunColor(WORLD_ARGS) {
    // Low and warm in battle, so that lit stone and shadow part in colour too.
    return U.mood.xyz * U.sun.w * mix(float3(1.0), U.place3.z > 0.5 ? float3(1.05, 0.99, 0.92) : float3(1.16, 0.93, 0.70), battle(WORLD_PASS));
}

// The light of the sky, colder in battle.
FN float3 skyTint(WORLD_ARGS) {
    return U.mood2.xyz * mix(float3(1.0), float3(0.66, 0.86, 1.18), battle(WORLD_PASS));
}

// The title's fire: a glow low on the horizon, behind the giant. `soft` 0…1 blurs it.
FN float3 titleFire(float3 d, float soft, WORLD_ARGS) {
    if (U.hero.x <= 0.0 || d.z > -0.05) { return float3(0.0); }
    float2 at = d.xy / -d.z - float2(0.02, 0.075);
    float away = length(at * float2(1.0, 1.35));
    float flicker = 0.94 + 0.06 * sin(U.time.x * 1.9) * sin(U.time.x * 0.7) * (1.0 - U.time.z);
    float core = exp(-away * mix(15.0, 5.0, soft));
    float wide = exp(-away * mix(4.6, 2.2, soft));
    return U.hero.x * flicker * (float3(1.0, 0.27, 0.050) * 1.35 * core + float3(1.0, 0.13, 0.022) * 0.085 * wide);
}

// The colour of thick mist in a direction. The sky fades into it at the horizon.
FN float3 mistColor(float3 d, WORLD_ARGS) {
    float2 toSun = normalize(U.sun.xz + 0.0001);
    float towards = 0.5 + 0.5 * dot(normalize(d.xz + 0.0001), toSun);
    float3 color = (U.mood2.xyz * 0.050 + sunColor(WORLD_PASS) * 0.030 * towards * towards * towards) * (1.0 - 0.55 * battle(WORLD_PASS));
    return color * (1.0 - 0.80 * U.hero.x) + titleFire(d, 0.0, WORLD_PASS);
}

// The painted sky: heavy cloud with one break, turned so that the break lies under the sun.
// `level2` picks a blurred version.
FN float3 skyImage(float3 d, float level2, WORLD_ARGS) {
    float2 ahead = normalize(U.sun.xz + 0.0001);
    float2 flat2 = float2(d.x * ahead.y - d.z * ahead.x, dot(d.xz, ahead));
    float2 uv = float2(ATAN2(-flat2.x, flat2.y) * 0.1591549 + 0.5, acos(clamp(d.y, -1.0, 1.0)) * 0.3183099);
    // The picture repeats sideways only, so keep blurred reads off its top and bottom edges.
    float edge = exp2(level2) / 1024.0;
    uv.y = clamp(uv.y, edge, 1.0 - edge);
#ifdef __METAL_VERSION__
    constexpr sampler skySampler(filter::linear, mip_filter::linear, address::repeat);
    float3 texel = skyMap.sample(skySampler, uv, level(level2)).rgb;
#else
    float3 texel = textureLod(skyMap, uv, level2).rgb;
#endif
    // Stored as a root, to keep the dark clouds smooth. The mood tints it.
    return 10.0 * texel * texel * U.mood2.xyz * float3(2.38, 1.92, 1.47);
}

// Light arriving from a direction. `blur` 0…1 is the roughness of what reflects it.
FN float3 skyLight(float3 d, float blur, WORLD_ARGS) {
    float facing = max(dot(d, U.sun.xyz), 0.0);
    float3 color = skyImage(d, blur * 6.5, WORLD_PASS);
    color += sunColor(WORLD_PASS) * pow(facing, mix(90.0, 3.0, sqrt(blur))) * mix(1.0, 0.06, sqrt(blur));
    color *= 1.0 - 0.90 * U.hero.x;
    color += titleFire(d, blur, WORLD_PASS) * (2.4 - 1.4 * blur);
    // What looks down sees the lit ground.
    float3 below = (U.mood2.xyz * 0.075 + sunColor(WORLD_PASS) * 0.030) * (1.0 - 0.85 * U.hero.x);
    return mix(below, color, smoothstep(-0.25 * blur - 0.02, 0.30 * blur + 0.02, d.y));
}

// While a ring closes, the rest of the board falls dark and grey for half a second.
FN float3 hushed(float3 color, float2 at, WORLD_ARGS) {
    // Before a great blow the surroundings lose their light, so that it looks bright.
    if (U.dim.w > 0.0) { color *= 1.0 - 0.80 * U.dim.w * smoothstep(U.dim.z, U.dim.z + 2.5, length(at - U.dim.xy)); }
    float age = U.capture.w;
    if (age < 0.0 || age > 1.1) { return color; }
    float held = smoothstep(0.0, 0.12, age) * (1.0 - smoothstep(0.5, 1.1, age));
    float outside = held * smoothstep(U.capture.z + 0.5, U.capture.z + 1.7, length(at - U.capture.xy));
    float grey = dot(color, float3(0.25, 0.65, 0.10));
    return mix(color, mix(color, float3(grey), 0.6) * 0.4, outside);
}

// The smoke over the battle, on ground and sky alike. `seen` is the place on the screen.
// Where the field ends, the giant's fire lights the smoke from behind. Above it the smoke closes to near
// black, and the scores stand there.
FN float3 addSmoke(float3 color, float2 seen, WORLD_ARGS) {
    float fight = battle(WORLD_PASS);
    if (fight <= 0.0 || seen.y <= 0.36) { return color; }
    float3 ro = eye(WORLD_PASS);
    float drift = U.time.x * 0.05 * (1.0 - U.time.z);
    // Two layers of the painted cloud. They slide apart as the camera moves, and drift slowly.
    float2 slide = float2(ro.x * 0.030 + drift * 0.10, 0.0);
    float even = 1.0 / max(dot(U.mood2.xyz, float3(0.71, 1.15, 0.15)), 0.05);
    float3 weight = float3(0.3, 0.6, 0.1) * even;
    float back = dot(skyImage(normalize(float3(seen.x * 0.62 + slide.x * 0.4, 1.02 - 0.75 * seen.y, -1.0)), 0.5, WORLD_PASS), weight);
    float near = dot(skyImage(normalize(float3(0.9 - seen.x * 0.42 - slide.x, 0.25 + 0.62 * seen.y, 0.8)), 1.0, WORLD_PASS), weight);
    float lit = smoothstep(0.26, 0.66, back);
    float veil = smoothstep(0.32, 0.72, near);
    float height = seen.y + 0.16 * (veil - 0.5);
    float glow = exp(-(height - 0.66) * (height - 0.66) * 42.0) * (0.55 + 0.45 * exp(-seen.x * seen.x * 1.2));
    // Without a place the giant's fire burns there.
    float3 tint = U.place3.z > 0.5 ? U.place5.rgb : float3(0.23, 0.060, 0.020);
    float3 smoke = (U.place3.z > 0.5 ? tint * 0.045 : float3(0.0085, 0.0040, 0.0030)) + tint * glow * (0.18 + 0.95 * lit) * (1.0 - 0.62 * veil);
    return mix(color, smoke, smoothstep(0.42, 0.76, height) * 0.96 * fight);
}

// The painted clouds seen from above, as a pattern that goes on for ever: 0 thin to 1 thick.
FN float cloudFrom(float2 p, float level2, WORLD_ARGS) {
    // The band with the best clouds, there and back again, so that it has no seam.
    float2 uv = float2(p.x, 0.15 + 0.29 * abs(fract(p.y) * 2.0 - 1.0));
#ifdef __METAL_VERSION__
    constexpr sampler cloudSampler(filter::linear, mip_filter::linear, address::repeat);
    float texel = skyMap.sample(cloudSampler, uv, level(level2)).g;
#else
    float texel = textureLod(skyMap, uv, level2).g;
#endif
    return smoothstep(0.13, 0.40, texel);
}

// Whether a roof hangs over the place and lets light in by one hole: still water under bare stone.
FN bool hasShaft(WORLD_ARGS) {
    return U.place3.z > 0.5 && U.place2.x < 0.5 && int(U.place2.y + 0.5) == 1;
}

// What lies far below the field, seen along a ray that looks down.
FN float3 abyss(float3 ro, float3 d, WORLD_ARGS) {
    float down = max(-d.y, 0.03);
    float still = 1.0 - U.time.z;
    float time = U.time.x * still;
    int kind = int(U.place2.y + 0.5);
    float3 fog = U.place.rgb;
    float2 toSun = normalize(U.sun.xz + 0.0001);
    float2 a = ro.xz + d.xz * (ro.y + U.place.w) / down;
    bool isPlain = U.time.w < 0.5;

    if (kind == 1 || kind == 4) {
        // Still water or a heavy sea. Both hold the sky, and the sea breaks white.
        float rough = kind == 4 ? 1.0 : 0.10;
        float3 swell = slopeNoise(a * float2(0.45, 0.80) + float2(time * 0.10, time * 0.42) * rough);
        float3 chop = isPlain ? float3(0.5, 0.0, 0.0) : slopeNoise(a * float2(1.7, 2.9) + float2(-time * 0.35, time * 0.8) * mix(0.25, 1.0, rough) + swell.x * 1.5);
        float2 slope = (swell.yz * 0.30 + chop.yz * 0.17) * rough + chop.yz * 0.012;
        float fine = 0.0;
        if (kind == 4 && !isPlain) {
            float3 ripple = slopeNoise(a * float2(4.6, 7.8) + chop.yz * 0.35 + float2(time * 0.6, time * 1.5));
            slope += ripple.yz * 0.10;
            fine = ripple.x - 0.5;
        }
        float3 n = normalize(float3(slope.x, 1.0, slope.y));
        float3 bounce = reflect(d, n);
        float facing = clamp(dot(n, -d), 0.0, 1.0);
        float mirror = 0.05 + 0.95 * pow(1.0 - facing, 4.0);
        float3 sky = skyImage(normalize(bounce + float3(a.x, 0.0, a.y) * 0.03), mix(1.0, 3.0, rough), WORLD_PASS);
        float glint = pow(max(dot(bounce, U.sun.xyz), 0.0), mix(500.0, 60.0, rough));
        float3 color = fog * (0.05 + 0.20 * swell.x * swell.x * rough) + sky * mix(mirror * 0.75 + (isIce(WORLD_PASS) ? 0.012 : 0.05), mirror * 0.95 + 0.022, rough) + sunColor(WORLD_PASS) * glint * mix(0.6, 0.30, rough);
        // The low sun lays a path on the water.
        color += sunColor(WORLD_PASS) * fog * 0.05 * smoothstep(-6.0, 14.0, dot(a, toSun)) * (0.3 + 1.4 * smoothstep(0.45, 0.8, chop.x) * rough);
        if (hasShaft(WORLD_PASS)) {
            // The shaft goes on into the water.
            float2 across = a - float2(U.place6.x + 0.4, U.place6.y - 0.8);
            color += sunColor(WORLD_PASS) * fog * 0.55 * smoothstep(5.0, 0.5, length(across));
        }
        if (kind == 4) {
            float lace = cloudFrom(a * float2(0.09, 0.15) + swell.yz * 0.05 + float2(0.0, time * 0.012), 0.0, WORLD_PASS);
            // White along the crests, torn into lace, with old foam trailing behind.
            float top = swell.x * 0.66 + chop.x * 0.34 + fine * 0.14;
            float foam = smoothstep(0.60, 0.80, top) * (0.35 + 0.65 * smoothstep(0.30, 0.62, lace + fine * 0.5));
            foam = max(foam, 0.40 * smoothstep(0.62, 0.92, lace + fine * 0.45) * smoothstep(0.30, 0.60, top));
            // It breaks against whatever stands in it.
            float near = 1.0;
            for (int i = 0; i < 9; i++) {
                int2 cell = int2(floor(a + 0.5)) + int2(i % 3 - 1, i / 3 - 1);
                if (isVoid(cell, WORLD_PASS)) { continue; }
                near = min(near, length(max(abs(a - float2(cell)) - 0.5, float2(0.0))));
            }
            foam = max(foam, smoothstep(0.55 + 0.25 * sin(time * 0.9 + a.x), 0.0, near + 0.35 * (1.0 - lace) - 0.12 * chop.x + 0.30 * fine));
            color = mix(color, fog * 1.10, foam * 0.70);
        }
        return color;
    }

    if (kind == 3) {
        // A bed of embers under dark smoke: plates of crust, and the fire between them.
        float2 q = a * 1.15 + (float2(noise2(a * 1.1), noise2(a * 1.3 + 30.0)) - 0.5) * 1.1 + (float2(noise2(a * 4.1), noise2(a * 4.7 + 9.0)) - 0.5) * 0.34;
        float2 base = floor(q);
        float first = 9.0;
        float second = 9.0;
        for (int i = 0; i < 9; i++) {
            float2 id = base + float2(float(i % 3 - 1), float(i / 3 - 1));
            float away = length(id + 0.15 + 0.7 * hash2(id) - q);
            if (away < first) {
                second = first;
                first = away;
            } else {
                second = min(second, away);
            }
        }
        float flow = noise2(a * 0.30 + float2(time * 0.05, 3.0));
        // Dying coals: mostly dark crust. What still glows lies here and there, and well away from the field.
        float away2 = smoothstep(2.0, 9.0, beyondField(a, WORLD_PASS));
        float awake = smoothstep(0.52, 0.84, noise2(a * 0.42 + float2(7.0, time * 0.05)) * 0.6 + flow * 0.4) * mix(0.25, 1.0, away2);
        float split = second - first;
        float heat = (0.55 * smoothstep(0.30, 0.0, split) + 0.45 * smoothstep(0.10, 0.0, split)) * awake * (0.35 + 0.90 * noise2(a * 3.3 + 5.0));
        float smoke = cloudFrom(a * float2(0.046, 0.125) + float2(time * 0.005, 0.0), 0.5, WORLD_PASS) * 0.95 + 0.45 * noise2(a * 0.35 - time * 0.08);
        float3 color = EMBER * (0.42 * heat + 0.75 * heat * heat) + U.place4.rgb * 0.040 * awake + fog * 0.05 * (0.6 + 0.8 * noise2(a * 2.6));
        return mix(color, fog * (0.08 + 0.35 * awake + 0.30 * flow), clamp(smoke, 0.0, 0.94));
    }

    // Fog or storm cloud, in two layers that slide apart as the camera moves.
    float pace = kind == 2 ? 0.012 : 0.004;
    float2 scale = kind == 2 ? float2(0.062, 0.170) : float2(0.046, 0.125);
    float2 drift = float2(time * pace, time * pace * 0.35);
    float wide = noise2(a * 0.16 + drift * 6.0);
    float thick = cloudFrom(a * scale + drift + 0.10 * wide, 0.5, WORLD_PASS) * 0.55 + wide * 0.62;
    float cover = smoothstep(0.26, 0.80, thick);
    // Brighter where the cloud thins towards the sun.
    float thinner = cloudFrom((a + toSun * 0.9) * scale + drift + 0.10 * wide, 1.0, WORLD_PASS) * 0.55 + noise2((a + toSun * 0.9) * 0.16 + drift * 6.0) * 0.62;
    float crestLight = clamp((thick - thinner) * 3.2 + 0.42, 0.0, 1.0);
    float deep = 0.4;
    if (!isPlain) {
        float2 b = ro.xz + d.xz * (ro.y + U.place.w * 2.2) / down;
        deep = smoothstep(0.30, 0.85, cloudFrom(b * scale * 0.55 - drift + 0.37, 1.0, WORLD_PASS) * 0.6 + noise2(b * 0.09 - drift * 3.0) * 0.5);
    }
    float lit = smoothstep(-16.0, 20.0, dot(a, toSun));
    float3 color = mix(fog * (0.10 + 0.42 * deep), fog * (0.22 + 0.98 * crestLight), cover * 0.90) * (0.34 + 1.0 * lit);
    // The low sun gilds the crests on its own side.
    color += sunColor(WORLD_PASS) * fog * 0.16 * cover * crestLight * crestLight * lit;
    // Far off it lies in its own haze, or it would outshine the field.
    color *= mix(1.0, 0.55, smoothstep(14.0, 45.0, length(a - ro.xz)));
    if (kind == 2 && U.place4.w > 0.0) {
        // Lightning, somewhere inside the cloud.
        float2 at = U.place6.xy + float2(sin(U.time.x * 0.37) * 5.0, cos(U.time.x * 0.23) * 7.0);
        float away = length(a - at);
        color += float3(0.62, 0.74, 1.0) * U.place4.w * (0.10 + 1.3 * exp(-away * 0.30)) * (0.25 + 1.1 * (1.0 - cover) + 0.6 * crestLight);
    }
    return color;
}

// How much light hangs in the air along a ray, up to `reach`.
FN float shaftAlong(float3 ro, float3 d, float reach, WORLD_ARGS) {
    float3 l = U.sun.xyz;
    float3 from = ro - float3(U.place6.x + 0.4, 0.0, U.place6.y - 0.8);
    float along = dot(d, l);
    float bend = max(1.0 - along * along, 0.05);
    // Where the ray passes closest to the middle of the beam.
    float t = clamp((along * dot(from, l) - dot(from, d)) / bend, 0.0, reach);
    float3 off = from + d * t;
    off -= l * dot(off, l);
    float away = length(off);
    float2 across = float2(off.x, off.z);
    float streaks = 0.65 + 0.70 * noise2(across * 1.9 + 7.0 + U.time.x * 0.03 * (1.0 - U.time.z));
    return smoothstep(3.0, 0.4, away) * streaks * smoothstep(0.0, 4.0, reach - t + 2.0) / sqrt(bend);
}

// Between the map and a match a cloud passes close before the camera, while `place3.z` runs from 1 to 2. It is dark
// and takes the colour of the place, but where it is thickest it has one colour everywhere, so the place behind it can change unseen.
FN float3 passingFog(WORLD_ARGS) {
    return mix(U.place.rgb * 0.13 + 0.006, float3(0.034, 0.038, 0.044), smoothstep(1.55, 1.95, U.place3.z));
}

FN float passing(float2 seen, WORLD_ARGS) {
    float share = clamp(U.place3.z - 1.0, 0.0, 1.0);
    if (share <= 0.0) { return 0.0; }
    float2 p = seen * float2(1.1, 1.7) + float2(U.time.x * 0.25, share * 0.9);
    float puff = noise2(p) * 0.62 + noise2(p * 2.3 + 11.0) * 0.38;
    return smoothstep(0.0, 0.42, share * 1.42 - puff);
}

FN float3 addAir(float3 color, float3 world, WORLD_ARGS) {
    float3 ro = eye(WORLD_PASS);
    float3 to = world - ro;
    float distance2 = length(to);
    float3 d = to / distance2;
    float thick = U.mood.w * (1.0 - 0.5 * U.access.x);
    float drift = U.time.x * 0.05 * (1.0 - U.time.z);
    float bank = noise2(world.xz * 0.21 + float2(drift, drift * 0.4)) * 0.62
        + noise2(world.xz * 0.63 - float2(drift * 1.3, 0.0)) * 0.38;
    float3 mist = mistColor(d, WORLD_PASS);

    // Ground mist hangs below the knees, thicker in some places than others.
    float low = (world.y < -0.02 && U.place3.z > 0.5 ? 0.0 : 1.0) * exp(-max(world.y, 0.0) * 4.0) * smoothstep(0.45, 0.85, bank) * 0.30 * thick;
    // Distance beyond the middle of the view.
    float focus = min(ro.y / max(column(U.cameraToWorld, 2).y, 0.05), 60.0);
    float far = max(distance2 - focus * mix(1.12, 0.10, U.hero.x), 0.0);
    float haze = 1.0 - exp(-far * mix(0.050, 0.011, U.hero.x) * thick);
    // On the title screen the giant stands dark before the fire, with its feet lost in the glow.
    float above = U.hero.x * smoothstep(0.1, 2.6, world.y);
    float below = U.hero.x * (1.0 - smoothstep(0.0, 4.2, world.y)) * smoothstep(9.0, 30.0, distance2) * mix(0.55, 1.0, bank);
    color = mix(color, mist * (1.0 - 0.85 * above), clamp(low + haze + below * 0.9, 0.0, 0.985));

    if (U.place3.z > 0.5) {
        if (world.y < -0.02) {
            if (isIce(WORLD_PASS)) {
                // Black water swallows the red first.
                color = color * exp(float3(0.30, 0.20, 0.16) * world.y) * float3(1.15, 1.10, 1.15) + U.place.rgb * 0.05;
            } else if (!isWater(WORLD_PASS)) {
                // Everything that hangs down fades into the abyss.
                color = mix(color, abyss(ro, d, WORLD_PASS), 1.0 - exp((world.y + 0.02) * 2.0 / max(U.place.w, 0.5)));
            }
        }
        if (hasShaft(WORLD_PASS)) { color += sunColor(WORLD_PASS) * 0.020 * shaftAlong(ro, d, distance2, WORLD_PASS); }
    }

    // The edges of the view sink into still darkness.
    float2 place = abs(screenPlace(world, WORLD_PASS)) * float2(0.88, 0.93);
    place *= place;
    float edge = sqrt(sqrt(place.x * place.x + place.y * place.y)) + 0.16 * (noise2(world.xz * 0.35) - 0.5);
    // In battle the pool of light does that work, and the grid stays readable to the edge.
    float fight = battle(WORLD_PASS);
    color = mix(color, mist * 0.20, clamp(smoothstep(0.70, 1.16, edge) * 0.90, 0.0, 1.0) * (1.0 - 0.8 * U.hero.x) * (1.0 - 0.80 * fight));
    // When a match opens, the horizon is still in view: the last of the ground takes the colour of the mist there.
    float last = smoothstep(-0.14, -0.015, d.y) * (1.0 - smoothstep(0.0, 0.5, world.y)) * smoothstep(0.0, 0.2, fight);
    color = mix(color, mist, last);
    // On the winning screen the smoke stays behind the fighters and off the last ring.
    float clear2 = max(smoothstep(0.02, 0.15, world.y), 1.0 - smoothstep(U.capture.z + 0.6, U.capture.z + 2.2, length(world.xz - U.capture.xy)));
    // Smoke rises behind the field, never over what stands on it.
    color = mix(addSmoke(color, screenPlace(world, WORLD_PASS), WORLD_PASS), color, max(0.9 * U.access.w * clear2, 1.0 - smoothstep(0.0, 1.5, beyondField(world.xz, WORLD_PASS))));
    return mix(hushed(color, world.xz, WORLD_PASS), passingFog(WORLD_PASS), passing(screenPlace(world, WORLD_PASS), WORLD_PASS));
}

FN float3 shadeSky(float2 pixel, WORLD_ARGS) {
    float2 ndc = (pixel / U.lens.zw * 2.0 - 1.0) * float2(1.0, -1.0);
    float3 d = normalize(column(U.cameraToWorld, 0) * ndc.x * U.lens.x * U.lens.y
        + column(U.cameraToWorld, 1) * ndc.y * U.lens.x - column(U.cameraToWorld, 2));
    if (U.place3.z > 0.5 && d.y < -0.03) {
        float3 ro = eye(WORLD_PASS);
        float2 floor2 = ro.xz - d.xz * ro.y / d.y;
        // Where the floor covers this for certain, nothing needs to be worked out. Lips are chipped up to a quarter of a square.
        if (!isIce(WORLD_PASS) && !isVoid(int2(floor(floor2 + float2(0.24, 0.24))), WORLD_PASS) && !isVoid(int2(floor(floor2 + float2(0.76, 0.24))), WORLD_PASS)
            && !isVoid(int2(floor(floor2 + float2(0.24, 0.76))), WORLD_PASS) && !isVoid(int2(floor(floor2 + float2(0.76, 0.76))), WORLD_PASS)) { return float3(0.0); }
        float3 deep = abyss(ro, d, WORLD_PASS);
        if (hasShaft(WORLD_PASS)) { deep += sunColor(WORLD_PASS) * 0.020 * shaftAlong(ro, d, (ro.y + U.place.w) / -d.y, WORLD_PASS); }
        // Towards the horizon it sinks into the mist. In the menus the camera looks along it, and it keeps still and dark.
        deep = mix(deep * (1.0 - 0.85 * U.hero.x), mistColor(d, WORLD_PASS), smoothstep(mix(-0.30, -0.42, U.hero.x), -0.04, d.y));
        return mix(hushed(addSmoke(deep, ndc, WORLD_PASS), float2(99.0), WORLD_PASS), passingFog(WORLD_PASS), passing(ndc, WORLD_PASS));
    }
    float3 cloud = skyImage(d, 0.0, WORLD_PASS);
    float thick = dot(cloud, float3(0.3, 0.6, 0.1));
    // On the title screen only the undersides over the fire can be seen.
    float relief = thick * thick * 2.2;
    float3 lit = cloud * 0.035 + float3(1.0, 0.17, 0.030) * relief * exp(-length(d.xy - float2(0.02, 0.10)) * 7.0);
    float3 color = mix(cloud * 0.45, lit, U.hero.x);
    float horizon = exp(-max(d.y, 0.0) * mix(7.0, 13.0, U.hero.x));
    color = mix(color, mistColor(d, WORLD_PASS), clamp(horizon, 0.0, 1.0));
    return mix(addSmoke(color, ndc, WORLD_PASS), passingFog(WORLD_PASS), passing(ndc, WORLD_PASS));
}

// MARK: - Light

// How much sun reaches a point, from the shadow map.
FN float sunShadow(float3 world, float3 n, WORLD_ARGS) {
    float4 h = U.shadowMatrix * float4(world + n * 0.014 + U.sun.xyz * 0.006, 1.0);
    float3 p = float3(h.x * 0.5 + 0.5, 0.5 - h.y * 0.5, h.z - 0.0003);
    if (p.x <= 0.0 || p.x >= 1.0 || p.y <= 0.0 || p.y >= 1.0 || p.z >= 1.0) { return 1.0; }
    if (U.time.w < 0.5) { return SHADOW(p); }
    // A spiral of taps, turned differently at each point so that the steps blur away.
    int taps = U.time.w > 1.5 ? 10 : 6;
    float angle = hash1(world.xz * 173.0 + world.y * 91.0) * 6.2831853;
    // The same softness on the ground at every zoom, but never less than the map can show.
    float3 rx = float3(U.shadowMatrix[0].x, U.shadowMatrix[1].x, U.shadowMatrix[2].x);
    float3 ry = float3(U.shadowMatrix[0].y, U.shadowMatrix[1].y, U.shadowMatrix[2].y);
    float3 rz = float3(U.shadowMatrix[0].z, U.shadowMatrix[1].z, U.shadowMatrix[2].z);
    float2 reach = max(float2(length(rx), length(ry)) * 0.016, float2(0.0006));
    // Each tap compares with the surface's own plane there, so that a tilted face doesn't shade itself.
    float2 rise = float2(2.0 * dot(n, rx) / dot(rx, rx), -2.0 * dot(n, ry) / dot(ry, ry))
        * length(rz) / max(dot(n, U.sun.xyz), 0.2);
    float light = 0.0;
    for (int i = 0; i < taps; i++) {
        float radius = sqrt((float(i) + 0.5) / float(taps));
        float turn = angle + float(i) * 2.3999632;
        float2 tap = float2(cos(turn), sin(turn)) * radius * reach;
        light += SHADOW(p + float3(tap, clamp(dot(rise, tap), -0.004, 0.004)));
    }
    return light / float(taps);
}

// Light from the effects at a spot in the air, from every side. `soft` keeps what is close to a lamp from burning out.
FN float3 fxLamp(float3 p, float4 lamp, float4 tint, float soft) {
    float3 to = lamp.xyz - p;
    float squared = dot(to, to);
    float window = clamp(1.0 - squared / max(lamp.w * lamp.w, 0.001), 0.0, 1.0);
    return tint.rgb * window * window / (squared + soft);
}

FN float3 fxLamps(float3 p, WORLD_ARGS) {
    float3 light = float3(0.0);
    if (U.lamp0.w <= 0.0) { return light; }
    light += fxLamp(p, U.lamp0, U.tint0, 1.10);
    if (U.lamp1.w <= 0.0) { return light; }
    light += fxLamp(p, U.lamp1, U.tint1, 1.10);
    if (U.lamp2.w <= 0.0) { return light; }
    light += fxLamp(p, U.lamp2, U.tint2, 1.10) + fxLamp(p, U.lamp3, U.tint3, 1.10);
    if (U.lamp4.w <= 0.0) { return light; }
    return light + fxLamp(p, U.lamp4, U.tint4, 1.10) + fxLamp(p, U.lamp5, U.tint5, 1.10);
}

// The same on a surface. It wraps a little round the edge, as the light of a cloud of fire would.
FN float3 fxLampOn(float3 p, float3 n, float4 lamp, float4 tint) {
    float3 to = lamp.xyz - p;
    return fxLamp(p, lamp, tint, 0.30) * clamp(dot(n, to) / sqrt(dot(to, to) + 0.001) * 0.85 + 0.15, 0.0, 1.0);
}

FN float3 fxLampsOn(float3 p, float3 n, WORLD_ARGS) {
    float3 light = float3(0.0);
    if (U.lamp0.w <= 0.0) { return light; }
    light += fxLampOn(p, n, U.lamp0, U.tint0);
    if (U.lamp1.w <= 0.0) { return light; }
    light += fxLampOn(p, n, U.lamp1, U.tint1);
    if (U.lamp2.w <= 0.0) { return light; }
    light += fxLampOn(p, n, U.lamp2, U.tint2) + fxLampOn(p, n, U.lamp3, U.tint3);
    if (U.lamp4.w <= 0.0) { return light; }
    return light + fxLampOn(p, n, U.lamp4, U.tint4) + fxLampOn(p, n, U.lamp5, U.tint5);
}

// Light from the fighters on the nine nearest squares, and how much of the sky they
// hide. `own` is left out: a fighter doesn't light itself.
FN float3 nearbyLight(float3 p, float3 n, int2 own, OUT(float) open, WORLD_ARGS) {
    int2 middle = int2(floor(p.xz + 0.5));
    float3 light = float3(0.0);
    open = 1.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            int2 cell = middle + int2(x, y);
            if (cell.x == own.x && cell.y == own.y) { continue; }
            float4 a = CELL_A(cell);
            int kind = int(a.x + 0.5);
            if (kind == 0 || kind == 4) { continue; }
            float2 flat2 = float2(cell) - p.xz;
            float away = length(flat2);
            // Reaches zero before the next square out would come into play.
            float window = clamp(1.0 - away * away / 2.25, 0.0, 1.0);
            window *= window;
            open *= 1.0 - (kind == 3 ? 0.70 : 0.52) * a.y * exp(-max(away - 0.10, 0.0) * 4.5) * window * exp(-p.y * 2.0);
            if (kind == 3) { continue; }
            if (kind == 5) {
                // The gold in the fallen lights only his own slab.
                light += float3(1.0, 0.60, 0.20) * a.y * window * (0.10 + 0.25 * a.w) * exp(-max(p.y, 0.0) * 2.0);
                continue;
            }
            float living = a.y * (1.0 - a.z);
            float4 b = CELL_B(cell);
            living *= 1.0 + min(b.z, 0.0);
            float flash = b.y * (1.0 - 0.65 * U.access.z);
            if (a.z > 0.0 && p.y > 0.02) {
                // Taken ground shines up at whoever stands round it, in the light of its new owner.
                float3 to = float3(flat2.x, 0.05 - p.y, flat2.y);
                float squared = dot(to, to);
                float facing = clamp(dot(n, to) / sqrt(squared + 0.001) + 0.15, 0.0, 1.0);
                light += (kind == 2 ? CORONA * 0.34 : EMBER * 0.50) * a.y * a.z * (1.0 - a.w) * window * facing / (squared + 0.35);
            }
            if (kind == 2) {
                float3 to = float3(flat2.x, 0.55 - p.y, flat2.y);
                float squared = dot(to, to);
                float facing = clamp(dot(n, to) / sqrt(squared + 0.001) + 0.20, 0.0, 1.0);
                float breath = 0.90 + 0.10 * sin(U.time.x * 1.7 + hash1(float2(cell)) * 40.0) * (1.0 - U.time.z);
                light += EMBER * float3(1.0, 1.25, 1.2) * living * breath * window * facing * 0.42 * (1.0 + 3.0 * flash) / (squared + 0.10);
            } else {
                // The ring lies on the ground: its light hugs the feet.
                float gap = abs(away - 0.41);
                light += CORONA * living * window * (0.34 + 1.4 * flash) * exp(-gap * 6.0) * exp(-max(p.y, 0.0) * 3.5) * (1.0 - 0.4 * n.y * step(0.05, p.y));
            }
        }
    }
    float fight = battle(WORLD_PASS);
    if (fight > 0.0) {
        // The fire beyond the top of the view catches every edge that faces it.
        light += fight * (U.place3.z > 0.5 ? U.place5.rgb * 1.9 : float3(1.0, 0.24, 0.055) * 0.42) * clamp(dot(n, float3(0.0, 0.12, -0.99)), 0.0, 1.0);
    }
    if (U.hero.x > 0.0) {
        // The fire stands behind the giant, so whoever faces it is a dark shape with a burning edge.
        float3 to = float3(0.6, 4.2, -34.0) - p;
        light += U.hero.x * float3(1.0, 0.33, 0.085) * 1.5 * clamp(dot(n, normalize(to)) + 0.04, 0.0, 1.0);
    }
    return light + fxLampsOn(p, n, WORLD_PASS);
}

// How much of the battle's light reaches a point: 1 near the fighters, 0 six squares away.
// On a crowded field it draws in towards the middle, or it would light everything alike.
FN float battlePool(float2 at, WORLD_ARGS) {
    float2 beyond = max(abs(at - U.pool.xy) - U.pool.zw * 0.45, float2(0.0));
    return 1.0 - smoothstep(1.0, 6.5, length(beyond) + 1.6 * (noise2(at * 0.45 + 60.0) - 0.5));
}

// The sun comes through gaps in the cloud: broad pools of light on the field.
FN float sunPool(float2 at, WORLD_ARGS) {
    float drift = U.time.x * 0.03 * (1.0 - U.time.z);
    float2 beam = normalize(float2(-U.sun.z, U.sun.x) + 0.0001);
    // Stretched along the light, so the pools read as shafts.
    float2 p = float2(dot(at, beam) * 0.26 + drift + 2.2, dot(at, float2(beam.y, -beam.x)) * 0.085 + 0.4);
    if (hasShaft(WORLD_PASS)) {
        // Light falls through the broken roof in one place.
        float2 across = at - float2(U.place6.x + 0.4, U.place6.y - 0.8);
        float away = length(across) + 1.1 * (noise2(at * 0.9 + 3.0) - 0.5);
        return mix(0.06, 1.7, smoothstep(3.0, 1.0, away));
    }
    float gap = noise2(p) * 0.78 + noise2(p * 2.7 + 4.0) * 0.22;
    return mix(0.30, 1.45, smoothstep(0.34, 0.66, gap)) * (1.0 - U.hero.x) + U.hero.x;
}

struct Surface {
    float3 albedo;
    float3 normal;
    float rough;
    float metal;
    float occlusion;
    // Extra soft light from the viewer's side, so that faces show against the low sun.
    float front;
    float3 emission;
};

// One surface under the sun, the sky and the light of the fighters.
FN float3 lightSurface(Surface s, float3 world, float shadow, float3 local, WORLD_ARGS) {
    float3 v = normalize(eye(WORLD_PASS) - world);
    float3 l = U.sun.xyz;
    float3 h = normalize(l + v);
    float nv = clamp(abs(dot(s.normal, v)), 0.02, 1.0);
    float nl = clamp(dot(s.normal, l), 0.0, 1.0);
    float nh = clamp(dot(s.normal, h), 0.0, 1.0);
    float vh = clamp(dot(v, h), 0.0, 1.0);
    float rough = clamp(s.rough, 0.06, 1.0);
    float a = rough * rough;
    float a2 = a * a;

    float3 base = s.albedo * (1.0 - s.metal);
    float3 f0 = mix(float3(0.04), s.albedo, s.metal);
    float spread = nh * nh * (a2 - 1.0) + 1.0;
    float shine = a2 / (spread * spread);
    float k = a * 0.5 + 0.0001;
    float visible = 0.25 / ((nl * (1.0 - k) + k) * (nv * (1.0 - k) + k));
    float edge = 1.0 - vh;
    float3 fresnel = f0 + (float3(1.0) - f0) * edge * edge * edge * edge * edge;
    float fight = battle(WORLD_PASS);
    float pool = battlePool(world.xz, WORLD_PASS);
    float gaps = sunPool(world.xz, WORLD_PASS);
    // The gaps in the cloud only stir the pool. A flare lifts it for a moment.
    float beam = mix(gaps, (0.50 + 0.50 * gaps) * mix(0.24, 0.92 + 0.8 * max(U.hero.w - 1.0, 0.0), pool), fight);
    if (hasShaft(WORLD_PASS)) { beam = gaps; }
    float dusk = mix(1.0, mix(0.56, 0.66, pool), fight);
    float3 sun = sunColor(WORLD_PASS) * nl * shadow * beam;
    // Seen from low down, on the title and the winning screen, wet stone in line with the sun would outshine
    // everyone standing on it.
    float most = mix(40.0, mix(1.5, 0.45, U.access.w), max(U.hero.x, U.access.w) * (1.0 - s.metal));
    float3 color = sun * (base + min(shine * visible, most) * fresnel);

    // Sky: a wide soft light from above, and its reflection.
    float3 fill = (skyTint(WORLD_PASS) * (0.40 + 0.34 * s.normal.y) + sunColor(WORLD_PASS) * 0.030) * (1.0 - 0.92 * U.hero.x);
    fill += mix(skyTint(WORLD_PASS) * 0.75 + U.mood.xyz * 0.25, U.mood.xyz * 0.62, 0.6 * fight) * s.front * nv * (1.0 - 0.96 * U.hero.x);
    if (U.place3.z > 0.5 && U.place2.z + U.place4.w > 0.0) {
        // Light from the abyss finds undersides, and whatever hangs over the edge.
        float under = 0.5 - 0.5 * s.normal.y;
        fill += (U.place4.rgb * U.place2.z + float3(0.62, 0.74, 1.0) * 0.55 * U.place4.w) * under * (world.y < -0.02 ? 1.6 : 0.8 * exp(-world.y * 1.2));
    }
    color += (base + f0 * 0.22 * s.metal) * fill * s.occlusion * dusk;
    float4 r = rough * float4(-1.0, -0.0275, -0.572, 0.022) + float4(1.0, 0.0425, 1.04, -0.04);
    float bent = min(r.x * r.x, exp2(-9.28 * nv)) * r.x + r.y;
    float3 mirror = f0 * (-1.04 * bent + r.z) + (1.04 * bent + r.w);
    color += skyLight(reflect(-v, s.normal), rough, WORLD_PASS) * mirror * s.occlusion * s.occlusion * dusk;

    // The title's fire stands where its sun is, so the one shadow serves both.
    local *= mix(1.0, 0.25 + 0.75 * shadow, U.hero.x);
    color += (base + f0 * 0.5) * local * mix(1.0, s.occlusion, 0.6);
    return color + s.emission;
}

// MARK: - Fighters: vertices

FN float3 unpackOctahedral(float2 e) {
    float3 n = float3(e, 1.0 - abs(e.x) - abs(e.y));
    float t = max(-n.z, 0.0);
    n.x += n.x >= 0.0 ? -t : t;
    n.y += n.y >= 0.0 ? -t : t;
    return normalize(n);
}

FN UnitPoint placeModel(float3 p, float3 n, float3 t, float side, float2 uv, float4 place, float4 pose,
                        float4 state, float4 look, WORLD_ARGS) {
    // The turn takes +z to (sin t, cos t).
    float s = sin(place.w);
    float c = cos(place.w);
    UnitPoint point;
    point.local = p;
    float3 q = p * pose.w;
    point.world = float3(q.x * c + q.z * s + place.x, q.y + place.y, q.z * c - q.x * s + place.z);
    point.normal = float3(n.x * c + n.z * s, n.y, n.z * c - n.x * s);
    point.tangent = float4(t.x * c + t.z * s, t.y, t.z * c - t.x * s, side);
    point.uv = uv;
    point.state = state;
    point.look = look;
    point.clip = U.viewProjection * float4(point.world, 1.0);
    float open;
    // Seen from the edge of its own square, so light comes from the right side.
    float3 from = float3(place.x + clamp(point.world.x - place.x, -0.45, 0.45), point.world.y,
                         place.z + clamp(point.world.z - place.z, -0.45, 0.45));
    point.glow = nearbyLight(from, point.normal, int2(floor(place.xz + 0.5)), open, WORLD_PASS);
    return point;
}

// Adds one pose, at a fractional row of SKIN, to the rows of a blended 3×4 matrix.
FN void addPose(int4 bones, float4 weights, float row, float share, INOUT(float4) x, INOUT(float4) y, INOUT(float4) z,
                SKIN_ARGS) {
    int first = int(row);
    float part = row - float(first);
    for (int i = 0; i < 4; i++) {
        float weight = weights[i] * share;
        if (weight < 0.002) { continue; }
        int at = bones[i] * 3;
        float early = weight * (1.0 - part);
        x += SKIN(int2(at, first)) * early;
        y += SKIN(int2(at + 1, first)) * early;
        z += SKIN(int2(at + 2, first)) * early;
        if (part > 0.01) {
            float late = weight * part;
            x += SKIN(int2(at, first + 1)) * late;
            y += SKIN(int2(at + 1, first + 1)) * late;
            z += SKIN(int2(at + 2, first + 1)) * late;
        }
    }
}

FN float tangentSide(float2 packed) {
    return (int(floor(packed.y * 32767.0 + 0.5)) & 1) == 1 ? -1.0 : 1.0;
}

FN UnitPoint skinUnit(float3 position, float2 normal, float2 tangent, float2 uv, int4 bones, float4 weights,
                      float4 place, float4 pose, float4 state, float4 look, SKIN_ARGS) {
    float4 x = float4(0.0);
    float4 y = float4(0.0);
    float4 z = float4(0.0);
    addPose(bones, weights, pose.x, pose.z, x, y, z, SKIN_PASS);
    if (pose.z < 0.999) { addPose(bones, weights, pose.y, 1.0 - pose.z, x, y, z, SKIN_PASS); }
    float4 p = float4(position, 1.0);
    float3 n = unpackOctahedral(normal);
    float3 t = unpackOctahedral(tangent);
    return placeModel(float3(dot(x, p), dot(y, p), dot(z, p)),
                      normalize(float3(dot(x.xyz, n), dot(y.xyz, n), dot(z.xyz, n))),
                      normalize(float3(dot(x.xyz, t), dot(y.xyz, t), dot(z.xyz, t))),
                      tangentSide(tangent), uv, place, pose, state, look, WORLD_PASS);
}

FN float3 tumbled(float3 p, float2 angles) {
    float s = sin(angles.x);
    float c = cos(angles.x);
    float3 q = float3(p.x, p.y * c - p.z * s, p.z * c + p.y * s);
    s = sin(angles.y);
    c = cos(angles.y);
    return float3(q.x * c - q.y * s, q.y * c + q.x * s, q.z);
}

FN UnitPoint placeProp(float3 position, float2 normal, float2 tangent, float2 uv, float4 place, float4 pose,
                       float4 state, float4 look, WORLD_ARGS) {
    float3 p = position;
    float3 n = unpackOctahedral(normal);
    float3 t = unpackOctahedral(tangent);
    if (pose.w < 0.0) {
        // A mirror image in still water: a negative size turns it inside out.
        n = -n;
        t = -t;
    }
    if (pose.x != 0.0 || pose.y != 0.0) {
        // Flying pieces tumble: round their own x, then round their own z.
        p = tumbled(p, pose.xy);
        n = tumbled(n, pose.xy);
        t = tumbled(t, pose.xy);
    }
    return placeModel(p, n, t, tangentSide(tangent), uv, place, pose, state, look, WORLD_PASS);
}

FN float4 shadowPoint(float3 world, WORLD_ARGS) {
    return U.shadowMatrix * float4(world, 1.0);
}

// MARK: - Fighters: shading

// How far a point is from the hem of what has crumbled: below 0 it is gone. Heads go first, in flakes.
FN float unitMargin(UnitPoint p) {
    float grain = noise3(p.local * 9.0 + p.look.y * 20.0) * 0.42 + noise3(p.local * 27.0 + p.look.y * 7.0) * 0.16
        + clamp(p.local.y / 1.2, 0.0, 1.0) * 0.42;
    return p.state.w * 1.12 - 0.06 - grain;
}

// 0 where a fighter has not arrived yet or has already crumbled.
FN float unitCoverage(UnitPoint p) {
    return clamp(unitMargin(p) * 9.0 + 0.5, 0.0, 1.0);
}

// Thin lines where two halves of a noise meet: cracks through a body.
FN float veins(float3 p) {
    // The finer noise breaks the lines of the coarse one, as stone would, and adds side cracks close to them.
    float fine = noise3(p * 24.0) - 0.5;
    float coarse = abs(noise3(p * 8.0) - 0.5 + fine * 0.30);
    float side = smoothstep(0.050, 0.010, abs(fine)) * smoothstep(0.16, 0.04, coarse);
    return max(smoothstep(0.034, 0.006, coarse), 0.55 * side);
}

FN float3 mapNormal(UnitPoint p, float3 texel) {
    float3 n = normalize(p.normal);
    float3 t = normalize(p.tangent.xyz - n * dot(n, p.tangent.xyz));
    float3 b = cross(n, t) * p.tangent.w;
    float2 d = texel.xy * 2.0 - 1.0;
    float up = sqrt(max(1.0 - dot(d, d), 0.02));
    return normalize(t * d.x + b * d.y + n * up);
}

FN float4 shadeUnit(UnitPoint p, SURFACE_ARGS) {
    float4 color = SAMPLE(colorMap, p.uv);
    float3 orm = SAMPLE(ormMap, p.uv).xyz;
    float3 v = normalize(eye(WORLD_PASS) - p.world);
    bool isVigil = p.look.x < 1.5;
    float flash = p.look.z * (1.0 - 0.65 * U.access.z);
    float still = 1.0 - U.time.z;
    // Below zero on the winning screen: whoever isn't in the last ring sinks into the dark.
    float bright = max(p.look.w, 0.0);
    float sunk = max(-p.look.w, 0.0);

    Surface s;
    s.normal = mapNormal(p, SAMPLE(normalMap, p.uv).xyz);
    s.albedo = color.rgb;
    // Baked at rest, so parts that touched then would stay black once the arms move.
    s.occlusion = (0.30 + 0.70 * orm.x) * (0.45 + 0.55 * smoothstep(-0.05, 0.40, p.local.y));
    s.rough = orm.y;
    s.metal = orm.z;
    s.front = 0.85;
    // In the battle's low light the soldiers are the first thing to see.
    if (isVigil) { s.front += 1.05 * battle(WORLD_PASS); }
    s.emission = float3(0.0);

    // Stone climbs from the feet behind a bright front.
    float grain = noise3(p.local * 7.0 + p.look.y * 30.0);
    // A lord in the menus can stay half stone. Then nothing moves or burns: rock fades raggedly into flesh.
    float resting = (1.0 - clamp(U.hero.w, 0.0, 1.0)) * step(p.state.x, 0.999);
    float height = p.state.x * 1.62 - 0.12 + (grain - 0.5) * mix(0.20, 0.46, resting);
    float stone = p.state.x >= 0.999 ? 1.0 : (p.state.x <= 0.001 ? 0.0
        : smoothstep(-0.11 * resting, mix(0.05, 0.12, resting), height - p.local.y));
    float living = 1.0 - stone;
    float3 front = float3(0.0);
    if (p.state.x > 0.001 && resting < 0.999 && (p.state.x < 0.999 || flash > 0.0)) {
        // Whoever closed the ring lends the light. Cracks run ahead of the stone and cool behind it.
        // A flash on a body of stone lights them all: something inside wants out.
        float away = p.local.y - height;
        float moving = p.state.x < 0.999 ? 1.0 : 0.0;
        float edge = exp(-away * away / 0.0002) * smoothstep(0.22, 0.55, noise3(p.local * 21.0)) * moving;
        float crack = veins(p.local + p.look.y * 9.0);
        float near = max((away > 0.0 ? exp(-away * 10.0) : 0.8 * exp(away * 5.0)) * moving, min(flash, 1.0) * (1.0 - moving));
        float heat = max(edge, crack * near);
        front = (isVigil ? molten(0.35 + 0.65 * heat) * 1.3 : CORONA * 2.6 * heat) * heat * (1.0 - resting);
    }
    // From 1 to 2 a flash is a blow: for a moment the body is white-hot metal.
    float blow = clamp(p.look.z - 1.0, 0.0, 1.0) * (1.0 - 0.65 * U.access.z);
    flash = min(flash, 1.0);

    float facing = clamp(dot(s.normal, v), 0.0, 1.0);
    float rim = 1.0 - facing;
    if (isVigil) {
        // Steel keeps the pale light of the ring round its feet. The title screen has no ring, only the fire ahead.
        float up = clamp(0.35 - 0.65 * s.normal.y, 0.0, 1.0) * exp(-max(p.local.y, 0.0) * 2.6) * (1.0 - U.hero.x);
        s.emission += CORONA * living * (0.04 + 0.60 * color.rgb) * up * (0.55 + 0.9 * bright + 1.0 * flash);
        s.emission += CORONA * living * color.a * (0.9 + 1.4 * bright);
        s.emission += mix(U.mood2.xyz * 0.16, float3(1.0, 0.33, 0.085) * 1.7, U.hero.x) * living * rim * rim * rim * orm.x;
    } else {
        float flow = noise3(p.local * 6.0 + float3(0.0, -U.time.x * 0.35 * still, p.look.y * 17.0));
        float breath = 0.88 + 0.12 * sin(U.time.x * 1.7 + p.look.y * 40.0) * still;
        float heat = color.a * (0.62 + 0.55 * flow) * breath * (1.0 + 0.18 * bright + 0.8 * flash);
        // The title's giant is seen so large that his throat needs shades, not one white patch.
        heat *= 1.0 - U.hero.x * 0.42 * smoothstep(0.45, 1.0, heat);
        // Under the ice he sleeps: his fire is out until he looks up.
        if (p.look.x > 4.5) {
            // Hottest round his head, and dying away towards hands and feet.
            float2 fromHead = p.world.xz - U.place6.xy;
            float near = exp(-dot(fromHead, fromHead) * 0.13);
            float split = veins(p.local * 1.5 + 3.0);
            split *= split * (0.40 + 0.75 * flow) * (0.25 + 0.75 * near);
            // His face stays whole, so that two eyes look up and not a web of cracks.
            float face = smoothstep(-0.08, -0.13, p.local.z) * smoothstep(0.17, 0.12, abs(p.local.x));
            float eyes = smoothstep(-0.140, -0.170, p.local.z) * smoothstep(0.13, 0.10, abs(p.local.x)) * smoothstep(0.012, 0.028, abs(p.local.x + 0.014)) * smoothstep(-0.54, -0.50, p.local.y);
            split *= 1.0 - 0.90 * face;
            heat = mix(heat * 0.12, max(mix(min(heat, 0.66), 9.0 * heat, eyes), min(split, 0.62)) * breath, bright);
            s.emission += float3(1.0, 0.20, 0.03) * 0.30 * eyes * bright * breath;
            // His own fire blinds: around it the hide falls dark.
            s.albedo *= 1.0 - 0.72 * bright * near;
            s.front *= 1.0 - 0.60 * bright * near;
            // Seen through ice he needs an outline: cold while he sleeps, his own fire once he looks up.
            float turned = 1.0 - clamp(dot(normalize(p.normal), v), 0.0, 1.0);
            float outline = smoothstep(0.35, 0.95, turned);
            s.emission += mix(float3(0.050, 0.130, 0.165) * (0.08 + 0.75 * outline), EMBER * (0.02 + 0.40 * outline) * (0.35 + 0.65 * near), bright);
        }
        s.emission += molten(heat) * 2.9 * living * (1.0 - sunk);
        // A dark hide on dark mud needs an edge: firelight from the side the sun doesn't reach.
        // Lords in the dark (0.92) keep part of it. The title's giant (1) is a plain black shape before the fire.
        float dark = clamp((1.0 - U.hero.x) * 12.5, 0.0, 1.0);
        float cold = p.look.x > 4.5 ? 1.0 : 0.0;
        float lee = clamp(0.60 - dot(s.normal, U.sun.xyz), 0.0, 1.0) * max(1.0 - U.hero.x, 0.62 * dark);
        s.emission += mix(float3(1.0, 0.36, 0.11), float3(0.16, 0.30, 0.38), cold) * max(living, 0.6 * resting) * rim * rim * rim * (0.08 + 0.95 * lee) * (0.4 + 0.6 * orm.x);
    }

    if (stone > 0.0) {
        // The body's own detail, carved in rock and dusted with ash.
        float shade = dot(color.rgb, float3(0.30, 0.59, 0.11));
        float worn = noise3(p.local * 23.0 + p.look.y * 9.0);
        float3 rock = float3(0.128, 0.127, 0.125) * (0.62 + 0.9 * clamp(shade * 2.2, 0.0, 0.8)) * (0.72 + 0.56 * worn);
        float dust = smoothstep(0.35, 0.95, s.normal.y + 0.35 * (grain - 0.5));
        rock = mix(rock, float3(0.185, 0.180, 0.170), dust * 0.55);
        // Taken soldiers are pale ash on black crust, taken monsters mid grey on mended stone.
        rock *= isVigil ? 2.6 : 1.7;
        // Chips have broken off a body that has stood for long, and the last heat dies in its cracks.
        float chip = smoothstep(0.56, 0.70, noise3(p.local * 13.0 + 5.0)) * resting;
        rock *= 1.0 + chip * 0.9 - 0.35 * resting * smoothstep(0.52, 0.56, noise3(p.local * 13.0 + 5.0)) * (1.0 - chip);
        s.emission += molten(color.a * 0.85) * 2.2 * stone * resting * exp(-max(height - p.local.y, 0.0) * 7.0);
        if (p.state.x < 0.999) { rock += (1.0 - resting) * 0.16 * worn * exp(-max(height - p.local.y, 0.0) * 16.0); }
        s.albedo = mix(s.albedo, rock, stone);
        // In the dark the grey must still tell rock from hide.
        s.emission += rock * float3(0.30, 0.25, 0.21) * stone * resting * U.hero.x * (0.35 + 0.65 * facing) * orm.x;
        s.rough = mix(s.rough, 0.93, stone);
        s.metal *= living;
        s.front *= 1.0 - (isVigil ? 0.60 : 0.45) * stone;
        if (p.state.z > 1.5) {
            // One of the fallen, from 2 when free to 3 when held: gold runs in his cracks, and a glint climbs through it now and then.
            float grit = 0.10 * (noise3(p.local * 15.0) - 0.5);
            float main2 = abs(noise3(p.local * 4.3 + p.look.y * 11.0) - 0.5 + grit);
            float side2 = abs(noise3(p.local * 9.0 + 20.0) - 0.5 + grit) + 0.10 * smoothstep(0.05, 0.16, main2);
            float vein = min(main2, side2 * 1.3);
            float seam = smoothstep(0.017, 0.006, vein);
            float bed = smoothstep(0.050, 0.012, vein);
            float climb = fract(U.time.x * 0.11 * still + p.look.y) * 2.4 - 0.4;
            float glint = exp(-(p.local.y - climb) * (p.local.y - climb) * 22.0) * still;
            // One kind of stone all over, without the soldier's own colours, and dust where it can lie.
            float3 carved = float3(0.235, 0.215, 0.185) * (0.55 + 0.75 * worn) * (0.45 + 0.55 * orm.x) + float3(0.10, 0.095, 0.085) * dust;
            s.albedo = mix(carved * (1.0 - 0.70 * bed), float3(0.95, 0.60, 0.22), seam);
            s.metal = mix(s.metal, 0.9, seam);
            s.rough = mix(s.rough, 0.35, seam);
            s.emission += float3(1.0, 0.56, 0.17) * (seam * (2.4 + 3.0 * glint) + 0.10 * bed) * (p.state.z - 1.0);
        }
        if (U.access.y > 0.5) {
            // Without colour to go by, the dead still carry their force's pattern.
            float band = isVigil ? step(0.5, fract(p.local.y * 7.0)) : step(0.5, fract((p.local.x + p.local.y + p.local.z) * 5.0));
            s.albedo *= mix(1.0, 0.55 + 0.75 * band, stone);
        }
    }

    float shadow = sunShadow(p.world, normalize(p.normal), WORLD_PASS);
    // A capture flares in a monster's cracks and along its edge. Its hide stays dark, also beside burning neighbours.
    float3 glow = p.glow * (isVigil ? 1.0 : 0.55 / (1.0 + 2.5 * flash));
    float3 lit = lightSurface(s, p.world, shadow, glow, WORLD_PASS) + front;
    lit += (isVigil ? CORONA * 0.45 * rim * rim * rim : EMBER * 2.4 * rim * rim * rim) * flash * flash * living;
    if (blow > 0.0) { lit = mix(lit, float3(1.0, 0.72, 0.42) * (0.25 + 5.5 * rim * rim + 5.0 * s.albedo * (0.4 + 0.6 * facing)), blow); }
    lit = mix(lit, float3(0.36, 0.35, 0.33), U.access.x * stone * smoothstep(0.62, 0.82, rim));

    lit *= 1.0 - 0.75 * sunk;
    // Seen from far off, the dead step back.
    lit *= 1.0 - (isVigil ? 0.0 : 0.25) * U.hero.z * stone;

    // Arriving and leaving: the body gathers from sparks, or falls to them.
    float cover = p.state.w >= 0.999 ? 1.0 : unitCoverage(p);
    if (p.state.w < 0.999) {
        // The hem burns, and what it reaches next is already black. In the menus' dusk a little of that light goes a long way.
        float margin = max(unitMargin(p), 0.0);
        float hem = exp(-margin * (isVigil ? 60.0 : 40.0)) * mix(1.0, 0.12, U.hero.x);
        lit *= mix(1.0, smoothstep(0.0, 0.24, margin), 0.85);
        // Stone falls to dust and has no fire left.
        lit += (isVigil ? mix(float3(1.0, 0.46, 0.15), CORONA, hem) * 2.4 : molten(0.30 + 0.75 * hem) * 1.9) * hem * (0.10 + 0.90 * living);
    }
    float3 aired = addAir(lit, p.world, WORLD_PASS);
    if (p.look.x > 4.5 && p.world.y < 0.0) {
        // Past the edge of the ice there is only black water over him. In the hole his face stays clear.
        float2 through = p.world.xz - v.xz * p.world.y / max(v.y, 0.1);
        float4 over = CELL_A(int2(floor(through + 0.5)));
        if (int(over.x + 0.5) == 4 && over.y < 0.5) {
            float clear = smoothstep(-0.36, 0.05, p.world.y) * smoothstep(1.3, -0.1, beyondField(p.world.xz, WORLD_PASS));
            aired = mix(aired, abyss(eye(WORLD_PASS), -v, WORLD_PASS), 1.0 - 0.14 * clear);
            aired = mix(aired, passingFog(WORLD_PASS), passing(screenPlace(p.world, WORLD_PASS), WORLD_PASS));
        }
    }
    return float4(aired, cover);
}

FN float4 shadeProp(UnitPoint p, SURFACE_ARGS) {
    float4 color = SAMPLE(colorMap, p.uv);
    float3 orm = SAMPLE(ormMap, p.uv).xyz;
    Surface s;
    s.normal = mapNormal(p, SAMPLE(normalMap, p.uv).xyz);
    s.albedo = color.rgb;
    s.occlusion = (0.30 + 0.70 * orm.x) * (0.60 + 0.40 * smoothstep(-0.02, 0.30, p.world.y));
    s.rough = orm.y;
    s.metal = orm.z;
    s.front = 0.70;
    s.emission = molten(color.a) * 1.6;
    if (p.look.w > 0.0) {
        // Torn out of a blast: white at the edges first, last in the hollows.
        float glow = p.look.w * (0.45 + 0.75 * noise3(p.local * 26.0 + p.look.y * 20.0));
        s.emission += molten(glow) * 2.6 * smoothstep(0.02, 0.12, p.look.w);
    }
    float ash = smoothstep(0.55, 0.95, s.normal.y + 0.4 * (noise3(p.world * 6.0) - 0.5));
    s.albedo = mix(s.albedo, float3(0.16, 0.155, 0.15), ash * 0.45);
    s.rough = mix(s.rough, 0.95, ash * 0.6);
    float shadow = sunShadow(p.world, normalize(p.normal), WORLD_PASS);
    float cover = p.state.w >= 0.999 ? 1.0 : unitCoverage(p);
    return float4(addAir(lightSurface(s, p.world, shadow, p.glow, WORLD_PASS), p.world, WORLD_PASS), cover);
}

// The Ghost skill: a pale burning double inside the stone body. Premultiplied, blended.
FN float4 shadeSpectre(UnitPoint p, WORLD_ARGS) {
    float3 v = normalize(eye(WORLD_PASS) - p.world);
    float rim = 1.0 - clamp(abs(dot(normalize(p.normal), v)), 0.0, 1.0);
    float rise = U.time.x * 0.9 * (1.0 - U.time.z);
    float lick = noise3(float3(p.local.x * 7.0, p.local.y * 3.2 - rise, p.local.z * 7.0) + p.look.y * 13.0);
    float3 tint = p.look.x < 1.5 ? float3(1.0, 0.52, 0.13) : float3(1.0, 0.27, 0.05);
    float flame = smoothstep(0.28, 0.72, lick);
    float light = 0.45 + 1.9 * rim * rim;
    // Each layer hides part of those behind it, so that armour in many layers can't add up to white.
    float cover = (0.12 + 0.42 * rim * rim) * (0.12 + 1.15 * flame) * smoothstep(-0.10, 0.30, p.local.y) * p.state.y * p.state.w;
    return float4(tint * light * cover, cover * 0.45);
}

// MARK: - Ground

// What a capture has done to the floor at a point.
struct Ground {
    // How far the newest capture has come here, 0…1.
    float reveal;
    // How far each force's territory has taken over here, 0…1.
    float2 held;
    // Distance to each force's border.
    float2 border;
    // 1 where that border only parts two captures of the same force.
    float2 within;
    // 1 on the line where each force's newest capture is spreading right now.
    float2 front;
};

FN float squareCode(float code, float2 f) {
    int shape = int(code + 0.5);
    if (shape == 0) { return 0.0; }
    if (shape == 2) { return step(f.x + f.y, 1.0); }
    if (shape == 3) { return step(f.y, f.x); }
    if (shape == 4) { return step(1.0, f.x + f.y); }
    if (shape == 5) { return step(f.x, f.y); }
    return 1.0;
}

// `way` leads to the nearest line, `across` is the direction square to it.
FN void nearLine(float2 q, float2 end, float shown, INOUT(float) best, INOUT(float2) way, INOUT(float2) across) {
    float along = clamp(dot(q, end) / dot(end, end), 0.0, 1.0);
    float2 to = end * along - q;
    // An unfinished line is a distant line.
    float away = length(to) + (1.0 - shown) * 2.0;
    if (away < best) {
        best = away;
        way = to;
        across = float2(-end.y, end.x);
    }
}

// Whether a force holds the ground on both sides of a line: 1 or 0.
FN float isWithin(float2 at, float2 across, bool ofBrood, WORLD_ARGS) {
    float2 one = at + across * 0.06;
    float2 two = at - across * 0.06;
    float4 a = GROUND(int2(floor(one)));
    float4 b = GROUND(int2(floor(two)));
    return squareCode(ofBrood ? a.y : a.x, one - floor(one)) * squareCode(ofBrood ? b.y : b.x, two - floor(two));
}

FN Ground readGround(float2 p, WORLD_ARGS) {
    Ground ground;
    ground.held = float2(0.0);
    ground.front = float2(0.0);
    int2 middle = int2(floor(p + 0.5));
    int2 square = int2(floor(p));
    float2 f = p - float2(square);
    float reveal = 0.0;
    float2 code = float2(0.0);
    float nearOnyx = 9.0;
    float nearEmber = 9.0;
    float2 wayOnyx = float2(0.0);
    float2 wayEmber = float2(0.0);
    float2 acrossOnyx = float2(0.0);
    float2 acrossEmber = float2(0.0);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            int2 at = middle + int2(x, y);
            float4 g = GROUND(at);
            int2 corner = at - square;
            if (corner.x >= 0 && corner.x <= 1 && corner.y >= 0 && corner.y <= 1) {
                float share = (corner.x == 1 ? f.x : 1.0 - f.x) * (corner.y == 1 ? f.y : 1.0 - f.y);
                reveal += share * g.w;
                if (corner.x == 0 && corner.y == 0) { code = g.xy; }
            }
            int bits = int(g.z + 0.5);
            if (bits == 0) { continue; }
            float2 q = p - float2(at);
            float shown = smoothstep(0.0, 0.16, g.w);
            if ((bits & 1) != 0) { nearLine(q, float2(1.0, 0.0), shown, nearOnyx, wayOnyx, acrossOnyx); }
            if ((bits & 2) != 0) { nearLine(q, float2(0.0, 1.0), shown, nearOnyx, wayOnyx, acrossOnyx); }
            if ((bits & 4) != 0) { nearLine(q, float2(1.0, 1.0), shown, nearOnyx, wayOnyx, acrossOnyx); }
            if ((bits & 8) != 0) { nearLine(q, float2(-1.0, 1.0), shown, nearOnyx, wayOnyx, acrossOnyx); }
            if ((bits & 16) != 0) { nearLine(q, float2(1.0, 0.0), shown, nearEmber, wayEmber, acrossEmber); }
            if ((bits & 32) != 0) { nearLine(q, float2(0.0, 1.0), shown, nearEmber, wayEmber, acrossEmber); }
            if ((bits & 64) != 0) { nearLine(q, float2(1.0, 1.0), shown, nearEmber, wayEmber, acrossEmber); }
            if ((bits & 128) != 0) { nearLine(q, float2(-1.0, 1.0), shown, nearEmber, wayEmber, acrossEmber); }
        }
    }
    ground.reveal = reveal;
    ground.border = float2(nearOnyx, nearEmber);
    ground.within = float2(0.0);
    // Further away, a border is too faint for it to matter.
    if (nearOnyx < 0.4) { ground.within.x = isWithin(p + wayOnyx, acrossOnyx, false, WORLD_PASS); }
    if (nearEmber < 0.4) { ground.within.y = isWithin(p + wayEmber, acrossEmber, true, WORLD_PASS); }
    if (code.x + code.y > 0.5) {
        // The change eats its way across the stone, with a ragged edge.
        float ragged = 0.30 * noise2(p * 5.0) + 0.12 * noise2(p * 17.0);
        float level = reveal * 1.55 - 0.05 - ragged;
        float taken = smoothstep(0.0, 0.14, level);
        float2 shape = float2(squareCode(code.x, f), squareCode(code.y, f));
        ground.held = shape * taken;
        float line = (level - 0.03) / (level > 0.03 ? 0.11 : 0.035);
        ground.front = shape * exp(-line * line) * step(reveal, 0.995);
    }
    return ground;
}

// Whether a closed ring's border runs through a square, from 0 to 1 as it is drawn.
FN float ringThrough(int2 cell, WORLD_ARGS) {
    float4 g = GROUND(cell);
    float shown = (int(g.z + 0.5) & 15) != 0 ? g.w : 0.0;
    g = GROUND(cell - int2(1, 0));
    if ((int(g.z + 0.5) & 1) != 0) { shown = max(shown, g.w); }
    g = GROUND(cell - int2(0, 1));
    if ((int(g.z + 0.5) & 2) != 0) { shown = max(shown, g.w); }
    g = GROUND(cell - int2(1, 1));
    if ((int(g.z + 0.5) & 4) != 0) { shown = max(shown, g.w); }
    g = GROUND(cell + int2(1, -1));
    if ((int(g.z + 0.5) & 8) != 0) { shown = max(shown, g.w); }
    return smoothstep(0.0, 0.5, shown);
}

// Coverage of a line of half width `half2` whose centre is `away` from the pixel.
FN float hairline(float away, float half2, float width) {
    float wide = max(half2, 0.5 * width);
    return clamp((wide - away) / width + 0.5, 0.0, 1.0) * half2 / wide;
}

FN GroundPoint placeGround(int vertexIndex, WORLD_ARGS) {
    // Two triangles round the middle of the view, wide enough for any camera we use.
    float2 corner = float2(vertexIndex == 1 || vertexIndex == 2 || vertexIndex == 4 ? 1.0 : -1.0,
                           vertexIndex == 2 || vertexIndex == 4 || vertexIndex == 5 ? 1.0 : -1.0);
    float2 middle = focusPoint(WORLD_PASS);
    GroundPoint point;
    point.world = float3(middle.x + corner.x * 90.0, 0.0, middle.y + corner.y * 90.0);
    point.clip = U.viewProjection * float4(point.world, 1.0);
    return point;
}

// One link between neighbours, for each force: a smooth line, or a jagged seam with breaks. Past 1 it only would
// form: then it is a row of short strokes, and counts into `wish`, above 0 for the Vigil and below for the Brood.
FN void addLink(float strength, float away, float along, float crooked, float whole, float width, INOUT(float) vigil, INOUT(float) brood, INOUT(float) wish) {
    if (abs(strength) > 1.0) {
        float stroke = clamp((0.30 - abs(fract(along * 6.0) - 0.5)) / (width * 6.0) + 0.5, 0.0, 1.0);
        float drawn = (abs(strength) - 1.0) * stroke * hairline(away, 0.019, width);
        if (drawn > abs(wish)) { wish = strength > 0.0 ? drawn : -drawn; }
    } else if (strength > 0.0) {
        vigil = max(vigil, strength * hairline(away, 0.010, width));
    } else if (strength < 0.0) {
        brood = max(brood, -strength * whole * hairline(abs(away - crooked), 0.013, width));
    }
}

// Cracks that run from the middle of a slab to its joints: 1 in a crack. `open2` widens them.
FN float slabCrack(float2 local, float2 cell, float open2, float width) {
    float away = length(local);
    float turn = ATAN2(local.y, local.x) * 0.1591549 + 0.11 * (noise2(local * 7.0 + cell * 3.0) - 0.5);
    float spokes = fract(turn + hash1(cell + 1.7)) * 6.0;
    float spoke = floor(spokes);
    float lean = 0.30 + 0.40 * hash1(cell * 1.3 + spoke);
    float gap = abs(fract(spokes) - lean) * 1.0471976 * away;
    float ring = abs(away - 0.21 - 0.10 * (noise2(local * 6.0 + cell) - 0.5)) + 0.20 * step(0.55, hash1(cell + spoke * 2.1));
    float thin = (0.005 + 0.014 * open2) * (0.5 + noise2(local * 13.0 + cell));
    return max(clamp((thin - gap) / width + 0.5, 0.0, 1.0), clamp((thin * 0.7 - ring) / width + 0.5, 0.0, 1.0)) * smoothstep(0.0, 0.05, away);
}

// Turns a direction of a slab's own space as the slab lies: its yaw, then the tumble of placeProp.
FN float3 asItLies(float3 v, float3 angles) {
    if (angles.x == 0.0 && angles.y == 0.0 && angles.z == 0.0) { return v; }
    float3 q = tumbled(v, angles.yz);
    float s = sin(angles.x);
    float c = cos(angles.x);
    return float3(q.x * c + q.z * s, q.y, q.z * c - q.x * s);
}

// Below the edge: a course of dressed stone, then torn rock. `at` is the place in the field, `n` the side's
// direction and `broken` 1 on the fresh face of a chip. A falling slab lies somewhere else, at `world`, turned by `angles`.
FN float3 shadeSide(float3 at, float3 n, float broken, float3 world, float3 angles, SURFACE_ARGS) {
    if (isIce(WORLD_PASS)) {
        // Light sinks into the edge of the ice and turns green.
        float deep = clamp(-at.y / max(U.place2.w, 0.1), 0.0, 1.0);
        float grain = noise2(float2(at.x + at.z, at.y * 0.4) * 7.0);
        float3 body = mix(float3(0.22, 0.40, 0.44), float3(0.030, 0.085, 0.105), sqrt(deep)) * (0.75 + 0.5 * grain);
        float3 ice = body * (skyTint(WORLD_PASS) * 0.55 + sunColor(WORLD_PASS) * 0.05) + float3(0.42, 0.52, 0.56) * smoothstep(-0.05, 0.0, at.y) * 0.45;
        // At match point his fire lights the hole from inside.
        ice += EMBER * U.place3.w * 0.9 * exp(-dot(world.xz - U.place6.xy, world.xz - U.place6.xy) * 0.7) * (0.6 + 0.4 * grain);
        return mix(hushed(ice, world.xz, WORLD_PASS), passingFog(WORLD_PASS), passing(screenPlace(world, WORLD_PASS), WORLD_PASS));
    }
    bool isAcross = abs(n.x) > abs(n.z);
    float along = isAcross ? at.z : at.x;
    float2 lot = floor(at.xz + n.xz * -0.02 + 0.5);
    float2 uv = float2(along + 0.5, at.y * 0.9 + 0.3 * hash1(lot)) / 5.0;
    float4 rock = SAMPLE(colorMap, uv);
    float3 bump = SAMPLE(normalMap, uv).xyz * 2.0 - 1.0;
    // Two blocks to a square in the first course.
    float dressed = smoothstep(-0.44, -0.38, at.y);
    float shift = hash1(lot + 4.0) * 0.5;
    float block = fract(along * 2.0 + shift);
    float mortar = dressed * smoothstep(0.045, 0.0, min(block, 1.0 - block) * 0.5) + smoothstep(0.035, 0.0, abs(at.y + 0.41));
    float3 side = isAcross ? float3(0.0, 0.0, 1.0) : float3(1.0, 0.0, 0.0);
    float3 torn = slopeNoise(float2(along * 2.6 + lot.x, at.y * 1.9 + lot.y));
    Surface s;
    float3 local = n + side * (bump.x * 1.1 - torn.y * 0.34 * (1.0 - dressed)) + float3(0.0, 1.0, 0.0) * (bump.y * 1.1 - torn.z * 0.30 * (1.0 - dressed) + 0.9 * broken);
    s.normal = asItLies(normalize(local), angles);
    float tone = mix(0.62 + 0.45 * torn.x, 0.72 + 0.42 * hash1(float2(floor(along * 2.0 + shift), lot.x + lot.y)), dressed);
    float grey = dot(rock.rgb, float3(0.30, 0.59, 0.11));
    s.albedo = mix(rock.rgb, float3(grey) * float3(1.0, 0.99, 0.96), 0.45) * tone * (1.0 - 0.65 * min(mortar, 1.0)) * mix(1.0, 1.35, broken);
    s.rough = 0.85;
    s.metal = 0.0;
    s.occlusion = mix(0.62, 0.92, max(dressed, broken));
    s.front = 1.7;
    s.emission = float3(0.0);
    if (isWater(WORLD_PASS)) {
        // Wet and dark where the water has been.
        float tide = smoothstep(0.30, 0.0, at.y + U.place.w - 0.10 * torn.x);
        s.albedo *= 1.0 - 0.60 * tide;
        s.rough = mix(s.rough, 0.25, tide);
    }
    if (U.place3.x > 0.0 && n.z > 0.5 && world.y > -0.6) {
        // The light of the turn spills over the near rim.
        s.emission += GILT * U.place3.x * 0.10 * s.albedo * 6.0 * exp(at.y * 7.0);
    }
    float open;
    float3 glow = nearbyLight(float3(world.x, max(world.y, 0.0) + 0.05, world.z) - n * 0.2, normalize(s.normal + float3(0.0, 0.7, 0.0)), int2(1 << 20, 0), open, WORLD_PASS) * exp(min(world.y, 0.0) * 1.8);
    return addAir(lightSurface(s, world, sunShadow(world, s.normal, WORLD_PASS), glow, WORLD_PASS), world, WORLD_PASS);
}

// The floor of the field, stone or ice. `spot` is the place in the field: a falling slab has left it, and lies at
// `p.world`, turned by `angles`. `lip` is the nearest edge: how far, and which way.
FN float4 shadeFloor(GroundPoint p, float2 spot, float3 angles, float3 lip, GROUND_ARGS) {
    float3 ro = eye(WORLD_PASS);
    float3 to = p.world - ro;
    float distance2 = length(to);
    float width = distance2 * 2.0 * U.lens.x / U.lens.w;

    // The ground of a turning box turns with it.
    float pit = 0.0;
    if (U.twist.w > 0.5) {
        float2 back = turned(spot - U.twist.xy, -U.twist.z);
        float inside = 1.5 - max(abs(back.x), abs(back.y));
        if (inside > 0.0) {
            spot = back + U.twist.xy;
            pit = smoothstep(0.05, 0.0, inside) * 0.8;
        } else if (isInTwist(spot, WORLD_PASS)) {
            pit = 1.0;
        } else {
            pit = smoothstep(0.05, 0.0, -inside) * 0.5;
        }
    }

    // Fighters stand on whole coordinates, in the middle of a slab, so the joints run at half steps.
    float2 paving = spot + 0.5;
    // Two layers: old paving, and the ash and mud that drown it.
    float4 slab = SAMPLE(colorMap, paving / 8.0);
    float3 slabNormal = SAMPLE(normalMap, paving / 8.0).xyz * 2.0 - 1.0;
    float3 slabOrm = SAMPLE(ormMap, paving / 8.0).xyz;
    float2 askew = float2(spot.x * 0.8 + spot.y * 0.6, spot.y * 0.8 - spot.x * 0.6);
    float4 mud = SAMPLE(mudColor, askew / 4.3);
    float3 mudBump = SAMPLE(mudNormal, askew / 4.3).xyz * 2.0 - 1.0;
    float3 mudSurface = SAMPLE(mudOrm, askew / 4.3).xyz;

    Ground ground = readGround(spot, WORLD_PASS);
    if (isInTwist(spot, WORLD_PASS) && pit > 0.99) { ground.held = float2(0.0); }
    float vigil = ground.held.x;
    float brood = ground.held.y;

    float broad = noise2(spot * 0.19 + 3.0);
    float middle2 = noise2(spot * 0.83 + 9.0);
    float drowned = smoothstep(0.34, 0.74, broad * 0.68 + middle2 * 0.32);
    // Mud fills the joints first, then climbs over the slabs. The Vigil's ground is swept clean.
    float level = mix(0.18, 1.02, drowned) * (1.0 - vigil) + 0.10 * brood;
    bool isPlace = U.place3.z > 0.5;
    bool isFrozen = isIce(WORLD_PASS);
    bool isWet = isPlace && U.place2.x > 1.5;
    if (hasShaft(WORLD_PASS)) { level += 0.12; }
    // High over the abyss the wind keeps the stone cleaner, most of all along the edge.
    if (isPlace) { level = level * 0.62 - 0.30 * smoothstep(0.55, 0.0, lip.x); }
    float cover = smoothstep(-0.10, 0.14, level + (mud.a - 0.5) * 0.30 - slab.a);
    float height = mix(slab.a, max(level, slab.a * 0.6) + (mud.a - 0.5) * 0.25, cover);

    float2 cell = floor(spot + 0.5);
    float2 local = spot - cell;
    float2 off = abs(local);
    float middleAway = length(local);
    float2 toJoint = 0.5 - off;
    float2 toStud = paving - floor(paving + 0.5);
    float studAway = length(toStud);
    float tilt = hash1(cell + 0.5);

    Surface s;
    // A step darker than the maps, so that pale steel stands out from it.
    s.albedo = mix(slab.rgb * (0.66 + 0.26 * tilt), mud.rgb * 0.72, cover);
    float2 lean = (hash2(cell + 7.0) - 0.5) * 0.10 * (1.0 - cover);
    // The maps' green points up the picture, which is towards smaller rows.
    float2 slope = mix(float2(slabNormal.x, -slabNormal.y),
                       float2(mudBump.x * 0.8 + mudBump.y * 0.6, -mudBump.y * 0.8 + mudBump.x * 0.6), cover) + lean;
    s.rough = mix(slabOrm.y, mudSurface.y, cover);
    s.occlusion = mix(slabOrm.x, mudSurface.x, cover);
    s.metal = 0.0;
    // Enough light in the shadows to see where dark hide ends.
    s.front = 1.25;
    s.emission = float3(0.0);

    if (isPlace) {
        // Each place has stone of its own colour: grey with a touch of the light from below.
        int below3 = int(U.place2.y + 0.5);
        float3 hue = U.place4.rgb / max(dot(U.place4.rgb, float3(0.30, 0.59, 0.11)), 0.01);
        s.albedo = mix(s.albedo, float3(dot(s.albedo, float3(0.30, 0.59, 0.11))) * mix(float3(1.0), min(hue, float3(1.5)), below3 == 3 ? 0.16 : 0.36), 0.82);
        // Basalt over the fire, pale rock over the storm.
        s.albedo *= below3 == 3 ? 0.60 : (below3 == 2 ? 1.12 : 1.0);
        // Stone that has stood in the water for long is dark.
        if (hasShaft(WORLD_PASS)) { s.albedo *= 0.72; }
        // Lips are worn pale.
        s.albedo *= 1.0 + 0.45 * smoothstep(0.07, 0.0, lip.x) * (1.0 - cover);
    }

    // From far off the ground steps back, so that the signs on it carry the game.
    float map = U.hero.z;
    s.albedo = mix(s.albedo, float3(0.056, 0.053, 0.050), 0.65 * map);
    slope *= 1.0 - 0.6 * map;

    // The grid must read through the mud: pale ash lies along every joint, over a shadowed groove.
    float joint = min(toJoint.x, toJoint.y);
    float groove = smoothstep(0.055, 0.015, joint);
    float seam = max(hairline(toJoint.x, 0.010, width), hairline(toJoint.y, 0.010, width));
    float bold = 1.0 + U.access.x;
    s.albedo *= 1.0 - 0.42 * groove;
    s.albedo = mix(s.albedo, float3(0.215, 0.200, 0.180) * bold, clamp(seam * (0.35 + 0.55 * middle2) * bold * (1.0 - 0.5 * map), 0.0, 1.0));

    // Every square must be easy to find, also in the dark round the battle.
    s.emission += float3(1.0, 0.80, 0.55) * 0.026 * seam * battle(WORLD_PASS) * (1.0 - vigil) * (1.0 - brood);

    // Water stands in the low places and holds the sky.
    float wetness = smoothstep(0.52, 0.80, noise2(spot * 0.33 + 21.0) * 0.70 + noise2(spot * 1.3 + 5.0) * 0.30) * (1.0 - vigil) * (1.0 - brood);
    if (isPlace) { wetness = isWet ? max(wetness, 0.42 + 0.55 * middle2) * (1.0 - vigil) * (1.0 - brood) : wetness * 0.55; }
    float water = smoothstep(0.0, 0.016 + width * 0.3, wetness * 0.70 - height * 0.64 + 0.05 * (noise2(spot * 5.0) - 0.5)) * (1.0 - 0.5 * seam);
    if (isFrozen) { water = 0.0; }
    float damp = isWet ? 0.85 : smoothstep(0.0, 0.7, wetness);
    s.albedo *= 1.0 - 0.55 * damp;
    s.rough = mix(s.rough, s.rough * (isWet ? 0.38 : 0.55), damp);

    // A worn metal stud where joints meet.
    float stud = clamp((0.038 - studAway) / width + 0.5, 0.0, 1.0);
    s.albedo = mix(s.albedo, float3(0.30, 0.225, 0.145) * (0.6 + 0.4 * bold), stud);
    s.metal = mix(s.metal, 0.85, stud);
    s.rough = mix(s.rough, 0.42, stud);
    slope = mix(slope, toStud / 0.038 * 0.45, stud);
    s.albedo *= 1.0 - 0.55 * smoothstep(0.020, 0.0, abs(studAway - 0.049)) * (1.0 - stud);
    water *= 1.0 - stud;

    float ripple = crest(spot, WORLD_PASS);
    if (U.pulse.z >= 0.0) {
        float2 away = spot - U.pulse.xy;
        slope += away / max(length(away), 0.05) * ripple * 0.30;
    }
    float2 swell = slopeNoise(spot * 3.0 + U.time.x * 0.12 * (1.0 - U.time.z)).yz * 0.006;
    if (U.place5.w > 1.5) {
        // Rain: each drop leaves a ring that widens and fades.
        float2 q = spot * 2.3;
        float2 id = floor(q);
        float age = fract(U.time.x * 0.8 * (1.0 - U.time.z) + hash1(id + 0.7));
        float2 off2 = q - id - 0.25 - 0.5 * hash2(id + 3.0);
        float ring = length(off2) - age * 0.42;
        swell += off2 / max(length(off2), 0.05) * exp(-ring * ring * 900.0) * (1.0 - age) * 0.35 * smoothstep(0.03, 0.008, width);
    }
    slope = mix(slope, swell, water);
    float clearIce = 1.0;
    float iceLine = 0.0;
    float iceSnow = 0.0;
    if (isFrozen) {
        // Black ice under blown snow: clear where the wind has swept it.
        float2 q = spot * 0.80 + (float2(noise2(spot * 2.3), noise2(spot * 2.5 + 30.0)) - 0.5) * 0.42;
        float2 base = floor(q);
        float first = 9.0;
        float second = 9.0;
        for (int i = 0; i < 9; i++) {
            float2 id = base + float2(float(i % 3 - 1), float(i / 3 - 1));
            float away = length(id + 0.15 + 0.7 * hash2(id) - q);
            if (away < first) {
                second = first;
                first = away;
            } else {
                second = min(second, away);
            }
        }
        float split = second - first;
        float fine = abs(noise2(spot * 3.0 + 11.0) - 0.5);
        float line = smoothstep(0.010 + width, 0.0, split) * (0.35 + 0.65 * middle2) + 0.10 * smoothstep(0.020, 0.0, fine) + 0.12 * smoothstep(0.30, 0.0, split) * middle2;
        float blown = noise2(spot * float2(0.34, 0.80) + 5.0) * 0.62 + noise2(spot * float2(1.1, 2.3) + 2.0) * 0.38;
        float snow = smoothstep(0.62, 0.92, blown + 0.24 * (mud.a - 0.5) + 0.36 * smoothstep(0.50, 0.0, lip.x) + 0.10 * brood) * (1.0 - 0.75 * vigil);
        // His breath keeps the middle clear.
        snow *= smoothstep(0.9, 2.6, length(spot - U.place6.xy));
        s.albedo = mix(float3(0.012, 0.024, 0.030), float3(0.27, 0.32, 0.35) * (1.0 - 0.4 * groove), clamp(line * 0.42 + snow, 0.0, 1.0));
        s.rough = mix(0.14, 0.92, snow);
        s.occlusion = 1.0;
        slope = mix(slope * 0.05, slope * 0.8, snow);
        clearIce = 1.0 - clamp(0.07 + snow + line * 0.40, 0.0, 1.0);
        iceLine = smoothstep(0.045 + width, 0.0, split);
        iceSnow = snow;
    }
    s.normal = asItLies(normalize(float3(slope.x, 1.0, slope.y)), angles);
    s.rough = mix(s.rough, 0.05, water);
    s.rough = mix(s.rough, max(s.rough, 0.88), U.access.w * (1.0 - water));
    s.albedo *= 1.0 - 0.72 * water;
    s.occlusion = mix(s.occlusion, 1.0, water);

    if (vigil > 0.0) {
        // Mended: pale, whole stone, but never as bright as the soldiers who won it.
        s.albedo = mix(s.albedo, min(s.albedo * 1.75 + float3(0.088, 0.078, 0.062), float3(0.44, 0.41, 0.36)) * (1.0 - 0.25 * map), vigil);
        s.rough = mix(s.rough, 0.55, vigil * (1.0 - stud));
    }

    float4 mark = isPlace ? MARK(int2(cell)) : float4(0.0);
    if (mark.y != 0.0) {
        // Cracked: dark where the ground is about to go, and lit from below where a fighter would be taken.
        float open2 = abs(mark.y);
        float crack = slabCrack(local, cell, open2, width) * smoothstep(0.0, 0.25, open2);
        s.albedo *= (1.0 - 0.92 * crack) * (1.0 - (mark.y > 0.0 ? 0.40 : 0.25) * open2);
        clearIce *= 1.0 - crack;
        if (mark.y > 0.0) {
            // In the light of whoever would take him. The slab's edge breaks into teeth as well.
            bool byBrood = U.place3.x >= U.place3.y;
            float bite = abs(fract((off.x > off.y ? local.y : local.x) * 5.0) - 0.5);
            float teeth = clamp((max(off.x, off.y) - 0.385 - 0.13 * bite) / width + 0.5, 0.0, 1.0) * step(max(off.x, off.y), 0.475);
            s.emission += (byBrood ? molten(0.66) : GILT * 0.95) * max(crack * 0.90, teeth * 0.32) * mark.y;
        } else {
            s.albedo *= 1.0 - 0.7 * open2 * smoothstep(0.07, 0.0, joint);
        }
    }
    if (isPlace && int(U.place2.y + 0.5) == 3) {
        // Ground over a fire: some joints glow a dull red, never as bright as a sign.
        float draught = smoothstep(0.46, 0.80, noise2(spot * 0.75 + float2(0.0, U.time.x * 0.10 * (1.0 - U.time.z))) + 0.25 * smoothstep(0.8, 0.0, lip.x));
        s.emission += U.place4.rgb * U.place2.z * draught * (0.55 * smoothstep(0.030, 0.0, joint) + 0.05 * exp(-joint * 14.0)) * (1.0 - 0.7 * cover) * (1.0 - vigil);
    }

    float open;
    int2 nowhere = int2(1 << 20, 0);
    float3 local2 = nearbyLight(float3(p.world.x, 0.0, p.world.z), s.normal, nowhere, open, WORLD_PASS);
    s.occlusion *= open;
    float shadow = sunShadow(p.world, asItLies(float3(0.0, 1.0, 0.0), angles), WORLD_PASS);

    // Marks and light that belong to the fighters standing here.
    float3 haze = float3(0.0);
    float4 a = CELL_A(int2(cell));
    float4 b = CELL_B(int2(cell));
    int kind = int(a.x + 0.5);
    // A spectre fights on in its stone body, so its mark on the ground comes back.
    float living = a.y * max(1.0 - a.z, a.w) * (1.0 + min(b.z, 0.0));
    float turnAngle = ATAN2(local.y, local.x);
    // Glows drawn for one square end before the next one begins.
    float inside2 = smoothstep(0.50, 0.41, max(off.x, off.y));
    float linked = 0.0;
    if (living > 0.0 && kind < 3 && middleAway < 0.5) {
        for (int i = 0; i < 9; i++) {
            float4 other = CELL_A(int2(cell) + int2(i % 3 - 1, i / 3 - 1));
            if (i != 4 && int(other.x + 0.5) == kind) { linked = max(linked, other.y * max(1.0 - other.z, other.w)); }
        }
    }
    // Whoever stands alone is quieter than a chain.
    float loud = living * mix(0.60, 1.0, linked) * (1.0 - map);
    // The last fighter to arrive: its own sign is heavier, and slowly swells and fades.
    float2 toLast = abs(cell - U.turn.xy);
    float last = U.turn.z > 0.5 && max(toLast.x, toLast.y) < 0.5 ? 1.0 - U.access.w : 0.0;
    float swell2 = last * (0.70 + 0.30 * sin(U.time.x * 1.8) * (1.0 - U.time.z));
    loud = max(loud, last * living * (1.0 - map)) * (1.0 + 0.9 * swell2);
    if (kind == 1 && living > 0.0) {
        // A closed ring's border joins its soldiers already.
        if (last < 1.0 && abs(middleAway - 0.400) < 0.16) { loud *= 1.0 - (1.0 - last) * ringThrough(int2(cell), WORLD_PASS); }
        float ring = hairline(abs(middleAway - 0.400), 0.0095 + 0.0060 * last, width);
        float around = 0.86 + 0.40 * sin(turnAngle + 2.4);
        s.emission += GILT * ring * loud * around * (1.75 + 5.0 * b.y);
        haze += GILT * loud * inside2 * 0.13 * exp(-abs(middleAway - 0.400) * 20.0);
    }
    if (kind == 5) {
        // The fallen stand on a thin square of gold, set on its corner: no fighter's sign looks like it.
        float around2 = (off.x + off.y) * 0.7071;
        float gem = hairline(abs(around2 - 0.315), 0.0085 + 0.0050 * a.w, width);
        float inner2 = hairline(abs(around2 - 0.268), 0.0040, width) * 0.6;
        s.emission += float3(1.0, 0.56, 0.17) * max(gem, inner2) * a.y * (1.35 + 1.3 * a.w);
        haze += float3(1.0, 0.56, 0.17) * a.y * inside2 * (0.045 + 0.06 * a.w) * exp(-abs(around2 - 0.315) * 16.0);
    }
    if (mark.z > 0.0 && kind < 3) {
        // Threatened: six notches close in on his sign, in the light of whoever threatens him.
        float beat = 0.80 + 0.20 * sin(U.time.x * 3.0) * (1.0 - U.time.z);
        float third = abs(fract(turnAngle * 0.9549297 + 0.5) - 0.5) * 1.0471976 * middleAway;
        float notch = clamp((0.030 + (middleAway - 0.33) * 0.42 - third) / width + 0.5, 0.0, 1.0)
            * clamp((middleAway - 0.33) / width + 0.5, 0.0, 1.0) * clamp((0.475 - middleAway) / width + 0.5, 0.0, 1.0);
        s.albedo *= 1.0 - 0.6 * notch * mark.z;
        s.emission += (kind == 1 ? molten(0.95) * 1.1 : GILT * 1.9) * notch * mark.z * beat;
    }
    if (kind == 2 && living > 0.0) {
        // Scorched ground in a broken crown of fire: as large as a soldier's ring, never as smooth.
        float2 lot = hash2(cell + 3.3);
        float pieces = lot.x < 0.5 ? 4.0 : 5.0;
        float round2 = fract(turnAngle * 0.1591549 + lot.y) * pieces;
        float piece = floor(round2);
        float along = round2 - piece;
        float tooth = abs(fract(along * 2.5 + hash1(cell + piece)) * 2.0 - 1.0);
        float radius = 0.375 + 0.055 * tooth + 0.022 * (hash1(cell * 1.7 + piece * 5.1) - 0.5);
        float taper = smoothstep(0.03, 0.22, along) * smoothstep(0.90, 0.66, along);
        float crown = hairline(abs(middleAway - radius), (0.0165 + 0.0070 * last) * taper + 0.0005, width) * step(0.02, taper);
        s.albedo *= 1.0 - 0.78 * living * smoothstep(0.47, 0.34, middleAway) * (1.0 - brood);
        s.emission += molten(0.92) * crown * loud * (1.25 + 2.2 * b.y);
        haze += EMBER * loud * inside2 * 0.16 * exp(-abs(middleAway - 0.40) * 18.0);
        if (b.y > 0.01 && U.turn.z > 1.5 && length(cell - U.turn.xy) < 0.5) {
            // The newest monster breaks the slab as it lands. The cracks cool with its flash.
            float turned2 = fract(turnAngle * 0.1591549 + lot.x + 0.10 * (noise2(local * 9.0 + cell) - 0.5)) * 7.0;
            float spoke = abs(fract(turned2) - 0.5) * 0.8975979 * middleAway;
            float span = 0.30 + 0.20 * hash1(cell + floor(turned2) * 3.7);
            float thin = 0.020 * smoothstep(span, 0.10, middleAway);
            s.emission += molten(0.45 + 0.6 * b.y) * smoothstep(thin + width, thin * 0.3, spoke) * smoothstep(span, span * 0.7, middleAway) * b.y * 1.6;
        }
    }

    if (brood > 0.0) {
        // Plates of crust with fire between them.
        float2 q = spot * 2.35 + (float2(noise2(spot * 1.7), noise2(spot * 1.9 + 30.0)) - 0.5) * 0.9;
        float2 base = floor(q);
        float first = 9.0;
        float second = 9.0;
        float2 plate = float2(0.0);
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                float2 id = base + float2(float(x), float(y));
                float away = length(id + 0.15 + 0.7 * hash2(id) - q);
                if (away < first) {
                    second = first;
                    first = away;
                    plate = id;
                } else {
                    second = min(second, away);
                }
            }
        }
        float crack = second - first;
        float flow = noise2(spot * 1.25 + float2(U.time.x * 0.07, 3.0) * (1.0 - U.time.z));
        float gap = 0.012 + 0.080 * smoothstep(0.30, 0.75, flow);
        float2 rock = (hash2(plate + 9.0) - 0.5) * 0.55;
        float3 tilted = asItLies(normalize(float3(slope.x * 1.2 + rock.x, 1.0, slope.y * 1.2 + rock.y)), angles);
        clearIce *= 1.0 - brood;
        s.normal = normalize(mix(s.normal, tilted, brood));
        s.albedo = mix(s.albedo, s.albedo * 0.30 + 0.004, brood * (1.0 - 0.6 * seam));
        s.rough = mix(s.rough, 0.62, brood);
        float heat = smoothstep(gap + 0.02 + width * 1.5, 0.0, crack);
        float3 fire = molten(heat * (0.25 + 0.65 * smoothstep(0.2, 0.8, flow))) * 0.95;
        fire += EMBER * 0.10 * exp(-crack * 8.0) * (0.15 + 1.2 * flow * flow);
        // From far off the crust goes quiet, so that living monsters burn brightest.
        s.albedo *= 1.0 - 0.45 * map * brood;
        s.emission += fire * brood * (1.0 - 0.75 * map);
    }
    if (vigil > 0.0) {
        // White gold lies quietly in the joints. It never moves.
        float carved = max(hairline(toJoint.x, 0.010, width), hairline(toJoint.y, 0.010, width));
        s.emission += float3(1.0, 0.76, 0.47) * carved * vigil * 0.75;
        haze += CORONA * (0.012 + 0.070 * exp(-joint * 13.0)) * vigil;
    }

    float3 color = lightSurface(s, p.world, shadow, local2, WORLD_PASS);
    if (water > 0.0) {
        // More mirror than real water at this angle, or it would be a black hole.
        float3 bounce = reflect(to / distance2, s.normal);
        // Exaggerated parallax, so that even a small puddle holds some cloud.
        float3 held = skyImage(normalize(bounce + float3(spot.x, 0.0, spot.y) * 0.22), 0.5, WORLD_PASS);
        float3 sky = mix(float3(dot(held, float3(0.3, 0.6, 0.1))), held, 0.35);
        sky = sky * sky * 0.17 * (1.0 - 0.75 * U.hero.x) * (1.0 - 0.85 * U.access.w) + titleFire(bounce, 0.1, WORLD_PASS)
            + float3(0.026, 0.009, 0.005) * U.access.w;
        // Whoever stands behind the water shows in it, as a dark shape or a burning one.
        float lean2 = length(bounce.xz) / max(bounce.y, 0.1);
        float2 away = normalize(bounce.xz + 0.0001);
        for (int i = 0; i < 9; i++) {
            int2 spot2 = int2(floor(p.world.xz + 0.5)) + int2(i % 3 - 1, i / 3 - 1);
            float4 who = CELL_A(spot2);
            if (who.x < 0.5 || who.x > 3.5 || who.y < 0.1) { continue; }
            float2 q = float2(spot2) - p.world.xz + (float2(noise2(spot * 9.0), noise2(spot * 9.0 + 20.0)) - 0.5) * 0.09;
            float along = clamp(dot(q, away), 0.0, 1.05 * lean2);
            float height2 = along / max(lean2, 0.01);
            float aside = length(q - away * along);
            float body = smoothstep(0.27, 0.10, aside + 0.14 * abs(height2 - 0.50)) * who.y;
            float3 shown = int(who.x + 0.5) == 2 ? EMBER * 0.22 * exp(-(height2 - 0.65) * (height2 - 0.65) * 18.0 - aside * aside * 60.0) * (1.0 - who.z) : U.mood2.xyz * 0.030;
            sky = mix(sky, shown, body);
        }
        // Far water is only a few pixels tall, so it thins out before it can shimmer.
        color = mix(color, color * 0.35 + sky * (1.0 - 0.55 * U.hero.x), water * (1.0 - smoothstep(0.06, 0.22, width)));
    }

    // Links between living neighbours, from the edge of one sign to the next: chains and gaps at a glance.
    int2 corner2 = int2(floor(spot));
    float2 f = spot - floor(spot);
    float4 here = LINKS(corner2);
    float4 below2 = LINKS(corner2 + int2(0, 1));
    float4 right2 = LINKS(corner2 + int2(1, 0));
    float smoothLink = 0.0;
    float brokenLink = 0.0;
    float wish = 0.0;
    float crooked = 0.055 * (noise2(spot * 11.0) - 0.4);
    float whole = smoothstep(0.30, 0.42, noise2(spot * 6.0 + 40.0));
    addLink(here.x, f.y, f.x, crooked, whole, width, smoothLink, brokenLink, wish);
    addLink(below2.x, 1.0 - f.y, f.x, crooked, whole, width, smoothLink, brokenLink, wish);
    addLink(here.y, f.x, f.y, crooked, whole, width, smoothLink, brokenLink, wish);
    addLink(right2.y, 1.0 - f.x, f.y, crooked, whole, width, smoothLink, brokenLink, wish);
    addLink(here.z, abs(f.x - f.y) * 0.7071, f.x * 1.4142, crooked, whole, width, smoothLink, brokenLink, wish);
    addLink(right2.w, abs(1.0 - f.x - f.y) * 0.7071, f.x * 1.4142, crooked, whole, width, smoothLink, brokenLink, wish);
    float between = smoothstep(0.395, 0.415, middleAway) * (1.0 + min(b.z, 0.0));
    color = mix(color, GILT * 0.95, smoothLink * between);
    color = mix(color, molten(0.80) * 0.62, brokenLink * between);
    if (wish != 0.0) { color = mix(color, wish > 0.0 ? GILT * 1.7 : molten(0.85) * 0.85, abs(wish) * smoothstep(0.24, 0.30, middleAway)); }

    if (map > 0.0 && living > 0.0 && kind < 3) {
        // Seen from far off: a pale disc with a dark heart, or a black one in a torn crown of fire.
        // One is lighter than the ground and one is darker, so they differ without colour too.
        float disc = clamp((0.44 - middleAway) / width + 0.5, 0.0, 1.0) * living * map;
        float heart = clamp((0.17 - middleAway) / width + 0.5, 0.0, 1.0);
        float tear = abs(fract(turnAngle * 0.6366198 + 0.5) - 0.5) * 1.5707963 * middleAway;
        float crown = clamp((middleAway - 0.335) / width + 0.5, 0.0, 1.0) * clamp((tear - 0.045) / width + 0.5, 0.0, 1.0);
        float3 sign2 = kind == 1 ? mix(float3(0.62, 0.55, 0.42), float3(0.02), heart) : mix(float3(0.006), float3(1.35, 0.36, 0.060), crown);
        // The stone still shows through, so the sign lies on the ground instead of the screen.
        color = mix(color, sign2 * (0.62 + 1.9 * dot(slab.rgb, float3(0.333))) * (1.0 + 0.7 * swell2), disc);
    }

    // Borders: a clean line of light, or a molten seam that wanders and breathes.
    // Captures that touch are one region: what parts them is only a trace.
    float2 edge2 = float2(1.0) - 0.80 * ground.within;
    float wire = hairline(ground.border.x, 0.032, width) * edge2.x;
    float seamAway = ground.border.y;
    if (lip.x < 0.5) {
        // Where a ring leans on the edge, the lip itself is part of it.
        float rim = abs(lip.x - 0.050);
        wire = max(wire, hairline(rim, 0.026, width) * vigil);
        haze += GILT * 0.17 * exp(-rim * 15.0) * vigil;
        seamAway = mix(seamAway, min(seamAway, rim), step(0.5, brood));
        // Whose turn it is: the near rim holds a quiet line for the Vigil, the far rim a torn one for the Brood.
        float isPit = CELL_A(int2(cell + floor(lip.yz * 1.2 + 0.5))).y;
        float mine = U.place3.x * smoothstep(0.75, 0.95, lip.z) * (1.0 - isPit) * (1.0 - vigil);
        float theirs = U.place3.y * smoothstep(0.75, 0.95, -lip.z) * (1.0 - isPit) * (1.0 - brood);
        float swell3 = 0.85 + 0.15 * sin(U.time.x * 1.6) * (1.0 - U.time.z);
        if (mine > 0.0) {
            color = mix(color, GILT * 1.35, hairline(rim, 0.0065, width) * mine * swell3);
            haze += GILT * 0.050 * exp(-rim * 13.0) * mine * swell3;
        }
        if (theirs > 0.0) {
            float tooth = abs(fract(spot.x * 4.5) * 2.0 - 1.0);
            float torn = hairline(abs(lip.x - 0.045 - 0.050 * tooth), 0.0085, width) * smoothstep(0.26, 0.36, noise2(spot * 3.7 + 11.0));
            color = mix(color, molten(0.90) * 1.1, torn * theirs * swell3);
            haze += EMBER * 0.10 * exp(-rim * 11.0) * theirs * swell3;
        }
    }
    // The line is white-hot where it is being drawn, so a light runs round the ring as it closes.
    float head = exp(-(ground.reveal - 0.16) * (ground.reveal - 0.16) * 46.0) * step(0.001, ground.reveal);
    color = mix(color, GILT * 2.7 + float3(5.0, 4.2, 3.0) * head, wire);
    haze += GILT * edge2.x * (0.17 * exp(-ground.border.x * 15.0) + 0.030 * exp(-ground.border.x * 4.5));
    float wander = noise2(spot * 9.0 + U.time.x * 0.15 * (1.0 - U.time.z));
    float molt = hairline(seamAway, 0.020 + 0.022 * wander, width) * edge2.y;
    color = mix(color, molten(0.74 + 0.35 * wander) * 1.4 + molten(1.2) * 1.2 * head, molt);
    haze += EMBER * edge2.y * (0.30 * exp(-seamAway * 13.0) + 0.05 * exp(-ground.border.y * 4.5));
    color += CORONA * 1.3 * ground.front.x + molten(0.90) * 0.40 * ground.front.y;

    if (b.x > 0.0) {
        // Bounty: a gold sigil, two rings with teeth between them, slowly turning.
        float angle = turnAngle + U.time.x * 0.10 * (1.0 - U.time.z);
        float rings = max(hairline(abs(middleAway - 0.492), 0.0095, width), hairline(abs(middleAway - 0.400), 0.0095, width));
        float tooth = abs(fract(angle * 1.9098593) - 0.5);
        float teeth = smoothstep(0.17 + width, 0.17 - width, tooth + (middleAway - 0.400) * 1.9)
            * step(0.400, middleAway) * step(middleAway, 0.492);
        float seal = max(rings, teeth) * b.x;
        float3 gold = float3(1.0, 0.62, 0.20);
        color = mix(color, gold * 1.35, seal);
        haze += gold * inside2 * 0.06 * exp(-abs(middleAway - 0.445) * 20.0) * b.x;
    }
    // How far inside the slab's own edge, and the frame that follows that edge.
    float inner = 0.455 - max(off.x, off.y);
    float slabFace = clamp(inner / width + 0.5, 0.0, 1.0);
    float3 stoneLight = 0.35 + 2.6 * slab.rgb;
    if (b.w > 0.0) {
        // The slab under the finger warms from its middle.
        color += float3(1.0, 0.86, 0.66) * stoneLight * slabFace * b.w * 0.16;
        color = mix(color, float3(1.0, 0.86, 0.66) * 1.1, hairline(abs(inner), 0.007 * bold, width) * b.w * 0.8);
    }
    if (mark.w > 0.0) {
        // Refused: the slab is framed and struck through, so it is plain without its light.
        float3 pale = float3(0.80, 0.86, 1.0);
        float strike = hairline(abs(fract((local.x + local.y) * 3.0) - 0.5) * 0.2357, 0.010 * bold, width) * step(max(off.x, off.y), 0.40);
        color += pale * stoneLight * slabFace * mark.w * 0.10;
        color = mix(color, pale * 0.85, max(hairline(abs(inner), 0.012 * bold, width), strike * 0.75) * mark.w);
    }
    if (b.z > 0.0) {
        // Targets: the whole slab is lit and framed. Where few can be picked, heavy corners close in on it.
        float strong = smoothstep(0.5, 1.0, b.z);
        float beat = 0.5 + 0.5 * sin(U.time.x * 3.2) * (1.0 - U.time.z);
        float3 lit = float3(1.0, 0.86, 0.66);
        color += lit * stoneLight * slabFace * mix(0.10, 0.17 + 0.07 * beat, strong);
        float frame = hairline(abs(inner), mix(0.006, 0.007, strong) * bold, width) * 0.75;
        float drawn = inner - 0.012 + 0.018 * beat;
        float bracket = hairline(abs(drawn), 0.017 * bold, width) * step(0.27, min(off.x, off.y)) * strong;
        color = mix(color, float3(1.0, 0.76, 0.46) * (1.05 + 0.45 * beat * strong), max(frame, bracket));
        haze += lit * 0.05 * exp(-abs(inner) * 16.0) * strong;
    }
    if (last > 0.5 && U.access.y > 0.5) {
        // Without colour to go by, the last fighter's slab has a frame as well.
        color = mix(color, float3(1.0, 0.88, 0.68), hairline(abs(max(off.x, off.y) - 0.445), 0.014 * bold, width) * (1.0 - max(b.z, 0.0)));
    }
    if (U.pulse.z >= 0.0) {
        float3 tint = U.pulse.w < 0.5 ? CORONA : (U.pulse.w < 2.5 ? EMBER * 1.5 : CORONA * 0.7);
        float age = U.pulse.z;
        float2 away = spot - U.pulse.xy;
        // What travels is dust and lifted ash, in the day's own light.
        float dust = ripple * (0.35 + 0.9 * noise2(spot * 2.6 + age * 1.5)) * smoothstep(0.3, 0.8, noise2(spot * 0.9));
        color = mix(color, U.mood2.xyz * 0.20 + sunColor(WORLD_PASS) * 0.050, clamp(dust * 0.75, 0.0, 0.6));
        // Reduce Motion: no travel, only this light, fading more slowly.
        float fade = exp(-age * mix(7.0, 3.5, U.time.z));
        fade *= mix(1.0, 0.35 * smoothstep(0.0, 0.15, age), U.access.z);
        // The first fighter of a side only lifts ash: the pool of light flares instead.
        color += tint * fade * 0.8 * step(U.pulse.w, 3.5) / (1.0 + 3.0 * dot(away, away));
    }
    float buried = mix(1.0, 0.03, pit);
    // On the winning screen the light closes in on the last ring.
    buried *= 1.0 - 0.65 * U.access.w * smoothstep(U.capture.z + 0.5, U.capture.z + 1.7, length(p.world.xz - U.capture.xy));
    float solid = 1.0;
    if (isFrozen) {
        // Whatever is drawn or lit on clear ice hides the water below it.
        float drawn = max(max(vigil * 0.42, seam * 0.75), max(max(wire, molt), max(smoothLink * between, brokenLink * between)));
        solid = max(1.0 - clearIce, max(drawn, slabFace * max(max(b.z, 0.0), mark.w) * 0.35));
        // Fighters throw no shadow on clear ice, but they darken it.
        solid = max(solid, (1.0 - open) * 0.8);
        color *= mix(1.0, solid, clearIce * 0.80);
        if (U.place3.w > 0.0) {
            // At match point his fire comes up through the ice, brightest in its cracks and round his head. What is drawn stays on top.
            float2 to = (spot - U.place6.xy) * float2(0.78, 0.92);
            float near = exp(-dot(to, to) * 0.16);
            float beat = 0.86 + 0.14 * sin(U.time.x * 1.6) * (1.0 - U.time.z);
            float3 fire = molten(0.62) * iceLine * near * 0.55
                + float3(1.0, 0.13, 0.015) * near * near * (0.05 + 0.30 * near) * (0.55 + 0.9 * noise2(spot * 1.4 + 3.0)) * (0.8 + 1.1 * iceSnow);
            color = color * (1.0 - 0.45 * U.place3.w * (1.0 - drawn)) + fire * beat * U.place3.w * (1.0 - 0.85 * drawn);
        }
    }
    float3 aired = addAir(color * buried, p.world, WORLD_PASS) + hushed(haze * buried, p.world.xz, WORLD_PASS);
    float veil = passing(screenPlace(p.world, WORLD_PASS), WORLD_PASS);
    return float4(mix(aired, passingFog(WORLD_PASS), veil), max(clamp(solid, 0.0, 1.0), veil));
}

// Where a ray under the floor meets the side of a standing square.
struct Strike {
    // A place on that side. For a mirror image, the place it shows.
    float3 at;
    float3 normal;
    // How much of the pixel it fills: 0 is a miss.
    float cover;
    // How far along the ray.
    float reach;
};

// Goes from square to square. With `mirror` above 0 the ray has met water that deep, `from` is on the water, and the way on
// leads through a mirrored world: what hangs down there is what stands above.
FN Strike strikeSide(float3 from, float3 way, float mirror, float width, WORLD_ARGS) {
    Strike hit;
    hit.at = from;
    hit.normal = float3(0.0, 0.0, 1.0);
    hit.cover = 0.0;
    hit.reach = 0.0;
    float2 flat2 = float2(abs(way.x) < 0.0001 ? 0.0001 : way.x, abs(way.z) < 0.0001 ? 0.0001 : way.z);
    float2 ahead = sign(flat2);
    int2 cell = int2(floor(from.xz + 0.5));
    bool isDeep = isWater(WORLD_PASS) && !isIce(WORLD_PASS);
    float floor2 = isDeep ? U.place.w * (mirror > 0.0 ? 2.0 : 1.0) : U.place2.w * 1.45;
    int steps = U.time.w < 0.5 ? 4 : 9;
    for (int i = 0; i < steps; i++) {
        float2 next = (float2(cell) + 0.5 * ahead - from.xz) / flat2;
        bool isX = next.x < next.y;
        float reach = isX ? next.x : next.y;
        cell += isX ? int2(int(ahead.x), 0) : int2(0, int(ahead.y));
        float y = from.y + way.y * reach;
        if (y < -floor2) { break; }
        if (isVoid(cell, WORLD_PASS)) { continue; }
        float3 at = float3(from.x + way.x * reach, mirror > 0.0 ? -2.0 * mirror - y : y, from.z + way.z * reach);
        float along = isX ? at.z : at.x;
        float hang = 99.0;
        if (isIce(WORLD_PASS)) {
            hang = U.place2.w * (0.80 + 0.45 * noise2(float2(along * 3.0, float(cell.x + cell.y))));
        } else if (!isDeep) {
            // Rock torn off at different depths, in blocks.
            float2 lot = float2(cell);
            hang = U.place2.w * (0.50 + 0.36 * hash1(lot + 0.3) + 0.44 * noise2(at.xz * 2.1 + 5.0) + 0.16 * hash1(float2(floor(along * 4.0), lot.x + lot.y)));
        }
        float cover = clamp((hang + at.y) / width + 0.5, 0.0, 1.0);
        if (cover <= 0.0) { continue; }
        // Smooth the upright edge of a corner whose other face looks away.
        float middle = isX ? float(cell.y) : float(cell.x);
        float past = along - middle;
        float outward = past > 0.0 ? 1.0 : -1.0;
        if (outward * (isX ? way.z : way.x) > 0.0) {
            int2 beside = cell + (isX ? int2(0, int(outward)) : int2(int(outward), 0));
            if (isVoid(beside, WORLD_PASS)) { cover = min(cover, clamp((0.5 - abs(past)) / width, 0.0, 1.0)); }
        }
        hit.at = at;
        hit.normal = isX ? float3(-ahead.x, 0.0, 0.0) : float3(0.0, 0.0, -ahead.y);
        hit.cover = cover;
        hit.reach = reach;
        return hit;
    }
    return hit;
}

FN float depthAt(float3 world, WORLD_ARGS) {
    float4 clip = U.viewProjection * float4(world, 1.0);
    return clip.z / clip.w;
}

// The floor, and below its edge the sides of the slabs. Premultiplied: clear ice and the pixels along an edge let through
// what lies behind them. An alpha below 0 means that nothing is here. `depth` is never nearer than the floor.
FN float4 shadeGround(GroundPoint p, OUT(float) depth, GROUND_ARGS) {
    depth = p.clip.z;
    float3 noTurn = float3(0.0);
    if (U.place3.z < 0.5) { return shadeFloor(p, p.world.xz, noTurn, float3(9.0, 0.0, 1.0), GROUND_PASS); }
    float3 to = p.world - eye(WORLD_PASS);
    float distance2 = length(to);
    float3 way = to / distance2;
    float width = distance2 * 2.0 * U.lens.x / U.lens.w;
    int2 cell = int2(floor(p.world.xz + 0.5));

    float2 f = p.world.xz - float2(cell);
    float3 lip = float3(0.0, 0.0, 1.0);
    float2 ahead = normalize(way.xz + 0.0001);
    bool isGone = isVoid(cell, WORLD_PASS);
    if (!isGone) {
        lip = lipOf(f, int(MARK(cell).x + 0.5));
        if (lip.x < 0.5) { lip.x -= isIce(WORLD_PASS) ? 0.10 * noise2(p.world.xz * 5.0) * noise2(p.world.xz * 1.7) : chipped(p.world.xz); }
    }
    // Along an edge that looks away, what broke off shows what lies behind.
    float hidden = dot(ahead, lip.yz);
    float pixel = width * mix(1.0, 1.0 / max(-way.y, 0.15), abs(hidden));

    if (isGone || (hidden > 0.0 && lip.x < -0.5 * pixel)) {
        Strike hit = strikeSide(p.world, way, 0.0, width, WORLD_PASS);
        if (hit.cover > 0.0) {
            depth = max(depth, depthAt(hit.at, WORLD_PASS));
            return float4(shadeSide(hit.at, hit.normal, 0.0, hit.at, noTurn, SURFACE_PASS) * hit.cover, hit.cover);
        }
        if (isWater(WORLD_PASS) && !isIce(WORLD_PASS) && way.y < -0.05) {
            // Down to the water, and on through the mirror.
            float3 onWater = p.world + way * (U.place.w / -way.y);
            float rough = U.place2.y > 3.5 ? 1.0 : 0.16;
            float2 slope = slopeNoise(onWater.xz * float2(2.6, 4.2) + U.time.x * 0.35 * (1.0 - U.time.z)).yz * 0.05 * rough;
            float3 bent = normalize(way + float3(slope.x, 0.0, slope.y));
            Strike image = strikeSide(onWater, bent, U.place.w, width, WORLD_PASS);
            if (image.cover > 0.0) {
                float3 seen = shadeSide(image.at, image.normal, 0.0, image.at, noTurn, SURFACE_PASS);
                float3 water = abyss(eye(WORLD_PASS), way, WORLD_PASS);
                // The nearer to the water line, the clearer.
                float clear2 = image.cover * mix(0.62, 0.34, rough) * smoothstep(1.4, 0.0, image.reach);
                depth = max(depth, depthAt(onWater, WORLD_PASS));
                return float4(mix(mix(water, seen * 0.80, clear2), passingFog(WORLD_PASS), passing(screenPlace(p.world, WORLD_PASS), WORLD_PASS)), 1.0);
            }
        }
        return float4(0.0, 0.0, 0.0, -1.0);
    }

    float cover = 1.0;
    if (hidden > 0.0) {
        cover = clamp(lip.x / pixel + 0.5, 0.0, 1.0);
    } else if (lip.x < 0.0 && !isIce(WORLD_PASS)) {
        // The fresh face of a chip, down to where the side begins.
        float3 at = float3(p.world.x, lip.x * 0.9, p.world.z);
        return float4(shadeSide(at, float3(lip.y, 0.0, lip.z), 1.0, at, noTurn, SURFACE_PASS), 1.0);
    }
    return shadeFloor(p, p.world.xz, noTurn, lip, GROUND_PASS) * cover;
}

// MARK: - Falling slabs

// A square of the field that has broken loose. `state.xz` is the square it was; what the ground shows there, it carries along.
FN UnitPoint placeSlab(float3 position, float2 normal, float2 tangent, float2 uv, float4 place, float4 pose,
                       float4 state, float4 look, WORLD_ARGS) {
    UnitPoint point = placeProp(position, normal, tangent, uv, place, pose, state, look, WORLD_PASS);
    // It has no use for a tangent and the light around it, but for its own normal and how it lies.
    point.tangent = float4(unpackOctahedral(normal), 1.0);
    point.glow = float3(place.w, pose.x, pose.y);
    point.local = position;
    return point;
}

// On the map every island wears the colour and the surface of its own place, 1 to 7 in the order of `Field`.
// `spot` is a place on that island's field, and `light` a pool of light on those that matter now.
FN float3 mapStone(float3 color, float2 spot, float2 local, float kind, float light, float width) {
    int place = int(kind + 0.5);
    float grey = dot(color, float3(0.30, 0.59, 0.11));
    float patch2 = noise2(spot * 0.75 + 3.0) * 0.65 + noise2(spot * 2.1) * 0.35;
    float3 tinted = grey * float3(1.02, 1.05, 1.12);
    if (place == 2) {
        // Black ice under snow, with pale cracks.
        float line = smoothstep(0.035 + width, 0.0, abs(noise2(spot * 1.05 + 9.0) - 0.5));
        tinted = (0.022 + grey * 0.42) * mix(float3(0.52, 0.86, 1.04), float3(2.7, 2.95, 3.1), max(smoothstep(0.50, 0.68, patch2), line * 0.6));
    } else if (place == 3) {
        tinted = grey * float3(0.66, 0.77, 0.69);
    } else if (place == 4) {
        tinted = grey * float3(1.10, 1.17, 1.38);
    } else if (place == 5) {
        // Wet: dark, with the sky in its puddles.
        tinted = grey * float3(0.48, 0.53, 0.57) + float3(0.050, 0.066, 0.076) * smoothstep(0.50, 0.60, patch2);
    } else if (place == 6) {
        // Fire in the joints.
        float joint = smoothstep(0.060 + width, 0.0, 0.5 - max(abs(local.x), abs(local.y)));
        tinted = grey * float3(0.62, 0.50, 0.44) + molten(0.62) * joint * (0.35 + 0.65 * patch2) * 0.85;
    } else if (place == 7) {
        tinted = grey * float3(1.16, 0.88, 0.66);
    }
    float pool = light * exp(-dot(spot, spot) * 0.110);
    return tinted * (0.85 + 0.15 * light + 2.0 * pool * float3(1.0, 0.86, 0.66)) + CORONA * 0.060 * pool;
}

FN float4 shadeSlab(UnitPoint p, GROUND_ARGS) {
    float cover = p.state.w >= 0.999 ? 1.0 : unitCoverage(p);
    float3 at = float3(p.state.x + p.local.x, p.local.y, p.state.z + p.local.z);
    float3 n = normalize(p.tangent.xyz);
    if (n.y > 0.75 && p.local.y > -0.12) {
        GroundPoint top;
        top.clip = p.clip;
        top.world = p.world;
        // Lower down there is less light, so nobody takes a drifting piece for a square of the field.
        float shade = mix(0.42, 1.0, smoothstep(-0.55, -0.05, p.world.y));
        float3 color = shadeFloor(top, at.xz, p.glow, float3(9.0, 0.0, 1.0), GROUND_PASS).rgb * shade;
        if (p.look.z > 0.5) {
            float width = length(p.world - eye(WORLD_PASS)) * 2.0 * U.lens.x / U.lens.w / 0.3;
            color = mapStone(color, at.xz, p.local.xz, p.look.z, p.look.w, width);
        }
        return float4(mix(color, passingFog(WORLD_PASS), passing(screenPlace(p.world, WORLD_PASS), WORLD_PASS)), cover);
    }
    float3 flat3 = normalize(float3(n.x, 0.0, n.z) + float3(0.0001, 0.0, 0.0));
    float3 side = shadeSide(at, normalize(mix(flat3, n, 0.7)), smoothstep(-0.12, 0.0, p.local.y), p.world, p.glow, SURFACE_PASS);
    if (int(p.look.z + 0.5) == 2) { side *= float3(0.75, 1.55, 1.95); }
    return float4(mix(side, passingFog(WORLD_PASS), passing(screenPlace(p.world, WORLD_PASS), WORLD_PASS)), cover);
}

// MARK: - Ash, embers and sparks

// Everything in the air comes from the clock and the maps, so nothing has to be stored.
FN SparkPoint placeSpark(int vertexIndex, int sparkIndex, WORLD_ARGS) {
    float2 corner = float2(vertexIndex == 1 || vertexIndex == 2 || vertexIndex == 4 ? 1.0 : -1.0,
                           vertexIndex == 2 || vertexIndex == 4 || vertexIndex == 5 ? 1.0 : -1.0);
    float index = float(sparkIndex);
    float time = U.time.x * (1.0 - U.time.z);
    float2 seed = hash2(float2(index * 0.731, 4.7));
    float2 other = hash2(float2(index * 0.417, 9.2));
    float2 focus = focusPoint(WORLD_PASS);
    float3 at = float3(0.0);
    float size = 0.0;
    float stretch = 1.0;
    float4 color = float4(0.0);

    if (sparkIndex < 616) {
        // Two embers for each square near the middle of the view, lit where a monster stands.
        int slot = sparkIndex / 2;
        int2 cell = int2(floor(focus + 0.5)) + int2(slot % 14 - 7, slot / 14 - 11);
        float4 a = CELL_A(cell);
        float living = int(a.x + 0.5) == 2 ? a.y * (1.0 - a.z) : 0.0;
        if (living > 0.05 && U.hero.x < 0.5) {
            float life = fract(time * (0.24 + 0.20 * seed.x) + seed.y);
            float2 sway = (float2(sin(life * 7.0 + seed.x * 6.0), cos(life * 6.0 + seed.y * 6.0)) * 0.10 + (other - 0.5) * 0.45);
            at = float3(float(cell.x) + sway.x, 0.35 + life * 1.5, float(cell.y) + sway.y);
            size = 0.013 * (0.6 + seed.y) * (1.0 - life * 0.6);
            stretch = 1.8;
            color = float4(molten(1.0 - 0.75 * life) * 1.3 * living * smoothstep(0.0, 0.1, life) * smoothstep(1.0, 0.7, life), 0.0);
        }
    } else if (sparkIndex < 680) {
        // A burst from the closing point.
        float age = U.pulse.z;
        if (age >= 0.0 && age < 1.2 && U.time.z < 0.5) {
            float angle = seed.x * 6.2831853;
            float speed = 1.2 + 3.4 * other.x;
            float run = speed * (1.0 - exp(-age * 2.6)) / 2.6;
            at = float3(U.pulse.x + cos(angle) * run, max(0.1 + (1.2 + 3.0 * other.y) * age - 4.5 * age * age, 0.01),
                        U.pulse.y + sin(angle) * run);
            size = 0.018 * (0.5 + seed.y) * (1.0 - age / 1.2);
            stretch = 1.5;
            color = float4((U.pulse.w < 0.5 ? CORONA * 2.4 : molten(1.0)) * (1.0 - age / 1.2), 0.0);
        }
    } else {
        // Ash drifting down and embers drifting up, in a block of air that follows the view.
        int air = U.place3.z > 0.5 ? int(U.place5.w + 0.5) : 0;
        bool isEmber = air == 0 && other.y < U.mood2.w * 0.75 + 0.25 * U.hero.x;
        float3 block = mix(float3(13.0, 4.5, 22.0), float3(9.0, 6.0, 13.0), U.hero.x);
        float fall = isEmber ? 0.42 : (air == 2 ? -8.5 : (air == 1 ? -0.42 : -0.16));
        float3 p = float3(seed.x, seed.y, other.x) * block + float3(air == 2 ? 0.9 : 0.17, fall, 0.07) * time * (0.6 + 0.8 * other.y);
        p += float3(sin(time * 0.7 + index), 0.0, cos(time * 0.6 + index * 1.7)) * 0.12;
        float3 corner3 = float3(focus.x, 0.0, focus.y) - float3(block.x, 0.0, block.z) * 0.5;
        float3 inside = (p - corner3) / block;
        at = corner3 + fract(inside) * block;
        float fade = smoothstep(0.0, 0.12, fract(inside.y)) * smoothstep(1.0, 0.8, fract(inside.y));
        size = isEmber ? 0.014 + 0.010 * seed.y : 0.011 + 0.014 * seed.x;
        stretch = isEmber ? 1.6 : 0.6 + 0.4 * abs(sin(time * 1.3 + index));
        color = isEmber ? float4(molten(0.85) * fade * (0.6 + 0.4 * sin(time * 5.0 + index)), 0.0)
                        : float4((U.mood2.xyz * 0.16 + sunColor(WORLD_PASS) * 0.05) * fade * 0.55, fade * 0.55);
        if (air == 1) {
            // Snow: larger, and pale in the moon.
            size = 0.013 + 0.018 * seed.x * seed.x;
            color = float4((U.mood2.xyz * 0.40 + sunColor(WORLD_PASS) * 0.07) * fade * 0.8, fade * 0.8);
        } else if (air == 2) {
            size = 0.006;
            color = float4((U.mood2.xyz * 0.42 + sunColor(WORLD_PASS) * 0.05) * fade * 0.55, fade * 0.35);
        }
    }

    SparkPoint point;
    point.corner = corner;
    point.color = color;
    point.kind = float4(0.0);
    if (size <= 0.0) {
        point.clip = float4(2.0, 2.0, 2.0, 1.0);
        return point;
    }
    // Never thinner than a pixel; dimmer instead.
    float width = length(at - eye(WORLD_PASS)) * 2.0 * U.lens.x / U.lens.w;
    float wide = max(size, width * 0.9);
    point.color *= size / wide;
    float3 world = at + column(U.cameraToWorld, 0) * corner.x * wide + column(U.cameraToWorld, 1) * corner.y * wide * stretch;
    // Rain falls in streaks, whichever way we look at it.
    if (sparkIndex >= 680 && U.place3.z > 0.5 && U.place5.w > 1.5) { world = at + column(U.cameraToWorld, 0) * corner.x * wide + float3(-0.10, 1.0, 0.0) * corner.y * 0.26; }
    point.clip = U.viewProjection * float4(world, 1.0);
    return point;
}

FN float4 shadeSpark(SparkPoint p, WORLD_ARGS) {
    float away = length(p.corner);
    float shape = smoothstep(1.0, 0.25, away);
    return p.color * shape * shape * (1.0 - clamp(U.place3.z - 1.0, 0.0, 1.0));
}

// MARK: - Post

// Bloom. The renderer runs, with a linear clamped sampler:
//   half size:  bloomPrefilter(scene)           quarter, 1/8, 1/16, 1/32: bloomDown(previous)
//   then back up, adding: 1/16 += bloomUp(1/32), 1/8 += bloomUp(1/16) … to half size.
// The half-size result is the `bloom` of finishFrame. `texel` is 1 / size of the image read.
FN float3 bloomPrefilter(float2 uv, float2 texel, IMAGE_ARGS) {
    float3 total = float3(0.0);
    float weight = 0.0;
    for (int i = 0; i < 4; i++) {
        float2 offset = float2(float(i % 2), float(i / 2)) * 2.0 - 1.0;
        float3 c = IMAGE_AT(uv + offset * texel * 0.5);
        float peak = max(c.x, max(c.y, c.z));
        // Only light sources glow. Weighting by brightness stops single pixels flickering.
        c *= clamp((peak - 0.55) / 0.9, 0.0, 1.0);
        float w = 1.0 / (1.0 + peak);
        total += min(c, float3(12.0)) * w;
        weight += w;
    }
    return total / weight;
}

FN float3 bloomDown(float2 uv, float2 texel, IMAGE_ARGS) {
    float3 sum = IMAGE_AT(uv) * 4.0;
    sum += IMAGE_AT(uv + texel * float2(-1.0, -1.0));
    sum += IMAGE_AT(uv + texel * float2(1.0, -1.0));
    sum += IMAGE_AT(uv + texel * float2(-1.0, 1.0));
    sum += IMAGE_AT(uv + texel * float2(1.0, 1.0));
    return sum / 8.0;
}

FN float3 bloomUp(float2 uv, float2 texel, IMAGE_ARGS) {
    float3 sum = IMAGE_AT(uv + texel * float2(-1.0, 0.0));
    sum += IMAGE_AT(uv + texel * float2(1.0, 0.0));
    sum += IMAGE_AT(uv + texel * float2(0.0, -1.0));
    sum += IMAGE_AT(uv + texel * float2(0.0, 1.0));
    sum *= 2.0;
    sum += IMAGE_AT(uv + texel * float2(-0.5, -0.5) * 2.0);
    sum += IMAGE_AT(uv + texel * float2(0.5, -0.5) * 2.0);
    sum += IMAGE_AT(uv + texel * float2(-0.5, 0.5) * 2.0);
    sum += IMAGE_AT(uv + texel * float2(0.5, 0.5) * 2.0);
    return sum / 12.0 * 0.85;
}

FN float3 curve(float3 x) {
    // An ACES-like curve in a wider space, so hot reds roll towards yellow and white.
    float3 a = float3(dot(x, float3(0.59719, 0.35458, 0.04823)), dot(x, float3(0.07600, 0.90834, 0.01566)),
                      dot(x, float3(0.02840, 0.13383, 0.83777)));
    float3 b = (a * (a + 0.0245786) - 0.000090537) / (a * (0.983729 * a + 0.4329510) + 0.238081);
    float3 c = float3(dot(b, float3(1.60475, -0.53108, -0.07367)), dot(b, float3(-0.10208, 1.10813, -0.00605)),
                      dot(b, float3(-0.00327, -0.07276, 1.07602)));
    return clamp(c, float3(0.0), float3(1.0));
}

// Exposure, bloom, tone curve, vignette and grain. `uv` runs 0…1 from the top left.
// Returns sRGB-encoded values: write them to a drawable WITHOUT an _srgb suffix
// (bgr10a2Unorm keeps the dark gradients free of bands).
FN float3 finishFrame(float3 hdr, float3 bloom, float2 uv, float4 lens, float4 time, float4 access) {
    float2 off = uv * 2.0 - 1.0;
    float shade = 1.0 - 0.16 * (1.0 - access.x) * dot(off * off, float2(0.8, 0.7));
    float3 color = curve((hdr + bloom * 0.075) * 1.55 * shade);
    float3 low = color * 12.92;
    float3 high = 1.055 * pow(max(color, float3(0.0031308)), float3(1.0 / 2.4)) - 0.055;
    float3 encoded = float3(color.x < 0.0031308 ? low.x : high.x, color.y < 0.0031308 ? low.y : high.y,
                            color.z < 0.0031308 ? low.z : high.z);
    float2 at = floor(uv * float2(lens.w * lens.y, lens.w));
    float grain = hash1(at + fract(time.y) * 511.0) + hash1(at + fract(time.y) * 293.0 + 71.0) - 1.0;
    float middle = dot(encoded, float3(0.3, 0.6, 0.1));
    return clamp(encoded + grain * 0.016 * (1.0 - 0.6 * middle) * (1.0 - access.x), float3(0.0), float3(1.0));
}

#include "FxCore.h"

#endif
