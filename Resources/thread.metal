#include <metal_stdlib>
using namespace metal;
// Living cross-stitch, the same as relay/thread.glsl draws on the phone. Every stitch is two crossing threads with their own
// ply, sheen and shadow, on woven cloth. The silk sheen and the woven ground follow the ideas in gokayfem/glsl-studies
// (textiles 06 and 10, MIT).
struct Eye { float4 at [[position]]; };
vertex Eye plane(uint i [[vertex_id]]) { return { float4(float2(i % 2, i / 2) * 4. - 1., 0., 1.) }; }

static float sq(float x) { return x * x; }
static float hash(float2 p) { float3 v = fract(p.xyx * float3(.1031, .1130, .1379)); v += dot(v, v.yzx + 19.19); return fract((v.x + v.y) * v.z); }
static float noise(float2 p) { float2 i = floor(p), f = fract(p); f *= f * (3. - 2. * f); return mix(mix(hash(i), hash(i + float2(1, 0)), f.x), mix(hash(i + float2(0, 1)), hash(i + 1.), f.x), f.y); }
static float3 lin(float3 c) { return c * c * (c * .305 + .695); }

/// Plain weave: warp and weft pass over and under each other. `u` is in threads.
static float weave(float2 u, float2 l, float fp) {
  float2 id = floor(u), f = fract(u) - .5; float over = fmod(abs(id.x + id.y), 2.);
  float2 slub = float2(noise(float2(id.x * 3.7, u.y * .23)), noise(float2(u.x * .19, id.y * 5.1))), r = sqrt(max(float2(0), 1. - 4.41 * f * f));
  float lift = mix(cos(M_PI_F * f.x), cos(M_PI_F * f.y), over), yarn = mix(r.y * (.72 + .5 * slub.y) + f.y * l.y * .9, r.x * (.72 + .5 * slub.x) + f.x * l.x * .9, over);
  return mix(yarn * (.55 + .45 * lift) * (.86 + .28 * noise(u * float2(5., 7.))), .62, smoothstep(.35, .95, fp));
}
/// One thread from corner to corner. Gives its colour, and how much of it covers this pixel in `a`.
static float4 thread_(float2 f, float way, float done, float3 dye, float seed, float3 L, float3 H, float fp) {
  float2 d = normalize(float2(1., way)), s = float2(-d.y, d.x);
  float along = dot(f, d), side = dot(f, s) + .012 * sin(along * 9. + seed * 6.), t = along / .672, w = .206 * (1. - .42 * pow(abs(t), 5.)) * (.93 + .14 * seed), v = side / w;
  float cut = smoothstep(0., .06, done * 1.06 - (t * .5 + .5)) * step(.001, done), cover = smoothstep(fp * .75, -fp * .75, abs(side) - w) * smoothstep(fp, -fp, abs(along) - .672) * cut;
  if (cover <= 0.) return float4(0);
  float z = sqrt(max(0., 1. - v * v)), bow = 1. - .62 * t * t, fine = exp(-sq(fp * 5.5)), phase = v * .55 + along * 2.5 + seed * 3., ply = cos(2. * M_PI_F * phase) * fine;
  float hair = (noise(float2(along * 7. + seed * 31., v * 5. + phase * 4.)) - .5) * fine;
  float3 n = normalize(float3(s * (v * .95 + .30 * sin(2. * M_PI_F * phase) * fine) + d * t * .55, z + .25)), T = normalize(float3(d, -.72 * t));
  float lit = max(0., dot(n, L)), tilt = dot(H, T) + .05 * ply + .10 * hair, sheen = exp(-sq(tilt / .17)) + .38 * exp(-sq(tilt / .42));
  float3 c = dye * (.20 + 1.02 * lit) * (.62 + .38 * z) * (.86 + .20 * ply + .34 * hair) * (.70 + .30 * bow);
  return float4(c + mix(dye, float3(1., .86, .74), .34) * sheen * (.10 + .42 * lit) * z * (.6 + .8 * hair + .4 * bow) * .62, cover);
}
/// Fills a frame of `R` (width by height) without squeezing. A tall picture shows its top.
static float2 fit(float2 p, float a, float R) { p = float2(p.x * .5 + .5, p.y * R * .5 + .5); return a > R ? float2(.5 + (p.x - .5) * R / a, p.y) : float2(p.x, a < 1. ? p.y * a / R : .5 + (p.y - .5) * a / R); }
/// What a stitch of a picture looks like: its dye, and whether there is one at all.
static float4 dye(texture2d<float> pic, float2 uv, float kind, float lod) {
  constexpr sampler s(filter::linear, mip_filter::linear, address::clamp_to_edge);
  float3 c = pic.sample(s, uv, level(lod)).rgb; float l = dot(c, float3(.3, .59, .11)), mean = dot(pic.sample(s, float2(.5), level(9.)).rgb, float3(.3, .59, .11));
  if (kind < .5) return float4(lin(clamp((l + (c - l) * 1.34) * 1.06 + .03, .045, 1.)), 1.);
  float far = mean > .5 ? mean - l : l - mean;      // red sews what stands out: the light parts of a dark picture, the dark parts of a light one
  return float4(far > mean * .5 ? float3(.34, .010, .024) : float3(.60, .022, .050), kind < 1.5 ? smoothstep(.0, .02, far - mean * .06) : 0.);
}

fragment float4 sewn(Eye in [[stage_in]], constant float4 *u [[buffer(0)]], texture2d<float> now [[texture(0)]], texture2d<float> next [[texture(1)]]) {
  // u0: width, height, hoop or frame, stitches across.  u1: hoop centre and radius, time left.  u2: light, its strength, time.
  // u3: the pointer and how far threads part around it, half real or not.  u4: how far the needle is, which way, a flash, .  u5: kinds, shapes
  constexpr sampler s(filter::linear, address::clamp_to_edge);
  float2 size = u[0].xy, px = in.at.xy; bool hoop = u[0].z > .5; float n = u[0].w, R = hoop ? 1. : size.x / size.y;
  float2 mid0 = hoop ? u[1].xy : size * .5; float half_ = hoop ? u[1].z : size.x * .5, one = 1. / half_; float2 p = (px - mid0) * one; float r = length(p);
  float3 L = normalize(float3(u[2].xy, 1.15) - float3(p, 0.)), H = normalize(L + float3(0, 0, 1)); float glow = u[2].z / (1. + .34 * dot(u[2].xy - p, u[2].xy - p)), fp = n * .5 * one;
  float3 c = float3(0); float alpha = 0.;

  if (!hoop || r < 1.075) {
    float2 q = hoop ? p * (1. + .016 * r * r) : p, v = q * n * .5 + (hoop ? 0. : float2(0., -.5 * n / R + floor(.5 * n / R + .5))), id = floor(v), f = fract(v) - .5, mid = p + (.5 - fract(v)) / (n * .5);
    float order = dot(mid, float2(u[4].y, .34 * R)) * .36 + .5 + (hash(id + 3.) - .5) * .05, k = clamp((u[4].x * 1.22 - order) / .11, 0., 1.);
    bool turned = k > .5; float kind = turned ? u[5].y : u[5].x, shape = turned ? u[5].w : u[5].z, sew = abs(k * 2. - 1.);
    float open = u[3].z, hole = open > 0. ? length(mid - u[3].xy) + (hash(id + 9.) - .5) * .06 - open : 1.; sew = min(sew, smoothstep(0., .09, hole));
    float bare = open > 0. ? 1. - smoothstep(.0, .22, hole) : 0.;
    // A post that's kept is half real, half sewn: the needle rests where the sewing stopped.
    if (u[3].w > .5 && kind < .5) { float j = id.y + .5 * n / R, i = id.x + n * .5; if (i < n * .42 + (j - n / R * .5) * .55 + sin(j * 1.9) * 1.5) { sew = 0.; bare = 1.; } }
    float left = 1.; if (hoop && u[1].w < 1.) { float a = atan2(mid.x, -mid.y) / (2. * M_PI_F); a = a < 0. ? a + 1. : a; float e = length(mid); if (e > .74 && e < .94 && a > u[1].w) left = 0.; }      // the ring runs out with the time
    float lod = log2(max(1., float(max(now.get_width(), next.get_width())) / n)) - .35; float2 uv = fit(mid, shape, R);
    float4 d = turned ? dye(next, uv, kind, lod) : dye(now, uv, kind, lod); if (left < .5) d.rgb = float3(.70, .60, .445);

    float3 ground = kind < .5 ? float3(.020, .0042, .0062) : float3(.70, .60, .445);
    float w1 = weave(v * 4., L.xy, fp * 4.), pin = smoothstep(.17, .07, length(abs(f) - .5));
    float3 cloth = ground * (.40 + .92 * w1) * (.34 + 1.12 * glow) * (1. - .72 * pin);
    if (bare > 0.) { float2 ru = fit(p, shape, R); float3 real = lin(turned ? next.sample(s, ru).rgb : now.sample(s, ru).rgb); cloth = mix(cloth, u[3].w > .5 && open <= 0. ? real : real * (.90 + .16 * w1), bare); }
    if (kind > 1.5) cloth *= 1. - .55 * pin * (1. - bare);
    if (kind > 2.5) { d.a = 0.; }
    float have = d.a * step(.02, sew), jit = .86 + .28 * hash(id + .7);
    if (have > 0.) {
      float2 off = -L.xy * .11; float u1 = abs(dot(f - off, normalize(float2(1, 1)))), u2 = abs(dot(f - off, normalize(float2(1, -1))));
      cloth *= 1. - .62 * have * sew * max(smoothstep(.34, .10, u1), smoothstep(.34, .10, u2));
      float4 low = thread_(f, 1., clamp(sew * 2., 0., 1.) * have, d.rgb * jit * .80, hash(id), L, H, fp), top = thread_(f, -1., clamp(sew * 2. - 1., 0., 1.) * have, d.rgb * jit * 1.08, hash(id + 41.), L, H, fp);
      low.rgb *= 1. - .55 * top.a - .42 * smoothstep(.36, .16, abs(dot(f - off * .6, normalize(float2(1, 1))))) * smoothstep(.5, 1., sew);
      cloth = mix(cloth, low.rgb * (.45 + 1.05 * glow), low.a); cloth = mix(cloth, top.rgb * (.45 + 1.05 * glow), top.a);
    }
    if (hoop) cloth *= 1. - .50 * smoothstep(.80, 1.0, r);
    c = cloth; alpha = hoop ? smoothstep(one * 1.5, -one * 1.5, r - .985) : 1.;
  }
  if (hoop) {
    // Two rings of dark lacquered wood, their shadow, and a brass screw on top.
    float ring = r - 1.035, wr = .062; if (r > 1.0) { float sh = .62 * exp(-max(0., length(p - float2(.02, .045) + L.xy * .03) - 1.07) * 15.); if (alpha < sh) { c = mix(float3(0), c, alpha); alpha = max(alpha, sh); } }
    if (abs(ring) < wr) {
      float v = ring / wr, m = v < -.22 ? (v + .61) / .39 : (v - .39) / .61, gap = smoothstep(.10, .0, abs(v + .22)), z = sqrt(max(0., 1. - m * m)); float3 nn = normalize(float3(p / r * m, z + .18)); float an = atan2(p.y, p.x);
      float grain = noise(float2(an * 34., r * 210.)) * .55 + noise(float2(an * 9., r * 90.)) * .45, li = max(0., dot(nn, L)), sp = pow(max(0., dot(nn, H)), 46.);
      float3 w = mix(float3(.080, .0125, .0135), float3(.21, .040, .030), grain) * (.16 + 1.25 * li * glow) + float3(1., .72, .58) * sp * glow * .62; w *= 1. - .8 * gap; w += float3(1., .20, .22) * u[4].z * (.35 + .65 * li);
      float a = smoothstep(one, -one, abs(ring) - wr + one); c = mix(c, w, a); alpha = max(alpha, a);
    }
    float2 sc = p - float2(0., -1.128), b = abs(sc) - float2(.052, .040); float box = length(max(b, 0.)) + min(max(b.x, b.y), 0.) - .012;
    if (box < one * 2.) { float rib = .72 + .28 * cos(sc.x * 260.), li = .5 + .5 * dot(normalize(float3(sc.x * 9., sc.y * 14., .8)), L), a = smoothstep(one, -one, box); c = mix(c, float3(.55, .33, .13) * rib * li * (.35 + 1.4 * glow) + float3(1., .85, .6) * pow(li, 14.) * .55 * glow, a); alpha = max(alpha, a); }
  }
  bool printed = !hoop && u[3].w > .5;
  float3 film = c * (2.51 * c + .03) / (c * (2.43 * c + .59) + .14), out = pow(clamp(film, 0., 1.), 1. / 2.2);
  (void)printed; out += (hash(px + fract(u[2].w)) - .5) / 255.;
  return float4(out * alpha, alpha);
}
