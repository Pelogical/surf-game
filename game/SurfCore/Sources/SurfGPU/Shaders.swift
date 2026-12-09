// Metal shaders for the experimental GPU riding renderer (WS05 graphics evaluation). Compiled at run time from source
// (device.makeLibrary(source:)) so the SwiftPM package needs no metallib build step on macOS or iOS.
//
// Uniform slots (float4 each), filled by GPURideRenderer.uniforms():
//   0 camPos.xyz, focal   1 camR.xyz, cx   2 camU.xyz, cy   3 camF.xyz, mirror (+1 / -1)
//   4 W, H, scale (W / 130), horizonY     5 H0, LP, Xb, flowT     6 propT, tms, tubeDark, exitLift
//   7 enhanced (0/1), quantise (0/1), gold (0/1), near
//   8..18 ocean ramp   19..22 sky   23..24 cloud   25..28 foam   29 sun   30 glint   31 headland   32 ink   33 light dir
//   34..36 deck   37..39 bottom   40..42 pad   43..45 gfx   46 x unused, y rider outline width (px)
#if canImport(Metal)
enum GPUShaders {
    static let source = #"""
#include <metal_stdlib>
using namespace metal;

#define CAMP U[0].xyz
#define FOCAL U[0].w
#define CAMR U[1].xyz
#define CX U[1].w
#define CAMU U[2].xyz
#define CY U[2].w
#define CAMF U[3].xyz
#define MIRROR U[3].w
#define TW U[4].x
#define TH U[4].y
#define SCALE U[4].z
#define HORIZON U[4].w
#define H0 U[5].x
#define LP U[5].y
#define XB U[5].z
#define FLOWT U[5].w
#define PROPT U[6].x
#define TMS U[6].y
#define TUBEDARK U[6].z
#define EXITLIFT U[6].w
#define ENHANCED U[7].x
#define QUANT U[7].y
#define GOLD U[7].z
#define NEARZ U[7].w
#define RAMP(i) U[8 + clamp(int(i), 0, 10)].xyz
#define SKY(i) U[19 + (i)].xyz
#define CLOUD(i) U[23 + (i)].xyz
#define FOAMC(i) U[25 + (i)].xyz
#define SUN U[29].xyz
#define GLINT U[30].xyz
#define HEADLAND U[31].xyz
#define INK U[32].xyz
#define LIGHTD U[33].xyz
#define FARZ 4000.0

constant float BAYER[16] = { 0.5/16, 8.5/16, 2.5/16, 10.5/16, 12.5/16, 4.5/16, 14.5/16, 6.5/16,
                             3.5/16, 11.5/16, 1.5/16, 9.5/16, 15.5/16, 7.5/16, 13.5/16, 5.5/16 };

static float bayer(float2 p) { int x = int(p.x) & 3, y = int(p.y) & 3; return BAYER[y * 4 + x]; }

static float hsh(float a, float b) {
    int ia = int(floor(a)), ib = int(floor(b));
    uint h = uint(ia) * 374761393u + uint(ib) * 668265263u;
    h = (h ^ (h >> 13)) * 1274126177u;
    h = h ^ (h >> 16);
    return float(h) / 4294967296.0;
}
static float sstep(float t) { t = clamp(t, 0.0, 1.0); return t * t * (3.0 - 2.0 * t); }
static float vn(float x, float s) { float i = floor(x), f = x - i, u = f * f * (3.0 - 2.0 * f); return mix(hsh(i, s), hsh(i + 1.0, s), u); }

// view-space position (x right, y up, z forward) of a world point
static float3 toView(constant float4 *U, float3 p) { float3 d = p - CAMP; return float3(dot(d, CAMR), dot(d, CAMU), dot(d, CAMF)); }
// clip position with the approved look's projection: sx = cx + F x / z, sy = cy - F y / z, in target pixels
static float4 toClip(constant float4 *U, float3 v) {
    float z = v.z;
    float cx = (2.0 * CX / TW - 1.0) * z + (2.0 * FOCAL / TW) * v.x;
    float cy = (1.0 - 2.0 * CY / TH) * z + (2.0 * FOCAL / TH) * v.y;
    float cz = (z - NEARZ) * FARZ / (FARZ - NEARZ);
    return float4(cx * MIRROR, cy, cz, z);
}
static float depthOf(constant float4 *U, float z) { return clamp((z - NEARZ) * FARZ / (FARZ - NEARZ) / z, 0.0, 1.0); }
// pixel position before the left-wave mirror (the CPU renderer shades unmirrored, then flips the image)
static float2 unmirror(constant float4 *U, float2 p) { return MIRROR < 0 ? float2(TW - p.x, p.y) : p; }
static float3 lightAdjust(constant float4 *U, float3 c) {
    float dk = TUBEDARK, lift = EXITLIFT;
    return float3(c.x * (1 - dk) + (1 - c.x) * lift, c.y * (1 - dk * 0.8) + (1 - c.y) * lift, c.z * (1 - dk * 0.6) + (1 - c.z) * lift);
}

// ---------------------------------------------------------------- sky (World.drawSky)
struct FSOut { float4 pos [[position]]; };
vertex FSOut fsVert(uint vid [[vertex_id]]) {
    float2 p = float2(float((vid << 1) & 2), float(vid & 2));
    FSOut o; o.pos = float4(p * 2.0 - 1.0, 1.0, 1.0); return o;
}
struct SkyOut { float4 color [[color(0)]]; };
fragment SkyOut skyFrag(FSOut in [[stage_in]], constant float4 *U [[buffer(1)]]) {
    float2 pp = unmirror(U, in.pos.xy);
    float x = floor(pp.x) / SCALE, y = floor(pp.y) / SCALE, hy = HORIZON / SCALE;
    float bay = bayer(pp);
    float par = CAMP.x * 0.15;
    float3 c;
    if (y < hy) {
        float t = y / max(1.0, hy);
        int b = min(3, int(floor(t * 3.2 + bay * 0.8)));
        c = SKY(b);
        float yi = floor(y);
        float cl = vn((x + par * 0.3 + TMS / 900.0) / 9.0, floor(yi / 4.0) + 50.0) + vn((x + par * 0.3) / 17.0, floor(yi / 8.0) + 70.0) * 0.6;
        if (y > 6 && y < hy - 10 && cl > 1.05 + bay * 0.12) c = CLOUD(cl > 1.2 ? 0 : 1);
        // headland on the shore side
        float lx = floor(x) + CAMP.x * 0.05;
        float hgt = max(0.0, 7.0 * vn(lx / 14.0, 3.0) + 4.0 * vn(lx / 5.0, 4.0) - 3.0 - floor(x) * 0.09);
        float k = (hy - 1.0) - y;
        if (k >= 0 && k < ceil(hgt)) c = k < 1 ? RAMP(4) : HEADLAND;
        if (GOLD > 0.5 && y >= hy - 9 && length(float2(x - 51.0, (y - hy + 1.0) * 1.3)) < 9.0) c = SUN;
    } else {
        float r = (y - hy) / max(1.0, 282.0 - hy);
        float v = 5.6 - r * 2.2 + (hsh(floor((x + par) / (2.0 + r * 4.0)), floor(y)) > 0.93 ? 1.2 : 0.0);
        c = RAMP(floor(v + bay - 0.5));
    }
    SkyOut o; o.color = float4(c, 1); return o;
}

// ---------------------------------------------------------------- wave (World.drawWave + water())
struct WaveV { float4 a; float4 b; float4 c; };   // a: X y z w   b: ny nz ph raw   c: fw reg h q
struct WaveOut {
    float4 pos [[position]];
    float X; float w; float z; float y; float ny; float nz; float ph; float raw; float fw; float zc;
    float reg [[flat]];
    float3 vdir;
};
vertex WaveOut waveVert(uint vid [[vertex_id]], const device WaveV *V [[buffer(0)]], constant float4 *U [[buffer(1)]]) {
    WaveV v = V[vid];
    float3 wp = float3(v.a.x, v.a.y, v.a.z);
    float3 vs = toView(U, wp);
    WaveOut o;
    o.pos = toClip(U, vs);
    o.X = v.a.x; o.y = v.a.y; o.z = v.a.z; o.w = v.a.w;
    o.ny = v.b.x; o.nz = v.b.y; o.ph = v.b.z; o.raw = v.b.w; o.fw = v.c.x; o.reg = v.c.y; o.zc = vs.z;
    o.vdir = normalize(wp - CAMP);
    return o;
}
struct WaveFOut { float4 color [[color(0)]]; float region [[color(1)]]; float zc [[color(2)]]; };
fragment WaveFOut waveFrag(WaveOut in [[stage_in]], constant float4 *U [[buffer(1)]]) {
    float2 pp = unmirror(U, in.pos.xy);
    int reg = int(in.reg + 0.5);
    float X = in.X, w = in.w, z = in.z, y = in.y, ph = in.ph, raw = in.raw, dist = in.zc, fwh = in.fw;
    float2 nn = normalize(float2(in.ny, in.nz) + 1e-6);
    float ny = nn.x, nz = nn.y;
    float bay = bayer(pp);
    float fog = min(1.0, dist / 70.0);
    float und = sin(X * 0.45 + z * 0.3 - PROPT * 1.3) * 0.5 + sin(X * 0.21 - z * 0.52 + PROPT * 0.8) * 0.5;
    float lam = max(0.0, ny * LIGHTD.y + nz * LIGHTD.z) + und * 0.06 * (reg == 0 ? 1.0 : 0.3);
    float v = reg == 0 ? 5.5 + lam * 0.6 - 2.0 * exp(-max(0.0, z - fwh) / 2.6) : 2.3 + lam * 1.2;
    if (reg == 2 || reg == 3) v += max(0.0, y) / H0 * (reg == 3 && ph > 0 ? 3.0 : 4.4);
    if (reg == 2 && z > fwh) v = 5.5 + lam * 0.6 - 2.0 * exp(-(z - fwh) / 2.6) + min(0.0, y) * 4.0;
    if (reg == 1) v = 3.2 + lam * 1.4 - (z < -2 ? 0.5 : 0.0);
    if (reg == 4) v = 0.4 + max(0.0, y) / H0 * 1.2;
    if (reg == 2 || reg == 3 || reg == 4) {
        float laneF = X * 7.0, lane = floor(laneF);
        bool thin = laneF - lane < 0.36;
        float spd = 0.8 + 0.5 * hsh(lane, 5.0), segL = 0.45 + max(0.0, y) * 0.14;
        float k = (w + FLOWT * spd) / segL, sk = floor(k), fr = k - sk, sv = hsh(lane, sk);
        float nearv = sstep(1.0 + ph * 1.2) * (0.35 + 0.65 * min(1.0, max(0.0, y) / (0.9 * H0)));
        if (thin && fr < 0.7 && sv > 0.82 - 0.3 * nearv) v += 1.5 + nearv;
        if (thin && sv < 0.04) v -= 1.2;
    }
    if (reg == 0 || reg == 1 || (reg == 2 && y < 0.25)) {
        float rz = z * 2.2 - PROPT * 2.0 + sin(X * 0.7) * 0.6, rp = rz - floor(rz);
        float dens = 1.0 - fog * 0.9, xs = X * (1.6 - fog), cell = hsh(floor(xs), floor(rz)), xs2 = xs - floor(xs);
        if (rp < 0.18 && xs2 < 0.45 && cell < 0.45 * dens) v += 1.4 * dens;
        if (rp > 0.55 && rp < 0.65 && cell > 0.85) v -= 0.8 * dens;
    }
    // GPU-only stylised light (enhanced mode): the thin lip glows when the light comes through it, the barrel's
    // ceiling picks up bounced light from the face, and the face catches dithered sun glints. All of it still goes
    // through the same 11-tone ramp and ordered dither, so the palette and the pixel look stay the approved ones.
    bool glint = false;
    if (ENHANCED > 0.5) {
        if (reg == 3 || reg == 4) { float thin = exp(-w * 1.6) * sstep(ph * 2.0); v += 2.2 * thin; }
        if (reg == 4) { v += 0.9 * sstep(1.0 - max(0.0, y) / max(0.1, H0)); }
        if (reg == 2 && y > 0.15) {
            float3 n3 = normalize(float3(0.0, ny, nz));
            float3 r = reflect(in.vdir, n3);
            float s = pow(max(0.0, dot(r, LIGHTD)), 24.0) * (1.0 - fog);
            float sparkle = hsh(floor(X * 9.0), floor((w + FLOWT * 0.7) * 6.0));
            if (s > 0.35 && sparkle > 0.86 - s * 0.3 && bay < s) glint = true;
        }
    }
    v = mix(v, 5.3, fog * 0.75);
    float3 c = RAMP(floor(v + (bay - 0.5) * 0.35));
    bool foam = false;
    if (reg == 3) {
        float edge = ph < 0 ? sstep(1.0 + ph / 0.5) * 0.18 : 0.22 + 0.55 * min(1.0, ph) + 0.25 * vn(X * 1.4, 31.0);
        if (w < edge) {
            float n = hsh(floor(X * 6.0), floor((w + FLOWT * 0.6) * 9.0));
            if (ph >= 0 || n > 0.55) { c = n > 0.5 ? FOAMC(0) : FOAMC(1); foam = true; }
        }
        if (!foam && ph > 0.05 && w < edge + 0.35) {
            float n = hsh(floor(X * 8.0), floor((w + FLOWT) * 7.0));
            if (n > 0.7) { c = FOAMC(2); foam = true; }
        }
    }
    if (!foam && raw > 1 && (reg == 0 || reg == 2) && y < 0.4) {
        float age = min(raw, 1.35) - 1.0, z0 = H0 * 0.95, spread = z0 + age * 1.6 * H0 + 0.4;
        if (z > z0 - 0.5 && z < spread) {
            float fz = (z - (z0 - 0.5)) / (spread - z0 + 0.5);
            float n = vn(X * 2.2, 41.0 + floor(z * 2.5)) * 0.6 + hsh(floor(X * 5.0), floor(z * 5.0 - PROPT * 3.0)) * 0.45;
            float keep = 0.35 + age * 0.9 + fz * 0.35;
            if (n > keep) { c = n > keep + 0.3 ? FOAMC(0) : n > keep + 0.12 ? FOAMC(1) : FOAMC(2); foam = true; }
        }
    }
    if (glint && !foam) c = GLINT;
    WaveFOut o;
    o.color = float4(c, 1);
    o.region = foam ? 5.0 / 255.0 : float(reg) / 255.0;
    o.zc = dist;
    return o;
}

// ---------------------------------------------------------------- rider capsules and head (ray-cast, Rig.sprite)
struct Cap { float4 a; float4 b; float4 t0; float4 t1; float4 t2; float4 look; float4 up; float4 h0; float4 h1; float4 h2; };
// a: xyz ra   b: xyz rb   t0..t2: tones, t0.w = group, t1.w = kind (0 capsule, 1 head)   look.w hair style   up.w headwear
struct CapOut { float4 pos [[position]]; uint inst [[flat]]; };
vertex CapOut capVert(uint vid [[vertex_id]], uint iid [[instance_id]], const device Cap *C [[buffer(0)]], constant float4 *U [[buffer(1)]]) {
    Cap c = C[iid];
    float3 va = toView(U, c.a.xyz), vb = toView(U, c.b.xyz);
    float R = max(c.a.w, c.b.w);
    float zmin = max(NEARZ, min(va.z, vb.z) - R);
    float2 sa = float2(CX + FOCAL * va.x / max(va.z, NEARZ), CY - FOCAL * va.y / max(va.z, NEARZ));
    float2 sb = float2(CX + FOCAL * vb.x / max(vb.z, NEARZ), CY - FOCAL * vb.y / max(vb.z, NEARZ));
    float pr = R * FOCAL / zmin + 2.0;
    float2 lo = min(sa, sb) - pr, hi = max(sa, sb) + pr;
    float2 corner = float2((vid & 1) ? hi.x : lo.x, (vid & 2) ? hi.y : lo.y);
    CapOut o;
    float nx = corner.x / TW * 2.0 - 1.0;
    o.pos = float4(nx * MIRROR, 1.0 - corner.y / TH * 2.0, 0.5, 1.0);
    o.inst = iid;
    return o;
}
// iq's round cone
static float sdRoundCone(float3 p, float3 a, float3 b, float r1, float r2) {
    float3 ba = b - a; float l2 = dot(ba, ba); float rr = r1 - r2; float a2 = l2 - rr * rr; float il2 = 1.0 / l2;
    float3 pa = p - a; float y = dot(pa, ba); float z = y - l2;
    float3 xv = pa * l2 - ba * y; float x2 = dot(xv, xv);
    float y2 = y * y * l2; float z2 = z * z * l2;
    float k = sign(rr) * rr * rr * x2;
    if (sign(z) * a2 * z2 > k) return sqrt(x2 + z2) * il2 - r2;
    if (sign(y) * a2 * y2 < k) return sqrt(x2 + y2) * il2 - r1;
    return (sqrt(x2 * a2 * il2) + y * rr) * il2 - r1;
}
struct CapFOut { float4 color [[color(0)]]; float2 rid [[color(3)]]; float depth [[depth(any)]]; };
fragment CapFOut capFrag(CapOut in [[stage_in]], const device Cap *C [[buffer(0)]], constant float4 *U [[buffer(1)]]) {
    Cap c = C[in.inst];
    float2 pp = unmirror(U, in.pos.xy);
    float3 rd = normalize(float3((pp.x - CX) / FOCAL, -(pp.y - CY) / FOCAL, 1.0));
    float3 va = toView(U, c.a.xyz), vb = toView(U, c.b.xyz);
    bool head = c.t1.w > 0.5;
    float t = max(NEARZ, min(va.z, vb.z) - max(c.a.w, c.b.w) * 2.0);
    float tMax = max(va.z, vb.z) + max(c.a.w, c.b.w) * 2.0 + 0.5;
    bool hit = false;
    float3 p = float3(0);
    if (head) {
        float3 oc = -va; float b = dot(oc, rd), cc = dot(oc, oc) - c.a.w * c.a.w, h = b * b - cc;
        if (h < 0) discard_fragment();
        t = -b - sqrt(h); hit = t > 0; p = rd * t;
    } else {
        for (int i = 0; i < 40 && t < tMax; i++) {
            p = rd * t;
            float d = sdRoundCone(p, va, vb, c.a.w, c.b.w);
            if (d < 0.0015) { hit = true; break; }
            t += d;
        }
    }
    if (!hit) discard_fragment();
    float3 n;
    if (head) n = normalize(p - va);
    else {
        float e = 0.002;
        n = normalize(float3(sdRoundCone(p + float3(e, 0, 0), va, vb, c.a.w, c.b.w) - sdRoundCone(p - float3(e, 0, 0), va, vb, c.a.w, c.b.w),
                             sdRoundCone(p + float3(0, e, 0), va, vb, c.a.w, c.b.w) - sdRoundCone(p - float3(0, e, 0), va, vb, c.a.w, c.b.w),
                             sdRoundCone(p + float3(0, 0, e), va, vb, c.a.w, c.b.w) - sdRoundCone(p - float3(0, 0, e), va, vb, c.a.w, c.b.w)));
    }
    // the rig's screen-fixed light (Rig.put): up the screen and toward the viewer
    float d = n.y * 0.8473 - n.z * 0.5312;
    int tone = d > 0.62 ? 0 : d < 0.02 ? 2 : 1;
    float3 col = tone == 0 ? c.t0.xyz : tone == 1 ? c.t1.xyz : c.t2.xyz;
    if (head) {
        float3 lv = normalize(toView(U, CAMP + c.look.xyz)), uv = normalize(toView(U, CAMP + c.up.xyz));
        float fc = dot(n, lv), tp = dot(n, uv);
        int wear = int(c.up.w + 0.5);           // 0 none, 1 hood, 2 cap, 3 band
        bool hood = wear == 1, lid = wear == 2 && tp > 0.3, band = wear == 3 && tp > 0.25 && tp < 0.5;
        bool hair = !(fc > 0.28 && !(tp > 0.5 && fc < 0.85)) || lid || band || (hood && fc <= 0.55);
        if (hair) col = tone == 0 ? c.h0.xyz : tone == 1 ? c.h1.xyz : c.h2.xyz;
    }
    CapFOut o;
    o.color = float4(col, 1);
    o.rid = float2(c.t0.w, p.z);
    o.depth = depthOf(U, p.z - 0.2);   // the CPU renderer lets the rider show unless the wave is clearly in front
    return o;
}

// ---------------------------------------------------------------- board (mesh, Rig.boardShape)
struct BoardV { float4 p; float4 tu; };   // p: xyz side (1 deck, -1 bottom, 0 rail)   tu: t, u, pr
struct BoardOut { float4 pos [[position]]; float side; float t; float u; float pr; float zc; };
vertex BoardOut boardVert(uint vid [[vertex_id]], const device BoardV *V [[buffer(0)]], constant float4 *U [[buffer(1)]]) {
    BoardV v = V[vid];
    float3 vs = toView(U, v.p.xyz);
    BoardOut o; o.pos = toClip(U, vs); o.pos.z = (vs.z - 0.2 - NEARZ) * FARZ / (FARZ - NEARZ); o.side = v.p.w; o.t = v.tu.x; o.u = v.tu.y; o.pr = v.tu.z; o.zc = vs.z;
    return o;
}
struct BoardFOut { float4 color [[color(0)]]; float2 rid [[color(3)]]; };
fragment BoardFOut boardFrag(BoardOut in [[stage_in]], constant float4 *U [[buffer(1)]]) {
    float3 col;
    float t = in.t, u = in.u, pr = max(0.05, in.pr);
    if (in.side > 0.5) {
        if (t < -0.5 && abs(u) < 0.8 * pr) col = U[41].xyz;
        else if (u < -0.3 * pr && u > -0.78 * pr) col = U[44].xyz;
        else col = abs(u) > 0.8 * pr ? U[34].xyz : U[35].xyz;
    } else if (in.side < -0.5) {
        col = abs(u) < 0.06 ? U[39].xyz : U[38].xyz;
    } else col = U[36].xyz;
    BoardFOut o; o.color = float4(col, 1); o.rid = float2(7.0, in.zc); return o;
}

// ---------------------------------------------------------------- composite: silhouettes, foam lines, rider ink
fragment float4 compFrag(FSOut in [[stage_in]], constant float4 *U [[buffer(1)]],
                         texture2d<float> color [[texture(0)]], texture2d<float> region [[texture(1)]],
                         texture2d<float> zct [[texture(2)]], texture2d<float> rid [[texture(3)]]) {
    uint2 q = uint2(in.pos.xy);
    uint W = uint(TW), H = uint(TH);
    float3 c = color.read(q).xyz;
    float2 r0 = rid.read(q).xy;
    float sc = SCALE;
    if (r0.x > 0.5) {
        // rider: a dark line where a nearer body part of another group overlaps (Rig.put separation)
        if (q.x > 0 && q.y > 0 && q.x < W - 1 && q.y < H - 1) {
            uint2 nb[4] = { q + uint2(1, 0), q - uint2(1, 0), q + uint2(0, 1), q - uint2(0, 1) };
            for (int i = 0; i < 4; i++) {
                float2 r1 = rid.read(nb[i]).xy;
                if (r1.x > 0.5 && abs(r1.x - r0.x) > 0.5 && r1.y < r0.y - 0.12) { c = sc >= 2.0 ? INK : c * 0.82; break; }
            }
        }
        return float4(lightAdjust(U, c), 1);
    }
    if (q.x > 0 && q.y > 0 && q.x < W - 1 && q.y < H - 1) {
        uint2 nb[4] = { q + uint2(1, 0), q - uint2(1, 0), q + uint2(0, 1), q - uint2(0, 1) };
        // the rider's outer outline, unless the wave is in front; OUTLINE px wide (1 at 1x, 2 at 3x in enhanced mode)
        float z0 = zct.read(q).x;
        int ow = int(U[46].y + 0.5);
        for (int d = 1; d <= ow; d++) {
            uint ud = uint(d);
            uint2 nd[4] = { uint2(min(q.x + ud, W - 1), q.y), uint2(q.x >= ud ? q.x - ud : 0u, q.y),
                            uint2(q.x, min(q.y + ud, H - 1)), uint2(q.x, q.y >= ud ? q.y - ud : 0u) };
            for (int i = 0; i < 4; i++) {
                float2 r1 = rid.read(nd[i]).xy;
                if (r1.x > 0.5 && z0 >= r1.y - 0.8) return float4(lightAdjust(U, INK), 1);
            }
        }
        float reg = region.read(q).x * 255.0;
        if (z0 < 1e8) {
            float lim = z0 * 1.22 + 0.8;
            bool sil = false;
            for (int i = 0; i < 4; i++) { float z1 = zct.read(nb[i]).x; if (z1 < 1e8 && z1 > lim) sil = true; }
            if (sil && abs(reg - 5.0) > 0.5) c = RAMP(1);
            else if (abs(reg - 5.0) > 0.5 && abs(reg - 3.0) > 0.5 && reg < 200.0) {
                for (int i = 0; i < 4; i++) if (abs(region.read(nb[i]).x * 255.0 - 5.0) < 0.5) { c = RAMP(1); break; }
            }
        }
    }
    return float4(lightAdjust(U, c), 1);
}

// ---------------------------------------------------------------- spray, lip spit and wake (World particles)
struct Part { float4 p; };   // xyz, w = colour index (0..3) + 10 * size in base pixels (1 or 2) + 100 * zTolerance tenths
struct PartOut { float4 pos [[position]]; float zc; float ci; float tol; float big; float2 corner; };
vertex PartOut partVert(uint vid [[vertex_id]], uint iid [[instance_id]], const device Part *P [[buffer(0)]], constant float4 *U [[buffer(1)]]) {
    Part pr = P[iid];
    float3 vs = toView(U, pr.p.xyz);
    float code = pr.p.w;
    float tol = floor(code / 100.0) / 10.0; code -= floor(code / 100.0) * 100.0;
    float big = floor(code / 10.0); float ci = code - big * 10.0;
    PartOut o;
    float z = max(vs.z, 0.0001);
    float2 s = float2(CX + FOCAL * vs.x / z, CY - FOCAL * vs.y / z);
    float px = max(1.0, round(SCALE));
    float size = big > 1.5 && vs.z < 10 && vs.z > 4 ? px * 2.0 : px;
    float2 base = floor(s + 0.5) - floor(px * 0.5);
    float2 corner = float2((vid & 1) ? size : 0.0, (vid & 2) ? size : 0.0);
    float2 sp = base + corner;
    float nx = sp.x / TW * 2.0 - 1.0;
    o.pos = vs.z < 0.2 ? float4(2, 2, 2, 1) : float4(nx * MIRROR, 1.0 - sp.y / TH * 2.0, 0.5, 1.0);
    o.zc = vs.z; o.ci = ci; o.tol = tol; o.big = size > px ? 1.0 : 0.0; o.corner = corner / px;
    return o;
}
fragment float4 partFrag(PartOut in [[stage_in]], constant float4 *U [[buffer(1)]], texture2d<float> zct [[texture(2)]]) {
    uint2 q = uint2(in.pos.xy);
    float z0 = zct.read(q).x;
    if (z0 < in.zc - in.tol) discard_fragment();
    int ci = int(in.ci + 0.5);
    if (in.big > 0.5) {
        if (in.corner.x >= 1.0 && in.corner.y >= 1.0) ci = 3; else if (in.corner.y >= 1.0) ci = 2;
    }
    return float4(lightAdjust(U, FOAMC(clamp(ci, 0, 3))), 1);
}
"""#
}
#endif
