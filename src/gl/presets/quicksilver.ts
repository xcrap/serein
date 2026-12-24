/**
 * Quicksilver — a sheet of liquid metal, vibrating.
 *
 * Drive a shallow layer of liquid at a frequency and it does not slosh: it
 * stands up into a lattice, stripes or squares or hexagons depending on how
 * the drive is composed, with a wavelength set by the frequency itself.
 * Faraday found this in 1831 and it is the most direct picture of pitch there
 * is — the note you are playing is the size of the cells.
 *
 * So the mapping is not decorative, it is the physics:
 *   · a bass line brings the long swells forward and a bright passage brings
 *     the chop forward, so the surface visibly coarsens and refines with the
 *     music — and it is always travelling while it does it.
 *   · which register is loudest sets which scale of swell dominates, and the
 *     eye reads the loudest scale as the size of the cells. Carried by
 *     amplitude and never by wavelength: scaling the field would slide every
 *     point in proportion to its distance and slide it back again.
 *   · the drums ruffle the two finest swells and flare the lamp. They used to
 *     drive the whole surface, and every reflection in the frame jumped on
 *     every hit and slid back. It reads from what the analyser measures and
 *     never from u_beatTime, which is a tempo *estimate*: on real music that
 *     figure ranges over an octave and drops its lock, so anything continuous
 *     driven by it speeds up and stops at random.
 *   · a kick throws a crown, carried outward by its own decay.
 *   · how far the reflection is broken up follows the phrase and the passage —
 *     quiet leaves a near mirror, a chorus shatters it.
 *
 * Nothing on the sheet emits: it is a mirror in a dark room, so every bright
 * thing on it is the lamp or the softbox above, cut to pieces by the lattice
 * and put back together at the horizon, where the sheet runs out into the room
 * it reflects.
 */
export const quicksilver = `
/**
 * The surface, and its slope, in closed form — the gradient of a sum of sines
 * is a sum of cosines, and a finite difference at this frequency would need
 * steps small enough to lose precision. Returns (height, d/dx, d/dy).
 *
 * Six travelling swells, each at the speed its own wavelength demands: in deep
 * water omega = sqrt(g k), so the long ones outrun the short ones. That
 * dispersion is why a sea never holds formation — the crests keep sliding
 * through one another, and it flows instead of standing still and pulsing.
 *
 * The wavenumbers are fixed and the music moves only the amplitudes. Driving a
 * wavelength from the register scales the whole field, which slides every point
 * in proportion to its distance from the origin and slides it back when the
 * register falls — the bouncing that has to be kept out of everything here. Re-
 * weighting fixed wavelengths gives the same reading of pitch, because the eye
 * reads whichever scale is loudest, and it moves nothing.
 *
 * They cross the view on a diagonal, all within one quarter. Travelling
 * straight across, their crests lay in line with the camera and drew stripes.
 *
 * drive is the drums; foot is how much of the sheet one pixel covers.
 */
vec3 sea(vec2 p, float t, vec3 band, float drive, vec2 foot) {
  float lo = 0.45 + band.x * 1.15;
  float mid = 0.45 + band.y * 1.15;
  float hi = 0.45 + band.z * 1.15;

  float h = 0.0;
  vec2 g = vec2(0.0);

  vec2 d0 = vec2( 0.8141,  0.5807); float k0 =  1.90; float a0 = 1.00 * lo;
  vec2 d1 = vec2( 0.6428,  0.7660); float k1 =  2.90; float a1 = 0.78 * lo;
  vec2 d2 = vec2( 0.9271,  0.3746); float k2 =  4.30; float a2 = 0.58 * mid;
  vec2 d3 = vec2( 0.5000,  0.8661); float k3 =  6.10; float a3 = 0.42 * mid;
  vec2 d4 = vec2( 0.9744,  0.2249); float k4 =  8.40; float a4 = 0.30 * hi;
  vec2 d5 = vec2( 0.4067,  0.9135); float k5 = 11.60; float a5 = 0.21 * hi;

  float s0 = dot(p, d0) * k0 - t * sqrt(k0) * 0.50;
  float s1 = dot(p, d1) * k1 - t * sqrt(k1) * 0.50;
  float s2 = dot(p, d2) * k2 - t * sqrt(k2) * 0.50;
  float s3 = dot(p, d3) * k3 - t * sqrt(k3) * 0.50;
  float s4 = dot(p, d4) * k4 - t * sqrt(k4) * 0.50;
  float s5 = dot(p, d5) * k5 - t * sqrt(k5) * 0.50;

  // Scaled by the whole sea before anything is taken away from it, so a swell
  // that fades out leaves the others exactly where they were.
  float whole = a0 + a1 + a2 + a3 + a4 + a5 + 1e-4;
  a4 *= 1.0 + drive * 1.1; a5 *= 1.0 + drive * 1.6;
  // Each swell dies as its wavelength nears a pixel: moire is the one thing a
  // mirror must never do. Fading the whole surface with distance instead left
  // the far half of the sheet flat.
  a0 *= gauss(k0 * dot(abs(d0), foot)); a1 *= gauss(k1 * dot(abs(d1), foot));
  a2 *= gauss(k2 * dot(abs(d2), foot)); a3 *= gauss(k3 * dot(abs(d3), foot));
  a4 *= gauss(k4 * dot(abs(d4), foot)); a5 *= gauss(k5 * dot(abs(d5), foot));

  h = a0*sin(s0) + a1*sin(s1) + a2*sin(s2) + a3*sin(s3) + a4*sin(s4) + a5*sin(s5);
  g = a0*k0*cos(s0)*d0 + a1*k1*cos(s1)*d1 + a2*k2*cos(s2)*d2
    + a3*k3*cos(s3)*d3 + a4*k4*cos(s4)*d4 + a5*k5*cos(s5)*d5;

  return vec3(h, g) / whole;
}

/**
 * The crown a kick throws, and its ring. Carried outward by the kick's own
 * decay rather than by a beat counter — u_beatTime is a tempo estimate and it
 * jumps on real music, which would teleport the ring mid-flight. Slope in
 * closed form, same as the lattice.
 */
vec3 crown(vec2 p, float amount) {
  float env = u_kick;
  if (env < 0.003) return vec3(0.0);
  vec2 origin = vec2(sin(u_flow * 0.05) * 1.15, 3.0 + cos(u_flow * 0.043 + 1.7) * 0.85);
  vec2 d = p - origin;
  float r = max(length(d), 1e-4);
  float front = (1.0 - env) * 2.4;
  float x = (r - front) * 7.0;
  float e = gauss(x * 0.34) * env;
  float h = sin(x) * e;
  float dh = cos(x) * 7.0 * e + sin(x) * e * (-2.0 * x * 0.34 * 0.34 * 7.0);
  return vec3(h, dh * d / r) * amount;
}

/**
 * The room the sheet is in: one lamp, low and ahead, a dim softbox high above
 * it, and otherwise dark.
 *
 * It has to be one compact source. A broad panel reflects as a broad wash and
 * the lattice can only ripple it slightly; a small bright source reflects as a
 * glitter path — thousands of separate glints, one wherever a facet happens to
 * be tilted right — and because the facets here are a lattice, the glints come
 * out on a lattice too. That is the picture: the spacing of the glitter is the
 * wavelength, and the wavelength is the note.
 *
 * The softbox is only ever seen in the sheet. The nearest part of a mirror
 * reflects what is overhead, and with nothing there the foreground was empty.
 */
vec3 room(vec3 d) {
  d = normalize(d);
  // Low enough to stand whole inside the frame.
  vec3 lamp = normalize(vec3(0.44, 0.165, 1.0));
  float c = max(dot(d, lamp), 0.0);
  // The lamp burns brighter in the full passages of a song and dims in the
  // quiet ones, so the glitter path opens and closes across its sections.
  float section = 0.45 + u_section * 0.65;
  // A kick flares it, where it is.
  vec3 col = world(0.99) * spow(c, 2600.0) * (4.0 + u_level * 5.0 + u_kick * 6.0 + power() * 4.0) * section;
  // Two widths of halo, or it ends in a ring.
  float halo = 0.40 + u_level * 0.80 + u_section * 0.60 + u_kick * 0.35;
  col += world(0.78 + u_centroid * 0.18) * (spow(c, 260.0) * 0.44 + spow(c, 60.0) * 0.17) * halo;
  col += world(0.44 + u_centroid * 0.20) * spow(c, 9.0) * (0.030 + u_level * 0.030 + u_air * 0.09);
  // A soft ambient, gathered low, that the whole sheet can reflect.
  col += world(0.30 + u_centroid * 0.18) * (exp(-d.y * 7.0) * 0.6 + 0.4)
       * (0.014 + u_swell * 0.022 + u_level * 0.014);
  // The softbox.
  float box = smoothstep(0.30, 0.48, d.y) * smoothstep(0.86, 0.44, d.y);
  col += world(0.24 + box * 0.16 + u_centroid * 0.16) * box * gauss((d.x - 0.15) / 0.80)
       * (0.045 + u_swell * 0.06 + u_level * 0.09) * section;
  return col;
}

vec3 scene(vec2 uv, vec2 st) {
  float t = u_flow;

  // A shallow view across the sheet, so it recedes rather than lying flat on
  // the glass. The surface is the plane y = 0 and the camera stands above it,
  // high enough that the nearest swells are not the size of the frame.
  vec3 ro = vec3(0.0, 0.85, 0.0);
  vec3 rd = normalize(vec3(uv.x * 1.15, uv.y * 1.15 - 0.26, 1.0));
  // No camera sway. A sin(t) yaw is a rigid swing left and right.

  // Above the horizon we are looking straight into the room, so the lamp
  // itself is in the frame and the glitter below is its reflection.
  if (rd.y > -0.004 * rd.z) return room(rd);

  float dist = -ro.y / rd.y;
  vec3 hit = ro + rd * dist;
  vec2 p = hit.xz;

  // Which register is putting energy into the sea. The eye reads whichever
  // scale is loudest, so this is still the note — it is just carried by
  // amplitude rather than by geometry.
  vec3 band = vec3(specSpread(0.10), specSpread(0.45), specSpread(0.80));
  // How hard the sheet is being driven, from the drum envelopes: a measurement
  // of the hits, not an inference about the beat.
  float drive = clamp(u_kick * 0.62 + u_snare * 0.45, 0.0, 1.0);
  float near = exp(-dist * 0.066);
  // One pixel's reach across the sheet and into it, which grows much faster
  // because the view is so shallow.
  vec2 foot = vec2(dist, dist * dist / ro.y) * 1.10 / u_resolution.y;

  // How far the facets tilt. Only figures that move over seconds: a reflection
  // is where the slope says it is, so anything quicker here shakes the frame.
  float amp = (0.090 + u_swell * 0.085 + u_section * 0.090) * near;

  vec3 lat = sea(p, t, band, drive, foot);
  vec3 ring = crown(p, 0.010 + u_kick * 0.030) * near;

  vec2 slope = lat.yz * amp + ring.yz;
  vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));

  vec3 view = -rd;
  vec3 refl = reflect(rd, n);
  // A facet tilted far enough away reflects the sheet, which reflects the room.
  refl.y = abs(refl.y);
  // Metal is most of a mirror at any angle and a perfect one at grazing. With
  // water's few percent, everything near the camera was black.
  float fres = 0.62 + 0.38 * spow(1.0 - max(dot(view, n), 0.0), 4.5);

  vec3 col = room(refl) * fres;
  // The metal's own colour, where it is not mirroring anything. The lattice
  // shows faintly in it, so the cells are legible even out of the glitter.
  col += world(0.14 + u_centroid * 0.12) * (1.0 - fres)
       * (0.010 + u_level * 0.040 + spow(clamp(lat.x * 0.5 + 0.5, 0.0, 1.0), 2.0) * 0.080 * near);

  // Far off, the sheet runs out into the room just above the horizon, so it
  // does not end on a drawn line.
  col = mix(room(vec3(rd.x, 0.004, rd.z)) * 0.80, col, exp(-dist * 0.030));

  return col;
}`;
