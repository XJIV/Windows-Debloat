// The living picture, step 1: one dot per letter. Red channel = how bright, green = red or not.
// Step 2 (letters.hlsl) turns every dot into a letter. Compiled for Windows' own ps_3_0.
sampler2D src : register(s0);
sampler2D noiseMap : register(s1);     // 258 x 258 random dots, made by Picture.ps1 (edges repeat)
float4 c0 : register(c0);              // cells across, cells down, cell width, cell height
float4 c1 : register(c1);              // middle x, middle y, size, time
float4 c2 : register(c2);              // four state numbers, 0 to 1 (see each picture)
float4 c3 : register(c3);              // look x, look y, cos yaw, sin yaw
float4 c4 : register(c4);              // cos pitch, sin pitch, blink, spin
#define T c1.w
static const float TAU = 6.2831853;
static const float3 L = float3(-0.4615, 0.6019, 0.6521);

float2 rnd(float2 p) { return tex2Dlod(noiseMap, float4((frac(floor(p) / 256.0) * 256.0 + 1.5) / 258.0, 0, 0)).rg; }
float h21(float2 p) { return rnd(p).r; }
float2 smoothMap(float2 p) { float2 i = floor(p), f = p - i; f = f * f * (3.0 - 2.0 * f);
    return tex2Dlod(noiseMap, float4((frac(i / 256.0) * 256.0 + 1.5 + f) / 258.0, 0, 0)).rg; }
float n2(float2 p) { return smoothMap(p).r; }
float n3(float3 p) { float k = floor(p.z), f = p.z - k; f = f * f * (3.0 - 2.0 * f);
    float2 r = smoothMap(p.xy + k * float2(37, 17)); return lerp(r.r, r.g, f); }
float ell(float3 p, float3 r) { return (length(p / r) - 1.0) * min(r.x, min(r.y, r.z)); }
float smin(float a, float b, float k) { float h = max(k - abs(a - b), 0.0) / k; return min(a, b) - h * h * k * 0.25; }
float3 toModel(float3 v) { float y = v.y * c4.x - v.z * c4.y, z = v.y * c4.y + v.z * c4.x; return float3(v.x * c3.z - z * c3.w, y, v.x * c3.w + z * c3.z); }
float3 toView(float3 p) { float x = p.x * c3.z + p.z * c3.w, z = -p.x * c3.w + p.z * c3.z; return float3(x, p.y * c4.x + z * c4.y, -p.y * c4.y + z * c4.x); }

// loose letters in the background, kept away from the picture
float2 ground(float2 c, float2 u, float dist, float bad) {
    float bx = floor(c.x / 4.0);
    float n = n2(u * float2(4, 7) + float2(63, 69)) * 0.62 + n2(u * float2(13, 22) + 140.0) * 0.38;
    float k = floor(T * 0.5 + h21(float2(bx, c.y)) * 9.0), a = smoothstep(1.02, 1.7, dist);
    float r = bad * step(0.72, h21(float2(bx + 55.0, c.y + 5.0)));
    float2 o = 0;
    if (h21(float2(bx + 3.0, c.y + k * 3.0)) > 0.99) o = float2(0.2 * a, 0);
    if (n > 0.63 && h21(float2(bx + k * 7.0, c.y)) > 0.3) o = float2((0.14 + (n - 0.63) * 2.0) * a, r);
    return o;
}
float2 draw(float2 c, float2 u);
float4 main(float2 uv : TEXCOORD) : COLOR {
    float2 c = min(floor(uv * c0.xy), c0.xy - 1.0);
    float2 u = float2((c.x + 0.5) * c0.z - c1.x, c1.y - (c.y + 0.5) * c0.w) / c1.z;
    return float4(saturate(draw(c, u)), 0, 1);
}

// Finds the surface, then measures its slope, in one loop (so the shape is compiled only once).
#define MARCH(SHAPE, uu, RAD, STEPS, EASE) \
    float z = -9.0, d0 = 0; float3 n = float3(0, 0, 1), hp = 0; int kind = 0; float4 mark = 0; \
    float qq = dot(uu, uu); \
    if (qq < RAD * RAD) { \
        float zz = sqrt(RAD * RAD - qq), endz = -zz, phase = 0; float3 g = 0; \
        [loop] for (int i = 0; i < STEPS; i++) { \
            float3 v = float3(uu, zz); \
            if (phase > 1.5) v += phase < 2.5 ? float3(0.012, 0, 0) : phase < 3.5 ? float3(0, 0.012, 0) : float3(0, 0, 0.012); \
            float4 m; int id; float3 p = toModel(v); float d = SHAPE(p, id, m); \
            if (phase < 0.5) { \
                if (d < 0.006) { phase = 2.0; z = zz; d0 = d; hp = p; kind = id; mark = m; } \
                else { zz -= max(0.008, d * EASE); if (zz < endz) break; } \
            } else { \
                if (phase < 2.5) g.x = d - d0; else if (phase < 3.5) g.y = d - d0; else g.z = d - d0; \
                phase += 1.0; if (phase > 4.5) break; \
            } } \
        n = normalize(g + 1e-5); }

// Windows Debloat: a pufferfish. The more bloat, the rounder it is.
// c2 = trouble, how bloated, -, -
#define BAD c2.x
#define PUFF c2.y
#define BLINK c4.z
#define SIZE lerp(float3(0.25, 0.33, 0.74), float3(0.8, 0.78, 0.84), PUFF)
float fish(float3 p, out int id, out float4 m) {
    float3 r = SIZE; float d = ell(p, r), fold = 0; id = 0; float s = abs(p.x);
    if (PUFF > 0.2 && d < 0.3 && p.z < r.z * 0.4) {
        float3 u = normalize(p / r) * 5.4, g = u - round(u); fold = 1.0 - smoothstep(0.0, 0.36, length(g));
        d -= fold * fold * 0.24 * smoothstep(0.2, 1.0, PUFF);
    }
    float e = length(float3(s - r.x * 0.68, p.y - r.y * 0.4, p.z - r.z * 0.62)) - 0.21; if (e < d) { d = e; id = 1; }
    float mo = ell(p - float3(0, -0.05, r.z * 0.97), float3(0.16, 0.11, 0.1)); if (mo < d) { d = mo; id = 2; }
    float back = -p.z - r.z, wag = sin(T * 3.2 - back * 3.0) * 0.16 * max(0.0, back + 0.2);
    float f = ell(p - float3(wag, 0, -r.z - 0.2), float3(0.045, 0.1 + 0.7 * clamp(back, 0.0, 0.4), 0.27));
    f = min(f, ell(float3(s - r.x - 0.12, p.y + 0.08 + sin(T * 5.0 + p.z * 9.0) * 0.06, p.z - 0.12 + (s - r.x) * 0.6), float3(0.24, 0.17, 0.045)));
    f = min(f, ell(p - float3(wag * 0.3, r.y + 0.06, -0.3), float3(0.04, 0.2, 0.24))); if (f < d) { d = f; id = 3; }
    m = fold; return d;
}
float2 draw(float2 c, float2 u) {
    float2 w = (u - float2(0, sin(T * 1.1) * 0.03)) / lerp(1.14, 0.97, PUFF), o;
    MARCH(fish, w, 1.5, 68, 0.6)
    if (z > -5.0) {
        float fo = mark.x; float3 r = SIZE; float l = max(0.0, dot(n, L)), rim = pow(1.0 - saturate(n.z), 2.5);
        if (kind == 1) {                                                  // eyes that look at the pointer
            float3 q = float3(hp.x - sign(hp.x) * r.x * 0.68, hp.y - r.y * 0.4, hp.z - r.z * 0.62) / 0.21, e = toView(q);
            float an = acos(clamp(dot(e, normalize(float3(c3.xy, 0.75))), -1.0, 1.0));
            if (abs(e.y) > 1.0 - BLINK * 1.05 || (BAD > 0.5 && e.y > 0.38)) o = float2(0.22 + 0.3 * l, BAD);
            else if (length(e.xy - float2(-0.3, 0.36)) < 0.2) o = float2(1, 0);
            else if (an < 0.46) o = 0; else if (an < 0.52) o = float2(0.95, BAD);
            else if (an < 0.9) o = float2(0.45 + 0.2 * sin(atan2(e.y, e.x) * 16.0), BAD); else o = float2(0.62 + 0.38 * l, 0);
        }
        else if (kind == 2) o = (length(float2(hp.x / 0.1, (hp.y + 0.05) / 0.055)) < 1.0 && hp.z > r.z * 1.02) ? 0 : float2(0.3 + 0.7 * l, BAD);
        else if (kind == 3) o = float2((0.14 + 0.62 * l) * (0.4 + 0.6 * smoothstep(0.1, 0.7, abs(sin(hp.y * 34.0 + hp.z * 20.0 + hp.x * 20.0)))) + rim * 0.1, BAD);
        else {
            float dk = smoothstep(0.5, 0.6, n3(hp * 5.5 + float3(24, 21, 22))) * smoothstep(-0.12, 0.08, hp.y) * (1.0 - fo), b = 0.15 + 0.62 * l + rim * 0.14;
            b *= 1.0 - 0.68 * dk; if (hp.y < -0.1) b = b * 1.1 + 0.05; b += fo * fo * 0.65;
            o = float2(max(0.05, b), BAD * max(step(0.4, dk), step(0.25, fo)));
        }
    } else {
        o = ground(c, u, length(u * float2(0.95, 1)), BAD);
        [loop] for (int j = 0; j < 12; j++) {                             // bubbles
            float a = j, p = frac(T * (0.05 + h21(float2(a, 1)) * 0.06) + h21(float2(a, 2))), br = 0.03 + h21(float2(a, 4)) * 0.06;
            float2 b = u - float2((h21(float2(a, 3)) - 0.5) * 5.0 + sin(T + a) * 0.05, -1.4 + p * 2.9);
            if (abs(length(b) - br) < 0.013) o = float2(0.5, 0); if (length(b - float2(-0.35, 0.35) * br) < 0.012) o = float2(0.8, 0);
        }
    }
    return o;
}
