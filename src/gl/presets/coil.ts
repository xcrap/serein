/**
 * Coil — one long luminous body moving through the dark.
 *
 * One strand, never two. Nothing travels along it: a light or a bulge running
 * down the body reads as a fault, not as life. What the music does is give the
 * body weight and colour — sustained energy at a frequency thickens the part
 * of the body carrying it, transients set that part burning — while the shape
 * itself belongs to the composition, and the seed chooses the composition.
 *
 * It is a body in depth, not a stroke: lit from above and to the left, and
 * swelling and shrinking as it comes nearer and goes away.
 */
export const coil = `
/**
 * A point on the body, s from 0 at the head to 1 at the tail.
 *
 * The seed picks the curve — its frequencies, its phases, how far it reaches —
 * so recomposing genuinely draws a different creature rather than the same one
 * shifted along.
 */
vec2 bodyAt(float s, float t, float lean) {
  float k1 = 0.48 + fract(u_seed * 0.317) * 0.55;
  float k2 = 0.80 + fract(u_seed * 0.713) * 0.70;
  float k3 = 1.90 + fract(u_seed * 0.191) * 1.60;
  float o1 = u_seed * 1.7;
  float o2 = u_seed * 2.3;

  float span = 3.4 + fract(u_seed * 0.107) * 2.2;
  float phase = s * span - t * 0.15;

  vec2 c = vec2(
    sin(phase * k1 + o1) * (1.02 + fract(u_seed * 0.53) * 0.28),
    sin(phase * k2 + o2) * (0.52 + fract(u_seed * 0.29) * 0.22)
  );
  c += vec2(sin(phase * k3 + o1), cos(phase * (k3 + 0.8) + o2)) * (0.12 + lean * 0.10);

  // The whole creature drifts through the frame rather than treading water.
  c += vec2(sin(t * 0.031 + o1) * 0.30, cos(t * 0.024 + o2) * 0.16);
  return c;
}

vec3 scene(vec2 uv, vec2 st) {
  float t = u_flow;
  vec2 p = uv * 2.35;
  p *= rot2(sin(t * 0.022) * 0.14);

  vec3 col = vec3(0.0);
  float nearest = 10.0;

  // One number, slowly followed, for how much the body leans. Taking this
  // from the fast spectrum is what makes a creature twitch.
  float lean = specSlow(0.10) * 0.5 + u_swell * 0.5;

  vec2 lightDir = normalize(vec2(-0.55, 0.84));
  float reach = 3.4 + fract(u_seed * 0.107) * 2.2;

  // Followed along the body rather than read raw at each segment, or
  // neighbouring segments differ and the joints show.
  float band = spow(specSlow(0.04), 1.2);
  float lit = spow(spec(0.04), 1.2);

  const int SEGMENTS = 46;
  vec2 previous = bodyAt(0.0, t, lean);

  for (int i = 1; i <= SEGMENTS; i++) {
    float s = float(i) / float(SEGMENTS);

    // Sustained energy gives this stretch of body its weight; the transient
    // at the same frequency sets it burning.
    band = mix(spow(specSlow(0.04 + s * 0.84), 1.2), band, 0.65);
    lit = mix(spow(spec(0.04 + s * 0.84), 1.2), lit, 0.65);

    vec2 here = bodyAt(s, t, lean);

    // Fat in the middle, tapering at both ends, with a fixed unevenness along
    // its length. No time in this: anything that moves along the body reads
    // as something crawling on it.
    float taper = spow(sin(s * PI), 0.5);
    float knots = 0.86 + 0.14 * sin(s * 7.0 + u_seed * 3.0);
    // Nearer stretches are thicker and brighter. Tied to the same phase as the
    // curve, so the depth belongs to the shape and does not travel along it.
    float near = 1.0 + 0.42 * sin((s * reach - t * 0.15) * 1.31 + u_seed * 2.9);
    float thickness = (0.024 + band * 0.080 + u_kick * 0.026 + u_sub * 0.020) * taper * knots * near + 0.002;

    vec2 pa = p - previous;
    vec2 ba = here - previous;
    float len = max(length(ba), 1e-4);
    vec2 dir = ba / len;
    float along = dot(pa, dir);
    vec2 off = pa - dir * along;
    float beyond = along - clamp(along, 0.0, len);
    nearest = min(nearest, length(off + dir * beyond));
    previous = here;

    // The light of the whole segment, integrated along it in closed form.
    // Taking the glow of the nearest point instead counts every joint twice,
    // once from each side, and strung a bead at all forty-six of them.
    // Integrals add up: two halves of a segment give exactly the whole.
    float a = thickness * 0.36;
    float c = dot(off, off) + a * a;
    float u0 = -along;
    float u1 = len - along;
    float q0 = 1.0 / sqrt(c + u0 * u0);
    float q1 = 1.0 / sqrt(c + u1 * u1);
    float once = u1 * q1 - u0 * q0;
    float cubed = u1 * q1 * q1 * q1 - u0 * q0 * q0 * q0;
    float fall = a * a / c;
    float halo = 0.5 * fall * once;
    float core = 0.25 * fall * (a * a * cubed + 2.0 * fall * once);

    // Lit from one side, so it is round.
    float side = 1.0 + 0.75 * dot(off, lightDir) / sqrt(c);

    // Head warm, tail cool, with the register of the music shifting the whole
    // gradient along the ramp.
    // The passage decides how much the body burns: a verse leaves it a
    // glowing thread, a chorus sets the whole length alight and warms it.
    vec3 tone = world(0.20 + s * 0.44 + lit * 0.34 + u_centroid * 0.14 + u_section * 0.12);
    col += tone * core * side * near * taper * (0.34 + lit * 0.90 + u_kick * 0.20) * (0.40 + u_section * 0.75);
    col += tone * halo * taper * (0.10 + lit * 0.28) * (0.35 + u_section * 0.75);
  }

  // The wake: water the body has just moved through still holds its light.
  col += world(0.30) * exp(-nearest * 3.2) * (0.035 + u_level * 0.26 + u_pulse * 0.12 + u_section * 0.10);
  col += world(0.55) * exp(-nearest * 8.0) * (0.010 + u_snare * 0.22);

  // Suspended particles, lit only where the body comes near them.
  vec2 grid = p * 22.0;
  vec2 id = floor(grid);
  vec2 f = fract(grid) - 0.5;
  vec2 h = hash22(id);
  // A second hash for size and brightness: taken from the one that places
  // them, every bright mote sat in the same corner of its cell, on a grid.
  vec2 k = hash22(id + 71.0);
  float size = mix(0.035, 0.10, k.y * k.y);
  float mote = smoothstep(size, 0.0, length(f - (h - 0.5) * 0.78)) * spow(k.x, 5.0) * 1.5;
  // Mostly there in the full passages; the hats set them glinting.
  col += world(0.72) * mote * exp(-nearest * 2.0) * (0.10 + u_section * 0.45 + u_hat * 1.1);

  return col;
}`;
