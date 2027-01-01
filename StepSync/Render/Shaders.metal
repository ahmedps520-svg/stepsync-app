#include <metal_stdlib>
using namespace metal;

// Draws the pieces of `Street` into a small picture, adds glow to everything
// that is light, and shows it with large square pixels.

struct Corner {  // as in Street.swift
    packed_float3 at;
    packed_float2 uv;
    packed_float4 tint;
    packed_float4 more;  // kind, light, flash, fog
};
struct Stage {  // as in Painter.swift
    float4 eye;  // width, height, horizon, pixels per step at z = 1
    float4 fog, road0, road1, road2, pave, left, right;
    float4 a;  // height of the eye, how far the street went by, ground, how much it covers
    float4 b;  // light of the camera picture, pulse, line between the feet, glow on the left
    float4 c;  // glow on the right, where the camera picture comes in
};
struct Spot {
    float4 position [[position]];
    float3 at;
    float2 uv;
    float4 tint [[flat]];
    float4 more [[flat]];
};
struct Paint {
    float4 color [[color(0)]];
    float4 shine [[color(1)]];
};

// `way` is 1, or -1 for the reflection in the road, and whether everything adds up.
vertex Spot streetVertex(uint i [[vertex_id]], const device Corner* corners [[buffer(0)]], constant Stage& s [[buffer(1)]], constant float2& way [[buffer(2)]]) {
    Corner c = corners[i];
    Spot o;
    o.at = float3(c.at);
    o.at.y *= way.x;
    o.uv = float2(c.uv);
    o.tint = float4(c.tint);
    o.more = float4(c.more);
    float z = c.at[2], near = 0.25, far = 40;
    o.position = float4(
        o.at.x * s.eye.w * 2 / s.eye.x, (o.at.y - s.a.x) * s.eye.w * 2 / s.eye.y + (1 - 2 * s.eye.z / s.eye.y) * z,
        (z * far - far * near) / (far - near), z);
    return o;
}

static float hash(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
}
static float mod(float a, float b) { return a - b * floor(a / b); }
// Like smoothstep, also from a larger to a smaller number.
static float soft(float a, float b, float x) {
    float t = clamp((x - a) / (b - a), 0.0, 1.0);
    return t * t * (3 - 2 * t);
}
static float bayer(float2 p) {
    int2 q = int2(p) & 3;
    int k = q.x ^ q.y;
    return (float(((k & 1) << 3) | ((q.y & 1) << 2) | (k & 2) | ((q.y & 2) >> 1)) + 0.5) / 16;
}

// On the sheets, paint has full alpha and light a little less.
static float4 one(texture2d<float> t, float2 p) { return t.read(uint2(clamp(p, float2(0), float2(t.get_width() - 1, t.get_height() - 1)))); }
static float4 take(texture2d<float> t, float2 uv, thread float& light) {
    float2 a = dfdx(uv), b = dfdy(uv), d = dot(a, a) > dot(b, b) ? a : b;
    if (length(d) < 1.35) {
        float4 c = one(t, uv);
        light = c.a > 0.6 && c.a < 0.9 ? 1 : 0;
        return float4(c.rgb, c.a > 0.5 ? 1 : 0);
    }
    float3 sum = 0;
    float n = 0;
    light = 0;
    for (int i = 0; i < 6; i++) {
        float4 c = one(t, uv + d * (float(i) - 2.5) / 6);
        if (c.a > 0.5) {
            sum += c.rgb;
            n += 1;
            if (c.a < 0.9) light += 1;
        }
    }
    light /= max(n, 1.0);
    return float4(sum / max(n, 1.0), n > 2.5 ? 1 : 0);
}

// The road of each place.
static float3 ground(float3 at, constant Stage& s, thread float& light) {
    light = 0;
    float scroll = s.a.y, pattern = s.a.z, pulse = s.b.y;
    float3 road0 = s.road0.rgb, road1 = s.road1.rgb, road2 = s.road2.rgb;
    float2 p = float2(at.x, at.z + scroll);
    float fine = soft(8, 2.5, at.z), grain = hash(floor(p * float2(34, 26)));
    float3 c = mix(road0, road1, step(0.55, noise(floor(p * float2(20, 14)) * 0.14)));
    c *= 1 + (grain > 0.93 ? 0.22 : grain < 0.07 ? -0.18 : 0.0) * fine;
    float dash = step(abs(p.x), 0.014) * step(fract(p.y * 1.25), 0.5);
    if (pattern < 0.5) {
        float zebra = step(mod(p.y, 9.6), 0.62) * step(fract(p.x * 4.5 + 0.25), 0.5) * step(abs(p.x), 0.96);
        c = mix(c, road2 * 1.25, zebra * 0.62);
        c = mix(c, road2, dash * 0.9);
    } else if (pattern < 1.5) {
        float row = floor(p.x * 7), at = p.y * 0.8 + hash(float2(row, 2));
        c = mix(road0, road1, hash(float2(row, floor(at))));
        if (fract(p.x * 7) < 0.09 || fract(at) < 0.015) c *= 1 - 0.5 * fine;
        c = mix(c, road2, dash * 0.7);
    } else if (pattern < 2.5) {
        float v = noise(float2(p.x * 9 + p.y * 3, p.y * 2 - p.x * 4));
        c = mix(c, road2, step(0.48, v) * step(v, 0.505) * fine * 0.8);
        c = mix(c, road2, dash * 0.8);
    } else if (pattern < 3.5) {
        float2 g = float2(p.x * 3.5, p.y * 2.6);
        g.x += mod(floor(g.y), 2) * 0.5;
        float2 f = fract(g);
        c = mix(road0, road1, hash(floor(g)));
        if (f.x < 0.05 || f.y < 0.07) c *= 1 - 0.35 * fine;
        else if (f.x < 0.1 || f.y < 0.13) c = mix(c, road2, 0.35 * fine);
    } else if (pattern < 4.5) {
        c = mix(c, road2, step(0.62, noise(p * float2(5, 2))) * 0.25);
        c = mix(c, float3(1, 0.82, 0.35), step(abs(abs(p.x) - 0.02), 0.009) * 0.85);
    } else if (pattern < 5.5) {
        float2 f = fract(float2(p.x * 2, p.y * 1.25));
        if (f.x < 0.03 || f.y < 0.03) c *= 0.6;
        else if (f.x < 0.05 || f.y < 0.05) c = mix(c, road2, 0.5);
        if (length((fract(float2(p.x * 2 + 0.5, p.y * 1.25 + 0.5)) - 0.5) * float2(0.5, 0.8)) < 0.035) {
            c = mix(c, float3(0.5, 1, 1), fine);
            light = 0.8 * fine;
        }
    } else if (pattern < 6.5) {
        float2 g = p * float2(4, 3), i = floor(g), f = fract(g);
        float m1 = 9, m2 = 9;
        for (int y = -1; y < 2; y++) {
            for (int x = -1; x < 2; x++) {
                float2 o = float2(x, y), r = o + float2(hash(i + o), hash(i + o + 7.3)) - f;
                float d = dot(r, r);
                if (d < m1) {
                    m2 = m1;
                    m1 = d;
                } else m2 = min(m2, d);
            }
        }
        float crack = sqrt(m2) - sqrt(m1);
        if (crack < 0.07) {
            c = mix(c, mix(float3(1, 0.75, 0.2), float3(1, 0.3, 0.05), crack / 0.07), 0.6 + 0.4 * fine);
            light = 0.75 + 0.25 * pulse;
        } else if (crack < 0.14) c *= 1.5;
    } else {
        float2 g = float2(p.x * 2.5, p.y * 1.8), f = fract(g);
        float on = hash(floor(g) + floor(scroll * 0.6));
        float3 hue = on < 0.33 ? float3(1, 0.2, 0.6) : on < 0.66 ? float3(0.2, 0.85, 1) : float3(0.55, 0.25, 1);
        float lit = step(0.45, hash(floor(g) * 1.7 + floor(scroll * 0.9)));
        c = mix(road1, hue, lit * (0.34 + 0.3 * pulse));
        light = lit * (0.2 + 0.35 * pulse);
        if (f.x < 0.05 || f.y < 0.05) {
            c = road1 * 0.7;
            light = 0;
        }
    }
    if (abs(abs(p.x) - 0.985) < 0.012) c = mix(c, road2 * 1.3, 0.8);
    return c;
}

fragment Paint streetFragment(
    Spot in [[stage_in]], constant Stage& s [[buffer(1)]], constant float2& way [[buffer(2)]], texture2d<float> kit [[texture(0)]], texture2d<float> wear [[texture(1)]],
    texture2d<float> bright [[texture(2)]], texture2d<float> hue [[texture(3)]]
) {
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    int kind = int(in.more.x + 0.5);
    float light = in.more.y, alpha = in.tint.a, add = way.y, pulse = s.b.y, scroll = s.a.y, covers = s.a.w;
    float3 c = in.tint.rgb, at = in.at;
    float2 uv = in.uv, pixel = in.position.xy;
    switch (kind) {
    case 0:
    case 10: {
        float l;
        float4 t = kind == 0 ? take(kit, uv, l) : take(wear, uv, l);
        if (t.a < 0.5) discard_fragment();
        c *= t.rgb;
        light = max(light, l * (0.85 + 0.5 * pulse));
        break;
    }
    case 2: {
        c = ground(at, s, light);
        float wet = noise(float2(at.x * 2.2, (at.z + scroll) * 0.9));
        alpha = clamp(covers + (wet > 0.52 ? 0.1 : -0.07), 0.0, 1.0);
        break;
    }
    case 3: {
        float2 g = float2(at.x * 6, (at.z + scroll) * 5), f = fract(g);
        c = s.pave.rgb * (hash(floor(g)) > 0.5 ? 1.35 : 1.15);
        if (f.x < 0.08 || f.y < 0.1) c = s.pave.rgb * 0.7;
        alpha = min(1.0, covers + 0.1);
        break;
    }
    case 4:
        c = mix(float3(0.96, 0.95, 1), uv.x < 0.5 ? s.left.rgb : s.right.rgb, step(fract((at.z + scroll) * 2), 0.5));
        light = 0.35;
        break;
    case 5: {  // fire
        float t = in.more.z;
        float2 p = float2(uv.x, 1 - uv.y);  // y from the feet up
        float n = noise(float2(p.x * 5, p.y * 5 - t * 5.5)) * 0.6 + noise(float2(p.x * 11 + 3, p.y * 10 - t * 9)) * 0.4;
        float v = (1 - abs(p.x) * (1.05 + 0.9 * p.y) + (n - 0.5) * 1.15 - p.y * 0.62) * soft(0, 0.1, p.y) * (1 - soft(0.5, 1, p.y)) + bayer(pixel) * 0.1;
        if (v < 0.22) discard_fragment();
        c = v > 0.62 ? float3(1, 0.97, 0.78) : v > 0.46 ? mix(in.tint.rgb, float3(1, 0.95, 0.5), 0.55) : v > 0.32 ? in.tint.rgb : in.tint.rgb * float3(0.85, 0.4, 0.45);
        alpha *= v > 0.32 ? 0.95 : 0.6;
        light = v > 0.46 ? 1 : 0.7;
        break;
    }
    case 6:
        alpha *= pow(max(0.0, 1 - length(uv)), 1.6);
        alpha = floor(alpha * 8 + bayer(pixel)) / 8;
        add = 1;
        break;
    case 7: {  // the camera
        float y = bright.sample(smooth, uv).r;
        float2 h = hue.sample(smooth, uv).rg - 0.5;
        c = mix(float3(y), y + float3(1.5748 * h.y, -0.1873 * h.x - 0.4681 * h.y, 1.8556 * h.x), 1.25) * s.b.x;
        c = clamp((c - 0.5) * 1.12 + 0.5, 0.0, 1.0);
        // The side that moves turns into its own color.
        bool left = pixel.x < s.b.z;
        c = mix(c, c * 0.55 + (left ? s.left.rgb : s.right.rgb) * 0.55, 0.5 * (left ? s.b.w : s.c.x));
        c = mix(c, c * (s.fog.rgb * 0.7 + 0.42) * 1.25, 0.5);
        alpha *= step(bayer(pixel), soft(s.c.y, s.c.z, pixel.y) * 1.02);
        light = 0.05;
        break;
    }
    case 8:
        if (abs(length(uv) - 0.84) > (0.2 * (1 - in.more.z) + 0.03) * 0.5) discard_fragment();
        add = 1;
        break;
    case 9: {  // rays
        float r = length(uv), a = atan2(uv.y, uv.x) + in.more.z * 0.35;
        alpha *= r > 1 ? 0 : step(0.5, fract(a * 9 / 6.2832)) * (1 - r) * 1.1;
        alpha = floor(alpha * 10 + bayer(pixel)) / 10;
        if (alpha <= 0) discard_fragment();
        add = 1;
        break;
    }
    default: break;
    }
    if (in.more.z < 0 && bayer(pixel) < -in.more.z) discard_fragment();  // dissolves
    if (kind != 5 && kind != 8 && kind != 9) c = mix(c, float3(1), clamp(in.more.z, 0.0, 1.0));
    float far = in.more.w * soft(3.2, 14, at.z) * 0.82;
    c = mix(c, s.fog.rgb, far);
    light *= 1 - far * 0.6;
    if (way.x < 0) {
        c = mix(c * 0.9, s.road1.rgb, soft(0, 2.3, -at.y) * 0.85);
        light *= 0.5;
    }
    Paint o;
    o.color = float4(c * alpha, add > 0.5 ? 0 : alpha);
    o.shine = float4(c * light * alpha, add > 0.5 ? 0 : alpha);
    return o;
}

vertex float4 planeVertex(uint i [[vertex_id]]) { return float4(float2(i & 1, i >> 1) * 4 - 1, 0, 1); }

// `way` is one pixel of the target, in the direction to blur.
fragment float4 blurFragment(float4 position [[position]], constant float4& way [[buffer(0)]], texture2d<float> from [[texture(0)]]) {
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    float2 uv = position.xy * way.zw, d = way.xy;
    float4 c = from.sample(smooth, uv) * 0.2;
    c += (from.sample(smooth, uv + d) + from.sample(smooth, uv - d)) * 0.17;
    c += (from.sample(smooth, uv + d * 2.1) + from.sample(smooth, uv - d * 2.1)) * 0.12;
    c += (from.sample(smooth, uv + d * 3.4) + from.sample(smooth, uv - d * 3.4)) * 0.075;
    c += (from.sample(smooth, uv + d * 4.8) + from.sample(smooth, uv - d * 4.8)) * 0.035;
    return c;
}

// `last`: how large a pixel of the game is, how far the picture has dissolved
// into the night, and how dark it is.
fragment float4 finalFragment(
    float4 position [[position]], constant float4& last [[buffer(0)]], constant float4& night [[buffer(1)]], constant float4& hole [[buffer(2)]], texture2d<float> from [[texture(0)]], texture2d<float> close [[texture(1)]], texture2d<float> wide [[texture(2)]]
) {
    constexpr sampler smooth(filter::linear, address::clamp_to_edge);
    float2 size = float2(from.get_width(), from.get_height()), p = min(floor(position.xy / last.x), size - 1), uv = (p + 0.5) / size;
    float b = bayer(p);
    if (b < last.y) return float4(night.rgb, 1);
    float3 c = from.read(uint2(p)).rgb + close.sample(smooth, uv).rgb * 0.55 + wide.sample(smooth, uv).rgb * 0.6;
    c = c / (1 + max(0.0, max(c.r, max(c.g, c.b)) - 1) * 0.75);
    float2 v = uv - 0.5;
    c *= (1 - 0.5 * dot(v, v)) * (1 - last.z);
    if (last.w > 0) {  // nearly out of energy: everything turns red, from the edges inward
        float edge = smoothstep(0.18, 0.62, length(v * float2(1.05, 0.85))), y = dot(c, float3(0.3, 0.59, 0.11));
        c = mix(c, float3(y * 1.15 + 0.05, y * 0.16, y * 0.2), last.w * (0.34 + 0.5 * edge));
        c += float3(0.6, 0.015, 0.04) * last.w * edge * edge;
    }
    c = floor(c * 26 + b) / 26;  // few colors, like an old console
    if (hole.z >= 0) {  // the picture closes around the giant
        float d = length(p - hole.xy) - hole.z;
        if (d > 3) c = night.rgb * 0.6;
        else if (d > 0) c = float3(1, 0.16, 0.24);
    }
    return float4(c, 1);
}
