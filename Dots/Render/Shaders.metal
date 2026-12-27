// The entry points. All of the look is in WorldCore.h.

#include "WorldCore.h"

constexpr sampler linearSampler(filter::linear, address::clamp_to_edge);
constexpr sampler shadowSampler(filter::linear, address::clamp_to_edge, compare_func::less_equal);
constexpr sampler surfaceSampler(filter::linear, mip_filter::linear, address::repeat, max_anisotropy(4));

// The bindings that every pass shares, in the order of WORLD_ARGS.
#define WORLD_BINDINGS \
    constant BoardUniforms &U [[buffer(1)]], \
    texture2d<float> cellA [[texture(0)]], \
    texture2d<float> cellB [[texture(1)]], \
    texture2d<float> groundMap [[texture(2)]], \
    depth2d<float> shadowMap [[texture(3)]], \
    texture2d<float> skyMap [[texture(10)]]

#define SURFACE_BINDINGS \
    WORLD_BINDINGS, \
    texture2d<float> colorMap [[texture(4)]], \
    texture2d<float> normalMap [[texture(5)]], \
    texture2d<float> ormMap [[texture(6)]]

#define GROUND_BINDINGS \
    SURFACE_BINDINGS, \
    texture2d<float> mudColor [[texture(7)]], \
    texture2d<float> mudNormal [[texture(8)]], \
    texture2d<float> mudOrm [[texture(9)]], \
    texture2d<float> linkMap [[texture(11)]], \
    texture2d<float> markMap [[texture(12)]]

/// One bad pixel would spread through the bloom, and a very bright one would undo the
/// smoothing of edges.
static float3 safe(float3 color) {
    return min(max(color, float3(0.0)), float3(100.0));
}

// MARK: - Fighters, walls and props

/// 32 bytes. The attributes are set up in BoardPipelines.
struct UnitVertex {
    float3 position [[attribute(0)]];
    float2 normal [[attribute(1)]];
    float2 tangent [[attribute(2)]];
    float2 uv [[attribute(3)]];
    uint4 bones [[attribute(4)]];
    float4 weights [[attribute(5)]];
};

/// The same memory layout as `UnitInstance` in Swift.
struct UnitInstance {
    float4 place;
    float4 pose;
    float4 state;
    float4 look;
};

struct UnitStage {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float4 tangent;
    float2 uv;
    float3 local;
    float3 glow;
    float4 state [[flat]];
    float4 look [[flat]];
};

static UnitStage packed(UnitPoint p, float4 position) {
    UnitStage out;
    out.position = position;
    out.world = p.world;
    out.normal = p.normal;
    out.tangent = p.tangent;
    out.uv = p.uv;
    out.local = p.local;
    out.glow = p.glow;
    out.state = p.state;
    out.look = p.look;
    return out;
}

static UnitPoint unpacked(UnitStage in) {
    UnitPoint p;
    p.clip = in.position;
    p.world = in.world;
    p.normal = in.normal;
    p.tangent = in.tangent;
    p.uv = in.uv;
    p.local = in.local;
    p.glow = in.glow;
    p.state = in.state;
    p.look = in.look;
    return p;
}

vertex UnitStage unitVertex(
    UnitVertex in [[stage_in]], uint id [[instance_id]], WORLD_BINDINGS,
    const device UnitInstance *units [[buffer(2)]],
    texture2d<float> skinMap [[texture(4)]])
{
    UnitInstance unit = units[id];
    UnitPoint p = skinUnit(
        in.position, in.normal, in.tangent, in.uv, int4(in.bones), in.weights,
        unit.place, unit.pose, unit.state, unit.look, SKIN_PASS);
    return packed(p, p.clip);
}

vertex UnitStage propVertex(
    UnitVertex in [[stage_in]], uint id [[instance_id]], WORLD_BINDINGS,
    const device UnitInstance *units [[buffer(2)]])
{
    UnitInstance unit = units[id];
    UnitPoint p = placeProp(
        in.position, in.normal, in.tangent, in.uv, unit.place, unit.pose, unit.state, unit.look, WORLD_PASS);
    return packed(p, p.clip);
}

vertex UnitStage slabVertex(
    UnitVertex in [[stage_in]], uint id [[instance_id]], WORLD_BINDINGS,
    const device UnitInstance *units [[buffer(2)]])
{
    UnitInstance unit = units[id];
    UnitPoint p = placeSlab(
        in.position, in.normal, in.tangent, in.uv, unit.place, unit.pose, unit.state, unit.look, WORLD_PASS);
    return packed(p, p.clip);
}

fragment float4 unitFragment(UnitStage in [[stage_in]], SURFACE_BINDINGS) {
    return float4(safe(shadeUnit(unpacked(in), SURFACE_PASS).rgb), 1.0);
}

fragment float4 propFragment(UnitStage in [[stage_in]], SURFACE_BINDINGS) {
    return float4(safe(shadeProp(unpacked(in), SURFACE_PASS).rgb), 1.0);
}

// Only what is appearing or vanishing pays for `discard_fragment`.

fragment float4 fadingUnitFragment(UnitStage in [[stage_in]], SURFACE_BINDINGS) {
    float4 color = shadeUnit(unpacked(in), SURFACE_PASS);
    if (color.a < 0.5) { discard_fragment(); }
    return float4(safe(color.rgb), 1.0);
}

fragment float4 fadingPropFragment(UnitStage in [[stage_in]], SURFACE_BINDINGS) {
    float4 color = shadeProp(unpacked(in), SURFACE_PASS);
    if (color.a < 0.5) { discard_fragment(); }
    return float4(safe(color.rgb), 1.0);
}

fragment float4 spectreFragment(UnitStage in [[stage_in]], WORLD_BINDINGS) {
    float4 color = shadeSpectre(unpacked(in), WORLD_PASS);
    return float4(safe(color.rgb), clamp(color.a, 0.0, 1.0));
}

// MARK: - Shadows

// These hand on only what is needed, so that nothing else is worked out.

struct ShadowStage {
    float4 position [[position]];
};

struct FadingShadowStage {
    float4 position [[position]];
    float3 local;
    float4 state [[flat]];
    float4 look [[flat]];
};

static ShadowStage shadowStage(float4 position) {
    ShadowStage out;
    out.position = position;
    return out;
}

static FadingShadowStage fadingShadowStage(UnitPoint p, float4 position) {
    FadingShadowStage out;
    out.position = position;
    out.local = p.local;
    out.state = p.state;
    out.look = p.look;
    return out;
}

vertex ShadowStage unitShadowVertex(
    UnitVertex in [[stage_in]], uint id [[instance_id]], WORLD_BINDINGS,
    const device UnitInstance *units [[buffer(2)]],
    texture2d<float> skinMap [[texture(4)]])
{
    UnitInstance unit = units[id];
    UnitPoint p = skinUnit(
        in.position, in.normal, in.tangent, in.uv, int4(in.bones), in.weights,
        unit.place, unit.pose, unit.state, unit.look, SKIN_PASS);
    return shadowStage(shadowPoint(p.world, WORLD_PASS));
}

vertex ShadowStage propShadowVertex(
    UnitVertex in [[stage_in]], uint id [[instance_id]], WORLD_BINDINGS,
    const device UnitInstance *units [[buffer(2)]])
{
    UnitInstance unit = units[id];
    UnitPoint p = placeProp(
        in.position, in.normal, in.tangent, in.uv, unit.place, unit.pose, unit.state, unit.look, WORLD_PASS);
    return shadowStage(shadowPoint(p.world, WORLD_PASS));
}

vertex FadingShadowStage fadingUnitShadowVertex(
    UnitVertex in [[stage_in]], uint id [[instance_id]], WORLD_BINDINGS,
    const device UnitInstance *units [[buffer(2)]],
    texture2d<float> skinMap [[texture(4)]])
{
    UnitInstance unit = units[id];
    UnitPoint p = skinUnit(
        in.position, in.normal, in.tangent, in.uv, int4(in.bones), in.weights,
        unit.place, unit.pose, unit.state, unit.look, SKIN_PASS);
    return fadingShadowStage(p, shadowPoint(p.world, WORLD_PASS));
}

vertex FadingShadowStage fadingPropShadowVertex(
    UnitVertex in [[stage_in]], uint id [[instance_id]], WORLD_BINDINGS,
    const device UnitInstance *units [[buffer(2)]])
{
    UnitInstance unit = units[id];
    UnitPoint p = placeProp(
        in.position, in.normal, in.tangent, in.uv, unit.place, unit.pose, unit.state, unit.look, WORLD_PASS);
    return fadingShadowStage(p, shadowPoint(p.world, WORLD_PASS));
}

fragment void fadingShadowFragment(FadingShadowStage in [[stage_in]]) {
    UnitPoint p = {};
    p.local = in.local;
    p.state = in.state;
    p.look = in.look;
    if (unitCoverage(p) < 0.5) { discard_fragment(); }
}

// MARK: - Ground, sky and sparks

struct GroundStage {
    float4 position [[position]];
    float3 world;
};

vertex GroundStage groundVertex(uint id [[vertex_id]], WORLD_BINDINGS) {
    GroundPoint p = placeGround(int(id), WORLD_PASS);
    GroundStage out;
    out.position = p.clip;
    out.world = p.world;
    return out;
}

/// The walls below the edges are further away than the floor that is drawn, never closer.
struct GroundColor {
    float4 color [[color(0)]];
    float depth [[depth(greater)]];
};

fragment GroundColor groundFragment(GroundStage in [[stage_in]], GROUND_BINDINGS) {
    GroundPoint p;
    p.clip = in.position;
    p.world = in.world;
    GroundColor out;
    float4 color = shadeGround(p, out.depth, GROUND_PASS);
    if (color.a < 0.0) { discard_fragment(); }
    out.color = float4(safe(color.rgb), clamp(color.a, 0.0, 1.0));
    return out;
}

/// A piece of the ground that has broken loose.
fragment float4 slabFragment(UnitStage in [[stage_in]], GROUND_BINDINGS) {
    float4 color = shadeSlab(unpacked(in), GROUND_PASS);
    if (color.a < 0.5) { discard_fragment(); }
    return float4(safe(color.rgb), 1.0);
}

struct FrameVertex {
    float4 position [[position]];
    float2 uv;
};

/// One triangle that covers the screen, as far away as possible. `uv` runs from the top
/// left.
vertex FrameVertex frameVertex(uint id [[vertex_id]]) {
    float2 corner = float2(float((id << 1) & 2), float(id & 2));
    FrameVertex out;
    out.position = float4(corner * 2.0 - 1.0, 1.0, 1.0);
    out.uv = float2(corner.x, 1.0 - corner.y);
    return out;
}

fragment float4 skyFragment(FrameVertex in [[stage_in]], WORLD_BINDINGS) {
    return float4(safe(shadeSky(in.position.xy, WORLD_PASS)), 1.0);
}

struct SparkStage {
    float4 position [[position]];
    float2 corner;
    float4 color [[flat]];
    float4 kind [[flat]];
};

vertex SparkStage sparkVertex(uint id [[vertex_id]], uint spark [[instance_id]], WORLD_BINDINGS) {
    SparkPoint p = placeSpark(int(id), int(spark), WORLD_PASS);
    SparkStage out;
    out.position = p.clip;
    out.corner = p.corner;
    out.color = p.color;
    out.kind = p.kind;
    return out;
}

fragment float4 sparkFragment(SparkStage in [[stage_in]], WORLD_BINDINGS) {
    SparkPoint p;
    p.clip = in.position;
    p.corner = in.corner;
    p.color = in.color;
    p.kind = in.kind;
    float4 color = shadeSpark(p, WORLD_PASS);
    return float4(safe(color.rgb), clamp(color.a, 0.0, 1.0));
}

// MARK: - Effects

#define FX_BINDINGS \
    WORLD_BINDINGS, \
    constant FxLayer &layer [[buffer(2)]], \
    texture2d<float> fxShapes [[texture(12)]], \
    texture2d<float> fxNoise [[texture(13)]], \
    texture2d<float> fxRamp [[texture(14)]], \
    texture2d<float> fxPath [[texture(15)]]

struct FxStage {
    float4 position [[position]];
    float3 world;
    float2 uv;
    float2 across;
    float4 color [[flat]];
    float4 wear [[flat]];
    float4 light;
    float soft [[flat]];
};

vertex FxStage fxVertex(uint id [[vertex_id]], uint particle [[instance_id]], FX_BINDINGS) {
    FxPoint p = placeFx(int(id), int(particle), layer, FX_PASS);
    FxStage out;
    out.position = p.clip;
    out.world = p.world;
    out.uv = p.uv;
    out.across = p.across;
    out.color = p.color;
    out.wear = p.wear;
    out.light = p.light;
    out.soft = p.soft;
    return out;
}

/// The color is multiplied by its opacity already. Opacity 0 only adds light.
fragment float4 fxFragment(FxStage in [[stage_in]], FX_BINDINGS) {
    FxPoint p;
    p.clip = in.position;
    p.world = in.world;
    p.uv = in.uv;
    p.across = in.across;
    p.color = in.color;
    p.wear = in.wear;
    p.light = in.light;
    p.soft = in.soft;
    float4 color = shadeFx(p, layer, dfdx(in.uv), dfdy(in.uv), FX_PASS);
    return float4(safe(color.rgb), clamp(color.a, 0.0, 1.0));
}

// MARK: - Bloom and finish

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
    /// x is how dark the frame is, and y how far it has withdrawn behind a menu, from 0 to 1.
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
    float grey = dot(color, float3(0.30, 0.59, 0.11));
    // Behind Pause the board keeps 45 % of its light. Bright spots keep less, so that words in
    // bone have a contrast of at least 4.5 even over white.
    float3 rested = mix(color, float3(grey), 0.6);
    color = mix(color, rested * 0.45 / (1.0 + 0.4 * rested), finish.fade.y);
    return float4(color * (1.0 - finish.fade.x), 1.0);
}
