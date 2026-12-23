// A small path tracer for the app icon and key art: an eclipse, black stone, embers.
//
//   g++ -O3 -march=native -ffast-math -pthread render.cpp -o render
//   ./render <scene> <width> <height> <samples> <threads> <out.f32>
//
// Writes linear RGB floats, top row first. finish.py turns them into pictures.
// 1 unit is 1 step of the board's grid, y is up, the floor is y = 0.
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <thread>
#include <vector>

struct V {
    float x = 0, y = 0, z = 0;
    V() {}
    V(float a) : x(a), y(a), z(a) {}
    V(float a, float b, float c) : x(a), y(b), z(c) {}
};
static V operator+(V a, V b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
static V operator-(V a, V b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
static V operator*(V a, V b) { return {a.x * b.x, a.y * b.y, a.z * b.z}; }
static V operator/(V a, V b) { return {a.x / b.x, a.y / b.y, a.z / b.z}; }
static float dot(V a, V b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
static V cross(V a, V b) { return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x}; }
static float length(V a) { return std::sqrt(dot(a, a)); }
static V unit(V a) { return a * (1 / length(a)); }
static float mix(float a, float b, float t) { return a + (b - a) * t; }
static V mix(V a, V b, float t) { return a + (b - a) * t; }
static float clamp01(float v) { return std::min(1.f, std::max(0.f, v)); }
static float smooth(float a, float b, float v) {
    float t = clamp01((v - a) / (b - a));
    return t * t * (3 - 2 * t);
}
static const float PI = 3.14159265f;

struct Random {
    uint64_t state;
    float next() {
        state = state * 6364136223846793005ull + 1442695040888963407ull;
        uint32_t x = uint32_t(((state >> 18) ^ state) >> 27), r = uint32_t(state >> 59);
        return ((x >> r) | (x << ((32 - r) & 31))) * 2.3283064e-10f * 0.9999999f;
    }
};

// MARK: Noise

static float hash(int x, int y, int z) {
    uint32_t h = uint32_t(x) * 374761393u + uint32_t(y) * 668265263u + uint32_t(z) * 2147483647u;
    h = (h ^ (h >> 13)) * 1274126177u;
    return ((h ^ (h >> 16)) & 0xffffff) / 16777215.f;
}
static float noise(V p) {
    float fx = std::floor(p.x), fy = std::floor(p.y), fz = std::floor(p.z);
    int x = int(fx), y = int(fy), z = int(fz);
    float u = p.x - fx, v = p.y - fy, w = p.z - fz;
    u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v); w = w * w * (3 - 2 * w);
    auto row = [&](int j, int k) { return mix(hash(x, y + j, z + k), hash(x + 1, y + j, z + k), u); };
    return mix(mix(row(0, 0), row(1, 0), v), mix(row(0, 1), row(1, 1), v), w);
}
static float fbm(V p, int octaves) {
    float sum = 0, size = 0.5f;
    for (int i = 0; i < octaves; i++) {
        sum += noise(p) * size;
        p = p * 2.03f + V(17.1f, 3.7f, 9.2f);
        size *= 0.5f;
    }
    return sum / (1 - size * 2);
}

// MARK: Scene

enum Kind { ONYX, EMBER };
struct Stone { V at; Kind kind; float dead = 0; };
struct Edge { V a, b; };
struct Scene {
    V eye, target;
    float fov;             // vertical, degrees
    float tiltX = 0;       // shifts the picture up without bending the horizon
    V sunAt;               // direction to the eclipse
    float sunRadius;       // its angular radius, radians
    float corona = 1;
    V sky = V(0.0090f, 0.0100f, 0.0125f);
    float fog = 0.02f;
    float grid = 1;
    float gloss = 1;       // below 1 is a more polished floor
    float emberPower = 1;
    V key = V(0);          // light from the upper left, only for the board pictures
    V keyAt = unit(V(-0.6f, 0.42f, 0.1f));
    std::vector<Stone> stones;
    std::vector<Edge> border;    // of the captured water
    std::vector<V> water;        // its corners, in order, on the floor
};

static Scene S;
static V sunRight, sunUp;

static const V CORONA(1.0f, 0.80f, 0.54f), FIRE(1.0f, 0.105f, 0.014f);
static const float SHELL = 0.36f;

/// The light of the eclipse and the sky for a direction. `blur`, in radii of the eclipse,
/// spreads the thin rim out, for mirrors too rough to show it as a line.
static V sky(V d, float blur = 0) {
    float up = std::max(0.f, d.y);
    V colour = S.sky * (0.35f + 0.9f * std::exp(-up * 5));
    float c = dot(d, S.sunAt);
    if (c <= 0) return colour;
    float x = dot(d, sunRight), y = dot(d, sunUp);
    float r = std::atan2(std::sqrt(x * x + y * y), c) / S.sunRadius;
    if (r > 14) return colour;
    float angle = std::atan2(y, x);
    V round(std::cos(angle), std::sin(angle), 0);
    float disc = smooth(0.994f - blur, 1 + blur, r);
    float out = std::max(0.f, r - 1);
    float rim = 1 / (1 / 60.f + blur), inner = 1 / (1 / 22.f + blur);
    // Broad plumes that lean as they rise, with fine threads of light inside them.
    float lean = angle + (fbm(round * 2.1f + V(6.6f, 1.2f, 0), 2) - 0.5f) * 0.9f * out;
    V bent(std::cos(lean), std::sin(lean), 0);
    float plume = 0.25f + 1.9f * smooth(0.36f, 0.78f, fbm(bent * 1.35f + V(3.1f, 8.2f, out * 0.2f), 3));
    float thread = 0.72f + 0.5f * smooth(0.3f, 0.72f, fbm(bent * 7.5f + V(1.7f, 4.4f, out * 0.5f), 4));
    float light = 16 * std::exp(-out * rim) * rim / 60
        + 2.4f * std::exp(-out * inner) * inner / 22 * (0.75f + 0.25f * thread)
        + 0.17f * std::exp(-out * 5.0f) * plume * thread
        + 0.006f / (1 + out * out * 1.6f) * plume * thread;
    // The last bead of the sun, burning through at one place on the rim.
    float bead = std::cos(angle - 2.25f);
    light *= 0.72f + 0.6f * smooth(-0.4f, 1.0f, bead);
    float glow = 0.006f / (1 + r * r * 0.2f);
    V tint = mix(V(1.0f, 0.90f, 0.72f), CORONA, smooth(0, 0.35f, out));
    return colour * mix(0.3f, 1, disc) + tint * (light * S.corona * disc) + CORONA * (glow * S.corona * mix(0.25f, 1, disc));
}

static V airColour(V d) {
    V flat = unit(V(d.x, 0.015f, d.z));
    float c = std::max(0.f, dot(flat, unit(V(S.sunAt.x, 0.015f, S.sunAt.z))));
    return S.sky * 1.1f + CORONA * (0.012f * S.corona * std::pow(c, 14.f));
}

struct Hit {
    float t = 1e9f;
    int stone = -1;   // -1 floor
    V n;
};

static bool ellipsoid(V o, V d, V c, V r, float &near, float &far) {
    V p = (o - c) / r, q = d / r;
    float a = dot(q, q), b = dot(p, q), k = dot(p, p) - 1, s = b * b - a * k;
    if (s <= 0) return false;
    s = std::sqrt(s);
    near = (-b - s) / a;
    far = (-b + s) / a;
    return true;
}
static V stoneRadii(const Stone &s) { return s.kind == ONYX ? V(0.37f, 0.15f, 0.37f) : V(SHELL); }

static Hit trace(V o, V d, int skip = -1) {
    Hit hit;
    if (d.y < -1e-6f) hit.t = -o.y / d.y, hit.n = V(0, 1, 0);
    if (hit.t < 1e-4f) hit.t = 1e9f;
    for (int i = 0; i < int(S.stones.size()); i++) {
        if (i == skip) continue;
        float a, b;
        V r = stoneRadii(S.stones[i]);
        if (!ellipsoid(o, d, S.stones[i].at, r, a, b)) continue;
        float t = a > 1e-3f ? a : b;
        if (t > 1e-3f && t < hit.t) {
            hit.t = t;
            hit.stone = i;
            V p = o + d * t - S.stones[i].at;
            hit.n = unit(p / (r * r));
        }
    }
    return hit;
}

/// How much light gets past the stones. Smoked glass lets a little of its own colour through.
static V shadow(V o, V d, float reach, int skip) {
    V pass(1);
    for (int i = 0; i < int(S.stones.size()); i++) {
        if (i == skip) continue;
        float a, b;
        if (!ellipsoid(o, d, S.stones[i].at, stoneRadii(S.stones[i]), a, b) || b < 1e-3f || a > reach) continue;
        if (S.stones[i].kind == ONYX) return V(0);
        pass = pass * V(0.10f, 0.05f, 0.04f);
    }
    return pass;
}

static void basis(V n, V &t, V &b) {
    t = unit(std::fabs(n.y) < 0.9f ? cross(V(0, 1, 0), n) : cross(V(1, 0, 0), n));
    b = cross(n, t);
}
static V cosine(V n, Random &rng) {
    float u = rng.next(), a = 2 * PI * rng.next(), r = std::sqrt(u);
    V t, b;
    basis(n, t, b);
    return unit(t * (r * std::cos(a)) + b * (r * std::sin(a)) + n * std::sqrt(1 - u));
}
static V microNormal(V n, float alpha, Random &rng) {
    float u = rng.next(), a = 2 * PI * rng.next();
    float c = std::sqrt((1 - u) / (1 + (alpha * alpha - 1) * u)), s = std::sqrt(std::max(0.f, 1 - c * c));
    V t, b;
    basis(n, t, b);
    return unit(t * (s * std::cos(a)) + b * (s * std::sin(a)) + n * c);
}
static V reflect(V d, V n) { return d - n * (2 * dot(d, n)); }
static V fresnel(V f0, float c) {
    float k = std::pow(1 - clamp01(c), 5.f);
    return f0 + (V(1) - f0) * k;
}

/// Signed distance to the water's edge: negative inside.
static float waterEdge(V p) {
    if (S.water.empty()) return 1e9f;
    float best = 1e9f;
    bool inside = false;
    size_t count = S.water.size();
    for (size_t i = 0, j = count - 1; i < count; j = i++) {
        V a = S.water[i], b = S.water[j];
        float ex = b.x - a.x, ez = b.z - a.z, px = p.x - a.x, pz = p.z - a.z;
        float t = clamp01((px * ex + pz * ez) / (ex * ex + ez * ez));
        best = std::min(best, std::hypot(px - ex * t, pz - ez * t));
        if ((a.z > p.z) != (b.z > p.z) && p.x < (b.x - a.x) * (p.z - a.z) / (b.z - a.z) + a.x) inside = !inside;
    }
    return inside ? -best : best;
}

struct Ground { V base, f0, n, glow; float alpha; };

static Ground ground(V p, float distance) {
    Ground g;
    V q(p.x, 0, p.z);
    float grain = fbm(q * 34, 3), cloud = fbm(q * 0.8f + V(5, 0, 2), 4);
    float vein = std::fabs(fbm(q * 0.55f + V(cloud * 1.6f, 0, 7), 4) - 0.5f);
    vein = 1 - smooth(0, 0.018f, vein);
    float fade = 1 / (1 + distance * 0.12f);
    g.base = V(0.020f, 0.0215f, 0.025f) * (0.55f + 0.9f * cloud) * (0.7f + 0.6f * grain) + V(0.030f, 0.027f, 0.024f) * (vein * 0.35f);
    g.f0 = V(0.05f);
    float wear = smooth(0.42f, 0.7f, fbm(q * 2.3f + V(9, 0, 1), 4));
    g.alpha = (0.035f + 0.10f * wear + 0.045f * grain) * S.gloss;
    float bump = 0.010f * fade * S.gloss;
    float e = 0.012f;
    float h0 = fbm(q * 11, 3), hx = fbm((q + V(e, 0, 0)) * 11, 3), hz = fbm((q + V(0, 0, e)) * 11, 3);
    float swell = 0.006f * S.gloss;
    float s0 = noise(q * 0.9f), sx = noise((q + V(0.05f, 0, 0)) * 0.9f), sz = noise((q + V(0, 0, 0.05f)) * 0.9f);
    g.n = unit(V(-(hx - h0) / e * bump * 0.18f - (sx - s0) / 0.05f * swell, 1, -(hz - h0) / e * bump * 0.18f - (sz - s0) / 0.05f * swell));
    g.glow = V(0);

    float water = waterEdge(p);
    if (water < 0) {
        g.base = V(0.0015f, 0.002f, 0.0025f);
        g.f0 = V(0.06f);
        g.alpha = 0.002f;
        float ripple = std::sin(std::hypot(p.x - S.water[0].x, p.z - S.water[0].z) * 9) * 0.0012f;
        g.n = unit(V(ripple + (noise(q * 5) - 0.5f) * 0.006f, 1, ripple + (noise(q * 5 + V(40)) - 0.5f) * 0.006f));
    }
    if (std::fabs(water) < 0.014f) {
        g.glow = V(1.0f, 0.84f, 0.60f) * 3.2f;
        return g;
    }
    if (water < 0) return g;

    float cx = std::fabs(p.x - std::round(p.x)), cz = std::fabs(p.z - std::round(p.z));
    float line = std::min(cx, cz), stud = std::hypot(cx, cz);
    bool inlay = S.grid > 0 && (line < 0.0085f || stud < 0.036f);
    if (inlay) {
        float polish = fbm(q * 19, 3);
        g.base = V(0.16f, 0.095f, 0.042f) * (0.5f + polish);
        g.f0 = mix(V(0.30f, 0.19f, 0.095f), V(0.66f, 0.45f, 0.24f), polish) * S.grid;
        g.alpha = 0.16f + 0.2f * (1 - polish);
        g.n = V(0, 1, 0);
        if (stud < 0.036f && stud > 1e-4f) {
            float k = stud / 0.036f * 0.5f;
            g.n = unit(V((p.x - std::round(p.x)) / stud * k, 1, (p.z - std::round(p.z)) / stud * k));
        }
    }
    return g;
}

/// The molten core: brightest where it faces you, with cooler crust drifting over it.
static V molten(V p, float facing) {
    float crust = fbm(p * 9 + V(2.2f, 7.1f, 4.4f), 4);
    float heat = smooth(0.26f, 0.70f, crust) * 0.6f + 0.4f;
    heat *= 0.22f + 0.78f * std::pow(clamp01(facing), 1.3f);
    V colour = mix(V(0.50f, 0.018f, 0.002f), FIRE, smooth(0.08f, 0.40f, heat));
    colour = mix(colour, V(1.0f, 0.33f, 0.07f), smooth(0.45f, 1.0f, heat));
    return colour * ((0.7f + 9 * heat * heat) * S.emberPower);
}
static const float CORE = 0.165f;

/// Light arriving at a rough point straight from the lamps.
static V direct(V p, V n, int self, Random &rng) {
    V sum(0);
    // The inner corona, as a soft ring of light.
    {
        float a = 2 * PI * rng.next(), r = S.sunRadius * (1 + 0.5f * rng.next() * rng.next());
        V d = unit(S.sunAt + (sunRight * std::cos(a) + sunUp * std::sin(a)) * std::tan(r));
        float c = dot(n, d);
        if (c > 0 && d.y > 0) sum = sum + CORONA * (S.corona * 26 * S.sunRadius * S.sunRadius * c / PI) * shadow(p, d, 1e9f, self);
    }
    if (S.key.x > 0) {
        V d = unit(S.keyAt + V(rng.next() - 0.5f, rng.next() - 0.5f, rng.next() - 0.5f) * 0.09f);
        float c = dot(n, d);
        if (c > 0) sum = sum + S.key * (c / PI) * shadow(p, d, 1e9f, self);
    }
    // One stone lamp, picked by how much it can matter here.
    float weights[64], total = 0;
    int lamps = std::min(64, int(S.stones.size()));
    for (int i = 0; i < lamps; i++) {
        const Stone &s = S.stones[i];
        V to = s.at - p;
        float far2 = dot(to, to);
        bool lit = i != self && s.dead == 0 && far2 < 60 && dot(n, to) > -0.3f;
        weights[i] = lit ? (s.kind == EMBER ? 1.f : 0.03f) / std::max(0.09f, far2) : 0;
        total += weights[i];
    }
    if (total <= 0) return sum;
    float pick = rng.next() * total;
    int i = 0;
    while (i < lamps - 1 && pick >= weights[i]) pick -= weights[i++];
    const Stone &s = S.stones[i];
    if (weights[i] <= 0) return sum;
    V to = s.at - p;
    float far2 = dot(to, to);
    V d = unit(to + V(rng.next() - 0.5f, rng.next() - 0.5f, rng.next() - 0.5f) * (s.kind == EMBER ? 0.4f : 0.6f));
    float c = dot(n, d);
    if (c <= 0) return sum;
    V light = s.kind == EMBER ? V(1.0f, 0.16f, 0.028f) * (1.6f * S.emberPower) : V(1.0f, 0.82f, 0.58f) * 0.05f;
    sum = sum + light * (c / std::max(0.09f, far2) * total / weights[i]) * shadow(p, d, std::sqrt(far2), i);
    return sum;
}

static V radiance(V o, V d, Random &rng) {
    V sum(0), weight(1);
    bool sharp = true;     // whether the lamps may be seen directly on this bounce
    float blur = 0;        // how much rough mirrors have smeared the eclipse so far
    for (int bounce = 0; bounce < 7; bounce++) {
        Hit hit = trace(o, d);
        if (hit.t > 1e8f) {
            V light = sky(d, blur);
            if (!sharp) light = V(std::min(light.x, 0.12f), std::min(light.y, 0.12f), std::min(light.z, 0.12f));
            return sum + weight * light;
        }
        V p = o + d * hit.t;
        float clear = std::exp(-hit.t * S.fog);
        sum = sum + weight * airColour(d) * (1 - clear);
        weight = weight * clear;

        if (hit.stone < 0) {
            Ground g = ground(p, hit.t);
            sum = sum + weight * g.glow;
            if (g.glow.x > 0) return sum;
            V m = microNormal(g.n, g.alpha, rng);
            float c = -dot(d, m);
            if (c <= 0) m = V(0, 1, 0), c = -d.y;
            V f = fresnel(g.f0, c);
            float pick = std::min(0.95f, std::max(0.1f, std::max(f.x, f.z)));
            if (rng.next() < pick) {
                d = reflect(d, m);
                if (d.y <= 0) d.y = -d.y + 1e-4f;
                weight = weight * f * (1 / pick);
                sharp = true;
                blur += (g.alpha > 0.01f ? 0.45f : 0) * g.alpha / S.sunRadius;
            } else {
                weight = weight * (V(1) - f) * g.base * (1 / (1 - pick));
                sum = sum + weight * direct(p + V(0, 1e-3f, 0), g.n, -1, rng);
                d = cosine(g.n, rng);
                sharp = false;
            }
            o = p + V(0, 1e-3f, 0);
            continue;
        }

        const Stone &s = S.stones[hit.stone];
        V n = hit.n, local = p - s.at;
        if (s.kind == ONYX) {
            // A thin line of light round the shoulder of polished obsidian.
            float round = std::hypot(local.x, local.z);
            float ring = std::exp(-std::pow((round - 0.325f) / 0.0065f, 2.f)) * (local.y > 0 ? 1 : 0);
            float halo = std::exp(-std::pow((round - 0.325f) / 0.035f, 2.f)) * (local.y > 0 ? 1 : 0);
            if (s.dead == 0) sum = sum + weight * (V(1.0f, 0.86f, 0.62f) * (ring * 7) + CORONA * (halo * 0.10f));
            V m = microNormal(n, 0.03f + 0.3f * s.dead, rng);
            float c = std::max(0.02f, -dot(d, m));
            V f = fresnel(V(0.055f), c);
            float pick = std::max(0.2f, std::min(0.95f, f.x));
            if (rng.next() < pick) {
                d = reflect(d, m);
                if (dot(d, n) < 0) return sum;
                weight = weight * f * (1 / pick);
                sharp = true;
            } else {
                weight = weight * mix(V(0.006f), V(0.035f), s.dead) * (1 / (1 - pick));
                sum = sum + weight * direct(p + n * 1e-3f, n, hit.stone, rng);
                d = cosine(n, rng);
                sharp = false;
            }
            o = p + n * 1e-3f;
            continue;
        }

        // Smoked glass round a molten core.
        float c = -dot(d, n);
        float k = fresnel(V(0.04f), c).x;
        float pick = std::max(0.25f, k);
        if (rng.next() < pick) {
            V m = microNormal(n, 0.02f + 0.3f * s.dead, rng);
            d = reflect(d, m);
            if (dot(d, n) < 0) d = reflect(d, n);
            weight = weight * (k / pick);
            o = p + n * 1e-3f;
            sharp = true;
            continue;
        }
        weight = weight * ((1 - k) / (1 - pick));
        float eta = 1 / 1.47f, k2 = 1 - eta * eta * (1 - c * c);
        V inside = unit(d * eta + n * (eta * c - std::sqrt(k2)));
        float a, b, near, far;
        ellipsoid(p, inside, s.at, V(SHELL), a, b);
        V smoke(1.6f, 3.4f, 4.2f);
        if (s.dead == 0 && ellipsoid(p, inside, s.at, V(CORE), near, far) && near > 0) {
            V q = p + inside * near - s.at;
            V heat = molten(q, -dot(inside, unit(q)));
            V dim(std::exp(-near * smoke.x), std::exp(-near * smoke.y * 0.35f), std::exp(-near * smoke.z * 0.35f));
            return sum + weight * heat * dim;
        }
        // The glow the smoke itself picks up from the core.
        float closest = length(cross(inside, s.at - p));
        if (s.dead == 0) sum = sum + weight * V(1.0f, 0.085f, 0.010f) * (0.20f * S.emberPower * std::exp(-(closest - CORE) * 22));
        weight = weight * V(std::exp(-b * smoke.x), std::exp(-b * smoke.y), std::exp(-b * smoke.z)) * (1 - 0.8f * s.dead);
        V q = p + inside * b, m = unit(s.at - q);
        float c2 = -dot(inside, m), e2 = 1.47f, k3 = 1 - e2 * e2 * (1 - c2 * c2);
        if (k3 <= 0) return sum;
        d = unit(inside * e2 + m * (e2 * c2 - std::sqrt(k3)));
        o = q - m * 1e-3f;
        sharp = true;
        if (std::max(weight.x, std::max(weight.y, weight.z)) < 0.002f) return sum;
    }
    return sum;
}

// MARK: Pictures

static V aim(float azimuth, float height) {
    float a = azimuth * PI / 180, h = height * PI / 180;
    return V(std::sin(a) * std::cos(h), std::sin(h), -std::cos(a) * std::cos(h));
}

static void icon() {
    S.eye = V(0.5f, 0.50f, 5.6f);
    S.target = V(0.5f, 0.50f, 0);
    S.fov = 36;
    S.tiltX = -0.03f;
    S.sunAt = aim(0, 0);
    S.sunRadius = 0.205f;
    S.fog = 0.012f;
    S.gloss = 0.22f;
    S.emberPower = 0.55f;
    S.stones = {{V(0.5f, SHELL, 0.5f), EMBER}};
}

static void put(Kind kind, std::vector<std::pair<int, int>> places) {
    for (auto &p : places) S.stones.push_back({V(p.first, kind == ONYX ? 0.15f : SHELL, p.second), kind});
}

/// Onyx stones in a closed loop. The ground inside has turned to water.
static void loop(std::vector<std::pair<int, int>> places) {
    put(ONYX, places);
    for (auto &p : places) S.water.push_back(V(p.first, 0, p.second));
}

static void light() {
    S.fog = 0.030f;
    S.gloss = 0.9f;
    S.emberPower = 0.7f;
    S.key = V(1.0f, 0.76f, 0.54f) * 7;
}

static void wide() {
    light();
    S.eye = V(0, 3.3f, 10.5f);
    S.target = V(0, 3.3f, 0);
    S.fov = 52;
    S.tiltX = -0.02f;
    S.sunAt = aim(0, 17.5f);
    S.sunRadius = 0.098f;
    loop({{-1, -3}, {0, -3}, {1, -3}, {2, -2}, {3, -1}, {3, 0}, {2, 1}, {1, 2}, {0, 3}, {-1, 2}, {-2, 1}, {-3, 0}, {-3, -1}, {-2, -2}});
    put(EMBER, {{0, 0}, {5, -2}, {6, -4}, {-5, -3}, {-6, 0}, {-7, -6}, {4, -7}, {-3, -9}, {9, -8}, {-11, -10}, {7, -13}, {-6, -14}, {10, -2}, {-10, -2}, {6, 2}});
    put(ONYX, {{5, -4}, {-5, -5}, {-4, -7}, {6, -6}, {7, -2}, {-8, -8}, {2, -11}, {11, -10}, {-9, -4}, {-4, 3}, {4, 1}, {-12, -13}, {13, -6}, {-7, 1}});
}

static void tall() {
    light();
    S.eye = V(0, 4.4f, 9.6f);
    S.target = V(0, 4.4f, 0);
    S.fov = 74;
    S.tiltX = -0.02f;
    S.sunAt = aim(0, 26);
    S.sunRadius = 0.118f;
    loop({{0, -3}, {1, -3}, {2, -2}, {2, -1}, {2, 0}, {1, 1}, {1, 2}, {0, 3}, {-1, 2}, {-1, 1}, {-2, 0}, {-2, -1}, {-2, -2}, {-1, -3}});
    put(EMBER, {{0, 0}, {3, -4}, {-3, -5}, {2, -8}, {-1, -10}, {5, -11}, {-6, -12}, {4, -1}, {-3, 1}});
    put(ONYX, {{-2, -6}, {4, -5}, {-4, -8}, {-4, -3}, {4, -8}, {1, -13}, {-3, -14}, {3, 1}, {-2, 4}});
}

int main(int count, char **args) {
    if (count < 7) return std::puts("render <scene> <width> <height> <samples> <threads> <out>"), 1;
    std::string name = args[1];
    int width = std::atoi(args[2]), height = std::atoi(args[3]), samples = std::atoi(args[4]);
    int threads = std::atoi(args[5]);
    if (name == "icon") icon();
    else if (name == "wide") wide();
    else if (name == "tall") tall();
    else return std::puts("unknown scene"), 1;

    sunRight = unit(cross(S.sunAt, V(0, 1, 0)));
    sunUp = cross(sunRight, S.sunAt);
    V forward = unit(S.target - S.eye), right = unit(cross(forward, V(0, 1, 0))), up = cross(right, forward);
    float scale = std::tan(S.fov * PI / 360);
    std::vector<float> picture(size_t(width) * height * 3);
    std::atomic<int> next{0};
    std::vector<std::thread> crew;
    for (int t = 0; t < threads; t++) crew.emplace_back([&] {
        for (int row; (row = next++) < height;) for (int column = 0; column < width; column++) {
            Random rng{uint64_t(row) * 9781 + uint64_t(column) * 6271 + 1};
            for (int i = 0; i < 4; i++) rng.next();
            V sum(0);
            for (int i = 0; i < samples; i++) {
                float x = (column + rng.next() - width * 0.5f) / (height * 0.5f) * scale;
                float y = (height * 0.5f - row - rng.next()) / (height * 0.5f) * scale + S.tiltX;
                V light = radiance(S.eye, unit(forward + right * x + up * y), rng);
                // A cap on single paths keeps stray sparks out of the picture.
                float top = std::max(light.x, std::max(light.y, light.z)), cap = 30;
                sum = sum + (top > cap ? light * (cap / top) : light);
            }
            float *out = &picture[(size_t(row) * width + column) * 3];
            out[0] = sum.x / samples; out[1] = sum.y / samples; out[2] = sum.z / samples;
        }
    });
    for (auto &worker : crew) worker.join();
    FILE *file = std::fopen(args[6], "wb");
    std::fwrite(picture.data(), 4, picture.size(), file);
    std::fclose(file);
}
