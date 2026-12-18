// One palette-knife mark (from knifeField).
//
// A knife mark is laid out along a short, slightly bent line - the way the knife was dragged -
// and described by how far its two edges are from that line at each point along it:
//
//      u = 0 (where the knife landed: blunt)  ...........  u = 1 (where it lifted: torn)
//
// One edge is the knife's edge: fairly straight, with a ridge of paint piled up along it.
// The other is where the paint ran out: ragged. Both wander with smooth noise, plus one or two
// sudden steps - the design doc's "smooth noise combined with a few sharp discontinuities", so
// it doesn't look like every point was jiggled on its own.
//
// Inside, the paint is whatever the panel's "carry" says (see the Paint class in the Marks tab),
// with streaks of a second colour dragged through it from beside the mark. The end is torn: the
// paint reaches further in some places than others, with the odd gap where the knife skipped.
// Some marks are leaf or shard shaped - pointed at both ends - instead of square-ended.

void paintKnife(PGraphics g, float cx, float cy, float len, float wid, float follow, Paint p) {
  // which way the knife is dragged - the field's direction, turned by up to 90 degrees when
  // following is low (the same rule as the bristle strokes)
  float[] f = fieldAt(cx, cy);
  float turn = random(-1, 1) * (1 - follow) * HALF_PI;
  float angle = f[2] > 0.05 ? atan2(f[1], f[0]) + turn : random(TWO_PI);
  if (random(1) < 0.5) angle += PI;
  Blade b = new Blade(cx, cy, angle, len, wid);

  // colours: the main one is the average under the mark, so it's nearly flat
  color main = averageUnder(b, p);
  if (p.carry == ONE) p.c0 = main;
  else if (p.carry == START_END) {
    float[] q0 = b.at(0.1, 0), q1 = b.at(0.9, 0);
    p.c0 = p.pick(q0[0], q0[1]);
    p.c1 = p.pick(q1[0], q1[1]);
  } else if (p.carry == TWO) {
    float[] q0 = b.at(0.4, -wid * 0.25), q1 = b.at(0.4, wid * 0.25);
    p.c0 = p.pick(q0[0], q0[1]);
    p.c1 = p.pick(q1[0], q1[1]);
  }
  float alpha = p.alpha;

  // the body, stopping short of the end where it breaks up
  float bodyEnd = random(0.72, 0.88);
  b.band(g, 0, bodyEnd, -1, 1, p, alpha, alpha);
  b.shapeBody(bodyEnd, alpha);

  // the torn end: thin slices across the mark, each reaching a different distance past the
  // body. The reach changes smoothly from slice to slice, and now and then a slice is missing
  int slices = 16;
  float tearSeed = random(1000);
  float rough = b.rough;
  float tear = 0.1 + 0.25 * rough;
  for (int k = 0; k < slices; k++) {
    if (random(1) < 0.08 * rough) continue;      // a gap where the knife skipped
    float reach = bodyEnd + tear * noise(tearSeed, k * 0.3);
    b.band(g, bodyEnd - 0.01, reach, map(k, 0, slices, -1, 1), map(k + 1, 0, slices, -1, 1), p, alpha, alpha * 0.6);
    b.shapeSlice(bodyEnd, reach, map(k, 0, slices, -1, 1), map(k + 1, 0, slices, -1, 1), alpha);
  }

  // streaks of a second colour from just beside the mark, as if the knife dragged it in -
  // strongest where the knife landed, fading out along the drag. Chunk and copy carry the
  // picture's own streaks, so they don't get these
  if (!p.textured()) {
    float side = random(1) < 0.5 ? 1 : -1;
    float[] q = b.at(random(0, 0.3), side * wid * random(0.6, 1.1));
    Paint streak = p.flat(p.pick(q[0], q[1]));
    int streaks = round(t("streaks") * random(1, 4));
    for (int k = 0; k < streaks; k++) {
      float v0 = random(-1, 0.7), v1 = v0 + random(0.08, 0.4);
      b.band(g, random(0, 0.1), random(0.3, 0.9), v0, v1, streak, alpha * 0.6, 0);
    }
  }

  // the ridge along the knife's edge: a thin strip, lighter if that edge faces the light
  // (from the upper left), darker if it faces away
  float ridge = t("ridge");
  if (ridge > 0) {
    float[] edgeNormal = b.sideNormal(b.ridgeSide);
    boolean lit = edgeNormal[0] * -0.7 + edgeNormal[1] * -0.7 > 0;
    Paint rp = p.flat(lerpColor(main, lit ? color(255) : color(0), 0.7 * ridge));
    float r = b.ridgeSide;
    b.band(g, 0.02, bodyEnd, r * 0.9, r * 1.0, rp, alpha * ridge, alpha * 0.3 * ridge);
  }
}

// The shape of one mark, and how to draw parts of it.
class Blade {
  float x0, y0, dx, dy, nx, ny;   // start of the line, its direction, and sideways
  float len, wid, bend, rough;
  int samples;                    // points along each edge
  float[] edgeA, edgeB;           // how far each edge is from the line, in pixels, at each sample
  float ridgeSide;                // +1 or -1: which edge is the knife's straight edge
  boolean leaf;                   // pointed at both ends instead of square-ended

  Blade(float cx, float cy, float angle, float len, float wid) {
    this(cx, cy, angle, len, wid, true);
  }

  // allowLeaf false: never leaf-shaped (scrapes)
  Blade(float cx, float cy, float angle, float len, float wid, boolean allowLeaf) {
    this.len = len;
    this.wid = wid;
    dx = cos(angle);
    dy = sin(angle);
    nx = -dy;
    ny = dx;
    x0 = cx - dx * len / 2;
    y0 = cy - dy * len / 2;
    bend = random(-0.08, 0.08);
    samples = (int) random(8, 16);
    ridgeSide = random(1) < 0.5 ? 1 : -1;
    leaf = allowLeaf && random(1) < t("leaf");

    rough = t("ragged") * 1.5;
    float seedA = random(1000), seedB = random(1000);
    // one or two places where an edge suddenly jumps in or out
    float stepAt = random(0.2, 0.8), stepBy = random(-0.25, 0.25) * rough;
    float step2At = random(1) < 0.5 ? random(0.3, 0.9) : 2, step2By = random(-0.2, 0.2) * rough;

    edgeA = new float[samples];
    edgeB = new float[samples];
    for (int i = 0; i < samples; i++) {
      float u = i / (float) (samples - 1);
      // lands blunt (a little narrower at the very start), full width in the middle,
      // narrowing towards the end
      float profile = leaf ? pow(sin(PI * (0.06 + 0.88 * u)), 0.6)
                           : (0.8 + 0.2 * min(1, u * 6)) * (1 - 0.35 * u * u);
      float straight = 1 + rough * 0.15 * (noise(seedA, u * 2) - 0.5);           // the knife's edge
      float ragged = 1 + rough * 0.9 * (noise(seedB, u * 4) - 0.5)                // where paint ran out
                     + (u > stepAt ? stepBy : 0) + (u > step2At ? step2By : 0);
      float half = wid / 2 * profile;
      if (ridgeSide > 0) { edgeA[i] = half * straight; edgeB[i] = half * max(0.2, ragged); }
      else               { edgeA[i] = half * max(0.2, ragged); edgeB[i] = half * straight; }
    }
  }

  // a point on the mark: u along it (0 .. 1, a little past 1 for the torn end), v sideways in pixels
  float[] at(float u, float v) {
    float b = bend * len * sin(PI * constrain(u, 0, 1));
    float ax = x0 + dx * len * u + nx * b, ay = y0 + dy * len * u + ny * b;
    return new float[] { ax + nx * v, ay + ny * v };
  }

  // how far the +1 / -1 edge is from the line at u (in between the samples it's interpolated)
  float edge(float u, float sideSign) {
    float t = constrain(u, 0, 1) * (samples - 1);
    int i = min((int) t, samples - 2);
    float[] e = sideSign > 0 ? edgeA : edgeB;
    return lerp(e[i], e[i + 1], t - i);
  }

  // the direction the +1 / -1 edge faces, outwards
  float[] sideNormal(float sideSign) {
    return new float[] { nx * sideSign, ny * sideSign };
  }

  // the paint's thickness over the body, up to u = end (the Impasto tab): like a stroke's, with the lip
  // highest along the knife's edge
  void shapeBody(float end, float alpha) {
    if (!shaping) return;
    float[] across = { -1, -0.9, -0.7, -0.35, 0, 0.35, 0.7, 0.9, 1 };
    int steps = max(6, samples);
    float[] row = null;
    for (int s = 0; s <= steps; s++) {
      float u = end * s / steps;
      float plus = edge(u, 1), minus = -edge(u, -1);
      float[] next = new float[across.length * 3];
      for (int k = 0; k < across.length; k++) {
        float[] q = at(u, lerp(minus, plus, (across[k] + 1) / 2));
        next[k * 3] = q[0];
        next[k * 3 + 1] = q[1];
        next[k * 3 + 2] = thicknessAt(u, across[k]);
      }
      if (row != null) shapeRows(row, next, alpha, alpha);
      row = next;
    }
  }

  // ... and over one slice of the torn end
  void shapeSlice(float end, float reach, float v0, float v1, float alpha) {
    if (!shaping) return;
    float[] row = null;
    for (int s = 0; s <= 1; s++) {
      float u = s == 0 ? end : reach;
      float plus = edge(u, 1), minus = -edge(u, -1);
      float[] a = at(u, lerp(minus, plus, (v0 + 1) / 2)), b = at(u, lerp(minus, plus, (v1 + 1) / 2));
      float[] next = { a[0], a[1], thicknessAt(u, v0), b[0], b[1], thicknessAt(u, v1) };
      if (row != null) shapeRows(row, next, alpha, alpha * 0.6);
      row = next;
    }
  }

  float thicknessAt(float u, float v) {
    return strokeThickness(u, v) * (v * ridgeSide > 0 ? 1 : 0.75);
  }

  // Fill the part of the mark from u0 to u1 and from v0 to v1 across it, where v -1 is one edge
  // and +1 the other (so a band is always inside the mark's outline), with paint p. The paint
  // fades from alpha a0 at u0 to a1 at u1. For chunk, the paint at each corner comes from the
  // same distance across the mark where the knife landed (u = 0), so it's smeared along the drag.
  void band(PGraphics g, float u0, float u1, float v0, float v1, Paint p, float a0, float a1) {
    int steps = max(2, round(samples * (u1 - u0)) + 1);
    p.begin(g);
    for (int s = 0; s <= steps; s++) {
      float t = s / (float) steps;
      float u = lerp(u0, u1, t);
      // where -1 and +1 are at this u
      float plus = edge(u, 1), minus = -edge(u, -1);
      float va = lerp(minus, plus, (v0 + 1) / 2), vb = lerp(minus, plus, (v1 + 1) / 2);
      float a = lerp(a0, a1, t);
      float[] pa = at(u, va), pb = at(u, vb);
      float[] ka = at(0, va), kb = at(0, vb);
      p.vertex(g, pa[0], pa[1], ka[0], ka[1], constrain(u, 0, 1), (v0 + 1) / 2, a);
      p.vertex(g, pb[0], pb[1], kb[0], kb[1], constrain(u, 0, 1), (v1 + 1) / 2, a);
    }
    p.end(g);
  }
}

// the average colour the paint would pick up over a few points spread through the mark
color averageUnder(Blade b, Paint p) {
  float r = 0, gr = 0, bl = 0;
  int n = 0;
  for (float u = 0.15; u < 0.9; u += 0.25) {
    for (float v = -0.5; v <= 0.5; v += 0.5) {
      float[] q = b.at(u, v * b.wid / 2);
      color c = p.pickRaw(q[0], q[1]);
      r += red(c);
      gr += green(c);
      bl += blue(c);
      n++;
    }
  }
  return p.vary(color(r / n, gr / n, bl / n));
}

// ---------------------------------------------------------------- one per triangle
// The knife's "one per triangle" (its box's toggle): the mesh's triangles (SETUP 4) one at a time, in
// a shuffled order, one mark each. The knife lands on one of the triangle's corners and, with that
// corner held, swings round from one of its sides to the other - so the paint is a fan the shape of
// the triangle, reaching a little past its far side and a little round each side ("bigger than its
// triangle"). Its far edge is ragged ("ragged edges"), and the side it ends on gets the ridge. Chunk
// smears the paint from the side it starts on, round the swing. Once every triangle has had its mark,
// it stops till RUN or CARRY ON (as the grid does)
IntList triOrder = new IntList();
int triAt = 0;
MeshResult triOrderFor;

void restartTris() {
  triAt = 0;
  triOrderFor = null;       // (shuffled again too)
}

// the next triangle's mark; false when there's none (no mesh, or every triangle's had one)
boolean paintTriKnife(PGraphics g) {
  MeshResult m = meshShown;
  if (m == null || m.tri == null || m.tri.size() < 6) return false;
  int n = m.tri.size() / 6;
  if (m != triOrderFor) {
    triOrder.clear();
    for (int i = 0; i < n; i++) triOrder.append(i);
    triOrder.shuffle(this);
    triAt = 0;
    triOrderFor = m;
  }
  // IN AREA: by the triangle's middle
  int a = areaWay();
  boolean areaOn = a > 0 && areaReady();
  while (triAt < n) {
    int k = triOrder.get(triAt++);
    float[] p = new float[6];
    for (int j = 0; j < 6; j++) p[j] = m.tri.get(k * 6 + j);
    float mx = (p[0] + p[2] + p[4]) / 3, my = (p[1] + p[3] + p[5]) / 3;
    if (areaOn && inArea(mx, my) != (a == 1)) continue;
    swingKnife(g, p, newPaint(toolAlpha(mx, my)));
    return true;
  }
  if (triAt == n) {
    println("knife: every triangle has its mark - RUN or CARRY ON starts again");
    triAt = n + 1;
  }
  return false;
}

// the swing over triangle p (x1, y1, x2, y2, x3, y3)
void swingKnife(PGraphics g, float[] p, Paint paint) {
  // the corner held, and the two the knife swings between (which one it starts at, at random)
  int c = (int) random(3);
  float px = p[c * 2], py = p[c * 2 + 1];
  int s = random(1) < 0.5 ? (c + 1) % 3 : (c + 2) % 3, e = 3 - c - s;
  float sx = p[s * 2], sy = p[s * 2 + 1], ex = p[e * 2], ey = p[e * 2 + 1];
  float a0 = atan2(sy - py, sx - px), a1 = atan2(ey - py, ex - px);
  float sweep = a1 - a0;
  while (sweep > PI) sweep -= TWO_PI;
  while (sweep < -PI) sweep += TWO_PI;
  if (abs(sweep) < 1e-3) return;
  // bigger than the triangle: further out, and round past each side
  float over = t("triOver");
  float from = a0 - sweep * over * 0.5, to = a0 + sweep * (1 + over * 0.5);
  float rough = t("ragged") * 1.5, seed = random(1000);
  int steps = max(8, ceil(abs(to - from) * 24));

  // how far the knife reaches at each angle: to the far side, and past it
  float[] rad = new float[steps + 1], ang = new float[steps + 1];
  for (int i = 0; i <= steps; i++) {
    float th = lerp(from, to, i / (float) steps);
    ang[i] = th;
    // where the line from the held corner at angle th meets the far side (s to e) - kept to the
    // sides' own angles past them, for the overshoot round each side
    float thIn = a0 + constrain((th - a0) / sweep, 0, 1) * sweep;
    float dx = cos(thIn), dy = sin(thIn);
    float fx = ex - sx, fy = ey - sy;
    float den = dx * fy - dy * fx;
    float r = abs(den) < 1e-6 ? max(dist(px, py, sx, sy), dist(px, py, ex, ey))
      : ((sx - px) * fy - (sy - py) * fx) / den;
    float ragged = 1 + rough * 0.25 * (noise(seed, i * 0.25) - 0.5);
    rad[i] = max(1, r) * (1 + over) * ragged;
  }

  // the colours it loads: one - the middle; start to end - by its first side and its last;
  // two colours - by the held corner and the far side
  float cx = (p[0] + p[2] + p[4]) / 3, cy = (p[1] + p[3] + p[5]) / 3;
  if (paint.carry == ONE) paint.c0 = paint.pick(cx, cy);
  else if (paint.carry == START_END) {
    paint.c0 = paint.pick(lerp(px, sx, 0.6), lerp(py, sy, 0.6));
    paint.c1 = paint.pick(lerp(px, ex, 0.6), lerp(py, ey, 0.6));
  } else if (paint.carry == TWO) {
    paint.c0 = paint.pick(lerp(px, cx, 0.5), lerp(py, cy, 0.5));
    paint.c1 = paint.pick(lerp(cx, (sx + ex) / 2, 0.5), lerp(cy, (sy + ey) / 2, 0.5));
  }

  // the fan: a strip from the held corner out to the far edge, round the swing. (Chunk: each point's
  // paint from where it would be at the start of the swing)
  float alpha = paint.alpha;
  int rings = 4;
  for (int ri = 0; ri < rings; ri++) {
    float f0 = ri / (float) rings, f1 = (ri + 1) / (float) rings;
    paint.begin(g);
    for (int i = 0; i <= steps; i++) {
      float t = i / (float) steps, ca = cos(ang[i]), sa = sin(ang[i]), c0 = cos(from), s0 = sin(from);
      float r0 = rad[i] * f0, r1 = rad[i] * f1;
      paint.vertex(g, px + ca * r0, py + sa * r0, px + c0 * r0, py + s0 * r0, t, f0, alpha);
      paint.vertex(g, px + ca * r1, py + sa * r1, px + c0 * r1, py + s0 * r1, t, f1, alpha);
    }
    paint.end(g);
  }

  // the ridge, along the side it ends on: lighter if that edge faces the light (from the upper left)
  float ridge = t("ridge");
  if (ridge > 0) {
    float dir = sweep > 0 ? 1 : -1;                // the way it swung: the end edge faces that way
    float nx = -sin(to) * dir, ny = cos(to) * dir;
    boolean lit = nx * -0.7 + ny * -0.7 > 0;
    Paint rp = paint.flat(lerpColor(paint.pick(cx, cy), lit ? color(255) : color(0), 0.7 * ridge));
    float back = min(abs(to - from) * 0.08, radians(4)) * dir;
    rp.begin(g);
    for (int k = 0; k <= 6; k++) {
      float r = rad[steps] * k / 6.0;
      rp.vertex(g, px + cos(to - back) * r, py + sin(to - back) * r, 0, 0, 0, 0, alpha * 0.3 * ridge);
      rp.vertex(g, px + cos(to) * r, py + sin(to) * r, 0, 0, 0, 0, alpha * ridge);
    }
    rp.end(g);
  }

  // its thickness (the Impasto tab): a slab, highest along the side it ends on, thinning at the far edge
  if (shaping) {
    float[] across = { 0, 0.2, 0.4, 0.6, 0.8, 0.92, 1 };
    float[] row = null;
    for (int i = 0; i <= steps; i++) {
      float t = i / (float) steps, ca = cos(ang[i]), sa = sin(ang[i]);
      float[] next = new float[across.length * 3];
      for (int k = 0; k < across.length; k++) {
        float r = rad[i] * across[k];
        next[k * 3] = px + ca * r;
        next[k * 3 + 1] = py + sa * r;
        next[k * 3 + 2] = (0.55 + 0.45 * t * t) * (across[k] > 0.9 ? 0.6 : 1);
      }
      if (row != null) shapeRows(row, next, alpha, alpha);
      row = next;
    }
  }
}
