// The whole look of the board: one file that is valid Metal and valid GLSL ES 3.00.
// Shaders.metal includes it for the game, tools/lookdev for pictures on any computer.
//
// The shared language is Metal's vector types plus the macros below. To stay valid in
// both: build vectors explicitly, keep decimal points in floats, assign struct fields one by
// one, and use no arrays, no mutable globals and no `mod`.

#ifndef BOARD_CORE_H
#define BOARD_CORE_H

#ifdef __METAL_VERSION__

#include <metal_stdlib>
using namespace metal;

#define FN static
#define CONST constant
#define OUT(type) thread type &
#define INOUT(type) thread type &
#define ATAN2(y, x) atan2(y, x)

#define BOARD_ARGS \
    constant BoardUniforms &U, texture2d<float> cellA, texture2d<float> cellB, texture2d<float> groundMap
#define BOARD_PASS U, cellA, cellB, groundMap
#define CELL_A(cell) cellA.read(uint2((cell) & 127))
#define CELL_B(cell) cellB.read(uint2((cell) & 127))
#define GROUND(cell) groundMap.read(uint2((cell) & 127))

// Needs a sampler with linear filtering, clamped to the edge.
#define IMAGE_ARGS texture2d<float> image, sampler imageSampler
#define IMAGE_AT(uv) image.sample(imageSampler, uv).rgb

#else

precision highp float;
precision highp int;
precision highp sampler2D;

#define float2 vec2
#define float3 vec3
#define float4 vec4
#define float4x4 mat4
#define int2 ivec2
#define FN
#define CONST const
#define OUT(type) out type
#define INOUT(type) inout type
#define ATAN2(y, x) atan(y, x)

// The including page declares `uniform BoardUniforms U` and the three samplers after
// this struct, through BOARD_GLOBALS.
#define BOARD_ARGS int boardUnused
#define BOARD_PASS 0
#define CELL_A(cell) texelFetch(cellA, (cell) & 127, 0)
#define CELL_B(cell) texelFetch(cellB, (cell) & 127, 0)
#define GROUND(cell) texelFetch(groundMap, (cell) & 127, 0)

#define IMAGE_ARGS sampler2D image
#define IMAGE_AT(uv) texture(image, uv).rgb

#endif

// The same memory layout as `BoardUniforms` in Swift. docs/DESIGN.md says what each means.
struct BoardUniforms {
    float4x4 cameraToWorld;
    float4 lens;
    float4 time;
    float4 turn;
    float4 pulse;
    float4 twist;
    float4 mood;
    float4 mood2;
    float4 sun;
    float4 hero;
    float4 access;
};

#ifndef __METAL_VERSION__
uniform BoardUniforms U;
uniform sampler2D cellA;
uniform sampler2D cellB;
uniform sampler2D groundMap;
#endif

// MARK: - Look

// Linear colours of the two forces and of the materials.
CONST float3 CORONA = float3(1.0, 0.78, 0.50);
CONST float3 EMBER = float3(1.0, 0.17, 0.022);
CONST float3 BRONZE = float3(0.42, 0.29, 0.165);
CONST float3 BASALT = float3(0.040, 0.042, 0.047);

// Highest thing a ray can meet, and highest thing that throws a shadow.
CONST float CEILING = 1.35;
CONST float SHADOW_CEILING = 0.78;
CONST float WALL_HEIGHT = 0.60;
CONST float WALL_RADIUS = 0.36;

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

// MARK: - Pieces

// What stands on one crossing.
struct Body {
    int kind;
    float seen;
    float dead;
    float ghost;
    float bounty;
    float flash;
    float mark;
    float seed;
    float3 center;
    float3 radii;
};

struct Hit {
    float t;
    // How much of the pixel the body covers, so that edges stay smooth.
    float cover;
    // Distance inside the outline, 0 at the edge, 1 in the middle.
    float edge;
    Body body;
};

FN float2 turned(float2 p, float angle) {
    float s = sin(angle);
    float c = cos(angle);
    return float2(p.x * c - p.y * s, p.x * s + p.y * c);
}

FN bool isInTwist(float2 spot, BOARD_ARGS) {
    float2 away = abs(spot - U.twist.xy);
    return U.twist.w > 0.5 && max(away.x, away.y) < 1.5;
}

// The travelling crest of a shockwave: 1 on the crest, 0 away from it.
FN float crest(float2 spot, BOARD_ARGS) {
    if (U.pulse.z < 0.0 || U.pulse.z > 1.6 || U.time.z > 0.5) { return 0.0; }
    float age = U.pulse.z;
    float reach = 7.5 * (1.0 - exp(-age * 1.9));
    float away = (length(spot - U.pulse.xy) - reach) / (0.13 + 0.30 * age);
    return exp(-away * away) * exp(-age * 2.6);
}

FN Body readBody(int2 cell, BOARD_ARGS) {
    Body body;
    float4 a = CELL_A(cell);
    body.kind = int(a.x + 0.5);
    body.seen = a.y;
    body.dead = a.z;
    body.ghost = a.w;
    body.bounty = 0.0;
    body.flash = 0.0;
    body.mark = 0.0;
    body.seed = 0.0;
    body.center = float3(0.0);
    body.radii = float3(1.0);
    if (body.kind == 0) { return body; }

    float4 b = CELL_B(cell);
    body.bounty = b.x;
    body.flash = b.y * (1.0 - 0.65 * U.access.z);
    body.mark = b.z;
    float2 spot = float2(cell);
    body.seed = hash1(spot + 3.7);
    float lift = b.w;
    if (isInTwist(spot, BOARD_PASS)) {
        spot = U.twist.xy + turned(spot - U.twist.xy, U.twist.z);
        lift += 0.10 * abs(sin(2.0 * U.twist.z));
    }
    lift += 0.16 * crest(spot, BOARD_PASS);
    lift += body.ghost * (0.24 + 0.025 * sin(U.time.x * 1.3 + body.seed * 6.0) * (1.0 - U.time.z));

    float size = 0.72 + 0.28 * smoothstep(0.0, 1.0, body.seen);
    if (body.kind == 1) {
        body.radii = float3(0.365, 0.165, 0.365) * size;
    } else if (body.kind == 2) {
        body.radii = float3(0.335, 0.265, 0.335) * size;
    } else {
        body.radii = float3(WALL_RADIUS, WALL_HEIGHT, WALL_RADIUS);
        lift -= WALL_HEIGHT * (1.0 - smoothstep(0.0, 1.0, body.seen));
    }
    float rest = body.kind == 3 ? 0.0 : body.radii.y;
    // Prisoners settle into the floor.
    lift -= 0.10 * body.dead * (1.0 - body.ghost) * (body.kind == 3 ? 0.0 : 1.0);
    body.center = float3(spot.x, rest + lift, spot.y);
    return body;
}

// MARK: - Light

FN float3 sunColor(BOARD_ARGS) {
    return U.mood.xyz * U.sun.w;
}

// What a polished surface sees in a direction: a dark vault, one long window of key light
// and a cold strip opposite. This is what gives obsidian and glass their shape.
FN float3 surroundings(float3 d, BOARD_ARGS) {
    float3 sun = U.sun.xyz;
    float3 across = normalize(cross(sun, float3(0.0, 1.0, 0.0)));
    float3 over = cross(across, sun);
    float facing = dot(d, sun);
    float u = dot(d, across);
    float v = dot(d, over);
    float window = smoothstep(0.60, 0.42, abs(u)) * smoothstep(0.085, 0.035, abs(v)) * step(0.0, facing);
    float haze = pow(max(facing, 0.0), 6.0);
    float3 color = U.mood.xyz * U.sun.w * (1.9 * window + 0.10 * haze);
    float3 opposite = normalize(float3(-sun.x, 0.45, -sun.z));
    color += U.mood2.xyz * 0.55 * smoothstep(0.88, 0.99, dot(d, opposite));
    color += U.mood2.xyz * (0.015 + 0.10 * smoothstep(-0.1, 1.0, d.y));
    // Below the horizon it sees the floor instead.
    return mix(float3(0.012, 0.012, 0.013) * U.sun.w * 0.4, color, smoothstep(-0.12, 0.05, d.y));
}

// How much of one body's shadow falls on a ray towards the light.
FN float3 bodyShadow(float3 p, float3 sun, Body body) {
    if (body.kind == 0 || body.seen <= 0.0) { return float3(1.0); }
    if (body.kind == 3) {
        // A pillar, measured in plan and in height.
        float2 along = normalize(sun.xz);
        float2 to = body.center.xz - p.xz;
        float ahead = dot(to, along);
        float side = abs(to.x * along.y - to.y * along.x);
        float run = max(ahead - 0.2, 0.0);
        float rise = p.y + run * sun.y / length(sun.xz);
        float soft = 0.025 + 0.085 * run;
        float top = body.center.y + WALL_HEIGHT;
        float block = smoothstep(soft, -soft, side - WALL_RADIUS * 0.94)
            * smoothstep(soft, -soft, rise - top) * smoothstep(-0.30, -0.12, ahead);
        return float3(1.0 - block);
    }
    float3 o = (p - body.center) / body.radii;
    float3 d = sun / body.radii;
    float a = dot(d, d);
    float b = dot(o, d);
    float ahead = -b / a;
    if (ahead <= 0.0) { return float3(1.0); }
    float miss = sqrt(max(dot(o, o) - b * b / a, 0.0));
    float soft = 0.05 + 0.22 * ahead;
    float block = smoothstep(1.0 + soft, 1.0 - soft, miss) * body.seen;
    // Living smoked glass lets some fire through.
    float3 through = body.kind == 2 ? float3(0.30, 0.045, 0.008) * (1.0 - body.dead) * (1.0 - 0.7 * miss) : float3(0.0);
    return mix(float3(1.0), max(through, float3(0.0)), block);
}

FN float3 sunlight(float3 p, int2 skip, BOARD_ARGS) {
    float3 sun = U.sun.xyz;
    float3 light = float3(1.0);
    float flat2 = max(length(sun.xz), 0.001);
    float tEnd = (SHADOW_CEILING - p.y) / max(sun.y, 0.05);
    int2 cell = int2(floor(p.xz + 0.5));
    float2 dir = float2(abs(sun.x) < 0.00001 ? 0.00001 : sun.x, abs(sun.z) < 0.00001 ? 0.00001 : sun.z);
    float2 side = float2(dir.x > 0.0 ? 1.0 : -1.0, dir.y > 0.0 ? 1.0 : -1.0);
    float2 next = (float2(cell) + 0.5 * side - p.xz) / dir;
    float2 each = float2(1.0) / abs(dir);
    int steps = U.time.w > 0.5 ? 5 : 3;
    for (int i = 0; i < steps; i++) {
        if (cell.x != skip.x || cell.y != skip.y) {
            light *= bodyShadow(p, sun, readBody(cell, BOARD_PASS));
        }
        float leave = min(next.x, next.y);
        if (leave > tEnd || flat2 < 0.01) { break; }
        if (next.x < next.y) {
            cell.x += int(side.x);
            next.x += each.x;
        } else {
            cell.y += int(side.y);
            next.y += each.y;
        }
    }
    return light;
}

FN float emberPower(Body body, BOARD_ARGS) {
    float breath = 0.90 + 0.10 * sin(U.time.x * 1.7 + body.seed * 40.0) * (1.0 - U.time.z);
    return (1.0 - body.dead) * body.seen * breath * (1.0 + 2.5 * body.flash);
}

// Light from the stones on the nine nearest crossings, and how much of the sky they hide.
FN float3 nearbyLight(float3 p, float3 n, int2 skip, OUT(float) open, BOARD_ARGS) {
    int2 middle = int2(floor(p.xz + 0.5));
    float3 light = float3(0.0);
    open = 1.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            int2 cell = middle + int2(x, y);
            Body body = readBody(cell, BOARD_PASS);
            if (body.kind == 0 || (cell.x == skip.x && cell.y == skip.y)) { continue; }
            float3 to = body.center - p;
            float away = length(to.xz);
            // Reaches zero before the next crossing out would come into play.
            float window = clamp(1.0 - away * away / 2.25, 0.0, 1.0);
            window *= window;
            float height = body.kind == 3 ? 0.30 : max(body.center.y, 0.05);
            float gap = max(away - body.radii.x * 0.86, 0.0);
            open *= 1.0 - 0.72 * body.seen * exp(-gap * (body.kind == 3 ? 5.0 : 8.5)) * window;
            float squared = dot(to, to) + 0.02;
            float facing = clamp(dot(n, to) / sqrt(squared) + 0.12, 0.0, 1.0);
            if (body.kind == 2) {
                light += EMBER * float3(1.0, 1.15, 1.0) * emberPower(body, BOARD_PASS)
                    * window * facing * 0.42 / (squared + 0.08);
            } else if (body.kind == 1) {
                // Light spills from the ring, so it hugs the stone.
                float power = (1.0 - body.dead) * body.seen * (1.0 + 7.0 * body.flash);
                light += CORONA * power * window * 0.62 * exp(-gap * 6.5) * exp(-height * 1.5);
            }
        }
    }
    return light;
}

// MARK: - Casting rays

// Where a ray meets a six-sided pillar standing on the floor. x enter, y leave, or x > y.
FN float2 pillarSpan(float3 o, float3 d, float turn, float radius, float top) {
    float2 span = float2(-1000.0, 1000.0);
    for (int i = 0; i < 3; i++) {
        float angle = turn + float(i) * 1.0471976;
        float2 n = float2(cos(angle), sin(angle));
        float speed = dot(d.xz, n);
        float at = dot(o.xz, n);
        float inv = 1.0 / (abs(speed) < 0.00001 ? 0.00001 : speed);
        float t1 = (-radius - at) * inv;
        float t2 = (radius - at) * inv;
        span.x = max(span.x, min(t1, t2));
        span.y = min(span.y, max(t1, t2));
    }
    float inv = 1.0 / (abs(d.y) < 0.00001 ? 0.00001 : d.y);
    float up = (top - o.y) * inv;
    float down = (-0.6 - o.y) * inv;
    span.x = max(span.x, min(up, down));
    span.y = min(span.y, max(up, down));
    return span;
}

// Tests one body. Adds the glow of rings the ray only just misses to `glow`.
FN void testBody(Body body, float3 ro, float3 rd, float width, INOUT(Hit) hit, INOUT(float3) glow, BOARD_ARGS) {
    if (body.kind == 0 || body.seen <= 0.0) { return; }
    if (body.kind == 3) {
        float2 span = pillarSpan(ro - body.center, rd, body.seed * 1.05, WALL_RADIUS * 0.93, WALL_HEIGHT);
        float cover = clamp((span.y - span.x) * 0.45 / width, 0.0, 1.0);
        if (cover > 0.0 && span.x > 0.0 && span.x < hit.t) {
            hit.t = span.x;
            hit.cover = cover;
            hit.edge = 1.0;
            hit.body = body;
        }
        return;
    }
    float3 o = (ro - body.center) / body.radii;
    float3 d = rd / body.radii;
    float a = dot(d, d);
    float b = dot(o, d);
    float near2 = -b / a;
    if (near2 <= 0.0) { return; }
    float3 closest = o + d * near2;
    float miss = length(closest);
    float pixel = width / body.radii.x;
    float cover = clamp((1.0 - miss) / pixel + 0.5, 0.0, 1.0) * smoothstep(0.0, 0.6, body.seen);

    if (body.kind == 1 && body.dead < 1.0 && miss < 1.5) {
        // The corona: brightest towards the key light, like the last bead of a sun.
        float bead = dot(closest / miss, normalize(U.sun.xyz * float3(1.0, 0.25, 1.0)));
        float out2 = max(miss - 1.0, 0.0);
        float halo = 0.34 * exp(-out2 * 17.0) + 0.10 * exp(-out2 * 5.0);
        halo *= smoothstep(0.34, 0.10, out2) * (0.60 + 0.40 * bead) * (1.0 - body.dead) * body.seen;
        glow += CORONA * halo * (1.0 - cover) * (1.0 + 5.0 * body.flash);
    }
    if (body.ghost > 0.0) {
        // A thin broken ring turning round a ghost.
        float t = (body.center.y - ro.y) / rd.y;
        float2 at = ro.xz + rd.xz * t - body.center.xz;
        float radius = length(at);
        float angle = ATAN2(at.y, at.x) + U.time.x * 0.35 * (1.0 - U.time.z) + body.seed * 6.0;
        float cut = smoothstep(0.30, 0.36, abs(fract(angle * 0.4774648) - 0.5));
        float thick = max(0.011, width * 0.8);
        float band = clamp((thick - abs(radius - 0.435)) / width + 0.5, 0.0, 1.0) * 0.011 / thick;
        float3 tint = body.kind == 1 ? CORONA : EMBER * 1.6;
        if (miss > 1.0 || t < near2) { glow += tint * band * (1.0 - cut) * 1.25 * body.ghost * body.seen; }
    }

    if (cover > 0.0) {
        float c = dot(o, o) - 1.0;
        float t = near2 - sqrt(max(b * b - a * c, 0.0)) / a;
        if (t > 0.0 && t < hit.t) {
            hit.t = t;
            hit.cover = cover;
            hit.edge = clamp(1.0 - miss, 0.0, 1.0);
            hit.body = body;
        }
    }
}

FN Hit emptyHit() {
    Hit hit;
    hit.t = 1000.0;
    hit.cover = 0.0;
    hit.edge = 0.0;
    hit.body.kind = 0;
    hit.body.seen = 0.0;
    hit.body.dead = 0.0;
    hit.body.ghost = 0.0;
    hit.body.bounty = 0.0;
    hit.body.flash = 0.0;
    hit.body.mark = 0.0;
    hit.body.seed = 0.0;
    hit.body.center = float3(0.0);
    hit.body.radii = float3(1.0);
    return hit;
}

// Walks the grid cell by cell and returns the first body the ray meets before `tEnd`.
// `skip` leaves out one crossing, so that a stone never sees itself.
FN Hit castRay(float3 ro, float3 rd, float tEnd, int steps, int2 skip, float width,
               INOUT(float3) glow, BOARD_ARGS) {
    Hit hit = emptyHit();
    int2 cell = int2(floor(ro.xz + 0.5));
    float2 dir = float2(abs(rd.x) < 0.00001 ? 0.00001 : rd.x, abs(rd.z) < 0.00001 ? 0.00001 : rd.z);
    float2 side = float2(dir.x > 0.0 ? 1.0 : -1.0, dir.y > 0.0 ? 1.0 : -1.0);
    float2 next = (float2(cell) + 0.5 * side - ro.xz) / dir;
    float2 each = float2(1.0) / abs(dir);

    for (int i = 0; i < steps; i++) {
        bool isSkipped = cell.x == skip.x && cell.y == skip.y;
        if (!isSkipped && !isInTwist(float2(cell), BOARD_PASS)) {
            testBody(readBody(cell, BOARD_PASS), ro, rd, width, hit, glow, BOARD_PASS);
        }
        float leave = min(next.x, next.y);
        if (hit.cover > 0.0 || leave > tEnd) { break; }
        if (next.x < next.y) {
            cell.x += int(side.x);
            next.x += each.x;
        } else {
            cell.y += int(side.y);
            next.y += each.y;
        }
    }

    // Stones on a turning box are not on whole crossings, so test all nine.
    if (U.twist.w > 0.5) {
        float2 mid = ro.xz + rd.xz * min(tEnd, 1.0);
        if (length(mid - U.twist.xy) < 3.2) {
            for (int i = 0; i < 9; i++) {
                int2 spot = int2(floor(U.twist.xy + 0.5)) + int2(i % 3 - 1, i / 3 - 1);
                if (spot.x == skip.x && spot.y == skip.y) { continue; }
                testBody(readBody(spot, BOARD_PASS), ro, rd, width, hit, glow, BOARD_PASS);
            }
        }
    }
    return hit;
}

// MARK: - Shading

// Molten colour from red heat (0) to white heat (1).
FN float3 molten(float heat) {
    float h = max(heat, 0.0);
    return EMBER * (0.30 * h + 1.9 * h * h) + float3(1.6, 0.85, 0.20) * h * h * h * h * h;
}

FN float3 bodyNormal(Hit hit, float3 p) {
    return normalize((p - hit.body.center) / (hit.body.radii * hit.body.radii));
}

// The ring just inside the outline of a living Onyx stone. Never thinner than two pixels.
FN float3 ring(Hit hit, float3 n, float width, BOARD_ARGS) {
    float pixel = width / hit.body.radii.x;
    float thick = max(0.040, 1.8 * pixel);
    float line = smoothstep(thick * 1.3, thick * 0.6, hit.edge);
    float bead = 0.5 + 0.5 * dot(normalize(float3(n.x, 0.0, n.z) + 0.0001), normalize(float3(U.sun.x, 0.0, U.sun.z)));
    float3 color = mix(float3(1.0, 0.60, 0.27), CORONA, bead) * line * (0.90 + 3.6 * bead * bead * bead * bead);
    color += float3(1.0, 0.52, 0.22) * exp(-hit.edge * 9.0) * 0.16 * (0.25 + bead * bead);
    return color * (1.0 + 4.0 * hit.body.flash);
}

// A cheap version of each body, for reflections.
FN float3 glimpse(Hit hit, float3 ro, float3 rd, float width, BOARD_ARGS) {
    float3 p = ro + rd * hit.t;
    float3 matte = float3(0.10, 0.095, 0.09);
    float3 n = hit.body.kind == 3 ? normalize(float3(p.x - hit.body.center.x, 0.1, p.z - hit.body.center.z)) : bodyNormal(hit, p);
    float3 dull = matte * (sunColor(BOARD_PASS) * max(dot(n, U.sun.xyz), 0.0) * 0.6 + U.mood2.xyz * 0.12);
    if (hit.body.kind == 3) { return dull * 0.8; }
    float3 live = hit.body.kind == 1
        ? ring(hit, n, width, BOARD_PASS)
        : molten(0.95 * smoothstep(0.12, 0.75, hit.edge)) * emberPower(hit.body, BOARD_PASS);
    return mix(live, dull, hit.body.dead);
}

FN float3 shadeWall(Hit hit, float3 p, float3 rd, float width, BOARD_ARGS) {
    float3 q = p - hit.body.center;
    float turn = hit.body.seed * 1.05;
    float detail = clamp(1.0 - width * 28.0, 0.0, 1.0);

    // The face with the largest reach is the one the point is on.
    float best = -1.0;
    float2 side = float2(1.0, 0.0);
    float second = -1.0;
    for (int i = 0; i < 6; i++) {
        float angle = turn + float(i) * 1.0471976;
        float2 n = float2(cos(angle), sin(angle));
        float reach = dot(q.xz, n) / (WALL_RADIUS * 0.93);
        if (reach > best) {
            second = best;
            best = reach;
            side = n;
        } else {
            second = max(second, reach);
        }
    }
    bool isTop = q.y > WALL_HEIGHT - 0.004;
    float along = dot(q.xz, float2(-side.y, side.x));
    float3 grain = slopeNoise(q.xz * 26.0 + hit.body.seed * 50.0);
    float3 broad = slopeNoise(q.xz * 7.0 + hit.body.seed * 90.0);
    float3 n;
    float tone = 0.75 + 0.5 * broad.x;
    float worn;
    if (isTop) {
        n = normalize(float3(-(broad.y * 0.05 + grain.y * 0.05 * detail), 1.0, -(broad.z * 0.05 + grain.z * 0.05 * detail)));
        // Worn, lighter rim.
        worn = smoothstep(0.86, 0.985, best);
        n = normalize(n + float3(side.x, 0.0, side.y) * worn * 0.9);
        // The mark: two crossing cuts, lit on one lip.
        float2 m = turned(q.xz, -turn - 0.7853982);
        float2 lineAt = abs(m);
        float reach = 0.19;
        float cutA = max(lineAt.x - 0.020, lineAt.y - reach);
        float cutB = max(lineAt.y - 0.020, lineAt.x - reach);
        float cut = min(cutA, cutB);
        float inside = clamp(-cut / width + 0.5, 0.0, 1.0);
        float2 slope = cutA < cutB ? float2(m.x > 0.0 ? 1.0 : -1.0, 0.0) : float2(0.0, m.y > 0.0 ? 1.0 : -1.0);
        slope = turned(slope, turn + 0.7853982);
        float lip = smoothstep(0.028, 0.0, abs(cut));
        n = normalize(n - float3(slope.x, 0.0, slope.y) * 0.8 * lip);
        tone *= mix(1.0, 0.22, inside);
    } else {
        // Drawn-out ribs down each face, and a few cross breaks.
        float3 rib = slopeNoise(float2(along * 17.0 + hit.body.seed * 40.0, q.y * 2.0));
        float crack = smoothstep(0.03, 0.0, abs(fract(q.y * 2.3 + hit.body.seed + 0.12 * broad.x) - 0.5));
        float2 bent = side + float2(-side.y, side.x) * (rib.y - 0.0) * 0.10;
        n = normalize(float3(bent.x, 0.02 + 0.25 * crack, bent.y));
        worn = smoothstep(0.90, 0.99, second) + smoothstep(WALL_HEIGHT - 0.05, WALL_HEIGHT, q.y);
        tone *= 0.62 + 0.5 * rib.x;
        tone *= 1.0 - 0.6 * crack;
    }
    tone *= 1.0 + 0.7 * clamp(worn, 0.0, 1.0);

    int2 own = int2(floor(hit.body.center.xz + 0.5));
    float open;
    float3 local = nearbyLight(p, n, own, open, BOARD_PASS);
    float3 key = sunColor(BOARD_PASS) * max(dot(n, U.sun.xyz), 0.0) * sunlight(p + n * 0.01, own, BOARD_PASS);
    float buried = isTop ? 1.0 : smoothstep(-0.1, 0.45, q.y);
    float3 albedo = float3(0.105, 0.103, 0.104) * tone;
    float3 color = albedo * (key + U.mood2.xyz * (0.20 + 0.18 * n.y) * open * buried + local * 0.8);
    float3 half2 = normalize(U.sun.xyz - rd);
    color += key * 0.035 * pow(max(dot(n, half2), 0.0), 18.0) * tone;
    return color;
}

// Light out: dusty, cold, with a trace of what it was.
FN float3 shadeDead(Hit hit, float3 p, float3 n, float3 rd, float width, BOARD_ARGS) {
    float3 q = (p - hit.body.center) / hit.body.radii;
    float3 grain = slopeNoise(p.xz * 30.0 + hit.body.seed * 70.0);
    float detail = clamp(1.0 - width * 28.0, 0.0, 1.0);
    float3 bumped = normalize(n + float3(grain.y, 0.0, grain.z) * 0.035 * detail);
    float dust = smoothstep(0.30, 0.95, n.y + 0.3 * (grain.x - 0.5));
    float3 body = hit.body.kind == 1 ? float3(0.030, 0.031, 0.034) : float3(0.062, 0.050, 0.045);
    float3 albedo = mix(body, float3(0.175, 0.165, 0.155), dust * (hit.body.kind == 1 ? 0.18 : 0.85));
    float radius = length(q.xz);
    if (hit.body.kind == 1) {
        // The ring is still there, as a pale scar.
        float scar = smoothstep(0.045 + width * 2.0, 0.02, abs(radius - 0.84));
        albedo = mix(albedo, float3(0.27, 0.25, 0.21), scar * (0.50 + 0.50 * grain.x));
    } else {
        // The core has burnt out: a hollow, with cracks running from it.
        float2 c = q.xz - rd.xz * 0.35;
        float hollow = smoothstep(0.46, 0.30, length(c) + 0.10 * (noise2(c * 5.0 + hit.body.seed * 9.0) - 0.5));
        float angle = ATAN2(c.y, c.x) * 0.9549297 + 0.8 * noise2(c * 4.0 + hit.body.seed * 20.0);
        float crack = smoothstep(0.075, 0.0, abs(fract(angle) - 0.5)) * smoothstep(0.95, 0.4, radius);
        albedo *= 1.0 - 0.72 * hollow;
        albedo *= 1.0 - 0.60 * crack * detail;
    }
    int2 own = int2(floor(hit.body.center.xz + 0.5));
    float open;
    float3 local = nearbyLight(p, n, own, open, BOARD_PASS);
    float3 key = sunColor(BOARD_PASS) * max(dot(bumped, U.sun.xyz), 0.0) * sunlight(p + n * 0.01, own, BOARD_PASS);
    float sky = 0.5 + 0.5 * n.y;
    float3 color = albedo * (key + U.mood2.xyz * 0.50 * sky * open + local * 0.7);
    float3 half2 = normalize(U.sun.xyz - rd);
    color += key * 0.02 * pow(max(dot(n, half2), 0.0), 24.0) * (1.0 - 0.7 * dust);
    if (U.access.y > 0.5) {
        // Without colour to go by, each dead stone carries its force's sign: a ring or a dot.
        float2 sign2 = q.xz - rd.xz * 0.25;
        float away = length(sign2);
        float shape = hit.body.kind == 1 ? abs(away - 0.42) - 0.085 : away - 0.30;
        float edge = width / hit.body.radii.x;
        color = mix(color, color * 0.25, clamp(0.5 - (shape - 0.05) / edge, 0.0, 1.0));
        color = mix(color, float3(0.30, 0.28, 0.25), clamp(0.5 - shape / edge, 0.0, 1.0));
    }
    color *= 1.0 - 0.45 * hit.body.ghost;
    // Increase Contrast: a steady, unlit outline.
    color = mix(color, float3(0.34, 0.33, 0.31), U.access.x * smoothstep(0.075, 0.045, hit.edge));
    // A ghost is thinner: cold light gathers at its edge.
    float3 rim = (hit.body.kind == 1 ? CORONA : EMBER * 1.3) * 0.45 + U.mood2.xyz * 0.25;
    color += rim * hit.body.ghost * pow(1.0 - clamp(-dot(n, rd), 0.0, 1.0), 2.0) * 1.1;
    return color;
}

FN float3 shadeOnyx(Hit hit, float3 n, float3 rd, float width, BOARD_ARGS) {
    float grazing = 1.0 - clamp(-dot(n, rd), 0.0, 1.0);
    float fresnel = 0.075 + 0.40 * grazing * grazing * grazing * grazing * grazing;
    float3 color = surroundings(reflect(rd, n), BOARD_PASS) * fresnel;
    // Volcanic glass is not quite opaque: a breath of brown near the light.
    color += U.mood.xyz * U.sun.w * 0.0065 * pow(max(dot(n, normalize(U.sun.xyz - rd)), 0.0), 7.0);
    return color + ring(hit, n, width, BOARD_PASS);
}

FN float3 shadeEmber(Hit hit, float3 p, float3 n, float3 rd, BOARD_ARGS) {
    // Follow the ray into the glass, in a space where the stone is a unit ball.
    float3 q = (p - hit.body.center) / hit.body.radii;
    q = normalize(q);
    float3 d = normalize(rd / hit.body.radii);
    float3 bent = refract(d, q, 0.72);
    float b = dot(q, bent);
    float miss2 = max(1.0 - b * b, 0.0);
    float miss = sqrt(miss2);
    const float CORE = 0.52;

    float flow = U.time.x * 0.10 * (1.0 - U.time.z);
    float heat = 0.0;
    if (miss < CORE) {
        float depth = sqrt(CORE * CORE - miss2);
        float3 s = (q + bent * (-b - depth)) / CORE;
        float3 at = s * 2.1 + float3(hit.body.seed * 31.0, flow, hit.body.seed * 17.0);
        float swirl = noise3(at);
        float crust = noise3(at * 2.3 + float3(0.0, -flow * 2.0, swirl * 1.6));
        float limb = depth / CORE;
        heat = (0.12 + 0.88 * limb) * smoothstep(0.0, 0.30, limb) * (0.40 + 0.72 * smoothstep(0.26, 0.68, 0.55 * swirl + 0.45 * crust));
    }
    float outside = max(miss - CORE * 0.92, 0.0);
    // Smoke swallows the light on its way out, so the rim stays dark.
    float3 color = molten(heat) * 1.55;
    color += EMBER * 0.26 * exp(-outside * 7.0);
    color *= emberPower(hit.body, BOARD_PASS);
    // The key light gathers on the far inside wall.
    float3 far = q + bent * (-2.0 * b);
    float focus = pow(max(-dot(far, U.sun.xyz), 0.0), 7.0);
    color += float3(0.75, 0.16, 0.035) * focus * 0.35 * U.sun.w * 0.4;

    float grazing = 1.0 - clamp(-dot(n, rd), 0.0, 1.0);
    float fresnel = 0.085 + 0.50 * grazing * grazing * grazing * grazing;
    return color + surroundings(reflect(rd, n), BOARD_PASS) * fresnel;
}

FN float3 shadeBody(Hit hit, float3 ro, float3 rd, float width, BOARD_ARGS) {
    float3 p = ro + rd * hit.t;
    if (hit.body.kind == 3) { return shadeWall(hit, p, rd, width, BOARD_PASS); }
    float3 n = bodyNormal(hit, p);
    float3 color = float3(0.0);
    if (hit.body.dead < 1.0) {
        color = hit.body.kind == 1
            ? shadeOnyx(hit, n, rd, width, BOARD_PASS)
            : shadeEmber(hit, p, n, rd, BOARD_PASS);
        if (U.time.w > 1.5) {
            // Neighbours show in the polish.
            float3 bounce = reflect(rd, n);
            float3 halo = float3(0.0);
            int2 own = int2(floor(hit.body.center.xz + 0.5));
            Hit seen = castRay(p, bounce, 1.6, 2, own, 0.06, halo, BOARD_PASS);
            float grazing = 1.0 - clamp(-dot(n, rd), 0.0, 1.0);
            float amount = 0.10 + 0.5 * grazing * grazing * grazing;
            if (seen.cover > 0.0) { color += min(glimpse(seen, p, bounce, 0.06, BOARD_PASS), float3(0.7)) * amount * seen.cover; }
        }
    }
    if (hit.body.dead > 0.0) {
        color = mix(color, shadeDead(hit, p, n, rd, width, BOARD_PASS), hit.body.dead);
    }
    // Struck: heat runs through the whole stone for a moment.
    float3 strike = hit.body.kind == 1 ? CORONA : float3(1.0, 0.45, 0.12);
    return color + strike * hit.body.flash * hit.body.flash * 0.35;
}

// MARK: - Floor

// What a capture has done to the floor at a point.
struct Ground {
    // How far each force's territory has taken over here, 0…1.
    float2 held;
    // Distance to each force's border, and the direction to it from Onyx's.
    float2 border;
    float2 toBorder;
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

FN void nearLine(float2 q, float2 end, float shown, INOUT(float) best, INOUT(float2) way) {
    float along = clamp(dot(q, end) / dot(end, end), 0.0, 1.0);
    float2 to = end * along - q;
    // An unfinished line is a distant line.
    float away = length(to) + (1.0 - shown) * 2.0;
    if (away < best) {
        best = away;
        way = to;
    }
}

FN Ground readGround(float2 p, BOARD_ARGS) {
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
    float2 wayOnyx = float2(1.0, 0.0);
    float2 wayEmber = float2(1.0, 0.0);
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
            if ((bits & 1) != 0) { nearLine(q, float2(1.0, 0.0), shown, nearOnyx, wayOnyx); }
            if ((bits & 2) != 0) { nearLine(q, float2(0.0, 1.0), shown, nearOnyx, wayOnyx); }
            if ((bits & 4) != 0) { nearLine(q, float2(1.0, 1.0), shown, nearOnyx, wayOnyx); }
            if ((bits & 8) != 0) { nearLine(q, float2(-1.0, 1.0), shown, nearOnyx, wayOnyx); }
            if ((bits & 16) != 0) { nearLine(q, float2(1.0, 0.0), shown, nearEmber, wayEmber); }
            if ((bits & 32) != 0) { nearLine(q, float2(0.0, 1.0), shown, nearEmber, wayEmber); }
            if ((bits & 64) != 0) { nearLine(q, float2(1.0, 1.0), shown, nearEmber, wayEmber); }
            if ((bits & 128) != 0) { nearLine(q, float2(-1.0, 1.0), shown, nearEmber, wayEmber); }
        }
    }
    ground.border = float2(nearOnyx, nearEmber);
    ground.toBorder = wayOnyx;
    if (code.x + code.y > 0.5) {
        // The change eats its way across the stone, with a ragged edge.
        float ragged = 0.30 * noise2(p * 5.0) + 0.12 * noise2(p * 17.0);
        float level = reveal * 1.55 - 0.05 - ragged;
        float taken = smoothstep(0.0, 0.14, level);
        float2 shape = float2(squareCode(code.x, f), squareCode(code.y, f));
        ground.held = shape * taken;
        float line = (level - 0.03) / (level > 0.03 ? 0.17 : 0.035);
        ground.front = shape * exp(-line * line) * step(reveal, 0.995);
    }
    return ground;
}

// Coverage of a line of half width `half2` whose centre is `away` from the pixel.
FN float hairline(float away, float half2, float width) {
    float wide = max(half2, 0.5 * width);
    return clamp((wide - away) / width + 0.5, 0.0, 1.0) * half2 / wide;
}

FN float3 shadeFloor(float3 p, float3 rd, float width, INOUT(float3) haze, BOARD_ARGS) {
    // The floor of a turning box turns with it.
    float2 spot = p.xz;
    float pit = 0.0;
    if (U.twist.w > 0.5) {
        float2 back = turned(spot - U.twist.xy, -U.twist.z);
        float inside = 1.5 - max(abs(back.x), abs(back.y));
        if (inside > 0.0) {
            spot = back + U.twist.xy;
            pit = smoothstep(0.05, 0.0, inside) * 0.8;
        } else if (isInTwist(spot, BOARD_PASS)) {
            pit = 1.0;
        } else {
            pit = smoothstep(0.05, 0.0, -inside) * 0.5;
        }
    }
    float detail = clamp(1.25 - width * 34.0, 0.0, 1.0);
    float fine = clamp(1.2 - width * 75.0, 0.0, 1.0);

    // Honed basalt: cloudy tone, faint veins, a fine tooth that catches the key light.
    float3 cloud = slopeNoise(spot * 0.43 + 11.0);
    float3 patchy = slopeNoise(spot * 1.9 + cloud.x * 1.4);
    // Each layer is turned a little, so the noise never lines up with the grid.
    float2 askew = float2(spot.x * 0.8 + spot.y * 0.6, spot.y * 0.8 - spot.x * 0.6);
    float3 grain = slopeNoise(askew * 17.0);
    float3 tooth = slopeNoise(float2(askew.x * 0.6 - askew.y * 0.8, askew.x * 0.8 + askew.y * 0.6) * 46.0 + 5.0);
    float2 slab = floor((spot + 4.5) / 8.0);
    float2 joint = abs(fract((spot + 4.5) / 8.0 + 0.5) - 0.5) * 8.0;
    float seam = hairline(min(joint.x, joint.y), 0.010, width);
    float tone = (0.74 + 0.26 * cloud.x + 0.26 * patchy.x) * (0.84 + 0.32 * hash1(slab));
    tone *= 1.0 + (0.26 * (grain.x - 0.5) + 0.38 * (tooth.x - 0.5) * fine) * detail;
    // Veins are long and nearly straight: noise stretched along one direction.
    // Dividing by the slope keeps them equally thin everywhere.
    float3 strand = slopeNoise(float2(askew.x * 0.11, askew.y * 0.95) + 40.0);
    float veinAway = abs(strand.x + 0.05 * patchy.x + 0.012 * grain.x - 0.52) / (0.25 + abs(strand.z));
    float vein = smoothstep(0.012 + width, 0.0, veinAway) * smoothstep(0.35, 0.9, cloud.x) * smoothstep(0.2, 0.9, abs(strand.z));
    float3 albedo = BASALT * tone * (1.0 + 0.9 * vein);
    float fleck = smoothstep(0.93, 0.99, tooth.x) * fine;
    albedo += float3(0.05, 0.055, 0.06) * fleck;
    albedo *= 1.0 - 0.7 * seam;
    float2 slope = (grain.yz * 0.010 + tooth.yz * 0.014 * fine) * detail + patchy.yz * 0.014;

    // The inlay: hairlines of bronze, and a stud on each crossing.
    float2 cell = floor(spot + 0.5);
    float2 local = spot - cell;
    float2 off = abs(local);
    float wear = 0.55 + 0.75 * noise2(spot * 3.1 + 70.0);
    float lines = max(hairline(off.x, 0.0080, width), hairline(off.y, 0.0080, width));
    float studAway = length(local);
    float stud = clamp((0.036 - studAway) / width + 0.5, 0.0, 1.0);
    float metal = max(lines * mix(wear, 1.0, U.access.x), stud);
    slope = mix(slope, local / 0.036 * 0.45, stud);

    Ground ground = readGround(spot, BOARD_PASS);
    if (isInTwist(p.xz, BOARD_PASS)) { ground = readGround(U.twist.xy + 90.0, BOARD_PASS); }

    float ripple = 0.0;
    if (U.pulse.z >= 0.0) {
        ripple = crest(spot, BOARD_PASS);
        float2 away = spot - U.pulse.xy;
        slope += away / max(length(away), 0.05) * ripple * 0.35;
    }

    float3 n = normalize(float3(-slope.x, 1.0, -slope.y));
    int2 nowhere = int2(1 << 20, 0);
    float open;
    float3 near2 = nearbyLight(p, n, nowhere, open, BOARD_PASS);
    float3 shadow = sunlight(float3(p.x, 0.002, p.z), nowhere, BOARD_PASS);
    // The key light comes through tall windows somewhere far off: broad soft shafts.
    float2 beam = normalize(float2(-U.sun.z, U.sun.x) + 0.0001);
    float shaft = noise2(float2(dot(spot, beam) * 0.30 + 2.6, 0.5)) + 0.10 * (patchy.x - 0.5);
    float3 key = sunColor(BOARD_PASS) * shadow * (0.50 + 1.12 * smoothstep(0.34, 0.60, shaft));
    float3 sky = U.mood2.xyz * open;
    float3 half2 = normalize(U.sun.xyz - rd);
    float glint = max(dot(n, half2), 0.0);

    float3 stone = albedo * (key * max(dot(n, U.sun.xyz), 0.0) + sky * 0.78 + near2);
    stone += key * (0.010 * pow(glint, 9.0) + 0.018 * pow(glint, 60.0)) * (0.6 + 0.8 * patchy.x);
    float3 bronze = BRONZE * (key * (0.085 + 0.34 * pow(glint, 10.0)) + sky * 0.42 + near2 * 0.45) * (1.0 + 0.8 * U.access.x);
    float3 color = mix(stone, bronze, metal);

    // Reflection of what stands on the floor.
    float water = ground.held.x;
    float lava = ground.held.y;
    float3 mirrored = float3(0.0);
    float3 bounceNormal = float3(0.0, 1.0, 0.0);
    float swellAt = 0.0;
    if (water > 0.0) {
        float3 swell = slopeNoise(spot * 2.6 + U.time.x * 0.09 * (1.0 - U.time.z));
        swellAt = smoothstep(0.35, 0.85, noise2(spot * float2(0.5, 1.5) + swell.x * 0.4));
        float2 bank = ground.toBorder / max(ground.border.x, 0.001) * exp(-ground.border.x * 26.0) * 0.30;
        float2 wave = swell.yz * 0.010 + bank;
        bounceNormal = normalize(float3(-wave.x, 1.0, -wave.y));
    }
    if (water > 0.0 || U.time.w > 0.5) {
        // Honed stone blurs what it mirrors; water doesn't.
        float blur = mix(0.09, width * 1.6, step(0.001, water));
        float3 bounce = reflect(rd, bounceNormal);
        float3 halo = float3(0.0);
        Hit seen = castRay(float3(p.x, 0.001, p.z), bounce, 0.75 / max(bounce.y, 0.2), 3, nowhere, blur, halo, BOARD_PASS);
        float3 vault = surroundings(bounce, BOARD_PASS) * mix(1.0, 0.16 + 0.75 * swellAt * swellAt, water);
        if (seen.cover > 0.0) { vault = mix(vault, glimpse(seen, p, bounce, blur, BOARD_PASS), seen.cover); }
        mirrored = vault + halo;
    }
    color += min(mirrored, float3(0.55)) * 0.055 * (0.5 + patchy.x) * (1.0 - metal) * (1.0 - water);

    if (water > 0.0) {
        // Still black water over the sunken floor: the stone shows only faintly.
        float3 deep = color * 0.05 + float3(0.0004, 0.0008, 0.0014);
        float3 still = deep + bronze * metal * 0.10 + min(mirrored, float3(2.4)) * 0.26;
        // The bank: the cut stone catches light on the far side and shades the near one.
        float lip = dot(ground.toBorder / max(ground.border.x, 0.001), normalize(U.sun.xz + 0.0001));
        still *= 1.0 - 0.75 * exp(-ground.border.x * 9.0) * clamp(0.4 + lip, 0.0, 1.0);
        still += albedo * key * 1.1 * clamp(-lip, 0.0, 1.0) * smoothstep(0.075, 0.055, ground.border.x);
        color = mix(color, still, water);
    }
    if (lava > 0.0) {
        // Plates of crust with fire between them.
        float2 q = spot * 2.35 + (float2(cloud.x, patchy.x) - 0.5) * 0.9;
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
        float2 lean = hash2(plate + 9.0) - 0.5;
        float crack = second - first;
        float flow = noise2(spot * 1.25 + float2(U.time.x * 0.07, 3.0) * (1.0 - U.time.z));
        float open2 = 0.012 + 0.075 * smoothstep(0.30, 0.75, flow);
        float3 tilt2 = normalize(float3(lean.x * 0.55 - slope.x * 1.5, 1.0, lean.y * 0.55 - slope.y * 1.5));
        float3 char2 = BASALT * 0.55 * (0.6 + 0.8 * grain.x);
        float lipLight = max(dot(tilt2, U.sun.xyz), 0.0);
        float3 plates = char2 * (key * lipLight * 1.25 + sky * 0.3 + near2 * 0.8);
        plates += key * 0.030 * pow(max(dot(tilt2, half2), 0.0), 40.0);
        plates = mix(plates, bronze * 0.45, metal * 0.55);
        float heat = smoothstep(open2 + 0.02 + width * 1.5, 0.0, crack);
        float3 burning = plates * (1.0 - heat) + molten(heat * (0.22 + 0.62 * smoothstep(0.2, 0.8, flow))) * 0.85;
        burning += EMBER * 0.085 * exp(-crack * 8.0) * (0.15 + 1.2 * flow * flow);
        color = mix(color, burning, lava);
    }

    // Borders. Corona is a clean wire; ember is a seam that wanders and breathes.
    float wire = hairline(ground.border.x, 0.016, width);
    color = mix(color, CORONA * 2.3, wire);
    haze += CORONA * (0.20 * exp(-ground.border.x * 15.0) + 0.035 * exp(-ground.border.x * 4.5));
    float wander = noise2(spot * 9.0 + U.time.x * 0.15 * (1.0 - U.time.z));
    float molt = hairline(ground.border.y, 0.017 + 0.020 * wander, width);
    color = mix(color, molten(0.72 + 0.35 * wander) * 1.35, molt);
    haze += EMBER * (0.30 * exp(-ground.border.y * 13.0) + 0.05 * exp(-ground.border.y * 4.5));

    // The edge of a spreading capture.
    color += CORONA * 1.3 * ground.front.x + molten(0.95) * 0.9 * ground.front.y;

    // Marks cut into the floor round a crossing.
    float4 b = CELL_B(int2(cell));
    float turnAngle = ATAN2(local.y, local.x);
    float bold = 1.0 + U.access.x;
    if (b.x > 0.0) {
        // Bounty: a gold seal, two rings with teeth between them, slowly turning.
        float angle = turnAngle + U.time.x * 0.10 * (1.0 - U.time.z);
        float rings = max(hairline(abs(studAway - 0.485), 0.0075, width), hairline(abs(studAway - 0.405), 0.0075, width));
        float tooth2 = abs(fract(angle * 1.9098593) - 0.5);
        float teeth = smoothstep(0.17 + width, 0.17 - width, tooth2 + (studAway - 0.405) * 2.1)
            * step(0.405, studAway) * step(studAway, 0.485);
        float seal = max(rings, teeth) * b.x;
        float3 gold = float3(1.0, 0.62, 0.20);
        color = mix(color, gold * (0.75 + 0.9 * pow(glint, 8.0)), seal);
        haze += gold * 0.045 * exp(-abs(studAway - 0.44) * 22.0) * b.x;
    }
    if (b.z > 0.0) {
        // Target: small ones are a lit diamond, large ones four arcs that close in.
        float beat = 0.5 + 0.5 * sin(U.time.x * 3.2) * (1.0 - U.time.z);
        float3 lit = float3(1.0, 0.86, 0.66) * (1.25 + 0.5 * beat);
        float mark;
        float glowAway;
        if (b.z < 0.75) {
            float diamond = off.x + off.y;
            mark = clamp((0.135 - diamond) / width + 0.5, 0.0, 1.0);
            mark = max(mark, hairline(abs(diamond - 0.215), 0.010 * bold, width));
            glowAway = max(diamond - 0.12, 0.0);
        } else {
            float radius = 0.455 - 0.020 * beat;
            float arc = smoothstep(0.13, 0.17, abs(fract(turnAngle * 0.6366198) - 0.5));
            mark = hairline(abs(studAway - radius), 0.017 * bold, width) * arc;
            glowAway = abs(studAway - radius);
        }
        color = mix(color, lit, mark);
        haze += lit * 0.09 * exp(-glowAway * 13.0);
    }
    if (U.turn.z > 0.5) {
        // The last stone: four short ticks, quiet and still.
        float2 from = abs(spot - U.turn.xy);
        float tick = max(hairline(from.x, 0.012 * bold, width) * step(0.40, from.y) * step(from.y, 0.50),
                         hairline(from.y, 0.012 * bold, width) * step(0.40, from.x) * step(from.x, 0.50));
        if (U.access.y > 0.5) { tick = hairline(abs(max(from.x, from.y) - 0.46), 0.012 * bold, width); }
        color = mix(color, float3(0.92, 0.80, 0.62) * 0.95, tick * (1.0 - b.z));
    }

    if (U.pulse.z >= 0.0) {
        float3 tint = U.pulse.w < 0.5 ? CORONA : (U.pulse.w < 2.5 ? EMBER * 1.5 : CORONA * 0.7);
        float age = U.pulse.z;
        float2 away = spot - U.pulse.xy;
        color += tint * ripple * ripple * 0.42 * (1.0 - 0.65 * U.access.z);
        // Reduce Motion: no travel, only this light, fading more slowly.
        float fade = exp(-age * mix(7.0, 3.5, U.time.z));
        fade *= mix(1.0, 0.35 * smoothstep(0.0, 0.15, age), U.access.z);
        color += tint * fade * 0.8 / (1.0 + 3.0 * dot(away, away));
    }
    float buried = mix(1.0, 0.03, pit);
    haze *= buried;
    return color * buried;
}

// MARK: - Air

FN float3 addAir(float3 color, float3 ro, float3 rd, float tFloor, float2 ndc, BOARD_ARGS) {
    // Low mist that drifts over the slab, and closes in at the edges of the view.
    float2 low = ro.xz + rd.xz * (tFloor - 0.7);
    float drift = U.time.x * 0.035 * (1.0 - U.time.z);
    float bank = noise2(low * 0.24 + float2(drift, drift * 0.4)) * 0.62 + noise2(low * 0.71 - drift * 1.3) * 0.38;
    float3 tint = U.mood2.xyz * 0.030 + U.mood.xyz * 0.018 * (1.0 + ndc.y - ndc.x * 0.6);
    float thick = U.mood.w * (1.0 - 0.5 * U.access.x);
    float amount = 0.07 * smoothstep(0.35, 0.85, bank) * thick;
    color = mix(color, tint * 1.1, clamp(amount, 0.0, 0.6));
    float2 far = abs(ndc) * float2(0.90, 0.94);
    float rim = smoothstep(0.62, 1.22, pow(pow(far.x, 4.0) + pow(far.y, 4.0), 0.25) + 0.22 * (bank - 0.5));
    color = mix(color, tint * 0.22, clamp(rim * (0.80 + 0.14 * thick), 0.0, 0.97));

    if (U.time.w > 0.5) {
        // Motes at two heights, too small to be more than a sparkle.
        for (int i = 0; i < 2; i++) {
            float height = 2.0 + 3.5 * float(i);
            float2 at = ro.xz + rd.xz * ((ro.y - height) / -rd.y);
            at += U.time.x * float2(0.045, -0.03) * (1.0 - U.time.z) * (1.0 + float(i));
            float2 id = floor(at * 0.8);
            float2 seed = hash2(id + 31.0 * float(i));
            float2 q = fract(at * 0.8) - 0.15 - 0.7 * seed;
            float size = 0.010 + 0.012 * seed.x;
            float lit = smoothstep(size, 0.0, length(q)) * step(0.55, seed.y);
            lit *= 0.5 + 0.5 * sin(U.time.x * 0.8 + seed.x * 40.0);
            color += U.mood.xyz * lit * 0.10 * (1.0 - rim);

            // Embers in the air rise slowly and flicker.
            float2 up = ro.xz + rd.xz * ((ro.y - height * 0.7) / -rd.y) + U.time.x * float2(0.10, 0.32) * (1.0 - U.time.z);
            float2 emberId = floor(up * 0.55);
            float2 other = hash2(emberId + 77.0 + 13.0 * float(i));
            float2 e = fract(up * 0.55) - 0.15 - 0.7 * other;
            float spark = smoothstep(0.014, 0.0, length(e * float2(1.0, 0.7))) * step(1.0 - 0.6 * U.mood2.w, other.y);
            color += EMBER * spark * 1.5 * (0.5 + 0.5 * sin(U.time.x * 5.0 + other.x * 50.0)) * (1.0 - rim);
        }
    }
    return color;
}

// MARK: - Views

FN float3 shadeHero(float2 pixel, BOARD_ARGS) {
    return float3(0.0);
}

// Linear HDR colour of one pixel. `pixel` is the centre of the pixel, origin top left.
FN float3 shadeBoard(float2 pixel, BOARD_ARGS) {
    if (U.hero.x > 0.0) { return shadeHero(pixel, BOARD_PASS); }
    float2 ndc = (pixel / U.lens.zw * 2.0 - 1.0) * float2(1.0, -1.0);
    float3 across = float3(U.cameraToWorld[0].x, U.cameraToWorld[0].y, U.cameraToWorld[0].z);
    float3 up = float3(U.cameraToWorld[1].x, U.cameraToWorld[1].y, U.cameraToWorld[1].z);
    float3 back = float3(U.cameraToWorld[2].x, U.cameraToWorld[2].y, U.cameraToWorld[2].z);
    float3 ro = float3(U.cameraToWorld[3].x, U.cameraToWorld[3].y, U.cameraToWorld[3].z);
    float3 rd = normalize(across * ndc.x * U.lens.x * U.lens.y + up * ndc.y * U.lens.x - back);
    rd.y = min(rd.y, -0.02);

    float tFloor = -ro.y / rd.y;
    float width = tFloor * 2.0 * U.lens.x / U.lens.w;
    float enter = max((CEILING - ro.y) / rd.y, 0.0);
    float3 start = ro + rd * enter;
    float left = tFloor - enter;

    // Front to back: the stones a pixel only partly covers, then what is behind them.
    float3 color = float3(0.0);
    float through = 1.0;
    int2 skip = int2(1 << 20, 0);
    int steps = U.time.w > 1.5 ? 7 : 5;
    for (int layer = 0; layer < 2; layer++) {
        float3 glow = float3(0.0);
        Hit hit = castRay(start, rd, left, steps, skip, width, glow, BOARD_PASS);
        color += glow * through;
        if (hit.cover <= 0.0 || hit.t > left) { break; }
        color += shadeBody(hit, start, rd, width, BOARD_PASS) * hit.cover * through;
        through *= 1.0 - hit.cover;
        skip = int2(floor(hit.body.center.xz + 0.5));
        if (through < 0.01) { break; }
    }
    if (through >= 0.01) {
        float3 haze = float3(0.0);
        color += (shadeFloor(ro + rd * tFloor, rd, width, haze, BOARD_PASS) + haze) * through;
    }
    return addAir(color, ro, rd, tFloor, ndc, BOARD_PASS);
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

#endif
