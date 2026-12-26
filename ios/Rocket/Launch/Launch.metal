// The launch, drawn live. One camera rises straight up from the launch site, and its height decides everything:
// how blue the sky is, how far the clouds have dropped, how round the Earth looks, how the exhaust spreads.
// Nothing is swapped or faded into something else. The numbers per moment are in LaunchShot.swift.
#include <metal_stdlib>
using namespace metal;

// All fours, so Swift and Metal lay it out the same way (LaunchUniforms in LaunchScene.swift).
struct U {
    float4 a;               // time, height (km), tan of half the view, width/height
    float4 b;               // size in pixels, exposure, vacuum
    float4 c;               // high, stars, star scale, word
    float4 sun, fwd, up;
    float4 clouds;          // lowest and highest cloud (km), engine mouth on screen
    float4 cells, nearD, farD, groundD;
    float4 ship;            // place on screen, direction down the ship
    float4 body;            // length, box, heat left in the engines
    float4 vacT;            // vacuum now, how fast it changes, when the engine starts easing off, when it's out
    float4 e;               // ship distance, engine light, frame, kind of particle
    float4 f;               // smoke, size of a source pixel, glow strength (or first step)
    float4 w0, w1, w2, w3, w4;
};
#define uT u.a.x
#define uAlt u.a.y
#define uTn u.a.z
#define uAsp u.a.w
#define uRes u.b.xy
#define uExpo u.b.z
#define uVac u.b.w
#define uHigh u.c.x
#define uSun u.sun.xyz
#define uFwd u.fwd.xyz
#define uUp u.up.xyz
#define uClouds u.clouds.xy
#define uNoz u.clouds.zw
#define uCells u.cells
#define uNearD u.nearD
#define uFarD u.farD
#define uGroundD u.groundD
#define uShip u.ship.xy
#define uAxis u.ship.zw
#define uLen u.body.x
#define uVacT u.vacT
#define uShipD u.e.x
#define uLamp u.e.y
#define uFrame u.e.z
#define uKind u.e.w
#define uDense u.f.x
#define uPx u.f.yz

constant float PI = 3.14159265, RE = 6371.0, TOP = 90.0, TH = 0.3141593, TG = 0.4886922;
constexpr sampler smooth_(filter::linear, address::clamp_to_edge);
constexpr sampler mips(filter::linear, mip_filter::linear, address::clamp_to_edge);
constexpr sampler exact(filter::nearest, address::clamp_to_edge);
constexpr sampler tiled(filter::linear, address::repeat);

static float sm(float a, float b, float x) { x = clamp((x - a) / (b - a), 0.0f, 1.0f); return x * x * (3.0 - 2.0 * x); }
static float h11(float p) { p = fract(p * 0.1031); p *= p + 33.33; p *= p + p; return fract(p); }
static float h12(float2 p) { float3 q = fract(float3(p.x, p.y, p.x) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

struct Full { float4 pos [[position]]; };
vertex Full launchFull(uint id [[vertex_id]]) { return { float4(id == 1 ? 3.0 : -1.0, id == 2 ? 3.0 : -1.0, 0, 1) }; }

// ---------- sky, sea, land and clouds
constant float3 bR = float3(5.8e-3, 13.5e-3, 33.1e-3), bO = float3(0.65e-3, 1.88e-3, 0.085e-3);
constant float bM = 3.2e-3;

struct World {
    constant U& u;
    texture2d<float> airT, ground, layer;
    texture3d<float> nearT, farT, nearMax, farMax, noise;

    float3 sunT(float h, float mu) { return airT.sample(smooth_, float2(clamp((mu + 0.35) / 1.35, 0.0, 1.0) * (255.0 / 256.0) + 0.5 / 256.0, sqrt(clamp(h / TOP, 0.0, 1.0)) * (127.0 / 128.0) + 0.5 / 128.0), level(0)).rgb; }
    float heightAt(float s, float mu) { float k = uAlt * (uAlt + 2.0 * RE) + 2.0 * (RE + uAlt) * s * mu + s * s; return k / (sqrt(max(0.0, RE * RE + k)) + RE); }
    // where a ray meets the shell h above the sea: near and far distance, or -1
    float2 shell(float mu, float h) { float b = (RE + uAlt) * mu, c = (uAlt - h) * (uAlt + h + 2.0 * RE), q = b * b - c; if (q < 0.0) return float2(-1.0); q = sqrt(q); return b < 0.0 ? float2(c / (-b + q), -b + q) : float2(-b - q, -c / (b + q)); }
    // light scattered by the air between here and s1, and what gets through it
    float3 air(float3 d, float s1, thread float3& T, int N) {
        T = float3(1.0); float R = RE + uAlt; float2 e = shell(d.y, TOP); if (e.y <= 0.0) return float3(0.0); float s0 = max(0.0, e.x); s1 = min(s1, e.y); if (s1 <= s0) return float3(0.0);
        bool inside = uAlt < TOP; float mid = -R * d.y, c = dot(d, uSun), pr = 0.0597 * (1.0 + c * c), g = 0.78, pm = 0.0796 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * c, 1.5); float3 Lr = float3(0.0), Lm = Lr, Ls = Lr, od = Lr; float pv = s0;
        for (int i = 0; i < N; i++) {
            float k = (float(i) + 1.0) / float(N), nx;
            if (inside) nx = s0 + (s1 - s0) * k * k; else if (mid > s0 && mid < s1) { float v = 2.0 * k - 1.0, w = 0.5 * (v * 0.35 + sign(v) * v * v * 0.65); nx = w < 0.0 ? mid + (mid - s0) * 2.0 * w : mid + (s1 - mid) * 2.0 * w; } else nx = s1 - (s1 - s0) * (1.0 - k) * (1.0 - k);
            float s = (pv + nx) * 0.5, ds = nx - pv; pv = nx; float h = max(0.0, heightAt(s, d.y)), er = exp(-h / 8.0), em = exp(-h / 1.2);
            float3 x = (bR * er + bM * 1.1 * em + bO * max(0.0, 1.0 - abs(h - 25.0) / 15.0)) * ds, m = exp(-(od + x * 0.5)); od += x; float mu = (R * uSun.y + s * c) / (RE + h); float3 st = sunT(h, mu) * m; Lr += st * er * ds; Lm += st * em * ds; Ls += m * (er * ds * sm(-0.12, 0.35, mu));
        }
        T = exp(-od); return Lr * bR * pr + Lm * (bM * pm) + Ls * bR * float3(0.020, 0.026, 0.032);
    }
    float3 clean(float3 c) { float m = min(c.x, c.z) - c.y, e = 0.012 * (c.x + c.y + c.z) + 1e-6; m = 0.5 * (m + sqrt(m * m + e * e)); c.y += m * 0.62; c.x -= m * 0.10; float g = 0.355 * c.z - c.y; e *= 0.5; g = 0.5 * (g + sqrt(g * g + e * e)); c.y += g * 0.7; return c; }
    float3 through(float3 col, float3 L, float3 T, float gz) { T = mix(T, float3(dot(T, float3(0.3, 0.5, 0.2))), float3(0.6 * uHigh)); return col * T + L * (PI * mix(mix(2.5, 0.46, uHigh), mix(2.5, 2.2, uHigh), pow(1.0 - gz, 10.0))); }
    float edge(float th) { return th / (2.0 * TH) + 0.5; }
    float edgeG(float th) { return th / (2.0 * TG) + 0.5; }
    float2 cloudAt(float th, float g, float h) {
        float y = (h - uClouds.x) / (uClouds.y - uClouds.x), x = edge(th); float k = smoothstep(14.4, 15.6, g); float2 a = float2(0.0), b = a;
        if (k < 1.0) a = nearT.sample(smooth_, float3(x, log(g / uNearD.x) * uNearD.y, y), level(0)).rg; if (k > 0.0) b = farT.sample(smooth_, float3(x, log(g / uFarD.x) * uFarD.y, y), level(0)).rg; return mix(a, b, float2(k));
    }
    // clear air: how far to the edge of this block. 0 where there may be cloud
    float leap(float th, float g, float h, float hz, float slope) {
        float y = (h - uClouds.x) / (uClouds.y - uClouds.x), x = edge(th); bool n = g < 15.0; float4 D = n ? uNearD : uFarD; float z = log(g / D.x) * D.y;
        if ((n ? nearMax.sample(exact, float3(x, z, y), level(0)).r : farMax.sample(exact, float3(x, z, y), level(0)).r) > 0.0) return 0.0;
        float2 c = n ? uCells.xy : uCells.zw; float ge = D.x * exp((floor(z * c.x) + 1.0) / c.x / D.y), k = slope > 0.0 ? floor(y * c.y) + 1.0 : ceil(y * c.y) - 1.0, he = uClouds.x + k / c.y * (uClouds.y - uClouds.x);
        if (n) ge = min(ge, 15.0); return min((ge - g) / max(hz, 0.02), abs(slope) < 1e-5 ? 1e6 : (he - h) / slope) + max(0.003, g * 0.0004);
    }
};

struct TwoLayers { float4 back [[color(0)]]; float4 front [[color(1)]]; };

fragment TwoLayers launchWorld(Full in [[stage_in]], constant U& u [[buffer(0)]],
    texture2d<float> airT [[texture(0)]], texture2d<float> ground [[texture(1)]], texture2d<float> layer [[texture(2)]],
    texture3d<float> nearT [[texture(3)]], texture3d<float> farT [[texture(4)]], texture3d<float> nearMax [[texture(5)]], texture3d<float> farMax [[texture(6)]], texture3d<float> noise [[texture(7)]]) {
    World W{u, airT, ground, layer, nearT, farT, nearMax, farMax, noise};
    float2 uv = in.pos.xy / uRes; float3 d = normalize(uFwd + float3(1, 0, 0) * ((2.0 * uv.x - 1.0) * uTn * uAsp) + uUp * ((1.0 - 2.0 * uv.y) * uTn));
    float R = RE + uAlt, th = atan2(d.x, d.z), hz = length(d.xz), px = 2.0 * uTn / uRes.y; float2 g0 = W.shell(d.y, 0.0); bool land = d.y < 0.0 && g0.x > 0.0; float s1 = land ? g0.x : 1e6; float3 T, L = W.air(d, s1, T, land ? 12 : 18), col; float sky = 0.0;
    float3 sunHere = W.sunT(2.5, uSun.y) * float3(0.98, 0.99, 1.02); sunHere = mix(sunHere, float3(dot(sunHere, float3(0.3, 0.5, 0.2))), float3(0.5 * uHigh));
    if (land) {
        float3 n = normalize(float3(d.x * s1, R + d.y * s1, d.z * s1)); float mu = dot(n, uSun), vw = clamp(-dot(n, d), 0.0, 1.0), g = atan2(s1 * hz, R + s1 * d.y) * RE, rho = log(max(g, 0.01) / uGroundD.x) * uGroundD.y;
        float3 st = W.sunT(0.0, mu); st = mix(st, float3(dot(st, float3(0.3, 0.5, 0.2))), float3(0.55 * uHigh)); float3 amb = float3(0.055, 0.085, 0.14) * 0.92, sea = float3(0.0105, 0.034, 0.074), a = sea; float far = sm(110.0, 260.0, g), sh = 1.0;
        float fx = s1 * px / (g * 2.0 * TG) * uGroundD.z, fy = s1 * px / max(0.06, vw) / g * uGroundD.y * uGroundD.w, lod = max(0.0, log2(max(fx, fy * 0.34)));
        if (g > uGroundD.x) { float3 c = float3(0.0); for (int i = -1; i < 2; i++) c += ground.sample(mips, float2(W.edgeG(th), rho + float(i) * fy * 0.3 / uGroundD.w), level(lod)).rgb; c /= 3.0; c *= c * 1.15; a = mix(sea, c, float3(sm(30.0, 60.0, g))); }
        // shadows of the clouds overhead
        if (g < 700.0) { float h = uClouds.x + 0.55, o = h / uSun.y; float2 q = float2(g * sin(th), g * cos(th)) + uSun.xz * o; float g2 = length(q), t2 = atan2(q.x, q.y); float c = 0.0; if (abs(t2) < TH * 0.98 && g2 > 0.4) c = W.cloudAt(t2, g2, h).r + W.cloudAt(t2, g2, h + 0.7).r; sh = 1.0 - 0.62 * clamp(c * 2.2, 0.0, 1.0) * (1.0 - far); }
        // clouds too far off to need depth, on a shell at their real height
        float2 cs = W.shell(d.y, 2.2); float3 cl = float3(0.0); float ca = 0.0; if (far > 0.0 && cs.x > 0.0) { float cg = atan2(cs.x * hz, R + cs.x * d.y) * RE, r2 = log(cg / uGroundD.x) * uGroundD.y; float3 k = float3(0.0); for (int i = -1; i < 2; i++) k += layer.sample(mips, float2(W.edgeG(th), r2 + float(i) * fy * 0.3 / uGroundD.w), level(lod + 0.45)).rgb; k /= 3.0; ca = k.r * far; cl = sunHere * (k.g * k.g * 1.12 * 0.86) + float3(0.09, 0.125, 0.18); sh *= mix(1.0, k.b, far); }
        float l0 = dot(a, float3(0.3, 0.5, 0.2)); float3 e = max(float3(0.0), mix(float3(l0), a, float3(1.30))) * pow(max(1e-4, l0) / 0.30, 0.36) * 1.12; a = mix(a, e * mix(float3(1.0), float3(1.5, 1.4, 1.1), float3(sm(-0.004, 0.030, a.r - a.b * 0.72))), float3(sm(60.0, 400.0, g)));
        col = a * (st * max(0.0, mu) * sh + amb * (0.4 + 0.6 * sh)); float3 hv = normalize(uSun - d); col += st * (pow(max(0.0, dot(n, hv)), 70.0) * 0.16 * sm(0.0, 0.05, a.z - a.x) * max(0.0, mu) * sh);
        col = mix(col, cl, float3(ca)); col = W.through(col, L, T, vw);
    } else { col = L * (PI * mix(2.5, 2.2, uHigh)); sky = 1.0; }
    // ---- clouds with depth
    float3 cB = float3(0.0), cF = float3(0.0); float aB = 1.0, aF = 1.0; float2 a = W.shell(d.y, uClouds.y), b = W.shell(d.y, uClouds.x); float lo = 0.0, hi = -1.0; bool within = uAlt < uClouds.y;
    if (within) { lo = 0.3; hi = a.y; } else if (d.y < 0.0 && a.x > 0.0) { lo = a.x; hi = a.y; }
    if (hi > 0.0) {
        if (d.y < 0.0 && b.x > 0.0) hi = min(hi, b.x); hi = min(hi, 760.0 / hz);
        float s = lo, tr = 1.0, dep = 0.0, dw = 0.0, jit = fract(52.9829189 * fract(dot(in.pos.xy, float2(0.06711056, 0.00583715))) + uFrame * 0.618034); float3 c = float3(0.0); bool past = false, gap = true, jump = false; float sl = abs(d.y) + 0.02;
        float cs = dot(d, uSun), ph = mix(0.0796 * (1.0 - 0.3025) / pow(1.3025 - 1.1 * cs, 1.5), 0.0796 * (1.0 - 0.0484) / pow(1.0484 + 0.44 * cs, 1.5), 0.45) * 4.02 + 0.10; float3 Ls = sunHere * PI * mix(0.74, 0.60, uHigh) * ph * 2.16;
        s += jit * max(0.01, s * 0.012);
        for (int i = 0; i < 200; i++) {
            if (s >= hi || tr < 0.012) break; float g = atan2(s * hz, R + s * d.y) * RE, h = W.heightAt(s, d.y);
            float far = 1.0 - sm(110.0, 260.0, g);
            float lp = W.leap(th, g, h, hz, (R * d.y + s) / (RE + h)); if (lp > 0.0) { s += lp; jump = true; continue; }
            float ds = max(0.014, min(g * 0.0085, 0.042 / sl)); if (jump) { jump = false; s += ds * jit; continue; } float2 v = W.cloudAt(th, g, h); float de = v.r;
            if (de <= 0.0) { s += ds * 2.4; gap = true; continue; } if (gap) { gap = false; s -= ds * 1.3; continue; } ds *= tr > 0.5 ? 0.42 : 1.0;
            // billows at the edges, sized to the distance from the launch site so they never swim or repeat in view
            float w; { float3 p = float3(g * d.x / hz, h, g * d.z / hz); float o = log2(mix(4.2, 11.0, sm(3.0, 24.0, g)) / g), k = floor(o), f = exp2(k); w = mix(noise.sample(tiled, p * f + k * 0.37, level(0)).r, noise.sample(tiled, p * f * 2.0 + k * 0.37 + 0.37, level(0)).r, o - k); w = w * 0.74 + 0.26 * noise.sample(tiled, p * f * 3.7 + 0.5, level(0)).r; w = sm(0.10, 0.82, w); de = sm(0.0, 0.34, de - (1.0 - w) * 0.27 * (1.0 - sm(0.30, 1.0, de))); }
            if (!past && s > uShipD) { past = true; cF = c; aF = tr; c = float3(0.0); tr = 1.0; }
            if (de > 0.004) {
                de *= 34.0 * far; float be = (pow(v.g, 4.5) * 0.74 + v.g * 0.26) * (0.50 + 0.62 * w), pw = 1.0 - 0.55 * exp(-de * 0.14), hh = clamp((h - uClouds.x) / (uClouds.y - uClouds.x), 0.0, 1.0);
                float3 li = Ls * be * pw + float3(0.098, 0.150, 0.250) * (0.42 + 0.58 * hh) * (0.42 + 0.72 * v.g);
                if (uLamp > 0.0) { float3 q = d * s - normalize(uFwd + float3(1, 0, 0) * ((2.0 * uNoz.x - 1.0) * uTn * uAsp) + uUp * ((1.0 - 2.0 * uNoz.y) * uTn)) * uShipD; float e2 = dot(q, q) / (uShipD * uShipD); li += float3(1.0, 0.62, 0.32) * (uLamp * 0.055 / (e2 + 0.010) * exp(-sqrt(e2) * 7.0)); }
                float ab = exp(-de * ds), wt = tr * (1.0 - ab); c += li * wt; dep += s * wt; dw += wt; tr *= ab;
            }
            s += ds;
        }
        if (!past) { cF = c; aF = tr; c = float3(0.0); tr = 1.0; }
        aF = max(0.0, (aF - 0.012) / 0.988); tr = max(0.0, (tr - 0.012) / 0.988);
        if (dw > 0.0) {
            float ds = dep / dw; float3 T2, L2 = W.air(d, ds, T2, 6), n = normalize(float3(d.x * ds, R + d.y * ds, d.z * ds)); float gz = clamp(-dot(n, d), 0.0, 1.0);
            if (tr < 1.0) cB = W.through(c / (1.0 - tr), L2, T2, gz) * (1.0 - tr); aB = tr; if (aF < 1.0 && ds > uShipD) cF = W.through(cF / (1.0 - aF), L2, T2, gz) * (1.0 - aF);
        }
    }
    return { float4(W.clean(cB + col * aB), sky * aB * aF), float4(W.clean(cF) * step(aF, 0.9999), aF) };
}

// ---------- exhaust: thousands of short-lived particles, each worked out from its own birth time
struct Fx { float4 pos [[position]]; float2 p; float4 c; float4 s; float a; float k [[flat]]; };

vertex Fx launchFxV(uint vid [[vertex_id]], uint iid [[instance_id]], constant U& u [[buffer(0)]]) {
    float i = float(iid), r1 = h11(i * 1.37 + 0.7), r2 = h11(i * 2.11 + 3.1), r3 = h11(i * 3.77 + 9.2), life, birth, seed; float2 q = float2(vid & 1, vid >> 1) * 2.0 - 1.0;
    life = uKind < 0.5 ? mix(0.07, 0.30, r1 * r1) : uKind < 2.5 ? mix(1.1, 2.3, r1) : mix(0.25, 0.8, r1);
    float ph = uT / life + r2, age = fract(ph) * life, k = floor(ph); seed = i * 7.13 + k * 17.7; birth = uT - age; float w01 = age / life, s1 = h11(seed), s2 = h11(seed + 1.7), s3 = h11(seed + 5.3), s4 = h11(seed + 8.8);
    float v = clamp(uVacT.x + (birth - uT) * uVacT.y, 0.0, 1.0), gs = (s1 + s2 + s3 - 1.5) * 0.82; float2 pos, dir; float w, l; float4 c = float4(0.0); float flick = 0.72 + 0.56 * h11(floor(birth * 34.0)) * h11(floor(birth * 13.0) + 4.0);
    if (uKind < 0.5) { // jet
        float an = gs * mix(0.045, 0.62, pow(v, 1.25)), sp = mix(5.2, 6.6, s4); dir = float2(sin(an), cos(an)); float b = sp * age * mix(1.0, 0.80, v);
        pos = float2(gs * 0.026 * (1.0 - 0.35 * sm(0.0, 0.10, b) * (1.0 - v)), 0.0) + dir * b; pos.x += (1.0 - v) * (sin(b * 9.0 - uT * 46.0 + s3 * 2.0) * 0.006 + sin(b * 17.0 - uT * 71.0 + s4 * 3.0) * 0.004) * sm(0.05, 0.7, b);
        float kb = 1.0 - sm(uVacT.z, uVacT.w, birth), kn = 1.0 - sm(uVacT.z, uVacT.w, uT); pos *= mix(0.05, 1.0, pow(kn, 1.2)); w = mix(0.017, 0.022, s2) * (1.0 + b * mix(1.1, 6.5, v)) * mix(0.45, 1.0, kb); l = w * mix(4.2, 2.6, v) * mix(0.8, 1.5, s3);
        float hot = exp(-b * mix(2.7, 4.6, v)), e = mix(1.0, 0.085, sm(0.05, 0.95, v)); float3 co = mix(mix(float3(1.0, 0.56, 0.17), float3(1.0, 0.82, 0.50), float3(sm(0.05, 0.75, hot))), mix(float3(0.30, 0.52, 1.0), float3(0.86, 0.93, 1.0), float3(sm(0.10, 0.85, hot))), float3(sm(0.12, 0.72, v)));
        co = mix(float3(1.0, 0.62, 0.30), co, float3(sm(0.0, 0.5, kn))); c = float4(co * (hot * e * flick * 0.20 * kb * kn * sm(0.0, 0.03, w01) * (1.0 - sm(0.72, 1.0, w01)) / (1.0 + b * mix(2.0, 16.0, v))), 0.0);
    } else if (uKind < 2.5) { // smoke, only where there is air to hold it
        float d = uDense * pow(1.0 - v, 1.5), b = 0.22 + age * mix(1.35, 1.9, s4) * (1.0 + age * 0.5); dir = float2(sin(gs * 0.1), cos(gs * 0.1)); pos = float2(gs * (0.040 + 0.055 * b), b); pos.x += sin(birth * 3.1 + s3 * 6.0) * 0.03 * b; w = l = (0.045 + 0.095 * pow(b, 0.8)) * mix(0.6, 1.4, s2);
        float lit = 0.5 - 0.5 * sin(gs * 1.2); c = float4(mix(float3(0.20, 0.25, 0.33), float3(0.80, 0.78, 0.74), float3(0.25 + 0.75 * lit)) + float3(1.0, 0.62, 0.25) * exp(-b * 4.2) * 1.1, 1.0) * (d * 0.17 * sm(0.0, 0.18, w01) * (1.0 - sm(0.35, 1.0, w01)));
    } else { // sparks
        float an = gs * 0.34; dir = normalize(float2(sin(an), cos(an))); float b = mix(2.4, 5.0, s4) * age * (1.0 - 0.35 * w01); pos = float2(gs * 0.03, 0.0) + dir * b + float2(sin(age * 21.0 + s3 * 6.0) * 0.012, 0.0) * b; w = mix(0.0016, 0.0034, s2 * s2); l = w * mix(2.5, 7.0, s3);
        c = float4(float3(1.0, 0.66, 0.30) * ((1.0 - v) * (1.0 - v) * uDense * 9.0 * (1.0 - w01) * (0.4 + 0.6 * h11(floor(uT * 50.0) + seed))), 0.0); if (s1 > 0.55) c *= 0.0;
    }
    float2 al = normalize(dir), si = float2(al.y, -al.x), o = pos + al * (uKind < 0.5 ? l * 0.9 : 0.0) + si * (q.x * w * 2.2) + al * (q.y * l * 2.2); float2 P = uShip + uLen * (uAxis * o.y + float2(uAxis.y, -uAxis.x) * o.x);
    float2 n = float2(P.x / uAsp, P.y);
    return { float4(n.x * 2.0 - 1.0, 1.0 - n.y * 2.0, 0, 1), q * 2.2, c, float4(s1, s2, s3, s4), o.y, uKind };
}
fragment float4 launchFxF(Fx in [[stage_in]], constant U& u [[buffer(0)]], texture3d<float> noise [[texture(0)]]) {
    float r = dot(in.p, in.p), g = max(0.0, exp(-r) - 0.0079); if (in.k < 0.5) g *= smoothstep(-0.006, 0.012, in.a); if (in.k < 0.5 || in.k > 2.5) return in.c * g;
    float n = noise.sample(tiled, float3(in.p * float2(0.16, 0.15) + in.s.xy, in.s.z + uT * 0.22)).g, m = noise.sample(tiled, float3(in.p * float2(0.42, 0.38) + in.s.zw, in.s.x - uT * 0.3)).g;
    float a = clamp(g * 1.6 - (1.0 - (n * 0.62 + m * 0.38)) * 0.98, 0.0, 1.0) * 1.5; float li = 0.62 + 0.38 * clamp(-in.p.x * 0.5 + (n - 0.5) * 2.2, -1.0, 1.0); return float4(in.c.rgb * li, in.c.a) * a * 1.6;
}

// ---------- the fire itself: one flowing field that swells a little as the air thins, then burns down into the engine
struct Plume { float4 pos [[position]]; float2 o; };
vertex Plume launchPlumeV(uint vid [[vertex_id]], constant U& u [[buffer(0)]]) {
    float2 q = float2(vid & 1, vid >> 1), o = float2((q.x * 2.0 - 1.0) * mix(0.55, 1.6, uVac), -0.02 + q.y * 2.4); float2 P = uShip + uLen * (uAxis * o.y + float2(uAxis.y, -uAxis.x) * o.x);
    return { float4(P.x / uAsp * 2.0 - 1.0, 1.0 - P.y * 2.0, 0, 1), o };
}
fragment float4 launchPlumeF(Plume in [[stage_in]], constant U& u [[buffer(0)]], texture3d<float> noise [[texture(0)]]) {
#define nz(p) noise.sample(tiled, (p)).g
    float2 vO = in.o; float r = length(vO), v = clamp(uVacT.x - uVacT.y * r * 0.16, 0.0, 1.0), k0 = 1.0 - sm(uVacT.z, uVacT.w, uT - r * 0.03); float3 c = float3(0.0); float al = 0.0;
    if (k0 > 0.002 && vO.y > -0.02) { // a jet: gas races down it, edges tear, heat drains toward the tail
        float b = max(vO.y, 0.0) / mix(0.05, 1.0, pow(k0, 1.25)), W = mix(0.026, 0.060, sm(0.0, 0.6, v)) * (1.0 + b * mix(0.75, 2.6, v)) * mix(0.50, 1.0, sm(0.0, 0.7, k0)), x = vO.x / W;
        float f = b * mix(1.0, 0.6, v), n1 = nz(float3(vO.x * 1.7, f * 1.25 - uT * 3.1, uT * 0.35)), n2 = nz(float3(vO.x * 4.3 + 0.4, f * 2.6 - uT * 5.6, uT * 0.5)), n3 = nz(float3(vO.x * 9.0 + 0.7, f * 5.0 - uT * 9.0, uT * 0.8)), n = (n1 * 0.5 + n2 * 0.32 + n3 * 0.18 - 0.5) * 2.6, k = sm(0.0, 0.42, b) * mix(0.25, 1.0, k0);
        x += (nz(float3(0.3, f * 0.9 - uT * 2.7, 0.2)) - 0.5) * 1.7 * k; float e = exp(-x * x * mix(1.5, 1.15, k) * (1.0 + n * 0.8 * k)), L = mix(1.45, 1.9, sm(0.0, 0.5, v));
        float heat = exp(-b * mix(1.55, 1.9, v)) * (1.0 - 0.30 * min(x * x, 2.0)) + n * 0.34 * k, tail = 1.0 - sm(0.45 * L, L, b + n * 0.40 * k);
        float3 h = mix(float3(0.88, 0.46, 0.10), float3(1.0, 0.66, 0.20), float3(sm(0.06, 0.36, heat))); h = mix(h, float3(1.0, 0.79, 0.36), float3(sm(0.30, 0.66, heat))); h = mix(h, float3(1.0, 0.95, 0.84), float3(sm(0.62, 1.02, heat))); h = mix(h, mix(float3(0.45, 0.62, 1.0), float3(0.92, 0.96, 1.0), float3(sm(0.2, 0.8, heat))), float3(sm(0.10, 0.55, v)));
        h = mix(mix(float3(1.0, 0.34, 0.07), float3(1.0, 0.72, 0.36), float3(sm(0.25, 0.9, heat))), h, float3(sm(0.02, 0.45, k0))); float p = mix(mix(0.0, 0.10, k0), 1.0, sm(0.0, 0.95, heat)); p *= p * 1.35 + 0.12; p *= 1.0 + 0.45 * cos(b * 46.0 - 1.0) * exp(-b * 7.0) * (1.0 - sm(0.0, 0.3, v));
        c += h * (e * tail * p * mix(3.3, 1.0, sm(0.05, 0.55, v)) * pow(k0, 0.55)); al = clamp(e * tail * sm(0.10, 0.62, heat), 0.0, 0.80) * (1.0 - sm(0.05, 0.6, v)) * k0;
    }
    return float4(c, al) * sm(-0.012, 0.012, vO.y);
#undef nz
}

// ---------- stars: sizes, colors and clusters drawn from how real ones are spread
struct Star { float4 pos [[position]]; float2 p; float3 c [[flat]]; };
vertex Star launchStarV(uint vid [[vertex_id]], uint iid [[instance_id]], constant U& u [[buffer(0)]], constant float4* stars [[buffer(1)]], texture2d<float> back [[texture(0)]]) {
    float4 aS = stars[iid * 2], aC = stars[iid * 2 + 1];
    float2 q = float2(vid & 1, vid >> 1) * 2.0 - 1.0; float3 d = float3(sin(aS.x) * cos(aS.y), sin(aS.y), cos(aS.x) * cos(aS.y)); float z = dot(d, uFwd); float2 s = float2(d.x / uAsp, dot(d, uUp)) / (z * uTn);
    float4 b = back.sample(smooth_, float2(s.x * 0.5 + 0.5, 0.5 - s.y * 0.5), level(0)); float sky = dot(b.rgb, float3(0.3, 0.5, 0.2)), k = b.a * u.c.y * exp(-sky * 260.0); float r = aS.z * u.c.z;
    return { z < 0.2 || k < 0.002 ? float4(3, 3, 0, 1) : float4(s + q * 2.6 * r / uRes * 2.0, 0, 1), q * 2.6, aC.rgb * aS.w * k };
}
fragment float4 launchStarF(Star in [[stage_in]]) { return float4(in.c * exp(-dot(in.p, in.p)), 0.0); }

// ---------- putting it together
static float4 cub(texture2d<float> t, float2 uv, float2 s) {
    float2 p = uv * s - 0.5, f = fract(p), i = floor(p); float2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f)), w1 = 1.0 + f * f * (-2.5 + 1.5 * f), w2 = f * (0.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (-0.5 + 0.5 * f), g = w1 + w2, o = w2 / g; float2 a = (i - 0.5) / s, b = (i + 0.5 + o) / s, c = (i + 2.5) / s;
    float4 r = t.sample(smooth_, float2(b.x, b.y)) * g.x * g.y + t.sample(smooth_, float2(a.x, b.y)) * w0.x * g.y + t.sample(smooth_, float2(c.x, b.y)) * w3.x * g.y + t.sample(smooth_, float2(b.x, a.y)) * g.x * w0.y + t.sample(smooth_, float2(b.x, c.y)) * g.x * w3.y; return r / ((g.x + w0.x + w3.x) * g.y + g.x * (w0.y + w3.y));
}
fragment float4 launchBack(Full in [[stage_in]], constant U& u [[buffer(0)]], texture2d<float> back [[texture(0)]], texture2d<float> word [[texture(1)]]) {
    float2 uv = in.pos.xy / uRes; float3 c = max(cub(back, uv, float2(back.get_width(), back.get_height())).rgb, float3(0.0)); float w = word.sample(mips, uv).r;
    if (uv.y < 0.34 && u.c.w > 0.0) { float l = dot(c, float3(0.3, 0.5, 0.2)); c += w * u.c.w * (float3(0.030, 0.034, 0.042) + c * 0.30) * mix(1.0, 0.65, clamp(l * 6.0, 0.0, 1.0)); }
    return float4(c, 1.0);
}

struct Ship { float4 pos [[position]]; float2 t; };
vertex Ship launchShipV(uint vid [[vertex_id]], constant U& u [[buffer(0)]]) {
    float2 q = float2(vid & 1, vid >> 1), o = (q - 0.5) * u.body.yz; float2 P = uShip + uLen * (uAxis * o.y + float2(uAxis.y, -uAxis.x) * o.x);
    return { float4(P.x / uAsp * 2.0 - 1.0, 1.0 - P.y * 2.0, 0, 1), q };
}
fragment float4 launchShipF(Ship in [[stage_in]], constant U& u [[buffer(0)]], texture2d<float> alpha [[texture(0)]], texture2d<float> l0 [[texture(1)]], texture2d<float> l1 [[texture(2)]], texture2d<float> l2 [[texture(3)]], texture2d<float> l3 [[texture(4)]], texture2d<float> l4 [[texture(5)]]) {
    float2 t = in.t; float a = alpha.sample(mips, t).r; float3 k0 = l0.sample(mips, t).rgb, k1 = l1.sample(mips, t).rgb, k2 = l2.sample(mips, t).rgb, k3 = l3.sample(mips, t).rgb, k4 = l4.sample(mips, t).rgb, hot = k4 * k4 * 1.5;
    float3 c = k0 * k0 * 4.0 * u.w0.rgb + k1 * k1 * u.w1.rgb + k2 * k2 * 0.5 * u.w2.rgb + k3 * k3 * 2.0 * u.w3.rgb + hot * u.w4.rgb;
    if (u.body.w > 0.0 && t.y > 0.875 && abs(t.x - 0.5) < 0.155) { float lip = abs(t.x - 0.5) < 0.083 && t.y > 0.905 ? 0.9465 : 0.9105, up = max(0.0, lip - t.y); c += float3(1.0, 0.21, 0.035) * (u.body.w * (dot(hot, float3(0.33)) * 2.6 * exp(-up * 60.0) + 0.055 * exp(-up * 120.0))); } // heat left in the engine mouths
    return float4(c * smoothstep(0.0, 0.08, a), a);
}
fragment float4 launchOver(Full in [[stage_in]], constant U& u [[buffer(0)]], texture2d<float> front [[texture(0)]], texture2d<float> fx [[texture(1)]]) {
    float2 uv = in.pos.xy / uRes; float4 f = front.sample(smooth_, uv), x = fx.sample(smooth_, uv); float2 p = float2((uv.x - uNoz.x) * uAsp, uv.y - uNoz.y) / uLen; float r2 = dot(p, p);
    // fire seen through cloud is a glow, not a shape
    float t = f.a; float3 c = x.rgb * t * t * t + f.rgb + float3(1.0, 0.60, 0.30) * ((1.0 - t) * uLamp * (0.16 * exp(-r2 * 20.0) + 0.07 * exp(-r2 * 4.0))); return float4(c, 1.0 - (1.0 - clamp(x.a, 0.0, 1.0)) * t);
}
fragment float4 launchDown(Full in [[stage_in]], constant U& u [[buffer(0)]], texture2d<float> tex [[texture(0)]]) {
    float2 q = in.pos.xy / uRes; float3 top = float3(u.f.w > 0.0 ? 7.0 : 1e4);
#define g(o) min(tex.sample(smooth_, q + uPx * float2 o).rgb, top)
    return float4(g((0, 0)) * 0.25 + (g((1, 1)) + g((-1, 1)) + g((1, -1)) + g((-1, -1))) * 0.125 + (g((2, 0)) + g((-2, 0)) + g((0, 2)) + g((0, -2))) * 0.0625, 1.0);
#undef g
}
fragment float4 launchUp(Full in [[stage_in]], constant U& u [[buffer(0)]], texture2d<float> tex [[texture(0)]]) {
    float2 q = in.pos.xy / uRes; float3 c = tex.sample(smooth_, q).rgb * 4.0;
    for (int i = -1; i < 2; i++) for (int j = -1; j < 2; j++) if (i != 0 || j != 0) c += tex.sample(smooth_, q + uPx * float2(i, j)).rgb * (i == 0 || j == 0 ? 2.0 : 1.0);
    return float4(c / 16.0 * u.f.w, 1.0);
}
static float fitted(float a) { return (a * (a + 0.0245786) - 0.000090537) / (a * (0.983729 * a + 0.4329510) + 0.238081); }
fragment float4 launchFinal(Full in [[stage_in]], constant U& u [[buffer(0)]], texture2d<float> tex [[texture(0)]], texture2d<float> glow [[texture(1)]]) {
    float2 q0 = in.pos.xy / uRes; float3 q = (tex.sample(smooth_, q0).rgb * 0.90 + glow.sample(smooth_, q0).rgb * 0.026) * uExpo; float2 e = q0 * 2.0 - 1.0; q *= 1.0 - 0.16 * (e.x * e.x * 0.5 + e.y * e.y * e.y * e.y);
    float3 m = float3(dot(q, float3(0.59719, 0.35458, 0.04823)), dot(q, float3(0.076, 0.90834, 0.01566)), dot(q, float3(0.0284, 0.13383, 0.83777))); m = float3(fitted(m.x), fitted(m.y), fitted(m.z));
    float3 r = saturate(float3(dot(m, float3(1.60475, -0.53108, -0.07367)), dot(m, float3(-0.10208, 1.10813, -0.00605)), dot(m, float3(-0.00327, -0.07276, 1.07602)))); r = mix(12.92 * r, 1.055 * pow(r, float3(1.0 / 2.4)) - 0.055, step(float3(0.0031308), r));
    float g = h12(in.pos.xy + uFrame * 7.31) + h12(in.pos.xy * 1.7 + uFrame * 3.17 + 91.0) - 1.0; r += g * 0.011 * (1.0 - r * 0.6); return float4(saturate(r), 1.0);
}
