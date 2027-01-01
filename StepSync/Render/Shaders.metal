#include <metal_stdlib>
using namespace metal;

// Keep these three in step with Gpu.swift.
struct Vertex { float4 position; float4 normal; };
struct Instance {
    float4 place;  // xyz, turn around y
    float4 size;   // half extents, corner radius or taper
    float4 color;  // rgb, how much it glows
    float4 more;   // material, seed, tilt around z, tilt around x
};
struct Frame {
    float4x4 viewProjection;
    float4x4 inverse;
    float4 eye;     // xyz, seconds
    float4 bend;    // sideways, up, distance travelled, beat
    float4 sound;   // bass, treble, pulse on the beat, fever
    float4 look;    // world, aspect, flash, fade
    float4 top, middle, low, sun, fog, light;  // colors; fog.w density, light: direction and ambient
    float4 left, right, accent;
    float4 pads;    // glow left, glow right, freeze, shuffle
    float4 skin[6];
};

// MARK: - Helpers

static float hash(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }
static float hash1(float p) { return fract(sin(p * 91.3458) * 47453.5453); }
static float noise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1), f.x), f.y);
}
static float fbm(float2 p) {
    float sum = 0, size = 0.5;
    for (int i = 0; i < 4; i++) { sum += size * noise(p); p = p * 2.03 + 17; size *= 0.5; }
    return sum;
}
static float3 bent(float3 p, constant Frame &f) {
    float z = min(p.z, 0.0);
    p.x += f.bend.x * z * z;
    p.y += f.bend.y * z * z;
    return p;
}
static float2 turn(float2 p, float a) { float c = cos(a), s = sin(a); return float2(c * p.x - s * p.y, s * p.x + c * p.y); }
static float stars(float3 d, float size) {
    float2 uv = float2(atan2(d.x, -d.z) * 1.6, d.y * 2.2) * size;
    float2 cell = floor(uv);
    float h = hash(cell);
    if (h < 0.82) { return 0; }
    float2 at = float2(hash(cell + 3.1), hash(cell + 7.7)) * 0.7 + 0.15;
    return smoothstep(0.11 * h, 0.0, length(fract(uv) - at)) * (h - 0.8) * 5;
}

// MARK: - Sky

static float3 sky(float3 d, constant Frame &f) {
    float t = f.eye.w, bass = f.sound.x, pulse = f.sound.z;
    int world = int(f.look.x + 0.5);
    float h = d.y;
    float3 c = mix(f.middle.rgb, f.top.rgb, smoothstep(0.02, 0.62, h));
    c = mix(f.low.rgb, c, smoothstep(-0.02, 0.24, h));
    float side = atan2(d.x, -d.z);
    float2 flat = float2(side, h);
    if (world == 0) {  // neon city
        c += stars(d, 42) * 0.5;
        float haze = fbm(float2(side * 3 + t * 0.03, h * 5));
        c += f.accent.rgb * haze * 0.35 * smoothstep(0.5, 0.0, h);
        for (int i = 0; i < 4; i++) {  // searchlights
            float a = side - (float(i) - 1.5) * 0.55 - 0.25 * sin(t * 0.5 + float(i) * 1.7) * (h + 0.1);
            c += f.accent.rgb * 0.10 * smoothstep(0.03 + 0.05 * h, 0.0, abs(a)) * smoothstep(0.9, 0.0, h) * (0.5 + bass);
        }
    } else if (world == 1) {  // sunset
        float2 s = flat - float2(0, 0.17);
        float r = length(s), size = 0.235 + 0.012 * pulse;
        float bars = step(0.0, sin((h - 0.17) * 95 + 0.5) + clamp((h - 0.16) * 9, -0.65, 2.0));
        float disc = smoothstep(size, size - 0.006, r) * mix(1.0, bars, step(h, 0.20));
        c += f.sun.rgb * exp(-r * 5.0) * (0.32 + 0.2 * bass);
        c = mix(c, mix(float3(1.5, 0.10, 0.50), float3(2.1, 1.05, 0.16), smoothstep(0.0, 0.38, h)), disc);
        c += stars(d, 46) * smoothstep(0.3, 0.6, h);
        float cloud = smoothstep(0.52, 0.8, fbm(float2(side * 2.4 + t * 0.01, h * 16)));
        c += float3(1.0, 0.35, 0.5) * cloud * 0.30 * smoothstep(0.02, 0.12, h) * smoothstep(0.55, 0.15, h);
    } else if (world == 2) {  // orbit
        c += (stars(d, 34) * 1.2 + stars(d.zyx * float3(1, 1, -1), 60) * 0.7);
        float n = fbm(float2(side * 2.2 + 3, h * 3.2 - t * 0.008));
        float n2 = fbm(float2(side * 3.1 - 5, h * 4 + t * 0.006));
        c += mix(f.accent.rgb, f.sun.rgb, n2) * pow(n, 3.4) * 1.5;
        float2 p = flat - float2(0.34, 0.40);
        float r = length(p);
        float disc = smoothstep(0.172, 0.168, r);
        float lit = clamp(dot(normalize(float3(p, sqrt(max(0.0, 0.03 - r * r)))), normalize(float3(-0.7, 0.5, 0.55))), 0.0, 1.0);
        float bands = 0.75 + 0.25 * sin(p.y * 90 + 3 * fbm(p * 14));
        c = mix(c, f.sun.rgb * lit * bands * 1.1 + 0.015, disc);
        float2 q = turn(p, 0.42);
        q.y *= 4.2;
        float ring = length(q);
        float gap = smoothstep(0.205, 0.215, ring) * smoothstep(0.345, 0.33, ring) * (0.6 + 0.4 * sin(ring * 190));
        c += f.sun.rgb * gap * 0.55 * (1 - disc * step(0.0, turn(p, 0.42).y));
        c += f.sun.rgb * exp(-r * 7) * 0.18;
    } else if (world == 3) {  // ice and northern lights
        c += stars(d, 44) * 0.9;
        for (int i = 0; i < 3; i++) {
            float k = float(i);
            float wave = 0.28 + 0.1 * k + 0.07 * sin(side * (2.1 + k) + t * 0.16 + k * 2) + 0.05 * sin(side * 6.3 - t * 0.22 + k);
            float above = h - wave;
            float curtain = exp(-max(0.0, above) * (5.5 - k)) * smoothstep(-0.02, 0.015, above);
            curtain *= 0.55 + 0.45 * noise(float2(side * 26 + k * 9, t * 0.7));
            float3 tone = mix(float3(0.1, 1.0, 0.55), float3(0.55, 0.25, 1.1), smoothstep(0.0, 0.3, above));
            c += tone * curtain * (0.42 + 0.5 * bass);
        }
    } else if (world == 4) {  // candy daylight
        float2 s = flat - float2(-0.3, 0.46);
        c += f.sun.rgb * (smoothstep(0.1, 0.09, length(s)) + 0.5 * exp(-length(s) * 5));
        float puff = fbm(float2(side * 2.6 + t * 0.012, h * 5.5));
        float cloud = smoothstep(0.46, 0.62, puff) * smoothstep(0.02, 0.1, h);
        c = mix(c, float3(1.02, 0.96, 1.02), cloud * 0.85);
        float r = length(flat - float2(0.05, -0.06));
        float band = (r - 0.42) / 0.1;
        if (band > 0 && band < 1) {
            float3 rainbow = clamp(abs(fract(band * 0.8 + float3(0.0, 0.66, 0.33)) * 6 - 3) - 1, 0.0, 1.0);
            c = mix(c, rainbow + 0.15, 0.42 * smoothstep(0.0, 0.1, band) * smoothstep(1.0, 0.9, band));
        }
    } else if (world == 5) {  // lava
        float smoke = fbm(float2(side * 2.5 - t * 0.02, h * 4 - t * 0.05));
        c = mix(c, float3(0.05, 0.015, 0.02), smoothstep(0.35, 0.75, smoke) * 0.8);
        c += float3(1.5, 0.35, 0.05) * exp(-max(0.0, h) * 7) * (0.45 + 0.55 * bass) * (0.6 + 0.8 * smoke);
        float2 cell = floor(float2(side * 30, h * 30 - t * 1.6));
        float spark = step(0.985, hash(cell)) * smoothstep(0.35, 0.0, length(fract(float2(side * 30, h * 30 - t * 1.6)) - 0.5));
        c += float3(2.2, 0.9, 0.2) * spark * smoothstep(0.7, 0.0, h);
    } else if (world == 6) {  // desert night
        c += stars(d, 40) * 1.1 + stars(d, 75) * 0.5;
        float band = fbm(float2(side * 2 + h * 3, h * 6 - side * 2));
        c += float3(0.45, 0.35, 0.8) * pow(band, 3.0) * 0.9;
        float2 m = flat - float2(0.27, 0.43);
        float moon = smoothstep(0.088, 0.084, length(m)) * smoothstep(0.078, 0.084, length(m - float2(0.036, 0.022)));
        c += float3(1.7, 1.5, 1.05) * moon + float3(0.8, 0.65, 0.4) * exp(-length(m) * 7) * 0.35;
    } else {  // main stage
        for (int i = 0; i < 7; i++) {
            float k = float(i) - 3;
            float a = side - k * 0.24 - 0.32 * sin(t * 0.9 + k * 1.3) * h;
            float beam = smoothstep(0.035 + 0.06 * h, 0.0, abs(a)) * smoothstep(1.0, 0.05, h);
            float3 tone = i % 2 == 0 ? f.left.rgb : f.right.rgb;
            c += tone * beam * (0.10 + 0.34 * pulse);
        }
        float grid = step(0.90, fract(side * 22)) + step(0.90, fract(h * 22));
        c += f.accent.rgb * grid * 0.05 * smoothstep(0.55, 0.2, h);
    }
    return c;
}

struct Screen { float4 position [[position]]; float2 uv; };
vertex Screen screenVertex(uint id [[vertex_id]]) {
    float2 p = float2((id << 1) & 2, id & 2);
    Screen out;
    out.position = float4(p * 2 - 1, 1, 1);
    out.uv = float2(p.x, 1 - p.y);
    return out;
}
// Everything that only mirrors the sky or fades into it reads a small map of it.
fragment float4 skyMapFragment(Screen in [[stage_in]], constant Frame &f [[buffer(0)]]) {
    float side = (in.uv.x - 0.5) * 2 * M_PI_F, h = in.uv.y * 1.1 - 0.1;
    float flat = sqrt(max(0.0, 1 - h * h));
    return float4(min(sky(float3(sin(side) * flat, h, -cos(side) * flat), f), 6.0), 1);
}
static float3 mirrored(float3 d, texture2d<float> map) {
    constexpr sampler s(filter::linear, s_address::repeat, t_address::clamp_to_edge);
    return map.sample(s, float2(atan2(d.x, -d.z) / (2 * M_PI_F) + 0.5, (d.y + 0.1) / 1.1), level(0)).rgb;
}
fragment float4 skyFragment(Screen in [[stage_in]], constant Frame &f [[buffer(0)]]) {
    float4 far = f.inverse * float4(in.uv.x * 2 - 1, 1 - in.uv.y * 2, 1, 1);
    float3 d = normalize(far.xyz / far.w - f.eye.xyz);
    float3 c = sky(d, f);
    return float4(c * f.look.w, 1);
}

// MARK: - Solid things

struct Solid {
    float4 position [[position]];
    float3 world;
    float3 normal;
    float3 local;
    float4 color;
    float4 more [[flat]];
    float3 size [[flat]];
};
static Solid place(float3 local, float3 normal, Instance i, constant Frame &f) {
    local.xy = turn(local.xy, i.more.z);
    normal.xy = turn(normal.xy, i.more.z);
    local.yz = turn(local.yz, i.more.w);
    normal.yz = turn(normal.yz, i.more.w);
    local.xz = turn(local.xz, i.place.w);
    normal.xz = turn(normal.xz, i.place.w);
    Solid out;
    out.world = bent(local + i.place.xyz, f);
    out.normal = normal;
    out.position = f.viewProjection * float4(out.world, 1);
    out.color = i.color;
    out.more = i.more;
    out.size = i.size.xyz;
    return out;
}
// Boxes of any size keep the same round corners.
vertex Solid boxVertex(uint id [[vertex_id]], uint n [[instance_id]], const device Vertex *v [[buffer(0)]], const device Instance *list [[buffer(1)]], constant Frame &f [[buffer(2)]]) {
    Instance i = list[n];
    if (i.more.x > 4.5 && i.more.x < 5.5) { i.place.y += abs(sin(f.bend.w * M_PI_F + i.more.y * 2.2)) * 0.45 * (0.3 + f.sound.x); }
    float r = min(i.size.w, min(i.size.x, min(i.size.y, i.size.z)));
    float3 local = v[id].position.xyz * (i.size.xyz - r) + v[id].normal.xyz * r;
    Solid out = place(local, v[id].normal.xyz, i, f);
    out.local = local;
    return out;
}
// Prisms get narrower towards the top: cones, pyramids, rocks, trunks.
vertex Solid prismVertex(uint id [[vertex_id]], uint n [[instance_id]], const device Vertex *v [[buffer(0)]], const device Instance *list [[buffer(1)]], constant Frame &f [[buffer(2)]]) {
    Instance i = list[n];
    float3 p = v[id].position.xyz;
    float up = p.y * 0.5 + 0.5;
    p.xz *= mix(1.0, i.size.w, up);
    Solid out = place(p * i.size.xyz, float3(0), i, f);
    out.local = p * i.size.xyz;
    return out;
}

static float3 finish(float3 c, float3 world, constant Frame &f, texture2d<float> map) {
    float3 away = world - f.eye.xyz;
    float far = length(away);
    float amount = 1 - exp(-pow(far * f.fog.w, 1.6));
    float3 haze = mix(f.fog.rgb, mirrored(normalize(float3(away.x, max(away.y, 0.02 * far), away.z)), map), 0.35);
    return mix(c, haze, amount) * f.look.w;
}
static float3 shade(float3 base, float3 n, float3 world, float gloss, constant Frame &f) {
    float3 l = normalize(f.light.xyz), e = normalize(f.eye.xyz - world);
    float sun = max(0.0, dot(n, l));
    float rim = pow(1 - max(0.0, dot(n, e)), 3.0);
    float3 ambient = mix(f.low.rgb, f.top.rgb + f.middle.rgb, n.y * 0.5 + 0.5) * f.light.w;
    float3 c = base * (ambient + f.sun.rgb * sun * 0.8);
    c += f.sun.rgb * pow(max(0.0, dot(n, normalize(l + e))), 48.0) * gloss;
    c += (f.middle.rgb + f.accent.rgb * 0.5) * rim * (0.25 + gloss * 0.6);
    return c;
}
// The sole and the heel of a shoe.
static float footprint(float2 p, float side) {
    p.x *= side;
    float sole = length((p - float2(0.03, -0.30)) / float2(0.37, 0.50)) - 1;
    float heel = length((p - float2(-0.02, 0.60)) / float2(0.27, 0.27)) - 1;
    return min(sole * 0.37, heel * 0.27);
}

fragment float4 solidFragment(Solid in [[stage_in]], constant Frame &f [[buffer(0)]], texture2d<float> map [[texture(0)]]) {
    float3 n = length(in.normal) > 0.1 ? normalize(in.normal) : normalize(cross(dfdx(in.world), dfdy(in.world)));
    float3 e = normalize(f.eye.xyz - in.world);
    if (dot(n, e) < 0) { n = -n; }
    int kind = int(in.more.x + 0.5);
    float seed = in.more.y, t = f.eye.w;
    float3 base = in.color.rgb;
    float glow = in.color.w;
    float3 c;
    if (kind == 1) {  // a tower with windows
        float3 a = abs(n);
        float2 uv = a.x > a.z ? in.local.zy : in.local.xy;
        float2 cell = floor(uv * float2(1.5, 1.15) + seed * 7);
        float2 part = fract(uv * float2(1.5, 1.15) + seed * 7);
        float pane = step(0.18, part.x) * step(part.x, 0.82) * step(0.25, part.y) * step(part.y, 0.78) * step(a.y, 0.5);
        float h = hash(cell + seed * 31);
        float height = (in.local.y + in.size.y) / (2 * in.size.y);
        // Some towers are an equalizer.
        float bar = step(height, 0.15 + 0.95 * mix(f.sound.x, f.sound.y, hash(float2(cell.x, seed))));
        float lit = seed > 0.55 ? bar * 1.3 : step(0.62, h) * (0.6 + 0.6 * hash1(h + floor(t * 0.3 + h * 9)));
        float3 tone = h > 0.86 ? f.accent.rgb : mix(base * 3.5 + 0.1, f.sun.rgb, h * 0.5);
        if (seed > 0.55) { tone = mix(f.left.rgb, f.right.rgb, height); }
        c = shade(base * 0.35, n, in.world, 0.3, f) + tone * pane * lit * 1.2;
        c += f.accent.rgb * smoothstep(0.93, 1.0, height) * glow;
    } else if (kind == 2) {  // a tile
        float2 half2 = in.size.xz;
        float2 q = abs(in.local.xz) - half2 + 0.16;
        float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.16;
        float top = smoothstep(0.55, 0.85, n.y);
        float side = seed < 0.25 ? -1.0 : 1.0;
        bool pair = fract(seed * 2) > 0.2;
        c = shade(base * 0.55, n, in.world, 0.9, f);
        float edge = smoothstep(-0.11, -0.05, d);
        float inner = smoothstep(-0.26, -0.20, d) * (1 - smoothstep(-0.18, -0.13, d));
        c = mix(c, base * 0.5 + float3(0.02), top);
        c += base * top * (0.35 + 0.35 * smoothstep(half2.y, -half2.y, in.local.z)) * 0.5;
        c += (base + 0.25) * top * edge * (1.5 + f.sound.z);
        if (pair) { c += float3(1.3, 1.2, 0.5) * top * inner * 1.2; }
        float at = half2.y - 0.72;
        float2 p = float2(in.local.x, in.local.z - at) / 0.56;
        float print = footprint(p, side);
        c = mix(c, float3(1.9, 1.9, 2.0), top * smoothstep(0.02, -0.02, print));
        if (half2.y > 1.0 && in.local.z < at - 0.55) {  // running arrows on a long one
            float y = fract(in.local.z * 0.8 + abs(in.local.x) * 0.55 + t * 1.6);
            float arrow = smoothstep(0.0, 0.06, y) * smoothstep(0.34, 0.28, y) * step(abs(in.local.x), half2.x * 0.55);
            c += (base + 0.35) * arrow * top * 1.1;
        }
        c += base * (1 - top) * 1.1;
        c *= 0.35 + glow;
    } else if (kind == 3) {  // pure light
        c = base * glow * (0.75 + 0.5 * f.sound.z);
    } else if (kind == 4) {  // ice, glass, crystal
        float facing = max(0.0, dot(n, e));
        float3 mirror = mirrored(reflect(-e, n), map);
        c = base * (0.25 + 0.35 * f.sound.x) + mirror * (0.35 + 0.65 * pow(1 - facing, 3.0));
        c += base * pow(1 - facing, 2.0) * 1.6 * (0.5 + glow);
        c += f.sun.rgb * pow(max(0.0, dot(n, normalize(normalize(f.light.xyz) + e))), 60.0) * 1.5;
    } else if (kind == 5) {  // the crowd
        float height = in.local.y / in.size.y;
        c = base * (0.05 + 0.12 * smoothstep(-0.5, 1.0, height));
        float3 tone = fract(seed * 7) > 0.5 ? f.left.rgb : f.right.rgb;
        c += tone * smoothstep(0.1, 1.0, n.y) * (0.15 + 0.5 * f.sound.z);
    } else if (kind == 6) {  // polished metal
        c = base * mirrored(reflect(-e, n), map) * 1.5 + shade(base * 0.25, n, in.world, 1.0, f);
    } else if (kind == 7) {  // a zone across the road
        float2 half2 = in.size.xz;
        float top = smoothstep(0.5, 0.8, n.y);
        float rim = smoothstep(0.22, 0.08, half2.x - abs(in.local.x)) + smoothstep(0.3, 0.1, half2.y - abs(in.local.z));
        float pattern;
        if (seed < 0.5) {  // freeze: frost
            float2 p = in.local.xz * 1.6;
            float frost = fbm(p * 2.2);
            pattern = smoothstep(0.48, 0.52, frost) * 0.35 + 0.35 * smoothstep(0.04, 0.0, abs(frost - 0.5));
        } else {  // shuffle: racing chevrons
            float y = fract((in.local.z + abs(in.local.x) * 0.6) * 0.42 + t * 2.2);
            pattern = smoothstep(0.0, 0.04, y) * smoothstep(0.5, 0.46, y) * 0.75;
        }
        c = base * (0.16 + pattern + rim * 1.1) * mix(0.5, 1.0, top) * (0.6 + 0.5 * f.sound.z + glow);
        return float4(finish(c, in.world, f, map), 0.82);
    } else {  // matte
        c = shade(base, n, in.world, 0.15, f) + base * glow;
    }
    return float4(finish(c, in.world, f, map), 1);
}

// MARK: - Sneakers

struct ShoePlace { float4 place; float4 pose; };  // xyz and turn; mirror, pitch, scale, glow
vertex Solid shoeVertex(uint id [[vertex_id]], uint n [[instance_id]], const device Vertex *v [[buffer(0)]], const device ShoePlace *list [[buffer(1)]], constant Frame &f [[buffer(2)]]) {
    ShoePlace s = list[n];
    float3 p = v[id].position.xyz, normal = v[id].normal.xyz;
    p.x *= s.pose.x;
    normal.x *= s.pose.x;
    // Tip over the toes.
    p.z += 0.34;
    p.yz = turn(p.yz, s.pose.y);
    normal.yz = turn(normal.yz, s.pose.y);
    p.z -= 0.34;
    p.xz = turn(p.xz, s.place.w);
    normal.xz = turn(normal.xz, s.place.w);
    Solid out;
    out.world = bent(p * s.pose.z + s.place.xyz, f);
    out.normal = normal;
    out.local = v[id].position.xyz;
    out.position = f.viewProjection * float4(out.world, 1);
    out.color = float4(v[id].position.w, v[id].normal.w, 0, s.pose.w);
    out.more = float4(0);
    out.size = float3(1);
    return out;
}
fragment float4 shoeFragment(Solid in [[stage_in]], constant Frame &f [[buffer(0)]]) {
    float3 n = normalize(in.normal), e = normalize(f.eye.xyz - in.world), at = in.local;
    if (dot(n, e) < 0) { n = -n; }
    int part = clamp(int(in.color.x + 0.5), 0, 5);
    float4 skin = f.skin[part];
    float weave = 1;
    if (part == 1) {
        float t = 0.5 - at.z, soft = max(0.0015, 0.7 * (fwidth(t) + fwidth(at.y)));
        weave = 0.93 + 0.07 * sin(at.z * 260) * sin(at.y * 260 + at.x * 260);
        // Three stripes lean forward on both sides.
        float s = t + (at.y - 0.085) * 0.62, lane = (s - 0.455) / 0.075, k = floor(lane + 0.5);
        float stripe = smoothstep(0.019 + soft, 0.019 - soft, abs(lane - k) * 0.075) * step(0.0, k) * step(k, 2.0) * smoothstep(0.045 - soft, 0.045 + soft, abs(at.x));
        skin = mix(skin, f.skin[3], stripe);
        // Toe cap and heel.
        float cap = smoothstep(-soft, soft, t - 0.835 - 0.9 * at.x * at.x * 3) + smoothstep(soft, -soft, t - 0.055 - 0.10 * (at.y - 0.085));
        skin = mix(skin, f.skin[2], min(1.0, cap));
        float hole = pow((t - 0.232) / 0.150, 2) + pow(at.x / 0.072, 2);
        if (at.y > 0.16) { skin = mix(f.skin[5], skin, smoothstep(0.72, 0.9, hole)); }
    }
    float3 base = skin.rgb;
    float3 l = normalize(float3(-0.35, 0.9, 0.45));
    float wrap = clamp(dot(n, l) * 0.6 + 0.4, 0.0, 1.0);
    float3 c = base * weave * (0.10 + 0.72 * wrap * wrap);
    c += base * (f.middle.rgb * 0.3 + (n.x < 0 ? f.left.rgb : f.right.rgb) * 0.22 * abs(n.x));
    c += pow(max(0.0, dot(n, normalize(l + e))), part == 0 ? 22.0 : 44.0) * 0.28;
    c *= 0.55 + 0.45 * smoothstep(0.0, 0.16, at.y);
    c += (f.accent.rgb * 0.6 + 0.15) * pow(1 - max(0.0, dot(n, e)), 3.5) * 0.7;
    c += base * skin.w * (0.8 + 0.8 * f.sound.z);
    c += base * in.color.w * 0.25;
    return float4(c * f.look.w, 1);
}

// MARK: - Road and ground

struct Road { float4 position [[position]]; float3 world; float2 at; };
vertex Road roadVertex(uint id [[vertex_id]], const device Vertex *v [[buffer(0)]], constant float4 &size [[buffer(1)]], constant Frame &f [[buffer(2)]]) {
    float3 p = v[id].position.xyz;
    Road out;
    p = float3(p.x * size.x, size.y, size.z + p.z * size.w);
    out.at = p.xz;
    out.world = bent(p, f);
    out.position = f.viewProjection * float4(out.world, 1);
    return out;
}
fragment float4 roadFragment(Road in [[stage_in]], constant Frame &f [[buffer(0)]], texture2d<float> map [[texture(0)]]) {
    float x = in.at.x, z = in.at.y, along = z - f.bend.z;
    float3 e = normalize(f.eye.xyz - in.world);
    float wide = 2.25;
    float a = abs(x);
    // A mirror with a little grain.
    float grain = noise(float2(x * 9, along * 2.5)) - 0.5;
    float3 mirror = mirrored(normalize(reflect(-e, normalize(float3(grain * 0.05, 1, grain * 0.03)))), map);
    float fresnel = 0.10 + 0.9 * pow(1 - max(0.0, e.y), 4.0);
    float3 dark = mix(float3(0.012, 0.012, 0.028), f.low.rgb * 0.10, 0.5);
    float3 lane = x < 0 ? f.left.rgb : f.right.rgb;
    float glow = x < 0 ? f.pads.x : f.pads.y;
    float3 c = dark + mirror * fresnel * 0.55;
    // The color of each side grows towards the player.
    float near = exp(min(z, 0.0) * 0.10) * smoothstep(7.0, 0.5, z);
    c += lane * 0.055 * (0.4 + near) * (0.7 + f.sound.x);
    c += lane * glow * near * 0.22 * smoothstep(1.2, 0.0, abs(a - 1.1));
    // Lines.
    float line = 0.018 + 0.0016 * -min(z, 0.0);
    float soft = line * 1.6;
    float3 white = float3(1.0);
    c += white * 0.55 * smoothstep(soft, line * 0.4, a);
    c += lane * 2.4 * smoothstep(soft * 2.4, line, abs(a - wide + 0.06)) * (0.8 + 0.7 * f.sound.z);
    c += lane * 0.16 * smoothstep(soft, line * 0.3, abs(a - 1.12));
    // Rungs pass with the music.
    float rung = abs(fract(along / 5.2) - 0.5) * 5.2;
    c += lane * 0.35 * smoothstep(0.03 + line, 0.0, rung) * step(a, wide - 0.1);
    // A wave runs out from the player on every beat.
    float wave = -z - (1 - f.sound.z) * 26;
    c += lane * 0.5 * exp(-wave * wave * 0.35) * f.sound.z;
    c += f.accent.rgb * f.sound.w * 0.10 * (0.6 + 0.4 * sin(along * 1.3 + f.eye.w * 9));
    return float4(finish(c, in.world, f, map), 1);
}
fragment float4 groundFragment(Road in [[stage_in]], constant Frame &f [[buffer(0)]], texture2d<float> map [[texture(0)]]) {
    int world = int(f.look.x + 0.5);
    float2 p = float2(in.at.x, in.at.y - f.bend.z);
    float3 e = normalize(f.eye.xyz - in.world);
    float far = length(in.world - f.eye.xyz);
    float t = f.eye.w;
    float3 c;
    if (world == 0 || world == 7) {  // wet street, arena floor
        float ripple = noise(p * 1.7 + t * 0.4) - 0.5;
        float3 mirror = mirrored(normalize(reflect(-e, normalize(float3(ripple * 0.10, 1, ripple * 0.06)))), map);
        float puddle = smoothstep(0.35, 0.6, fbm(p * 0.14));
        c = f.low.rgb * 0.05 + mirror * mix(0.10, 0.65, puddle);
        float2 g = abs(fract(p / 4) - 0.5) * 4;
        c += f.accent.rgb * 0.22 * smoothstep(0.05 + far * 0.002, 0.0, min(g.x, g.y)) * (0.4 + f.sound.x);
    } else if (world == 1) {  // grid on the water
        float2 g = abs(fract(p / 3) - 0.5) * 3;
        float w = 0.03 + far * 0.0022;
        float3 mirror = mirrored(normalize(reflect(-e, normalize(float3(0.04 * sin(p.y * 1.3 + t), 1, 0.05 * sin(p.y * 2.1 - t))))), map);
        c = f.low.rgb * 0.08 + mirror * 0.35;
        c += f.accent.rgb * smoothstep(w * 1.7, w * 0.4, min(g.x, g.y)) * (0.5 + 0.9 * f.sound.x);
    } else if (world == 2) {  // open space
        discard_fragment();
        c = float3(0);
    } else if (world == 3) {  // snow over ice
        float n = fbm(p * 0.35);
        float3 mirror = mirrored(normalize(reflect(-e, float3(0, 1, 0))), map);
        c = mix(float3(0.10, 0.20, 0.36), float3(0.42, 0.56, 0.78), smoothstep(0.35, 0.7, n)) * 0.55 + mirror * 0.45 * (1 - smoothstep(0.3, 0.6, n));
        c += step(0.992, hash(floor(p * 9))) * 0.9 * step(far, 30.0);
    } else if (world == 4) {  // a sea of clouds
        float n = fbm(p * 0.13 + t * 0.05);
        c = mix(f.middle.rgb * 0.95, float3(1.0, 0.95, 1.0), smoothstep(0.3, 0.62, n));
        c += f.sun.rgb * 0.15 * smoothstep(0.55, 0.8, n);
    } else if (world == 5) {  // lava between black plates
        float2 q = p * 0.33;
        float n = fbm(q + float2(0, t * 0.05)), crack = abs(fbm(q * 1.7 + n) - 0.47);
        float hot = smoothstep(0.075, 0.0, crack);
        c = float3(0.03, 0.018, 0.02) * (0.6 + n);
        c += mix(float3(1.5, 0.18, 0.02), float3(2.6, 1.5, 0.35), hot) * hot * (0.55 + 0.9 * f.sound.x);
    } else {  // dunes
        float wave = sin(p.y * 1.1 + 2.5 * noise(p * 0.22) + p.x * 0.5) * 0.5 + 0.5;
        float n = fbm(p * 0.09);
        c = mix(float3(0.20, 0.115, 0.10), float3(0.46, 0.29, 0.20), 0.55 * n + 0.45 * wave) * (0.35 + 0.5 * f.light.w);
        c += f.sun.rgb * 0.05 * wave;
    }
    return float4(finish(c, in.world, f, map), 1);
}

// MARK: - Light and sparks

struct Spark {
    float4 place;  // xyz, size
    float4 color;  // rgb, how long it is compared with its width
    float4 more;   // kind, turn, progress, unused
};
struct Lit { float4 position [[position]]; float2 uv; float4 color; float4 more [[flat]]; };
vertex Lit sparkVertex(uint id [[vertex_id]], uint n [[instance_id]], const device Spark *list [[buffer(0)]], constant Frame &f [[buffer(1)]], constant float4x4 &view [[buffer(2)]]) {
    Spark s = list[n];
    float2 corner = float2(id & 1 ? 1 : -1, id & 2 ? 1 : -1);
    float3 p = bent(s.place.xyz, f);
    int kind = int(s.more.x + 0.5);
    if (kind >= 10) {  // flat on the road
        float2 q = turn(corner * float2(1, s.color.w) * s.place.w, s.more.y);
        p = bent(s.place.xyz + float3(q.x, 0, q.y), f);
    } else {
        float2 q = turn(corner * float2(1, s.color.w) * s.place.w, s.more.y);
        p += float3(view[0][0], view[1][0], view[2][0]) * q.x + float3(view[0][1], view[1][1], view[2][1]) * q.y;
    }
    Lit out;
    out.position = f.viewProjection * float4(p, 1);
    out.uv = corner;
    out.color = float4(s.color.rgb, s.color.w);
    out.more = s.more;
    return out;
}
fragment float4 sparkFragment(Lit in [[stage_in]], constant Frame &f [[buffer(0)]]) {
    int kind = int(in.more.x + 0.5);
    float r = length(in.uv), a;
    if (kind == 0) { a = pow(max(0.0, 1 - r), 2.2); }  // soft light
    else if (kind == 1) {  // star
        float2 q = abs(in.uv);
        a = max(0.0, 1 - r) * (0.15 / (0.15 + 9 * q.x * q.y)) * 1.5;
    } else if (kind == 2) { a = step(max(abs(in.uv.x), abs(in.uv.y)), 0.9); }  // confetti
    else if (kind == 3) { a = smoothstep(1.0, 0.0, abs(in.uv.x)) * smoothstep(1.0, 0.2, abs(in.uv.y)); }  // beam
    else if (kind == 10) { a = pow(max(0.0, 1 - r), 1.8); }  // glow on the road
    else if (kind == 11) {  // ring
        float w = mix(0.30, 0.05, in.more.z);
        a = smoothstep(w, 0.0, abs(r - 1 + w)) * step(r, 1.0);
    } else {  // footprint
        float2 p = in.uv * float2(1, in.color.w) / 0.72;
        float d = footprint(p, in.more.w);
        a = smoothstep(0.02, -0.03, d) * 0.75 + smoothstep(0.30, 0.0, abs(d)) * 0.35;
    }
    return float4(in.color.rgb * a * f.look.w, 0);
}

// MARK: - After everything is drawn

fragment float4 brightFragment(Screen in [[stage_in]], texture2d<float> image [[texture(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 px = 1.0 / float2(image.get_width(), image.get_height());
    float3 c = 0;
    for (int i = 0; i < 4; i++) {
        float2 o = float2(i & 1 ? 1 : -1, i & 2 ? 1 : -1);
        c += min(image.sample(s, in.uv + o * px).rgb, 12.0);
    }
    c *= 0.25;
    float top = max(c.r, max(c.g, c.b));
    return float4(c * smoothstep(0.9, 2.4, top), 1);
}
fragment float4 downFragment(Screen in [[stage_in]], texture2d<float> image [[texture(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 px = 1.0 / float2(image.get_width(), image.get_height());
    float3 c = image.sample(s, in.uv).rgb * 4;
    for (int i = 0; i < 4; i++) { c += image.sample(s, in.uv + float2(i & 1 ? 1 : -1, i & 2 ? 1 : -1) * px).rgb; }
    return float4(c / 8, 1);
}
fragment float4 upFragment(Screen in [[stage_in]], texture2d<float> image [[texture(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 px = 1.0 / float2(image.get_width(), image.get_height());
    float3 c = 0;
    for (int i = 0; i < 4; i++) { c += image.sample(s, in.uv + float2(i & 1 ? 0.5 : -0.5, i & 2 ? 0.5 : -0.5) * px * 1.5).rgb * 2; }
    c += image.sample(s, in.uv + float2(px.x * 2, 0)).rgb + image.sample(s, in.uv - float2(px.x * 2, 0)).rgb;
    c += image.sample(s, in.uv + float2(0, px.y * 2)).rgb + image.sample(s, in.uv - float2(0, px.y * 2)).rgb;
    return float4(c / 12, 1);
}
static float3 film(float3 x) { return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0); }
fragment float4 finalFragment(Screen in [[stage_in]], texture2d<float> image [[texture(0)]], texture2d<float> bloom [[texture(1)]], constant Frame &f [[buffer(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);
    float2 uv = in.uv, out = uv - float2(0.5, 0.42);
    float fever = f.sound.w, hit = f.look.z;
    float split = 0.0012 + 0.004 * fever + 0.006 * hit;
    float3 c;
    c.r = image.sample(s, uv + out * split).r;
    c.g = image.sample(s, uv).g;
    c.b = image.sample(s, uv - out * split).b;
    if (fever > 0.01) {  // the world rushes past
        float3 rush = 0;
        for (int i = 1; i <= 5; i++) { rush += image.sample(s, uv - out * 0.018 * float(i) * fever).rgb; }
        c = mix(c, rush / 5, 0.55 * smoothstep(0.15, 0.6, length(out)) * fever);
    }
    c += bloom.sample(s, uv).rgb * (0.50 + 0.30 * fever);
    c *= 1 - 0.55 * smoothstep(0.35, 0.95, length(out * float2(0.9, 1)));
    c += f.accent.rgb * hit * 0.05;
    c = film(c * 0.66);
    c = max(float3(0.0), mix(float3(dot(c, float3(0.21, 0.72, 0.07))), c, 1.16));
    c = pow(c, float3(1 / 2.2));
    c += (hash(uv * 800 + fract(f.eye.w)) - 0.5) * 0.018;
    return float4(c, 1);
}
