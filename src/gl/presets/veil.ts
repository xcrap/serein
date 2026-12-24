/**
 * Veil — a membrane held between low and high.
 *
 * A length of cloth hangs between a thread above it and a thread below. It is
 * lit through rather than painted on: creases gather the light, folds show
 * their edges, and the stretch between the threads carries a little of the
 * same sheen. The first version drew flat bands along noise with a fixed width
 * across the *field*, so wherever the field was steep the band tore into thin
 * jagged strips, like paper. Everything here is measured in distance instead.
 *
 * How it listens: loudness gives the cloth its girth, the low end lights the
 * drape, the top end the upper thread and the middle the lower one, and the
 * passage opens and dims the whole. The music moves none of it. It drifts on
 * u_flow, so it follows the music's pace, the Motion slider and Reduce Motion.
 */
export const veil = `
/** Value noise and its gradient: (value, d/dx, d/dy). */
vec3 noiseD(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 w = f * f * (3.0 - 2.0 * f);
  vec2 dw = 6.0 * f * (1.0 - f);
  float a = hash21(i);
  float b = hash21(i + vec2(1.0, 0.0)) - a;
  float c = hash21(i + vec2(0.0, 1.0)) - a;
  float e = hash21(i + vec2(1.0)) - a - b - c;
  return vec3(a + b * w.x + c * w.y + e * w.x * w.y,
              dw * (vec2(b, c) + e * w.yx));
}

/**
 * Three soft octaves with their gradient. Five octaves is a torn edge; cloth
 * has folds and no grit. The offset centres it where fbm() sits.
 */
vec3 fbmD(vec2 p) {
  vec3 value = vec3(0.085, 0.0, 0.0);
  float amp = 0.5;
  mat2 rot = mat2(0.82, -0.57, 0.57, 0.82);
  mat2 chain = mat2(1.0, 0.0, 0.0, 1.0);
  for (int i = 0; i < 3; i++) {
    vec3 n = noiseD(p);
    value += amp * vec3(n.x, n.yz * chain);
    p = rot * p * 2.03 + 1.7;
    chain = rot * chain * 2.03;
    amp *= 0.42;
  }
  return value;
}

vec3 scene(vec2 uvIn, vec2 st) {
  vec2 uv = uvIn * 2.0;
  float t = u_flow;
  vec2 p = rot2(-0.12) * uv;
  float px = 2.0 / u_resolution.y;

  // Fixed scales. The bands used to set these, and the pattern zoomed in and
  // out with every phrase.
  const vec2 scale = vec2(1.62, 0.80);
  vec3 warp = fbmD(p * scale + vec2(t * 0.045, u_seed));
  vec3 warp2 = fbmD(p * 2.45 - vec2(t * 0.03, u_seed * 0.7));
  warp.yz *= scale;
  warp2.yz *= 2.45;

  const float lift = 0.78;
  const float sway = 0.10;
  float y = p.y + (warp.x - 0.5) * lift
    + sin(p.x * 2.2 + t * 0.35) * sway;
  vec2 slope = vec2(0.0, 1.0) + warp.yz * lift
    + vec2(cos(p.x * 2.2 + t * 0.35) * 2.2 * sway, 0.0);

  float yFilament = y + 0.19 + (warp2.x - 0.5) * 0.20;
  float yEcho = y - 0.20 + sin(p.x * 3.4 - t) * 0.07;

  // The field over its own slope is distance, so a line keeps its width where
  // the field is steep instead of thinning to a scratch.
  float d = y / max(length(slope), 0.35);
  float dFilament = abs(yFilament) / max(length(slope + warp2.yz * 0.20), 0.35);
  float dEcho = abs(yEcho) / max(length(slope + vec2(cos(p.x * 3.4 - t) * 0.238, 0.0)), 0.35);

  // The cloth turns as it goes, edge-on to face-on, so its girth varies.
  float turn = 0.5 + 0.5 * sin(p.x * 2.6 + warp2.x * 7.0 - t * 0.11);
  float girth = (0.026 + u_level * 0.038 + u_pulse * 0.014) * mix(0.35, 1.25, turn);
  float across = clamp(d / girth, -1.0, 1.0);
  float body = 1.0 - smoothstep(girth - px, girth + px, abs(d));

  // Creases fan between the two threads, so the cloth reads as gathered on
  // them. Light collects in a crease and along a turned edge.
  float between = clamp(yFilament / max(yFilament - yEcho, 0.05), 0.0, 1.0);
  float gather = between * 5.0 + p.x * 3.2 + warp2.x * 9.0 + t * 0.05;
  float crease = 0.5 + 0.5 * sin(gather);
  float fine = 0.5 + 0.5 * sin(gather * 2.7 - warp.x * 8.0);
  float sheen = spow(crease, 3.0) * (0.70 + 0.30 * fine);
  float rim = spow(abs(across), 7.0);
  float film = 0.20 + 0.60 * sheen + 0.36 * rim;

  // The drape: only between the threads, and brightest near the fold.
  float held = smoothstep(-px, px, yFilament) * smoothstep(-px, px, -yEcho);
  float drape = held * (0.035 + (0.15 + u_bass * 0.22) * sheen) * (0.40 + 0.60 * exp(-abs(d) * 9.0));

  // The threads catch the light in different places, so they never read as a
  // pair of parallel lines.
  float glint = 0.35 + 0.95 * smoothstep(0.25, 0.75, warp2.x);
  float wFilament = (0.0032 + u_air * 0.008) * (0.6 + 0.8 * warp.x);
  float wEcho = (0.0026 + u_mid * 0.005) * (0.6 + 0.8 * warp.x);
  float filament = (1.0 - smoothstep(wFilament - px, wFilament + px, dFilament)) * glint;
  float echo = (1.0 - smoothstep(wEcho - px, wEcho + px, dEcho)) * (1.45 - glint);
  float haze = exp(-4.6 * abs(y));
  float sideFade = smoothstep(1.55, 0.05, abs(p.x));

  // Every colour comes through world(), the same as every other preset, and
  // these have to be spread across the ramp. The echo used to sit at 0.54,
  // between the two ends of the membrane gradient, so it always drew itself
  // in a colour the membrane was already using — two lines, one colour.
  vec3 ember = world(0.20);
  vec3 lilac = world(0.48);
  vec3 ice = world(0.74);
  vec3 echoTone = world(1.00);
  vec3 spectral = mix(ember, lilac, smoothstep(-0.8, 0.9, p.x + warp.x));

  // A verse is a dim room, a chorus an open one.
  float passage = 0.55 + u_section * 0.50;
  vec3 col = vec3(0.022, 0.021, 0.019);
  col += spectral * (body * film + drape) * sideFade * passage;
  col += filament * ice * (0.45 + u_air * 0.55) * sideFade * passage;
  col += echo * echoTone * (0.24 + u_flux * 0.5) * sideFade * passage;
  col += haze * spectral * (0.06 + u_level * 0.20 + u_pulse * 0.14) * sideFade * passage;

  return col;
}`;
