shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Offline port of the cloud bake in petalwake-zh-CN.html.
const vec3 uSunDir = vec3(-0.5104065, 0.5591929, -0.6532905);
const vec3 uSunColor = vec3(3.3, 3.0, 2.55);
const vec3 uSkyZenith = vec3(0.05, 0.17, 0.56);
const vec3 uSkyMid = vec3(0.135, 0.38, 0.86);
const vec3 uSkyHorizon = vec3(0.56, 0.76, 0.93);
const vec3 uSunHalo = vec3(1.0, 0.8, 0.52);
const vec3 uAmbGround = vec3(0.2, 0.23, 0.14);
const vec3 uSeed = vec3(13.7, 4.1, 91.3);
const float uCoverage = 0.44;

vec3 skyBase(vec3 d){
  float y = max(d.y, 0.0);
  float mu = dot(d, uSunDir);
  float hz = pow(1.0 - y, 5.0);
  vec3 c = mix(uSkyMid, uSkyZenith, pow(y, 0.62));
  c = mix(c, uSkyHorizon, hz);
  // forward-scattering glow around the sun, strongest in the thick air near the horizon
  float m = max(mu, 0.0);
  c += uSunHalo * (pow(m, 7.0) * 0.20 + pow(m, 40.0) * 0.28 + pow(m, 600.0) * 1.4) * (0.55 + 0.9 * hz);
  // slightly darker, bluer sky opposite the sun
  c *= 1.0 - 0.14 * pow(max(-mu, 0.0), 2.0) * (1.0 - hz);
  return c;
}

const float RP = 520000.0;                 // a small planet pulls the cloud deck down to the horizon
const float H0 = 1350.0, H1 = 4700.0;
const float SIGMA = 0.045;

float h13(vec3 p){ p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
vec3 h33(vec3 p){ p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.xxy + p.yxx) * p.zyx); }
float h12(vec2 p){ vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vn2(vec2 p){ vec2 i = floor(p), f = fract(p); vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(h12(i), h12(i + vec2(1, 0)), u.x), mix(h12(i + vec2(0, 1)), h12(i + vec2(1, 1)), u.x), u.y); }
float vn3(vec3 p){ vec3 i = floor(p), f = fract(p); vec3 u = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(h13(i), h13(i + vec3(1,0,0)), u.x), mix(h13(i + vec3(0,1,0)), h13(i + vec3(1,1,0)), u.x), u.y),
             mix(mix(h13(i + vec3(0,0,1)), h13(i + vec3(1,0,1)), u.x), mix(h13(i + vec3(0,1,1)), h13(i + vec3(1,1,1)), u.x), u.y), u.z); }
float fbm2d(vec2 p){ float s = 0.0, a = 0.5; for (int i = 0; i < 4; i++){ s += a * vn2(p); p = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * p * 2.03; a *= 0.5; } return s / 0.9375; }
// inverted cellular noise: round billows
float worley(vec3 p){
  vec3 i = floor(p), f = fract(p);
  float d = 1.0;
  for (int z = -1; z <= 1; z++) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++){
    vec3 g = vec3(float(x), float(y), float(z));
    vec3 o = h33(i + g);
    vec3 r = g + o - f;
    d = min(d, dot(r, r));
  }
  return 1.0 - sqrt(d);
}
float rm(float v, float a, float b){ return clamp((v - a) / (b - a), 0.0, 1.0); }

float coverageAt(vec2 xz){
  vec2 q = xz / 21000.0 + uSeed.xy;
  q += 0.42 * vec2(vn2(q * 1.9 + 3.1), vn2(q * 1.9 - 7.3)) - 0.21;
  float c = fbm2d(q);
  return smoothstep(0.62 - uCoverage * 0.42, 0.86 - uCoverage * 0.30, c);
}

// lod: 0 = full detail, 1 = light march (cheap)
float density(vec3 p, float alt, int lod){
  float hf = (alt - H0) / (H1 - H0);
  if (hf <= 0.0 || hf >= 1.0) return 0.0;
  float cov = coverageAt(p.xz);
  if (cov < 0.01) return 0.0;
  // every cell towers to its own height
  float topN = vn2(p.xz / 3400.0 + uSeed.yz);
  float top = mix(0.24, 1.0, pow(topN, 1.4) * (0.35 + 0.65 * cov));
  float prof = smoothstep(0.0, 0.055, hf) * (1.0 - smoothstep(top * 0.42, top, hf));
  // bases are flat, tops are cauliflower
  vec3 q = p / 2300.0 + vec3(0.0, uSeed.z, 0.0);
  q.y *= 1.25;
  float shape = worley(q) * 0.62 + worley(q * 2.1 + 5.0) * 0.26 + vn3(q * 4.3) * 0.12;
  float base = rm(shape, 1.0 - cov * prof * 0.92, 1.0);
  if (base <= 0.0) return 0.0;
  if (lod == 0){
    float det = worley(q * 5.3 + 2.0) * 0.6 + vn3(q * 11.0) * 0.4;
    base = rm(base, det * 0.46, 1.0);
  }
  // denser toward the top where the updraft condenses
  return base * mix(0.75, 1.25, hf);
}

float hg(float mu, float g){ float g2 = g * g; return (1.0 - g2) / (12.566 * pow(1.0 + g2 - 2.0 * g * mu, 1.5)); }

vec2 shell(vec3 ro, vec3 rd, float r){
  // ro relative to planet centre; returns near/far hit (or -1)
  float b = dot(ro, rd);
  float c = dot(ro, ro) - r * r;
  float h = b * b - c;
  if (h < 0.0) return vec2(-1.0);
  h = sqrt(h);
  return vec2(-b - h, -b + h);
}

void fragment(){
  // texel -> direction (must match cloudUV in sky.js)
  float az = (UV.x - 0.5) * 6.2831853;
  float el = UV.y * UV.y * 1.5707963;
  vec3 rd = vec3(cos(az) * cos(el), sin(el), sin(az) * cos(el));
  vec3 C = vec3(0.0, -RP, 0.0);
  vec3 ro = vec3(0.0, 80.0, 0.0);
  vec3 col = vec3(0.0);
  float T = 1.0;
  float mu = dot(rd, uSunDir);

  // ---- cumulus
  float t0 = shell(ro - C, rd, RP + H0).y;
  float t1 = shell(ro - C, rd, RP + H1).y;
  if (t0 > 0.0 && t1 > t0){
    t1 = min(t1, t0 + 46000.0);
    const int STEPS = 84;
    float dt = (t1 - t0) / float(STEPS);
    float n = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
    float t = t0 + dt * n;
    float phase = 0.74 + 2.3 * hg(mu, 0.80) + 0.5 * hg(mu, -0.3);
    for (int i = 0; i < STEPS; i++){
      vec3 p = ro + rd * t;
      float alt = length(p - C) - RP;
      float d = density(p, alt, 0);
      if (d > 0.002){
        // light march toward the sun
        float od = 0.0;
        float ls = 70.0;
        vec3 lp = p;
        for (int j = 0; j < 6; j++){
          lp += uSunDir * ls;
          float la = length(lp - C) - RP;
          od += density(lp, la, 1) * ls;
          ls *= 1.75;
        }
        float hf = clamp((alt - H0) / (H1 - H0), 0.0, 1.0);
        // multiple scattering keeps the sunlit side luminous instead of going grey
        float beer = max(exp(-od * SIGMA), 0.62 * exp(-od * SIGMA * 0.22));
        float powder = 1.0 - exp(-d * 90.0 * SIGMA * 2.0);
        vec3 sun = uSunColor * beer * mix(1.0, powder, 0.35) * phase;
        // sky light: lavender in the shaded bases, bright blue-white on top
        vec3 amb = mix(vec3(0.46, 0.52, 0.78), vec3(0.86, 0.96, 1.16), hf) * (0.70 + 0.30 * hf);
        amb += uAmbGround * 0.3 * (1.0 - hf);
        vec3 S = sun * 0.92 + amb * 0.80;
        // aerial perspective: distant towers sink into the haze
        float fogT = exp(-t * 2.6e-5);
        S = mix(skyBase(normalize(vec3(rd.x, max(rd.y, 0.0) * 0.5 + 0.03, rd.z))), S, fogT);
        float a = 1.0 - exp(-d * SIGMA * dt);
        col += T * S * a;
        T *= 1.0 - a;
        if (T < 0.012) break;
      }
      t += dt;
    }
  }

  // ---- cirrus: thin wind-combed ice high above
  float tc = shell(ro - C, rd, RP + 9500.0).y;
  if (tc > 0.0 && T > 0.02){
    vec3 p = ro + rd * tc;
    vec2 q = p.xz / 9000.0 + uSeed.zx;
    q = mat2(vec2(0.82, 0.57), vec2(-0.57, 0.82)) * q;
    q += 0.5 * vec2(vn2(q * 0.7 + 2.0), vn2(q * 0.7 - 5.0));
    float streak = fbm2d(vec2(q.x * 0.55, q.y * 3.2));
    float sheet = fbm2d(q * 0.33 + 9.0);
    float c = smoothstep(0.50, 0.85, streak) * smoothstep(0.42, 0.70, sheet);
    c *= 0.55 * exp(-tc * 1.3e-5);
    vec3 S = uSunColor * (0.22 + hg(mu, 0.7) * 1.6) + vec3(0.5, 0.62, 0.85) * 0.5;
    col += T * S * c;
    T *= 1.0 - c;
  }

  // fade the deck out right at the horizon line so it meets the haze cleanly
  float hz = smoothstep(0.0, 0.035, rd.y);
  COLOR = vec4(col * hz * 0.25, (1.0 - T) * hz);
}
