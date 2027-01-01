// The look of the game: ink on paper. Flat inks darken each other where they
// overlap, and pictures turn into printed dots.
#include <metal_stdlib>
using namespace metal;

// Keep both in step with Show.swift.
struct Sheet {
    float4 size;   // width, height, pixels per point, line between the feet
    float4 paper, ink, left, right;
    float4 floor;  // pattern, its strength, how far it moved, strength of the camera picture
    float4 film;   // contrast, color on the left, color on the right
    float4 fade;
    float4 place;  // where the camera picture lies: x, y, width, height
};
struct Shape {
    float4 box;   // middle and half size
    float4 tint;  // color and strength
    float4 more;  // kind, radius, turn, extra
    float4 rest;  // picture, top edge, where it fades in, where it ends
};
constexpr sampler smoothed(filter::linear, mip_filter::linear, address::clamp_to_edge);

static float wrap(float a, float b) { return a - b * floor(a / b); }
static float2 wrap(float2 a, float b) { return a - b * floor(a / b); }
static float chance(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}
static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(chance(i), chance(i + float2(1, 0)), f.x), mix(chance(i + float2(0, 1)), chance(i + float2(1, 1)), f.x), f.y);
}
// How much ink a dark spot gets from a screen of round dots, 45 degrees.
static float dots(float2 at, float dark, float density) {
    const float pitch = 3.9;
    float2 q = float2(at.x + at.y, at.y - at.x) * 0.70710678 / pitch;
    float t = (cos(2 * M_PI_F * q.x) + cos(2 * M_PI_F * q.y)) * 0.25 + 0.5;
    float soft = 0.36 / density;
    return dark < 0.05 ? 0 : smoothstep(-soft, soft, dark * 1.08 - 1.02 + t);
}
// Ink never covers paper perfectly.
static float worn(float2 at) { return 1 - 0.55 * smoothstep(0.80, 0.93, noise(at * 1.9)) * smoothstep(0.45, 0.8, noise(at * 0.11 + 7)); }

// MARK: - The floor

vertex float4 floorVertex(uint id [[vertex_id]]) { return float4(float2(id & 1, id >> 1) * 4 - 1, 0, 1); }

static float stroke(float d, float w, float density) { return 1 - smoothstep(w - 0.5 / density, w + 0.5 / density, abs(d)); }

static float pattern(float2 p, constant Sheet &s) {
    float d = s.size.z, scroll = s.floor.z, kind = s.floor.x;
    float y = p.y - scroll, x = p.x - s.size.w;
    if (kind < 0.5) {  // crosswalk: worn stripes across
        float k = wrap(y, 150);
        return step(k, 64) * (0.55 + 0.45 * step(0.34, noise(float2(x, y) * 0.16)));
    }
    if (kind < 1.5) {  // boardwalk: planks with nails
        float row = floor(y / 74), o = chance(float2(row, 3)) * 200;
        float seam = stroke(wrap(x + o, 236) - 118, 0.9, d);
        float2 nail = float2(abs(wrap(x + o, 236) - 118) - 8, abs(wrap(y, 74) - 37) - 22);
        return max(max(stroke(wrap(y, 74), 1.1, d), seam), 1 - smoothstep(1.3, 2.1, length(nail)));
    }
    if (kind < 2.5) {  // ice: scratches of skates
        float v = 0;
        for (float i = 0; i < 5; i++) {
            float2 c = float2((chance(float2(i, 1)) - 0.5) * 900, wrap(chance(float2(i, 2)) * 1300 + scroll, 1300) - 230);
            v = max(v, stroke(length(p - float2(s.size.w, 0) - c) - 190 - 90 * i, 0.8, d) * step(0.3, noise(p * 0.012 + i * 9)));
        }
        return v;
    }
    if (kind < 3.5) {  // meadow: blades of grass
        float2 c = floor(float2(x, y) / 46), q = wrap(float2(x, y), 46) - 23;
        q -= (float2(chance(c), chance(c + 7)) - 0.5) * 24;
        float v = 0;
        for (float i = -1; i < 2; i++) v = max(v, stroke(q.x - i * (4 + 0.025 * (12 - q.y) * (12 - q.y)), 1, d) * step(-8, q.y) * step(q.y, 9));
        return v * step(0.35, chance(c + 3));
    }
    if (kind < 4.5)  // desert: ripples in the sand
        return stroke(wrap(y + 15 * sin(x * 0.018 + y * 0.004) + 7 * sin(x * 0.05 + 1), 34) - 17, 1 + 0.7 * noise(float2(x, y) * 0.03), d);
    if (kind < 5.5) {  // moon: craters
        float2 c = floor(float2(x, y) / 104);
        float v = 0;
        for (float i = 0; i < 4; i++) {
            float2 k = floor(c + float2(wrap(i, 2), floor(i / 2)) - 0.5);
            float2 q = float2(x, y) - (k + 0.5 + (float2(chance(k), chance(k + 5)) - 0.5) * 0.7) * 104;
            float r = 9 + 26 * chance(k + 11), e = length(q);
            v = max(v, stroke(e - r, 0.9, d));
            v = max(v, stroke(e - r * 0.72, 0.7, d) * step(0, q.y - q.x * 0.4));
        }
        return v;
    }
    if (kind < 6.5) {  // volcano: cracked basalt
        float2 q = float2(x, y) / 62, c = floor(q);
        float a = 9, b = 9;
        for (float j = -1; j < 2; j++)
            for (float i = -1; i < 2; i++) {
                float2 k = c + float2(i, j), o = k + float2(chance(k), chance(k + 9));
                float e = length(q - o);
                if (e < a) { b = a; a = e; } else if (e < b) { b = e; }
            }
        return 1 - smoothstep(0.02, 0.045, b - a);
    }
    float2 c = floor(float2(x, y) / 78);  // dance floor: checkers
    return wrap(c.x + c.y, 2);
}

fragment float4 floorFragment(float4 position [[position]], constant Sheet &s [[buffer(0)]], texture2d<float> camera [[texture(0)]], texture2d<float> mean [[texture(1)]]) {
    float density = s.size.z;
    float2 at = position.xy / density;
    float3 c = s.paper.rgb * (1 + 0.018 * (noise(at * 1.1) - 0.5) + 0.012 * (noise(at * 0.35) - 0.5));
    if (s.floor.y > 0) c *= mix(float3(1), s.paper.rgb * 0.93, pattern(at, s) * s.floor.y);
    if (s.floor.w > 0) {
        float2 uv = (at - s.place.xy) / s.place.zw, px = 1.4 / s.place.zw;
        float2 border = smoothstep(float2(0), float2(0.09, 0.05), uv) * smoothstep(float2(0), float2(0.09, 0.05), 1 - uv);
        float seen = border.x * border.y * s.floor.w * smoothstep(s.fade.x, s.fade.y, at.y) * (1 - smoothstep(s.fade.z, s.fade.w, at.y));
        uv = saturate(uv);
        float gain = s.film.x;
        float y = camera.sample(smoothed, uv, level(0)).r, d = (y - mean.sample(smoothed, uv, level(0)).r) * gain;
        float2 g = float2(
            camera.sample(smoothed, uv + float2(px.x, 0), level(0)).r - camera.sample(smoothed, uv - float2(px.x, 0), level(0)).r,
            camera.sample(smoothed, uv + float2(0, px.y), level(0)).r - camera.sample(smoothed, uv - float2(0, px.y), level(0)).r);
        float dark = saturate(-d * 1.35 - 0.10);
        dark = max(dark, clamp(d * 0.8 - 0.22, 0.0, 0.30));
        dark = max(dark, clamp(length(g) * gain * 1.9 - 0.36, 0.0, 0.8));
        // The side that moves is printed in its own ink.
        float side = smoothstep(-6.0, 6.0, at.x - s.size.w);
        float3 own = mix(s.left.rgb, s.right.rgb, side) * 0.82;
        float3 use = mix(s.ink.rgb, own, mix(s.film.y, s.film.z, side));
        c *= mix(float3(1), use, dots(at, dark, density) * seen * worn(at));
    }
    return float4(c, 1);
}

// MARK: - Everything on it

struct Spot {
    float4 position [[position]];
    float2 local;
    float4 box [[flat]];
    float4 tint [[flat]];
    float4 more [[flat]];
    float4 rest [[flat]];
};
vertex Spot shapeVertex(uint id [[vertex_id]], uint n [[instance_id]], constant Sheet &s [[buffer(0)]], const device Shape *shapes [[buffer(1)]]) {
    Shape shape = shapes[n];
    Spot out;
    float2 corner = float2(id & 1, id >> 1) * 2 - 1;
    out.local = corner * (shape.box.zw + 1.5);
    float c = cos(shape.more.z), e = sin(shape.more.z);
    float2 p = shape.box.xy + float2(out.local.x * c - out.local.y * e, out.local.x * e + out.local.y * c);
    out.position = float4(p / s.size.xy * 2 - 1, 0, 1);
    out.position.y *= -1;
    out.box = shape.box;
    out.tint = shape.tint;
    out.more = shape.more;
    out.rest = shape.rest;
    return out;
}

static float rounded(float2 p, float2 b, float r) {
    float2 q = abs(p) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

fragment float4 shapeFragment(Spot in [[stage_in]], constant Sheet &s [[buffer(0)]], constant float &solid [[buffer(1)]], texture2d_array<float> soles [[texture(0)]], texture2d_array<float> shoes [[texture(1)]]) {
    float density = s.size.z;
    float2 at = in.position.xy / density, b = in.box.zw;
    if (at.y < in.rest.y) discard_fragment();
    float enter = in.rest.z > 0 ? smoothstep(in.rest.z, in.rest.z + 70, at.y) : 1;
    int kind = int(in.more.x + 0.5);
    float extra = in.more.w, cover = 0;
    uint picture = uint(in.rest.x + 0.5);
    if (kind == 3 || kind == 4) {
        float2 uv = in.local / b * 0.5 + 0.5;
        float inside = step(0, uv.x) * step(0, uv.y) * step(uv.x, 1) * step(uv.y, 1);
        if (extra > 0.5) uv.x = 1 - uv.x;
        if (kind == 3) cover = soles.sample(smoothed, uv, picture).r * inside;
        else {
            // Darkness and color, both already multiplied by the last number.
            float4 t = shoes.sample(smoothed, uv, picture);
            float there = smoothstep(0.35, 0.65, t.a) * inside * in.tint.a;
            if (solid > 0.5) return float4(in.tint.rgb, 1) * there;
            // The color sits a little beside the dots, as in a real print.
            float4 o = shoes.sample(smoothed, uv + float2(0.012, -0.006), picture);
            float dark = t.a < 0.5 ? 0 : saturate(1.06 - t.r / t.a * 1.12);
            float3 c = mix(float3(1), in.tint.rgb, o.g * inside * in.tint.a);
            return float4(c * mix(float3(1), s.ink.rgb, dots(at, dark, density) * there), 1);
        }
    } else if (kind == 5) {
        cover = saturate(0.5 - (length(in.local) - b.x) * density);
    } else {
        float d = rounded(in.local, b, min(in.more.y, min(b.x, b.y)));
        cover = saturate(0.5 - d * density);
        if (kind == 1) cover -= saturate(0.5 - (d + extra) * density);
        if (kind == 2) {
            float up = b.y - in.local.y - extra;  // above the solid foot
            cover *= 1 - step(0, up) * saturate(0.5 - (abs(wrap(up, 18) - 1.6) - 1.6) * density);
        }
        if (kind == 6) cover *= saturate(0.5 - (abs(wrap((at.x + in.local.y) * 0.7071, 11) - 5.5) - extra) * density);
    }
    if (solid > 0.5) return float4(in.tint.rgb, 1) * cover * in.tint.a;
    cover *= in.tint.a * enter * worn(in.local + in.box.xy * 0.37 + 40);
    if (in.rest.w > 0) cover *= 1 - smoothstep(in.rest.w - 120, in.rest.w, at.y);
    return float4(mix(float3(1), in.tint.rgb, cover), 1);
}
