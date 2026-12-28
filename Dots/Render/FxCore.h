// Everything that burns, smokes, cuts or flies for a moment. Part of WorldCore.h, with the same rules:
// valid Metal and valid GLSL ES 3.00. docs/EFFECTS.md says what each number means.
//
// Nothing here has a memory: where a particle is follows from its number and the time alone.

#ifndef FX_CORE_H
#define FX_CORE_H

#ifdef __METAL_VERSION__
#define FX_ARGS \
    WORLD_ARGS, texture2d<float> fxShapes, texture2d<float> fxNoise, texture2d<float> fxRamp, texture2d<float> fxPath
#define FX_PASS WORLD_PASS, fxShapes, fxNoise, fxRamp, fxPath
#define FX_TEXEL(name, at) name.read(uint2(at))
#else
uniform sampler2D fxShapes;
uniform sampler2D fxNoise;
uniform sampler2D fxRamp;
uniform sampler2D fxPath;
#define FX_ARGS int unused
#define FX_PASS 0
#define FX_TEXEL(name, at) texelFetch(name, at, 0)
#endif

// One drawn layer, as Swift and tools/lookdev fill it in.
struct FxLayer {
    float4 place;
    float4 aim;
    float4 clock;
    float4 kind;
    float4 birth;
    float4 motion;
    float4 drift;
    float4 body;
    float4 turn;
    float4 strip;
    float4 sheet;
    float4 grow;
    float4 times;
    float4 fade;
    float4 more;
    float4 path;
};

struct FxPoint {
    float4 clip;
    float3 world;
    float2 uv;
    // Slash: along the strip, and how far the blade has come. Other strips and meshes: facing or side, and height.
    float2 across;
    float4 color;
    // x eaten away, y heat of the heart, z chance, w cell and, behind the point, how far the next frame has come.
    float4 wear;
    // Light of the effects' lamps, and how much of the sun gets here.
    float4 light;
    // The height over which it melts into the ground.
    float soft;
};

// MARK: - Reading a layer

FN bool fxHas(FxLayer layer, int flag) {
    return (int(layer.kind.w + 0.5) & flag) != 0;
}

// A curve of four keys.
FN float fxCurve(float4 times, float4 values, float at) {
    if (at <= times.x) { return values.x; }
    if (at < times.y) { return mix(values.x, values.y, (at - times.x) / max(times.y - times.x, 0.0001)); }
    if (at < times.z) { return mix(values.y, values.z, (at - times.y) / max(times.z - times.y, 0.0001)); }
    if (at < times.w) { return mix(values.z, values.w, (at - times.z) / max(times.w - times.z, 0.0001)); }
    return values.w;
}

FN float4 fxRampAt(float row, float share, FX_ARGS) {
    float x = clamp(share, 0.0, 1.0) * 31.0;
    int left = int(min(floor(x), 30.0));
    int y = int(row + 0.5);
    return mix(FX_TEXEL(fxRamp, int2(left, y)), FX_TEXEL(fxRamp, int2(left + 1, y)), x - float(left));
}

FN float4 fxChance(float number, float salt) {
    float2 a = hash2(float2(number * 0.7310 + salt * 3.17, salt * 91.70 + 4.7));
    float2 b = hash2(float2(number * 0.4170 + salt * 7.91, salt * 53.30 + 19.2));
    return float4(a, b);
}

// MARK: - Flight

FN float3 fxPathAt(FxLayer layer, int index, FX_ARGS) {
    int point = int(layer.path.x + 0.5) + index;
    return FX_TEXEL(fxPath, int2(point % 256, point / 256)).xyz;
}

// A place on the closed line through the path's points. `share` 0 and 1 are both the first point.
FN float3 fxTrack(FxLayer layer, float share, OUT(float3) along, FX_ARGS) {
    int points = int(layer.path.y + 0.5);
    float at = share * float(points);
    int index = min(int(at), points - 1);
    float3 one = fxPathAt(layer, index, FX_PASS);
    float3 two = fxPathAt(layer, (index + 1) % points, FX_PASS);
    // Both fires run towards the first point.
    along = (two - one) * (share < 0.5 ? -1.0 : 1.0);
    return mix(one, two, at - float(index));
}

// Where one particle is `age` seconds after its birth, away from the layer's place.
FN float3 fxFlight(FxLayer layer, int particle, float age, float life, float4 a, float4 b, FX_ARGS) {
    float scale = layer.place.w;
    int from = int(layer.birth.x + 0.5);
    float count = max(layer.kind.z, 1.0);
    float radius = layer.birth.y * scale;
    // Spread evenly round the circle and then shaken, so that few still make a ring.
    float around = 6.2831853 * ((float(particle) + a.x) / count + layer.kind.y);
    float3 out3 = float3(cos(around), 0.0, sin(around));
    float3 spot = float3(0.0);
    if (from == 1) {
        spot = out3 * radius * sqrt(a.y);
    } else if (from == 2) {
        spot = out3 * radius;
    } else if (from == 3) {
        spot = float3(fract(a.x * 7.31 + a.y) * 2.0 - 1.0, 0.0, a.y * 2.0 - 1.0) * radius;
        out3 = normalize(spot + float3(0.0001, 0.0, 0.0));
    } else if (from == 4) {
        float high = a.y * 2.0 - 1.0;
        out3 = float3(out3.x * sqrt(1.0 - high * high), high, out3.z * sqrt(1.0 - high * high));
        spot = out3 * radius;
    } else if (from == 5) {
        spot = (layer.aim.xyz - layer.place.xyz) * ((float(particle) + a.x) / count);
        out3 = float3(cos(a.y * 6.2831853), 0.0, sin(a.y * 6.2831853));
        spot += out3 * radius * b.y;
    } else if (from == 6 && layer.path.y > 0.5) {
        if (fxHas(layer, 16)) {
            float3 along;
            spot = fxTrack(layer, (float(particle) + 0.5) / count, along, FX_PASS) - layer.place.xyz;
        } else {
            spot = fxPathAt(layer, particle % int(layer.path.y + 0.5), FX_PASS) - layer.place.xyz;
        }
        out3 = float3(cos(a.y * 6.2831853), 0.0, sin(a.y * 6.2831853));
        spot += out3 * radius * b.y;
    }
    float3 middle = float3(0.0, layer.birth.w * scale, 0.0);
    spot += middle + float3(0.0, layer.birth.z * scale * a.z, 0.0);
    if (int(layer.kind.x + 0.5) == 4) {
        // A flying blade goes where it was aimed.
        float3 ahead = layer.aim.xyz - layer.place.xyz;
        out3 = normalize(float3(ahead.x, 0.0, ahead.z) + float3(0.0, 0.0, 0.0001));
    }

    float speed = mix(layer.motion.x, layer.motion.y, a.w) * scale;
    float gravity = layer.motion.w * scale;
    float drag = layer.drift.x;
    float run = drag > 0.01 ? (1.0 - exp(-drag * age)) / drag : age;
    float3 at = spot;
    if (fxHas(layer, 8)) {
        // Drawn in: slowly at first, then faster and faster.
        float3 away = spot - middle;
        float gone = speed * age * (0.25 + 1.2 * age / life) / max(length(away), 0.001);
        at = middle + away * max(1.0 - gone, 0.0);
    } else {
        float up = clamp(layer.motion.z * (0.65 + 0.70 * b.x), 0.0, 1.0);
        if (layer.more.x > 0.0) {
            float3 ahead = layer.aim.xyz - layer.place.xyz;
            out3 = mix(out3, normalize(ahead + float3(0.0, 0.0, 0.0001)), layer.more.x);
        }
        float3 way = normalize(out3 * (1.0 - up) + float3(0.0, up + 0.0001, 0.0));
        if (gravity > 0.0) {
            // Thrown: up, down, and to rest or into one more hop where it lands.
            float rise = way.y * speed;
            float land = (rise + sqrt(rise * rise + 2.0 * gravity * max(spot.y, 0.0))) / gravity;
            float air = min(age, land);
            float after = max(age - land, 0.0);
            float kept = layer.fade.w * gravity * land * 0.7;
            float slide = air + after * layer.fade.w * 0.6;
            float runs = drag > 0.01 ? (1.0 - exp(-drag * slide)) / drag : slide;
            at += float3(way.x, 0.0, way.z) * speed * runs;
            at.y = age < land ? spot.y + rise * age - 0.5 * gravity * age * age : max(kept * after - 0.5 * gravity * after * after, 0.0);
        } else {
            at += way * speed * run;
            // Hot smoke rises until the air holds it back.
            at.y += -gravity * (drag > 0.01 ? (age - run) / drag : 0.5 * age * age);
        }
    }
    if (abs(layer.drift.y) > 0.001) {
        float angle = layer.drift.y * run;
        float2 q = turned(at.xz, angle);
        at.x = q.x;
        at.z = q.y;
    }
    if (layer.drift.z > 0.0) {
        float loose = layer.drift.z * scale * min(age * 2.0, 1.0);
        at += loose * float3(sin(age * 2.6 + b.z * 40.0) + 0.5 * sin(age * 6.1 + a.x * 31.0),
                             0.6 * sin(age * 2.1 + b.w * 40.0), cos(age * 2.3 + a.w * 40.0) + 0.5 * sin(age * 5.3 + a.y * 27.0));
    }
    return at;
}

// MARK: - Vertices

// The corner of a strip or a mesh of `columns`: xy 0…1 across the whole.
FN float2 fxCorner(int vertexIndex, int columns, int rows) {
    int quad = vertexIndex / 6;
    int k = vertexIndex % 6;
    float2 corner = float2(k == 1 || k == 2 || k == 4 ? 1.0 : 0.0, k == 2 || k == 4 || k == 5 ? 1.0 : 0.0);
    return (float2(float(quad % columns), float(quad / columns)) + corner) / float2(float(columns), float(rows));
}

FN FxPoint placeFx(int vertexIndex, int particle, FxLayer layer, FX_ARGS) {
    FxPoint point;
    point.clip = float4(2.0, 2.0, 2.0, 1.0);
    point.world = float3(0.0);
    point.uv = float2(0.0);
    point.across = float2(0.0);
    point.color = float4(0.0);
    point.wear = float4(0.0);
    point.light = float4(0.0);
    point.soft = 0.0;

    int shape = int(layer.kind.x + 0.5);
    float scale = layer.place.w;
    float4 a = fxChance(float(particle), layer.kind.y);
    float wait = layer.kind.z > 1.5 ? fract(a.x * 5.7 + a.w * 3.1) : 0.0;
    // Two fires start opposite the path's first point and meet there.
    bool runs = fxHas(layer, 16) && layer.path.y > 0.5;
    float line = (float(particle) + 0.5) / max(layer.kind.z, 1.0);
    if (runs) { wait = abs(2.0 * line - 1.0); }
    float age = layer.clock.x - layer.clock.y * wait;
    float life = max(mix(layer.clock.z, layer.clock.w, a.z), 0.001);
    if (age < 0.0) { return point; }
    if (fxHas(layer, 1)) {
        // Reborn elsewhere each time.
        float cycle = floor(age / life);
        age -= cycle * life;
        a = fxChance(float(particle) + cycle * 17.0, layer.kind.y);
    } else if (age >= life) {
        return point;
    }
    float4 b = fxChance(float(particle), layer.kind.y + 0.37);
    float share = age / life;

    point.color = fxRampAt(layer.path.z, share, FX_PASS);
    float4 worn = fxRampAt(layer.path.z + 1.0, share, FX_PASS);
    if (point.color.a <= 0.002) { return point; }
    // No two burn alike.
    point.color.rgb *= layer.kind.z > 1.5 ? 0.70 + 0.60 * b.z : 1.0;
    float cell = layer.strip.w;
    if (fxHas(layer, 4)) { cell += min(share * layer.sheet.z, layer.sheet.z - 1.0); }
    point.wear = float4(worn.x, worn.y, b.w, cell);

    float size = mix(layer.body.x, layer.body.y, b.y) * scale * fxCurve(layer.times, layer.grow, share);
    if (size <= 0.0) { return point; }
    float half2 = size * 0.5;
    float3 middle = layer.place.xyz + fxFlight(layer, particle, age, life, a, b, FX_PASS);
    float angle = mix(layer.turn.x, layer.turn.y, a.y) + mix(layer.turn.z, layer.turn.w, b.x) * age;
    float3 ro = eye(WORLD_PASS);
    float3 right = column(U.cameraToWorld, 0);
    float3 up = column(U.cameraToWorld, 1);
    float3 world = middle;
    float bias = 0.0;
    // What runs along a line and doesn't fly lies along it.
    float3 along = float3(0.0);
    if (runs && layer.motion.y <= 0.0) { fxTrack(layer, line, along, FX_PASS); }

    if (shape == 0 && layer.more.z > 0.0) {
        // Stands with its foot where it was born, then tips over: a fang, a slab, a petal.
        float2 q = fxCorner(vertexIndex, 1, 1);
        float fallen = clamp((age - layer.strip.y) / max(layer.strip.x, 0.01), 0.0, 1.0);
        float lean = mix(layer.more.z, layer.more.w, fallen * fallen) + (a.x - 0.5) * 0.16;
        float2 off = middle.xz - layer.place.xz;
        float2 inwards = length(off) > 0.001 ? -normalize(off) : float2(cos(a.x * 6.2831853), sin(a.x * 6.2831853));
        float3 axis = float3(inwards.x * cos(lean), sin(lean), inwards.y * cos(lean));
        float3 side = normalize(cross(axis, ro - middle) + float3(0.00001, 0.0, 0.0));
        // Its curve bends the way it leans.
        side *= dot(side.xz, inwards) < 0.0 ? -1.0 : 1.0;
        world = middle + axis * (1.0 - q.y) * size * layer.body.z + side * (q.x - 0.5) * size;
        point.uv = q;
        point.soft = 0.05;
        bias = layer.fade.z * size;
    } else if (shape == 0) {
        float2 corner = fxCorner(vertexIndex, 1, 1) * 2.0 - 1.0;
        float2 halves = float2(half2, half2 * layer.body.z);
        float2 axis = float2(-sin(angle), cos(angle));
        if (layer.drift.w > 0.0) {
            float before = max(age - 0.016, 0.0);
            float3 way = (middle - layer.place.xyz - fxFlight(layer, particle, before, life, a, b, FX_PASS)) / max(age - before, 0.001);
            float2 seen = float2(dot(way, right), dot(way, up));
            float fast = length(seen);
            if (fast > 0.02) { axis = seen / fast; }
            halves.y *= 1.0 + layer.drift.w * fast;
        }
        if (dot(along, along) > 0.0) {
            float2 seen = float2(dot(along, right), dot(along, up));
            axis = seen / max(length(seen), 0.0001);
        }
        // Never thinner than a pixel; dimmer instead.
        float pixel = length(middle - ro) * U.lens.x / U.lens.w;
        float wide = max(halves.x, pixel);
        point.color.rgb *= halves.x / wide;
        halves = float2(wide, max(halves.y, pixel));
        float2 off = float2(axis.y, -axis.x) * corner.x * halves.x + axis * corner.y * halves.y;
        world = middle + right * off.x + up * off.y;
        point.uv = float2(corner.x, -corner.y) * 0.5 + 0.5;
        point.soft = min(size * 0.30, 0.22);
        bias = layer.fade.z * size;
    } else if (shape == 1) {
        float2 corner = fxCorner(vertexIndex, 1, 1) * 2.0 - 1.0;
        float2 off = turned(corner * float2(half2, half2 * layer.body.z), angle);
        if (dot(along, along) > 0.0) {
            float2 ahead = normalize(along.xz + float2(0.0, 0.0001));
            off = float2(-ahead.y, ahead.x) * corner.x * half2 - ahead * corner.y * half2 * layer.body.z;
        }
        world = float3(middle.x + off.x, middle.y + 0.004, middle.z + off.y);
        point.uv = corner * 0.5 + 0.5;
        bias = 0.02;
    } else if (shape == 2) {
        // Shoots up to its height, then stands.
        float2 q = fxCorner(vertexIndex, 24, 1);
        float round2 = q.x * 6.2831853 + angle;
        float shown = layer.strip.y > 0.0 ? 1.0 - pow(1.0 - clamp(age / layer.strip.y, 0.0, 1.0), 3.0) : 1.0;
        float3 out3 = float3(cos(round2), 0.0, sin(round2));
        world = middle + out3 * half2 * (1.0 + layer.strip.z * q.y) + float3(0.0, layer.body.w * scale * shown * q.y, 0.0);
        point.uv = float2(q.x * layer.fade.y, 1.0 - q.y);
        point.across = float2(abs(dot(out3, normalize(ro - middle))), q.y);
    } else if (shape == 3) {
        float2 q = fxCorner(vertexIndex, 32, 6);
        float round2 = q.x * 6.2831853 + angle;
        float high = q.y * 1.5707963;
        float3 out3 = float3(cos(round2) * cos(high), sin(high), sin(round2) * cos(high));
        world = middle + out3 * half2 * float3(1.0 + layer.strip.z * q.y, layer.body.z * layer.body.w, 1.0 + layer.strip.z * q.y);
        point.uv = float2(q.x * layer.fade.y, 1.0 - q.y);
        point.across = float2(abs(dot(out3, normalize(ro - world))), q.y);
    } else if (shape == 4) {
        // A crescent bent round the striker, its outer side the edge of the blade: widest behind the tip, thin at the tail.
        float2 q = fxCorner(vertexIndex, 24, 1);
        float3 ahead = layer.aim.xyz - layer.place.xyz;
        ahead = length(ahead.xz) > 0.01 ? normalize(float3(ahead.x, 0.0, ahead.z)) : float3(0.0, 0.0, 1.0);
        float3 side = float3(ahead.z, 0.0, -ahead.x) * cos(angle) + float3(0.0, sin(angle), 0.0);
        float bend = (q.x - 0.5) * layer.strip.x;
        float thick = min(layer.body.z, 1.0) * 0.60 * pow(max(sin(3.14159265 * pow(q.x, 1.7)), 0.0), 0.7);
        world = middle + (ahead * cos(bend) + side * sin(bend)) * half2 * (1.0 - thick * (1.0 - q.y));
        point.uv = float2(q.x * layer.fade.y, 1.0 - q.y);
        float came = clamp(age / max(layer.strip.y, 0.001), 0.0, 1.0);
        point.across = float2(q.x, 1.0 - (1.0 - came) * (1.0 - came));
        bias = layer.fade.z * 0.5;
    } else {
        // A strip along a line or a curve, always turned to the camera.
        float2 q = fxCorner(vertexIndex, 8, 1);
        float3 one = middle;
        float3 two = layer.aim.xyz;
        if (shape == 5 && fxHas(layer, 8)) {
            // Between where it was born and the layer's own middle, drawn from either end.
            two = layer.place.xyz + float3(0.0, layer.birth.w * scale, 0.0);
            if (layer.strip.y < 0.0) {
                float3 outer = one;
                one = two;
                two = outer;
            }
        }
        float3 at = middle;
        along = float3(0.0, 1.0, 0.0);
        if (shape == 5) {
            float came = clamp(age / max(abs(layer.strip.y), 0.001), 0.0, 1.0);
            along = two - one;
            at = one + along * q.x * came;
            if (layer.drift.z > 0.0) {
                float beat = floor(age * 24.0) + b.x * 50.0;
                float free = sin(q.x * 3.14159265) * layer.drift.z * scale;
                at += (float3(hash1(float2(q.x * 40.0, beat)), hash1(float2(beat, q.x * 40.0)), hash1(float2(q.x * 40.0 + 9.0, beat))) - 0.5) * 2.0 * free;
            }
            // A pattern that repeats is pulled along by the head, its links never stretch.
            float laid = layer.fade.y > 1.0 ? (1.0 + (q.x - 1.0) * came) * layer.fade.y : q.x;
            point.uv = float2(laid, 1.0 - q.y);
            // Spark, streak and wisp point up in the atlas: here they point ahead.
            int cellNow = int(cell + 0.5);
            if (cellNow == 1 || cellNow == 5 || cellNow == 63) { point.uv = float2(1.0 - q.y, 1.0 - q.x); }
        } else {
            // Rises out of the body, hangs, and is drawn away faster and faster.
            float tail = max(layer.drift.w, 0.10);
            float then = max(share - tail / life * q.x, 0.0);
            float soon = max(then - 0.02, 0.0);
            float3 lift = one + (float3(a.x - 0.5, 0.9 + 0.6 * a.y, a.z - 0.5) * 1.6) * scale;
            float go = then * then * (1.6 - 0.6 * then);
            float past = soon * soon * (1.6 - 0.6 * soon);
            at = mix(mix(one, lift, go), mix(lift, two, go), go);
            along = at - mix(mix(one, lift, past), mix(lift, two, past), past) + float3(0.0, 0.0001, 0.0);
            half2 *= 1.0 - 0.85 * q.x;
            point.uv = float2(1.0 - q.y, q.x);
        }
        float3 side = normalize(cross(along, ro - at) + float3(0.00001, 0.0, 0.0));
        world = at + side * (q.y - 0.5) * 2.0 * half2;
        point.across = float2(q.y * 2.0 - 1.0, q.x);
        bias = layer.fade.z * size;
    }

    point.world = world;
    point.clip = U.viewProjection * float4(world, 1.0);
    // Sorted as if it stood a little nearer, so that figures don't cut it in half.
    float3 to = ro - world;
    float4 nearer = U.viewProjection * float4(world + normalize(to) * min(bias, length(to) * 0.5), 1.0);
    point.clip.z = nearer.z / nearer.w * point.clip.w;
    if (fxHas(layer, 2)) {
        point.light = float4(fxLamps(world, WORLD_PASS), sunPool(middle.xz, WORLD_PASS));
        float fight = battle(WORLD_PASS);
        if (fight > 0.0) { point.light.w = mix(point.light.w, mix(0.24, 0.95, battlePool(middle.xz, WORLD_PASS)), fight); }
    }
    return point;
}

// MARK: - Pixels

// One cell of the atlas: r shape, g heat, b what goes last when it is eaten away, a light from above or a fine edge.
// `at` 0…1 from the top left; `dx`, `dy` its slope on the screen.
FN float4 fxShape(float index, float2 at, float2 dx, float2 dy, FX_ARGS) {
    float2 corner = float2(fract(index / 8.0) * 8.0, floor(index / 8.0));
    // Half a texel of the third smaller picture stays free, so that neighbours never shine through.
    float2 uv = (corner + clamp(at, 0.016, 0.984)) / 8.0;
#ifdef __METAL_VERSION__
    constexpr sampler shapeSampler(filter::linear, mip_filter::linear, address::clamp_to_edge, lod_clamp(0.0, 4.0));
    return fxShapes.sample(shapeSampler, uv, gradient2d(dx / 8.0, dy / 8.0));
#else
    return textureGrad(fxShapes, uv, dx / 8.0, dy / 8.0);
#endif
}

FN float4 fxNoiseAt(float2 at, float2 dx, float2 dy, FX_ARGS) {
#ifdef __METAL_VERSION__
    constexpr sampler noiseSampler(filter::linear, mip_filter::linear, address::repeat);
    return fxNoise.sample(noiseSampler, at, gradient2d(dx, dy));
#else
    return textureGrad(fxNoise, at, dx, dy);
#endif
}

// `slopeX` and `slopeY` say how fast point.uv changes from pixel to pixel; only the fragment stage can know.
// How much ground there is under a place: 1 on the field, 0 over a pit, the abyss or where the ground has fallen.
FN float fxFooting(float2 at, FX_ARGS) {
    if (U.place3.z < 0.5) { return 1.0; }
    int2 cell = int2(floor(at));
    float2 f = at - floor(at);
    float4 firm = float4(isVoid(cell, WORLD_PASS) ? 0.0 : 1.0, isVoid(cell + int2(1, 0), WORLD_PASS) ? 0.0 : 1.0,
                         isVoid(cell + int2(0, 1), WORLD_PASS) ? 0.0 : 1.0, isVoid(cell + int2(1, 1), WORLD_PASS) ? 0.0 : 1.0);
    // Half way between two middles lies the lip. It is chipped, so the fade is soft.
    return smoothstep(0.40, 0.58, mix(mix(firm.x, firm.y, f.x), mix(firm.z, firm.w, f.x), f.y));
}

FN float4 shadeFx(FxPoint point, FxLayer layer, float2 slopeX, float2 slopeY, FX_ARGS) {
    int shape = int(layer.kind.x + 0.5);
    float time = layer.clock.x;
    bool over = fxHas(layer, 2);
    float2 uv = point.uv;
    bool runs = shape >= 2 && shape < 6;
    if (runs) { uv += layer.sheet.xy * time; }
    float2 inCell = uv;
    if (runs) {
        inCell.x = uv.x - floor(uv.x);
        if (abs(layer.sheet.y) > 0.0) { inCell.y = uv.y - floor(uv.y); }
    }
    float cell = floor(point.wear.w + 0.001);
    float4 mask = fxShape(cell, inCell, slopeX, slopeY, FX_PASS);
    float later = point.wear.w - cell;
    if (later > 0.01) { mask = mix(mask, fxShape(cell + 1.0, inCell, slopeX, slopeY, FX_PASS), later); }
    // Marks as wide as three squares: a stored distance keeps their edges sharp.
    if ((cell > 7.5 && cell < 9.5) || (cell > 10.5 && cell < 13.5)) {
        float fine = clamp(length(slopeX + slopeY) * 16.0, 0.02, 0.5);
        mask.x = smoothstep(0.5 - fine, 0.5 + fine, mask.w) * (0.30 + 0.70 * mask.x) * smoothstep(0.0, 0.10, mask.x);
    }

    // Most of a cell is empty. The slopes are given, so leaving early is safe.
    if (mask.x < 0.004) { return float4(0.0); }
    bool isCloud = (cell > 1.5 && cell < 2.5) || (cell > 15.5 && cell < 31.5);

    // Eaten away from the thin places. What is about to go burns.
    float worn = point.wear.x;
    if (shape == 4) { worn = clamp(worn * (1.0 + 0.9 * (1.0 - point.across.x)), 0.0, 1.0); }
    if (shape == 2) { worn = clamp(worn * (1.0 + 0.9 * point.across.y), 0.0, 1.0); }
    float keep = 1.0;
    float burn = 0.0;
    float grain = 0.5;
    float billow = 0.5;
    if (worn > 0.001 || runs || over) {
        float fine = shape == 1 ? 1.3 : 0.62;
        float4 noise = fxNoiseAt(uv * fine + point.wear.zz * float2(7.3, 3.9) + float2(0.0, 0.04 * time), slopeX * fine, slopeY * fine, FX_PASS);
        grain = noise.x * 0.62 + noise.y * 0.38;
        billow = noise.y;
        // A mark on the ground goes in the order it was drawn, and comes when that runs backwards.
        float held = shape == 1 ? mix(grain, mask.z, 0.80) : mix(grain, mask.z, 0.40);
        float line = worn * 1.14;
        // Clouds thin out, everything else tears.
        float tear = isCloud ? 0.45 : 0.10;
        keep = worn > 0.001 ? smoothstep(line - tear, line, held + 0.0001) : 1.0;
        burn = layer.fade.x * smoothstep(0.0, 0.06, worn) * (1.0 - smoothstep(line, line + 0.12, held)) * keep;
    }
    // A cloud is thick: its body hides, only its hem lets light through.
    if (isCloud) { mask.x = 1.0 - (1.0 - mask.x) * (1.0 - mask.x); }
    float cover = mask.x * keep * point.color.a;
    // Marks need ground to lie on, and so does the dust that creeps over it.
    if (shape == 1) {
        cover *= fxFooting(point.world.xz, FX_PASS);
    } else if (shape == 0 && over && point.world.y < 0.6) {
        cover *= mix(fxFooting(point.world.xz, FX_PASS), 1.0, smoothstep(0.15, 0.6, point.world.y));
    } else if (shape == 2 && point.world.y < 2.2) {
        // A pillar with nothing to stand on has no foot.
        cover *= mix(fxFooting(point.world.xz, FX_PASS), 1.0, smoothstep(0.0, 2.2, point.world.y));
    }

    if (shape == 0) {
        cover *= smoothstep(0.0, max(point.soft, 0.0001), point.world.y);
    } else if (shape == 2) {
        // Thin where the wall is seen flat on, thick at its sides; open at the top.
        cover *= (1.0 - 0.55 * point.across.x) * (1.0 - smoothstep(min(layer.more.y, 0.999), 1.0, point.across.y) * (1.0 - step(0.999, layer.more.y))) * (0.45 + 1.1 * grain);
    } else if (shape == 3) {
        float rim = 1.0 - point.across.x;
        cover *= over ? 0.75 + 0.45 * rim : 0.05 + 1.30 * rim * rim * (0.4 + grain);
        // The picture is pinched at the top.
        if (!over) { cover *= 1.0 - 0.9 * smoothstep(0.70, 0.95, point.across.y); }
    } else if (shape == 4) {
        // Nothing before the edge of the blade, and a tail that fades behind it.
        float behind = point.across.y * 1.02 - point.across.x;
        cover *= smoothstep(0.0, 0.02, behind) * mix(0.30 + 0.70 * exp(-behind * 2.4), 1.0, step(0.999, point.across.y));
    }

    if (!over) {
        float3 tint = point.color.rgb;
        float most = max(tint.x, max(tint.y, tint.z));
        float3 hue = tint / max(most, 0.0001);
        // As metal does: hotter goes from red through orange and yellow to white, never through pink.
        // The thin parts keep a deeper colour than the ramp, or everything bright would look grey.
        float hot = clamp(mask.y * mask.y + 0.06 * most * mask.x, 0.0, 1.0);
        hue = pow(max(hue, float3(0.001)), float3(mix(1.20, 0.32, hot)));
        tint = hue * most * (0.40 + 0.90 * mask.y);
        tint += (most + 0.2) * hue * (shape == 1 ? 1.0 : 2.2) * burn;
        return float4(tint * cover * layer.sheet.w * layer.path.w, 0.0);
    }

    // Smoke, dust and dark. Light comes from the sun, the sky and the effects' lamps.
    // Clouds, bursts, husks and fangs know their own light from above.
    bool isLit = isCloud || (cell > 13.5 && cell < 15.5) || (cell > 47.5 && cell < 55.5);
    float above = isLit ? mask.w : 0.5;
    float day = isLit ? 0.06 + 2.60 * above * above + 0.45 * above : 1.0;
    // Billows: deep between the lobes, light on them.
    float relief = isCloud ? 0.62 + 0.75 * billow : 0.72 + 0.5 * grain;
    float3 lit = point.color.rgb * (sunColor(WORLD_PASS) * point.light.w * 0.20 * day + skyTint(WORLD_PASS) * 0.36 * (0.5 + 0.5 * day)
        + point.light.rgb * (0.85 - 0.45 * above)) * relief;
    // Fire sits deep inside and shows through where the cloud tears.
    float3 fire = molten(point.wear.y * (0.35 + 0.75 * mask.y) * (1.20 - 1.15 * smoothstep(0.10, 0.90, grain))) * 1.5 * smoothstep(0.0, 0.05, point.wear.y)
        + EMBER * burn * 1.2;
    float hides = clamp(cover * layer.sheet.w, 0.0, 1.0);
    return float4((lit + fire * layer.path.w) * hides, hides);
}

#endif
