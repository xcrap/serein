/**
 * Harp — sixteen strings of light, one per band of the spectrum, strung between
 * a curved neck and a rising soundboard: long and slack on the left, short and
 * tight on the right, and closer together as they recede.
 *
 * A string that is not sounding is a faint thread, so the instrument is always
 * whole and a quiet passage does not empty the right of the frame. One that is
 * sounding burns. Held notes hang still; that is what slow music needs.
 *
 * A struck string blurs, it does not swing. A real one moves far too fast to
 * follow, and what the eye sees is the spindle it sweeps out, brightest at the
 * edges where it turns. The first version swung each string on
 * sin(flow * rate), with the rate following the music: that is phase times a
 * changing number, so the longer it had been running the harder it jittered.
 */
export const harp = `
/** The neck and the soundboard, at u across the instrument. */
float neckAt(float u) {
  return 0.44 - 0.33 * u * u * (3.0 - 2.0 * u) + 0.05 * u;
}

float footAt(float u) {
  return -0.44 + 0.25 * u * u;
}

vec3 scene(vec2 uv, vec2 st) {
  float t = u_flow;
  vec2 p = uv;

  vec3 col = vec3(0.0);
  // What the strings throw on the wood they are strung to.
  vec3 pool = vec3(0.0);
  float px = 0.75 / u_resolution.y;

  const int STRINGS = 16;
  for (int i = 0; i < STRINGS; i++) {
    float k = (float(i) + 0.5) / float(STRINGS);
    // Sustained energy decides how much of the string there is; the fast
    // spectrum only decides how brightly it burns.
    float band = spow(specSlow(0.04 + k * 0.86), 1.35);
    float lit = spow(spec(0.04 + k * 0.86), 1.35);
    float presence = smoothstep(0.12, 0.58, band);

    // Spacing closes toward the treble, as it does on a harp seen at an angle.
    float u = 1.0 - spow(1.0 - k, 1.25);
    float x0 = (u - 0.5) * 1.50;
    float neck = neckAt(u);
    float foot = footAt(u);
    float height = clamp((p.y - foot) / (neck - foot), 0.0, 1.0);

    // Strings are hung, not painted onto the edges of the frame.
    float hang = smoothstep(0.0, 0.05, height) * smoothstep(1.0, 0.95, height);
    float along = 0.30 + 0.70 * sin(height * PI);

    // Each part of the kit strikes its own part of the instrument.
    float excite = clamp(
      u_kick * smoothstep(0.62, 0.0, k)
      + u_snare * smoothstep(0.10, 0.62, k)
      + u_hat * smoothstep(0.55, 1.0, k) * 0.7,
      0.0, 1.0);

    // The spindle a struck string sweeps out, wider for the slack low ones. A
    // string in simple motion spends its time as 1/sqrt(w*w - d*d), so its
    // edges are the brightest part of the blur.
    float d = abs(p.x - x0);
    float width = max(0.0010 + band * 0.0016, px);
    float shape = sin(height * PI);
    float swing = shape * presence * (0.0008 + excite * 0.0085) * (1.15 - k * 0.80);
    float open = max(swing * swing - d * d, 0.0);
    float core = width / sqrt(open * 2.6 + width * width + width * swing * 0.3)
      * exp(-spow(max(d - swing, 0.0) / width, 1.4));

    float glow = exp(-max(d - swing, 0.0) * (90.0 - band * 45.0));
    float burn = 0.55 + lit * 0.70 + excite * 0.35;

    // The moment it is struck, light runs the length of the string: a warming
    // of the string itself, not a bead sliding along it.
    float travel = fract(t * 0.55 + float(i) * 0.13);
    float bead = gauss((height - travel) / 0.16) * excite;

    vec3 tone = world(0.12 + k * 0.60 + lit * 0.20 + u_centroid * 0.08);
    vec3 hot = mix(tone, world(0.98), 0.35);
    float sounding = along * hang * presence * burn;
    col += mix(tone, hot, bead) * core * sounding * (0.28 + band * 1.1) * (1.0 + bead * 1.4);
    // The same light over a wider blur, so a strike does not flood the frame.
    col += tone * glow * sounding * (0.010 + band * 0.24) / (1.0 + swing * 110.0);

    // At rest, a thread.
    col += world(0.16 + k * 0.40) * exp(-spow(d / max(0.0011, px), 1.4)) * along * hang * (0.18 + u_section * 0.06);

    pool += tone * exp(-d * 13.0) * presence * (0.10 + band * 0.55 + excite * 0.35);
  }

  // The neck and the soundboard: a lit edge and a soft falloff into the dark
  // beyond it, coloured by whichever strings are sounding nearby.
  float across = clamp(p.x / 1.50 + 0.5, 0.0, 1.0);
  float over = p.y - neckAt(across);
  float under = footAt(across) - p.y;
  float frame = exp(-abs(over) * (over > 0.0 ? 16.0 : 46.0)) + exp(-abs(under) * (under > 0.0 ? 16.0 : 46.0));
  float edge = exp(-abs(over) * 420.0) + exp(-abs(under) * 420.0);
  float ends = exp(-max(abs(p.x) - 0.75, 0.0) * 36.0);
  col += ends * (pool + world(0.30) * (0.11 + u_section * 0.04)) * (frame * 0.16 + edge * 0.40);

  // Air in the room, so the strings are not floating in a vacuum.
  col += world(0.16) * fbm3(p * 1.8 + vec2(t * 0.008, -t * 0.005)) * (0.014 + u_air * 0.060 + u_section * 0.020);

  return col;
}`;
