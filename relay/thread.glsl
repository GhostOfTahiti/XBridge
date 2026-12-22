#version 300 es
// Living cross-stitch. Every stitch is two crossing threads with their own ply, sheen and shadow, on woven cloth in a hoop.
// The silk sheen and the woven ground follow the ideas in gokayfem/glsl-studies (textiles 06 and 10, MIT).
precision highp float;
uniform vec2 size;          // the canvas in pixels
uniform vec3 hoop;          // centre and radius, in pixels
uniform vec4 light;         // where the light is, in hoop radii, how strong, and the time
uniform vec3 lens;          // the finger: threads part around it and show the real picture
uniform vec3 wave;          // how far the needle has come (0 to 1), and which way it goes
uniform vec2 kind;          // 0 full colour, 1 red on linen, 2 holes only: now and next
uniform vec2 shape;         // width by height of both pictures
uniform float across;       // stitches from side to side
uniform vec4 title;         // where the title is, in pixels from the top left
uniform float tied;         // 0 to 1: the ring flashes when something is allowed
uniform sampler2D now, next, words;
out vec4 color;

float hash(vec2 p) { vec3 v = fract(p.xyx * vec3(.1031, .1130, .1379)); v += dot(v, v.yzx + 19.19); return fract((v.x + v.y) * v.z); }
float noise(vec2 p) { vec2 i = floor(p), f = fract(p); f *= f * (3. - 2. * f); return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + 1.), f.x), f.y); }
float sq(float x) { return x * x; }
vec3 lin(vec3 c) { return c * c * (c * .305 + .695); }

/// Plain weave: warp and weft pass over and under each other. `u` is in threads.
float weave(vec2 u, vec2 l, float fp) {
  vec2 id = floor(u), f = fract(u) - .5; float over = mod(id.x + id.y, 2.);
  vec2 slub = vec2(noise(vec2(id.x * 3.7, u.y * .23)), noise(vec2(u.x * .19, id.y * 5.1)));
  vec2 r = sqrt(max(vec2(0), 1. - sq(2.1) * f * f));                                   // each yarn is round
  float lift = mix(cos(3.14159 * f.x), cos(3.14159 * f.y), over);
  float yarn = mix(r.y * (.72 + .5 * slub.y) + f.y * l.y * .9, r.x * (.72 + .5 * slub.x) + f.x * l.x * .9, over);
  float v = yarn * (.55 + .45 * lift) * (.86 + .28 * noise(u * vec2(5., 7.)));
  return mix(v, .62, smoothstep(.35, .95, fp));
}

/// One thread from corner to corner. Gives its colour, and how much of it covers this pixel in `a`.
vec4 thread(vec2 f, float way, float done, vec3 dye, float seed, vec3 L, vec3 H, float fp) {
  vec2 d = normalize(vec2(1., way)), s = vec2(-d.y, d.x);
  float along = dot(f, d), side = dot(f, s) + .012 * sin(along * 9. + seed * 6.), half_ = .672, t = along / half_;
  float w = .206 * (1. - .42 * pow(abs(t), 5.)) * (.93 + .14 * seed), v = side / w;
  float cut = smoothstep(0., .06, done * 1.06 - (t * .5 + .5)) * step(.001, done);
  float cover = smoothstep(fp * .75, -fp * .75, abs(side) - w) * smoothstep(fp, -fp, abs(along) - half_) * cut;
  if (cover <= 0.) return vec4(0);
  float z = sqrt(max(0., 1. - v * v)), bow = 1. - .62 * t * t, fine = exp(-sq(fp * 5.5));
  float phase = v * .55 + along * 2.5 + seed * 3., ply = cos(6.28318 * phase) * fine;                 // strands twist round each other
  float hair = (noise(vec2(along * 7. + seed * 31., v * 5. + phase * 4.)) - .5) * fine;
  vec3 n = normalize(vec3(s * (v * .95 + .30 * sin(6.28318 * phase) * fine) + d * t * .55, z + .25)), T = normalize(vec3(d, -.72 * t));
  float lit = max(0., dot(n, L)), tilt = dot(H, T) + .05 * ply + .10 * hair;
  float sheen = exp(-sq(tilt / .17)) + .38 * exp(-sq(tilt / .42));
  vec3 c = dye * (.20 + 1.02 * lit) * (.62 + .38 * z) * (.86 + .20 * ply + .34 * hair) * (.70 + .30 * bow);
  c += mix(dye, vec3(1., .86, .74), .34) * sheen * (.10 + .42 * lit) * z * (.6 + .8 * hair + .4 * bow) * .62;
  return vec4(c, cover);
}

/// Fills the hoop without squeezing. A tall picture shows its top, because that's where its point usually is.
vec2 fit(vec2 p, float a) { p = p * .5 + .5; return a > 1. ? vec2(.5 + (p.x - .5) / a, p.y) : vec2(p.x, p.y * a); }

/// What a stitch of a picture looks like: its dye, and whether there is one at all.
vec4 dye(sampler2D pic, vec2 uv, float k, vec2 id, float lod) {
  vec3 c = textureLod(pic, uv, lod).rgb; float l = dot(c, vec3(.3, .59, .11)), mean = dot(textureLod(pic, vec2(.5), 9.).rgb, vec3(.3, .59, .11));
  if (k < .5) return vec4(lin(clamp((l + (c - l) * 1.34) * 1.06 + .03, .045, 1.)), 1.);
  float far = mean > .5 ? mean - l : l - mean;      // red sews what stands out: the light parts of a dark picture, the dark parts of a light one
  return vec4(far > mean * .5 ? vec3(.34, .010, .024) : vec3(.60, .022, .050), k < 1.5 ? smoothstep(.0, .02, far - mean * .06) : 0.);
}

void main() {
  vec2 px = vec2(gl_FragCoord.x, size.y - gl_FragCoord.y), p = (px - hoop.xy) / hoop.z; float r = length(p), one = 1. / hoop.z;
  vec3 at = vec3(light.xy, 1.15), L = normalize(at - vec3(p, 0.)), H = normalize(L + vec3(0, 0, 1)); float far = 1. / (1. + .34 * dot(light.xy - p, light.xy - p));
  float glow = light.z * far;

  // The oxblood cloth behind everything, with soft folds that run towards the hoop.
  float fold = sin(p.x * 2.3 + 1.3 * sin(p.y * 1.7)) * .5 + .5 * sin(p.y * 3.1 - p.x * 1.4 + 2.), pull = exp(-sq((r - 1.12) / .30));
  fold += pull * .7 * sin(atan(p.y, p.x) * 17. + 2. * sin(r * 5.));
  float pitch = max(3.2, hoop.z * .0125), g = weave(px / pitch, L.xy, 1. / pitch);
  vec3 c = vec3(.034, .0052, .0092) * (.35 + 1.15 * g) * (.62 + .24 * fold) * (.40 + 1.5 * glow);
  c += vec3(.16, .018, .032) * sq(g) * glow * .22;

  if (r < 1.075) {
    float n = across, fp = n * .5 * one, wide = .985;
    vec2 q = p * (1. + .016 * r * r), u = q * n * .5, id = floor(u), f = fract(u) - .5, mid = (id + .5) / (n * .5);     // the cloth is stretched a little
    // The needle goes over the cloth in a slanted wave. Behind it is the next picture.
    float order = dot(mid, vec2(wave.y, .34)) * .36 + .5 + (hash(id + 3.) - .5) * .05, k = clamp((wave.x * 1.22 - order) / .11 + .0, 0., 1.);
    bool turned = k > .5; float seen = turned ? kind.y : kind.x, sewn = abs(k * 2. - 1.);
    // Threads part around the finger, the nearest first.
    float hole = lens.z > 0. ? length(mid - lens.xy) + (hash(id + 9.) - .5) * .10 - lens.z : 1.; sewn = min(sewn, smoothstep(0., .13, hole));
    vec2 uv = fit(mid * wide, turned ? shape.y : shape.x); float lod = log2(max(1., 640. / n)) - .35;
    vec4 d = turned ? dye(next, uv, seen, id, lod) : dye(now, uv, seen, id, lod);

    // The ground: dark for full colour, linen for the rest. Four holes round every stitch.
    vec3 ground = seen < .5 ? vec3(.020, .0042, .0062) : vec3(.70, .60, .445);
    float w1 = weave(u * 4., L.xy, fp * 4.); vec2 hh = abs(f) - .5; float pin = smoothstep(.17, .07, length(hh));
    vec3 cloth = ground * (.40 + .92 * w1) * (.34 + 1.12 * glow) * (1. - .72 * pin);
    // The real picture lies underneath, printed on the cloth.
    vec2 ru = fit(q * wide, turned ? shape.y : shape.x); vec3 real = lin(turned ? textureLod(next, ru, 0.).rgb : textureLod(now, ru, 0.).rgb); float bare = 1. - smoothstep(.0, .35, hole);
    if (lens.z > .001) cloth = mix(cloth, real * (.86 + .22 * w1) * 1.02, bare);
    if (seen > 1.5) cloth *= 1. - .55 * pin * (1. - bare) * step(d.x, 1.);

    float jit = .86 + .28 * hash(id + .7), a = hash(id), b = hash(id + 41.), have = d.a * step(.02, sewn);
    vec3 in_ = cloth;
    if (have > 0.) {
      // Shadows first, away from the light. Then the lower thread, then the one on top.
      vec2 off = -L.xy * .11; float u1 = abs(dot(f - off, normalize(vec2(1, 1)))), u2 = abs(dot(f - off, normalize(vec2(1, -1))));
      in_ *= 1. - .62 * have * sewn * max(smoothstep(.34, .10, u1), smoothstep(.34, .10, u2));
      vec4 low = thread(f, 1., clamp(sewn * 2., 0., 1.) * have, d.rgb * jit * .80, a, L, H, fp);
      vec4 top = thread(f, -1., clamp(sewn * 2. - 1., 0., 1.) * have, d.rgb * jit * 1.08, b, L, H, fp);
      low.rgb *= 1. - .55 * top.a - .42 * smoothstep(.36, .16, abs(dot(f - off * .6, normalize(vec2(1, 1))))) * smoothstep(.5, 1., sewn);
      in_ = mix(in_, low.rgb * (.45 + 1.05 * glow), low.a); in_ = mix(in_, top.rgb * (.45 + 1.05 * glow), top.a);
    }
    in_ *= 1. - .50 * smoothstep(.80, 1.0, r);                                             // the hoop shades its own edge
    c = mix(c, in_, smoothstep(one * 1.5, -one * 1.5, r - .985));
  }

  // The hoop: two rings of dark lacquered wood, and a brass screw on top.
  float ring = r - 1.035, wr = .062, shade = exp(-max(0., length(p - vec2(.02, .045) + L.xy * .03) - 1.09) * 13.);
  if (r > 1.09) c *= 1. - .72 * shade;
  if (abs(ring) < wr) {
    float v = ring / wr, gap = smoothstep(.10, .0, abs(v + .22)), z = sqrt(max(0., 1. - sq(v < -.22 ? (v + .61) / .39 : (v - .39) / .61)));
    vec2 o = p / r; vec3 nn = normalize(vec3(o * (v < -.22 ? (v + .61) / .39 : (v - .39) / .61), z + .18)); float an = atan(p.y, p.x);
    float grain = noise(vec2(an * 34., r * 210.)) * .55 + noise(vec2(an * 9., r * 90.)) * .45;
    vec3 wood = mix(vec3(.080, .0125, .0135), vec3(.21, .040, .030), grain); float li = max(0., dot(nn, L)), sp = pow(max(0., dot(nn, H)), 46.);
    vec3 w = wood * (.16 + 1.25 * li * glow) + vec3(1., .72, .58) * sp * glow * .62; w *= 1. - .8 * gap;
    w += vec3(1., .20, .22) * tied * (.35 + .65 * li);
    c = mix(c, w, smoothstep(one, -one, abs(ring) - wr + one));
  }
  vec2 sc = p - vec2(0., -1.128); vec2 b = abs(sc) - vec2(.052, .040); float box = length(max(b, 0.)) + min(max(b.x, b.y), 0.) - .012;
  if (box < one * 2.) { float rib = .72 + .28 * cos(sc.x * 260.), li = .5 + .5 * dot(normalize(vec3(sc.x * 9., sc.y * 14., .8)), L); c = mix(c, vec3(.55, .33, .13) * rib * li * (.35 + 1.4 * glow) + vec3(1., .85, .6) * pow(li, 14.) * .55 * glow, smoothstep(one, -one, box)); }

  // The title, in satin stitch: one line of silk beside the other.
  vec2 tuv = (px - title.xy) / title.zw;
  if (all(greaterThan(tuv, vec2(0))) && all(lessThan(tuv, vec2(1)))) {
    float m = textureLod(words, tuv, 0.).a;
    vec2 e = 1.6 / title.zw; c *= 1. - .75 * textureLod(words, tuv - vec2(0., 4.) / title.zw, 2.).a * (1. - m);
    if (m > .004) {
      vec2 gr = vec2(textureLod(words, tuv + vec2(e.x * 2., 0), 1.6).a - textureLod(words, tuv - vec2(e.x * 2., 0), 1.6).a, textureLod(words, tuv + vec2(0, e.y * 2.), 1.6).a - textureLod(words, tuv - vec2(0, e.y * 2.), 1.6).a);
      float s = (px.x - px.y * .26) / 2.9, row = floor(s), v = fract(s) * 2. - 1., j = hash(vec2(row, 5.)), z = sqrt(max(0., 1. - v * v * .9));
      vec3 T = normalize(vec3(.25, .97, -1.1 * dot(gr, vec2(.25, .97)))), nn = normalize(vec3(-gr * 1.3 + vec2(v * .5, 0.), .8));
      float li = max(0., dot(nn, L)), tilt = dot(H, T) + .10 * (j - .5) + .08 * (noise(vec2(row * 3., px.y * .16)) - .5);
      vec3 silk = vec3(.60, .020, .046); vec3 w = silk * (.42 + .95 * li) * (.55 + .5 * z) * (.80 + .4 * j) * (.55 + .85 * glow) + mix(silk, vec3(1., .74, .66), .5) * (exp(-sq(tilt / .15)) + .3 * exp(-sq(tilt / .4))) * (.25 + .6 * z) * glow * .85;
      c = mix(c, w, m);
    }
  }
  c = c * (2.51 * c + .03) / (c * (2.43 * c + .59) + .14);                                  // Narkowicz's film curve
  color = vec4(pow(clamp(c, 0., 1.), vec3(1. / 2.2)) + (hash(px + fract(light.w)) - .5) / 255., 1.);
}
