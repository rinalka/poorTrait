// FILL: one thing in each piece, all over it - a piece at a time, in a shuffled order, "pieces per
// frame" of them, till every piece has had its fill; then it stops till RUN or CARRY ON (as START AT's
// grid does). No MOVEMENT: the pieces say where it goes.
//
// The pieces ("fill each"):
//   piece of the area   IN AREA's area, each part of it on its own: each mass, triangle, object or
//                       face part picked, each patch of a colour chosen, each part of the zone (with
//                       "outside it", each part of what's left). With All: each mass
//   blob / mass / mesh shape   every one of them (SETUP 2's blobs and masses, SETUP 4's shapes) whose
//                       middle IN AREA allows
// What goes in ("with"):
//   solid colour   one colour: the average of what COLOUR picks up all over the piece
//   brush          a blob of paint the piece's shape, a little wobbly and spilling over its edge - its
//                  paint COLOUR's carry, as SPLATTER's drops' is (what was SPLATTER's "fill a blob")
//   knife          one wide stroke right across the piece, the long way, dragging the paint from where
//                  it lands over the rest ("drag") - so it mixes things up - in streaks, its far end
//                  running out ragged
//   texture        lines drawn as if by hand, in the piece's colour made darker or lighter: cross hatching,
//                  angled lines, scratches, waves, wood grain, swirls, scales, clouds or bands (textureFill)
//   watercolour    a wash in the piece's colour: a soft wobbly edge bleeding a little past it, a darker
//                  rim where the pigment pooled, blotches and blooms inside, the paper's grain. Where
//                  two pieces' washes overlap, they mix (washDown)
//   perlin noise   the same wash, its pigment in a pattern of perlin noise ("noise size" across), light
//                  to dark in the piece's colour - one pattern over the whole picture, so pieces that
//                  touch carry it on
//   noise lines    thin see-through lines flowing along that same perlin noise, crowding and crossing,
//                  darker where they pile up - cut to the piece
//   shade          in greys, as a charcoal drawing of a still life: the piece shaded as a rounded form
//                  lit by one light ("light left - right" and "top - bottom" place it, off the picture
//                  too), so it's lit on the side towards the light and dark away from it, with a little
//                  light reflected back into the dark side near its edge. How rounded it is ("how
//                  rounded") comes from its shape; the map maker's normal, depth and curvature maps bend
//                  that ("follow the depth and curvature maps"). Its grey is as light as what COLOUR picks
//                  up there, on average. Then it's made uneven ("blotchy") and the paper's tooth shows
//                  through the dark ("paper grain")
// Solid colour, knife, texture and watercolour are worked out as a picture of the piece (its edge soft by a pixel),
// put down in one go; the brush is drawn as shapes.

class FillPieces {
  int[] of;                  // each pixel's piece (-1: none)
  int w, h, n;
  int[] x0, y0, x1, y1, count;   // each piece's box and size, in its pixels
  float[] mx, my;            // its middle: the pixel of its own nearest its average place (+ 0.5)
}
FillPieces fillPieces;
String fillFor = "";
IntList fillOrder = new IntList();
int fillNext = 0;
boolean fillShuffle = true;
String fillWarned = "";

// (RUN and CARRY ON) every piece again, in a new order
void restartFill() {
  fillNext = 0;
  fillShuffle = true;
  washPass++;
}

void paintFills(PGraphics g) {
  if (!fillReady()) return;
  washRead = false;
  int n = countFor(t("rate"));
  for (int i = 0; i < n; i++) {
    int k = nextPiece();
    if (k < 0) return;
    fillPiece(g, k);
    markCount++;
  }
}

// the pieces for the settings now, made again when they or what they're made of change; false if
// there's nothing to make them from yet
boolean fillReady() {
  int each = (int) t("each");
  int a = areaWay();
  boolean areaOn = a > 0 && areaReady();
  String key, why = null;
  int[] src = null;
  int w = 0, h = 0;
  if (each == 0 && areaOn) {
    key = "area " + areaFor + " " + a;
  } else {
    MassResult r = massShown;
    MeshResult m = meshShown;
    if (each == 3) {
      if (m == null) why = "the mesh isn't ready - SETUP 4";
      else { src = m.regionOf; w = m.w; h = m.h; }
    } else if (r == null) why = "the masses aren't ready - SETUP 2";
    else { src = each == 1 ? r.blobOf : r.regionOf; w = r.w; h = r.h; }
    key = System.identityHashCode(src) + " " + each + " " + (areaOn ? areaFor + " " + a : "all");
  }
  if (why != null) {
    if (!why.equals(fillWarned)) println("fill: " + why);
    fillWarned = why;
    return false;
  }
  fillWarned = "";
  if (key.equals(fillFor) && fillPieces != null) return true;
  fillFor = key;
  fillPieces = src == null ? areaPieces(a == 1) : labelPieces(src, w, h);
  // the ones IN AREA allows, by their middles (the area's own pieces are in it already)
  boolean[] ok = new boolean[fillPieces.n];
  FillPieces P = fillPieces;
  for (int k = 0; k < P.n; k++) {
    ok[k] = P.count[k] >= 3;
    if (ok[k] && src != null && areaOn) ok[k] = inArea(P.mx[k] * photo.width / P.w, P.my[k] * photo.height / P.h) == (a == 1);
  }
  fillOrder.clear();
  for (int k = 0; k < P.n; k++) if (ok[k]) fillOrder.append(k);
  fillShuffle = true;
  println("fill: " + fillOrder.size() + " pieces");
  return true;
}

// pieces from a picture of numbers (each pixel's mass, blob, shape ...)
FillPieces labelPieces(int[] src, int w, int h) {
  FillPieces P = new FillPieces();
  P.of = src;
  P.w = w;
  P.h = h;
  for (int k : src) P.n = max(P.n, k + 1);
  pieceStats(P);
  return P;
}

// the area's pieces: each part of it joined up, and - where it's made of things (masses, triangles,
// colours ...) - each of those on its own. want: in the area (true) or outside it
FillPieces areaPieces(boolean want) {
  int w = areaW, h = areaH;
  FillPieces P = new FillPieces();
  P.w = w;
  P.h = h;
  P.of = new int[w * h];
  java.util.Arrays.fill(P.of, -1);
  int[] stack = new int[w * h];
  for (int s = 0; s < P.of.length; s++) {
    if (areaIn[s] != want || P.of[s] >= 0) continue;
    int id = P.n++, key = want ? areaKey[s] : 0;
    int end = 0;
    stack[end++] = s;
    P.of[s] = id;
    while (end > 0) {
      int i = stack[--end], x = i % w, y = i / w;
      for (int d = 0; d < 4; d++) {
        int j = d == 0 ? (x > 0 ? i - 1 : -1) : d == 1 ? (x < w - 1 ? i + 1 : -1) : d == 2 ? (y > 0 ? i - w : -1) : (y < h - 1 ? i + w : -1);
        if (j < 0 || P.of[j] >= 0 || areaIn[j] != want || (want && areaKey[j] != key)) continue;
        P.of[j] = id;
        stack[end++] = j;
      }
    }
  }
  pieceStats(P);
  return P;
}

// each piece's box, size and middle
void pieceStats(FillPieces P) {
  int n = P.n;
  P.x0 = new int[n];
  P.y0 = new int[n];
  P.x1 = new int[n];
  P.y1 = new int[n];
  P.count = new int[n];
  P.mx = new float[n];
  P.my = new float[n];
  java.util.Arrays.fill(P.x0, Integer.MAX_VALUE);
  java.util.Arrays.fill(P.y0, Integer.MAX_VALUE);
  double[] sx = new double[n], sy = new double[n];
  for (int i = 0; i < P.of.length; i++) {
    int k = P.of[i];
    if (k < 0) continue;
    int x = i % P.w, y = i / P.w;
    P.x0[k] = min(P.x0[k], x);
    P.y0[k] = min(P.y0[k], y);
    P.x1[k] = max(P.x1[k], x);
    P.y1[k] = max(P.y1[k], y);
    sx[k] += x;
    sy[k] += y;
    P.count[k]++;
  }
  float[] best = new float[n];
  java.util.Arrays.fill(best, Float.MAX_VALUE);
  for (int i = 0; i < P.of.length; i++) {
    int k = P.of[i];
    if (k < 0) continue;
    float x = i % P.w, y = i / P.w;
    float d = sq((float) (x - sx[k] / P.count[k])) + sq((float) (y - sy[k] / P.count[k]));
    if (d < best[k]) {
      best[k] = d;
      P.mx[k] = x + 0.5;
      P.my[k] = y + 0.5;
    }
  }
}

// the next piece, in the shuffled order; -1 once every one's had its fill
int nextPiece() {
  if (fillShuffle) {
    fillOrder.shuffle(this);
    fillNext = 0;
    fillShuffle = false;
  }
  if (fillNext < fillOrder.size()) return fillOrder.get(fillNext++);
  if (fillNext == fillOrder.size()) {
    println("fill: every piece is filled - RUN or CARRY ON starts again");
    fillNext++;
  }
  return -1;
}

// whether pixel (x, y) of the pieces' picture is in piece k
float inPiece(int k, int x, int y) {
  FillPieces P = fillPieces;
  return x < 0 || y < 0 || x >= P.w || y >= P.h || P.of[x + y * P.w] != k ? 0 : 1;
}

void fillPiece(PGraphics g, int k) {
  FillPieces P = fillPieces;
  float sx = photo.width / (float) P.w, sy = photo.height / (float) P.h;
  float cx = P.mx[k] * sx, cy = P.my[k] * sy;
  float alpha = toolAlpha(cx, cy);
  int kind = (int) t("kind");
  if (kind == 1) {
    brushFill(g, k, alpha);
    return;
  }
  // a picture of the piece - no bigger than it needs to be - put down over its box (watercolour's
  // with room round it to bleed into)
  float bx = P.x0[k] * sx, by = P.y0[k] * sy;
  float bw = (P.x1[k] + 1 - P.x0[k]) * sx, bh = (P.y1[k] + 1 - P.y0[k]) * sy;
  if (kind == 4 || kind == 5) {
    float room = (0.04 + 0.12 * t("bleed")) * max(bw, bh) + 6;
    bx -= room;
    by -= room;
    bw += 2 * room;
    bh += 2 * room;
  }
  float sc = min(1, (kind == 2 || kind == 4 || kind == 5 ? 600 : 1200) / max(bw, bh));
  int iw = max(1, ceil(bw * sc)), ih = max(1, ceil(bh * sc));
  float[] m = pieceMask(k, bx, by, bw, bh, iw, ih);
  Paint p = newPaint(255);
  PImage img = createImage(iw, ih, ARGB);
  img.loadPixels();
  if (kind == 0) solidFill(img, m, k, p, cx, cy);
  else if (kind == 2) knifeFill(img, m, k, p, bx, by, bw / iw, bh / ih);
  else if (kind == 3) textureFill(img, m, k, p, cx, cy, iw / bw);
  else if (kind == 6) noiseLinesFill(img, m, k, p, cx, cy, bx, by, bw / iw);
  else if (kind == 7) shadeFill(img, m, k, p, cx, cy, bx, by, bw / iw);
  else waterFill(img, m, k, p, cx, cy, kind == 5, bx, by, bw / iw);
  img.updatePixels();
  // (washes that overlap mix, instead of one darkening the other)
  if ((kind == 4 || kind == 5) && (int) t("blend") == 0 && g.pixelWidth == photo.width && g.pixelHeight == photo.height) {
    washDown(g, img, bx, by, bw, bh, alpha / 255, kind + " " + t("each") + " " + t("inArea"), P.mx[k] + " " + P.my[k] + " " + P.count[k]);
    return;
  }
  g.tint(255, alpha);
  g.image(img, bx, by, bw, bh);
  g.noTint();
  g.removeCache(img);
}

// how much of each of the picture's iw x ih pixels (over the box bx, by, bw, bh on the photo) is in
// piece k: 0 .. 1, soft across a pixel of the pieces' picture
float[] pieceMask(int k, float bx, float by, float bw, float bh, int iw, int ih) {
  FillPieces P = fillPieces;
  float[] m = new float[iw * ih];
  for (int j = 0; j < ih; j++) {
    float fy = (by + (j + 0.5) * bh / ih) * P.h / photo.height - 0.5;
    int y0 = floor(fy);
    float v = fy - y0;
    for (int i = 0; i < iw; i++) {
      float fx = (bx + (i + 0.5) * bw / iw) * P.w / photo.width - 0.5;
      int x0 = floor(fx);
      float u = fx - x0;
      float in = lerp(lerp(inPiece(k, x0, y0), inPiece(k, x0 + 1, y0), u), lerp(inPiece(k, x0, y0 + 1), inPiece(k, x0 + 1, y0 + 1), u), v);
      m[i + j * iw] = smoothstep(0.25, 0.75, in);
    }
  }
  return m;
}

// the average of what COLOUR picks up over piece k (up to 400 of its pixels, at random)
color pieceColour(int k, Paint p, float cx, float cy) {
  FillPieces P = fillPieces;
  float r = 0, gr = 0, b = 0;
  int n = 0;
  for (int tries = 0; tries < 4000 && n < 400; tries++) {
    int x = (int) random(P.x0[k], P.x1[k] + 1), y = (int) random(P.y0[k], P.y1[k] + 1);
    if (inPiece(k, x, y) < 0.5) continue;
    color c = p.pickRaw(constrain((x + 0.5) * photo.width / P.w, 0, photo.width - 1), constrain((y + 0.5) * photo.height / P.h, 0, photo.height - 1));
    r += red(c);
    gr += green(c);
    b += blue(c);
    n++;
  }
  color c = n == 0 ? p.pickRaw(cx, cy) : color(r / n, gr / n, b / n);
  if (p.expBright && !p.accent) c = zoneBright(c, cx, cy);
  return withContrast(p.vary(c), cx, cy);
}

void solidFill(PImage img, float[] m, int k, Paint p, float cx, float cy) {
  int c = pieceColour(k, p, cx, cy) & 0xFFFFFF;
  for (int i = 0; i < m.length; i++) img.pixels[i] = round(255 * m[i]) << 24 | c;
}

// one wide stroke across piece k, the long way: each spot takes the paint from further back along
// the stroke ("drag": at 1, all of it from where the knife landed), in streaks, and the far end runs
// out raggedly. (ux, uy: the photo's pixels in one of the picture's)
void knifeFill(PImage img, float[] m, int k, Paint p, float bx, float by, float ux, float uy) {
  FillPieces P = fillPieces;
  float sx = photo.width / (float) P.w, sy = photo.height / (float) P.h;
  // the long way: the way its pixels spread most (and which end it starts at, at random)
  double mx = 0, my = 0, xx = 0, yy = 0, xy = 0;
  int n = 0;
  for (int y = P.y0[k]; y <= P.y1[k]; y++) {
    for (int x = P.x0[k]; x <= P.x1[k]; x++) {
      if (P.of[x + y * P.w] != k) continue;
      float px = (x + 0.5) * sx, py = (y + 0.5) * sy;
      mx += px;
      my += py;
      xx += px * px;
      yy += py * py;
      xy += px * py;
      n++;
    }
  }
  mx /= n;
  my /= n;
  float cxx = (float) (xx / n - mx * mx), cyy = (float) (yy / n - my * my), cxy = (float) (xy / n - mx * my);
  float th = 0.5 * atan2(2 * cxy, cxx - cyy) + (random(1) < 0.5 ? PI : 0) + random(-0.15, 0.15);
  if (t("oneWay") > 0.5) th = fillWay();          // every piece dragged the same way
  float ax = cos(th), ay = sin(th);
  float cx = (float) mx, cy = (float) my;
  // how far it goes along that way, and across
  float lo = Float.MAX_VALUE, hi = -Float.MAX_VALUE, wide = 1;
  int iw = img.width, ih = img.height;
  for (int j = 0; j < ih; j++) {
    for (int i = 0; i < iw; i++) {
      if (m[i + j * iw] <= 0) continue;
      float x = bx + (i + 0.5) * ux - cx, y = by + (j + 0.5) * uy - cy;
      float a = x * ax + y * ay;
      lo = min(lo, a);
      hi = max(hi, a);
      wide = max(wide, abs(-x * ay + y * ax));
    }
  }
  float span = max(1, hi - lo);
  float drag = t("smear"), streaks = t("streaks"), rough = t("ragged");
  float seed = random(1000);
  for (int j = 0; j < ih; j++) {
    for (int i = 0; i < iw; i++) {
      float mm = m[i + j * iw];
      if (mm <= 0) {
        img.pixels[i + j * iw] = 0;
        continue;
      }
      float x = bx + (i + 0.5) * ux - cx, y = by + (j + 0.5) * uy - cy;
      float a = x * ax + y * ay, b = -x * ay + y * ax;
      float u = (a - lo) / span;
      // where its paint comes from: further back along the stroke, wavering a little across it
      float fa = lo + (a - lo) * (1 - drag);
      float fb = b + (noise(seed + b * 0.02, u * 3) - 0.5) * wide * 0.15 * drag;
      float px = constrain(cx + fa * ax - fb * ay, 0, photo.width - 1), py = constrain(cy + fa * ay + fb * ax, 0, photo.height - 1);
      color c = p.pickRaw(px, py);
      // streaks along it
      float s = 1 + streaks * 0.5 * (noise(seed + 50 + b * 0.25, u * 0.5) - 0.5);
      // the far end, where the paint runs out
      float end = 1 - rough * 0.35 * noise(seed + 90, b * 0.04);
      float left = 1 - smoothstep(end - 0.04, end + 0.02, u);
      img.pixels[i + j * iw] = round(255 * mm * left) << 24
        | constrain(round(red(c) * s), 0, 255) << 16 | constrain(round(green(c) * s), 0, 255) << 8 | constrain(round(blue(c) * s), 0, 255);
    }
  }
}

// texture: lines over piece k, drawn as if by hand, in its colour made darker or lighter (see TexField
// below for the patterns). (per: the picture's pixels in one of the photo's)
//
// Every pattern but scratches is the same thing underneath: a height over the piece, and a line
// drawn wherever it crosses a whole number of "spacing"s - like the contour lines on a map, so the
// lines never cross, crowd where it's steep and open out where it's gentle, and where the height
// jumps (the seam between two scales, two bands, two clouds) a line runs along the jump. The
// pattern makes the height; then, for every one, "how far off straight" bends it in big slow
// curves ("bend size" across), and the hand: "hand wobble" makes each line waver on its own and
// the gaps between them uneven, and the lines stop short of the piece's edge or run a little past
// it by different amounts; "line weight changes" makes them thicker and thinner along their
// length (pressing harder and lighter); "breaks" lifts the pen here and there
void textureFill(PImage img, float[] m, int k, Paint p, float cx, float cy, float per) {
  if ((int) t("tex") == TEX_PHOTO) {
    photoFill(img, m, per);
    return;
  }
  color c = pieceColour(k, p, cx, cy);
  float tone = t("tone");
  c = tone < 0 ? lerpColor(c, color(0), -tone) : lerpColor(c, color(255), tone);
  int rgb = c & 0xFFFFFF;
  int iw = img.width, ih = img.height;
  float gap = max(1.5 / per, t("spacing"));             // (in the photo's pixels)
  float half = max(0.3, t("lineWidth") * per / 2);      // (in the picture's)
  float th = radians(t("angle")) + random(-0.08, 0.08);
  float[] cov = new float[iw * ih];
  int kind = (int) t("tex");
  if (kind == TEX_SCRATCH) {
    scratchFill(cov, m, iw, ih, gap * per, half, th);
  } else {
    float[] edge = boxBlur(m, iw, ih, max(1, round(gap * per * 0.5)));    // (for where lines stop)
    for (int pass = 0; pass < (kind == TEX_HATCH ? 2 : 1); pass++) {
      // (cross hatching's second lot not quite at right angles, as a hand does it)
      float a = th + (pass == 0 ? 0 : HALF_PI + random(-0.12, 0.12) * (0.3 + t("texHand")));
      TexField F = new TexField(kind, a, gap, iw / per, ih / per);
      texLines(cov, F, edge, iw, ih, per, gap, half);
    }
  }
  for (int i = 0; i < m.length; i++) img.pixels[i] = round(255 * m[i] * cov[i]) << 24 | rgb;
}

// the lines of field F into cov (0 - 1 of each pixel inked)
void texLines(float[] cov, TexField F, float[] edge, int iw, int ih, float per, float gap, float half) {
  float hand = t("texHand"), pressure = t("texPressure"), breaks = t("texBreaks");
  float[] f = new float[iw * ih], along = new float[iw * ih];
  for (int j = 0; j < ih; j++) for (int i = 0; i < iw; i++) {
    f[i + j * iw] = F.at((i + 0.5) / per, (j + 0.5) / per);
    along[i + j * iw] = F.along;
  }
  float s1 = random(1000), s2 = random(1000), s3 = random(1000), s4 = random(1000), s5 = random(1000);
  float brk = breaks <= 0 ? -1 : 0.22 + 0.3 * breaks;
  for (int j = 0; j < ih; j++) for (int i = 0; i < iw; i++) {
    int q = i + j * iw;
    if (edge[q] <= 0.02) continue;
    // how steep it is here (photo pixels of height for each of the picture's)
    float gx = (f[min(i + 1, iw - 1) + j * iw] - f[max(i - 1, 0) + j * iw]) / (min(i + 1, iw - 1) - max(i - 1, 0));
    float gy = (f[i + min(j + 1, ih - 1) * iw] - f[i + max(j - 1, 0) * iw]) / (min(j + 1, ih - 1) - max(j - 1, 0));
    float steep = max(1e-4, sqrt(gx * gx + gy * gy));
    float ph = f[q] / gap;
    float n = round(ph), a = along[q];
    // the hand: each line a little off where it should be, and wavering along its length
    ph += hand * (0.24 * (noise(n * 0.61, s1) - 0.5) + 0.32 * (noise(a * 0.02, n * 0.37 + s2) - 0.5));
    float d = abs(ph - round(ph)) * gap / steep;          // (how far from the line, in the picture's pixels)
    float w = max(0.45, half * (1 + pressure * 1.5 * (noise(a * 0.012, n * 0.53 + s3) - 0.5)));
    float o = constrain(w + 0.5 - d, 0, 1);
    if (o <= 0) continue;
    if (brk > 0) o *= smoothstep(brk - 0.03, brk + 0.03, noise(a * 0.035, round(ph) * 0.71 + s4));
    // where it stops near the edge: each line its own way in or out
    float e = 0.5 + hand * 0.7 * (noise(round(ph) * 0.83, s5) - 0.5);
    o *= smoothstep(e - 0.06, e + 0.06, edge[q]);
    o *= 1 - 0.25 * hand * random(1);                   // (the ink not quite even)
    cov[q] = max(cov[q], o);
  }
}

// scratches: short strokes, near the angle, all over it - about one per gap x gap x 3 - each a little
// bent ("how far off straight") and thinning to its ends. (gap and half in the picture's pixels)
void scratchFill(float[] cov, float[] m, int iw, int ih, float gap, float half, float th) {
  int count = round(iw * ih / (gap * gap * 3));
  float bend = t("texOff");
  for (int s = 0; s < count; s++) {
    float x = random(iw), y = random(ih);
    if (m[constrain((int) x, 0, iw - 1) + constrain((int) y, 0, ih - 1) * iw] <= 0) continue;
    float a = th + random(-0.5, 0.5), len = gap * random(1.5, 6), w = half * random(0.5, 1.2);
    float dx = cos(a), dy = sin(a), curve = bend * random(-0.6, 0.6) / len;
    for (float d = -len / 2; d <= len / 2; d += 0.5) {
      float fade = 1 - pow(abs(d) / (len / 2), 3);
      float side = curve * d * d;
      float px = x + dx * d - dy * side, py = y + dy * d + dx * side, r = w * fade;
      for (int j = floor(py - r - 1); j <= ceil(py + r + 1); j++) {
        if (j < 0 || j >= ih) continue;
        for (int i = floor(px - r - 1); i <= ceil(px + r + 1); i++) {
          if (i < 0 || i >= iw) continue;
          float o = constrain(r + 0.5 - dist(i + 0.5, j + 0.5, px, py), 0, 1);
          cov[i + j * iw] = max(cov[i + j * iw], o);
        }
      }
    }
  }
}

final int TEX_HATCH = 0, TEX_LINES = 1, TEX_SCRATCH = 2, TEX_WAVES = 3, TEX_WOOD = 4, TEX_SWIRLS = 5,
  TEX_SCALES = 6, TEX_CLOUDS = 7, TEX_BANDS = 8, TEX_PHOTO = 9;

// texture's "photo": the piece covered with one of the SAMPLES (the Samples tab), pasted down as it
// is (the layer's opacity is the only blending). If the whole photo, turned at random, covers the
// piece, it goes down in one go; if not it's torn up: pieces of it ("torn piece size" of it across,
// more or less), each its own way round, their edges ragged ("torn edges"), pasted down at random
// over what's still bare, till all of it's covered. "photo size" is how big it is on the picture:
// 1, a pixel of it for each of the photo's. (per: the picture's pixels in one of the photo's)
void photoFill(PImage img, float[] m, float per) {
  PImage S = chosenSample();
  int iw = img.width, ih = img.height;
  java.util.Arrays.fill(img.pixels, 0);
  if (S == null) return;
  S.loadPixels();
  float q = 1 / (max(0.01, t("photoScale")) * per);      // (the sample's pixels in one of the picture's)
  float SW = S.width / q, SH = S.height / q;             // (its size in the picture's pixels)
  float[] A = new float[iw * ih];                         // (how covered each pixel is so far)
  // the piece's pixels, and its middle
  IntList in = new IntList();
  double mx = 0, my = 0;
  for (int i = 0; i < m.length; i++) if (m[i] > 0.02) {
    in.append(i);
    mx += i % iw + 0.5;
    my += i / iw + 0.5;
  }
  if (in.size() == 0) return;
  mx /= in.size();
  my /= in.size();
  // the whole photo, if some way round it covers the piece
  int step = max(1, in.size() / 6000);
  for (int tries = 0; tries < 16; tries++) {
    float th = random(TWO_PI), ca = cos(th), sa = sin(th);
    boolean fits = true;
    for (int n = 0; n < in.size() && fits; n += step) {
      int i = in.get(n);
      float x = i % iw + 0.5 - (float) mx, y = i / iw + 0.5 - (float) my;
      fits = abs(x * ca + y * sa) < SW / 2 - 1.5 && abs(-x * sa + y * ca) < SH / 2 - 1.5;
    }
    if (fits) {
      pasteChunk(img, A, S, q, (float) mx, (float) my, th, SW / 2, SH / 2, SW / 2, SH / 2, 0, 0);
      finishPhoto(img, A, m);
      return;
    }
  }
  // torn up: a piece at a time, over a bare spot
  float tear = t("photoTear"), rough = t("photoRough");
  for (int pieces = 0; pieces < 800; pieces++) {
    int at = -1;
    for (int tries = 0; tries < 200 && at < 0; tries++) {
      int i = in.get((int) random(in.size()));
      if (m[i] > 0.3 && A[i] < 0.97) at = i;
    }
    if (at < 0) {                   // (none found at random: what's left, if anything)
      IntList bare = new IntList();
      for (int n = 0; n < in.size(); n++) if (m[in.get(n)] > 0.3 && A[in.get(n)] < 0.97) bare.append(in.get(n));
      if (bare.size() == 0) break;
      at = bare.get((int) random(bare.size()));
    }
    float a = min(SW / 2, tear * SW / 2 * random(0.7, 1.15)), b = min(SH / 2, tear * SH / 2 * random(0.7, 1.15));
    float ux = random(a, SW - a), uy = random(b, SH - b);   // (where in the photo it's torn from)
    float amp = rough * 0.14 * min(a, b);
    pasteChunk(img, A, S, q, at % iw + 0.5 + random(-0.3, 0.3) * a, at / iw + 0.5 + random(-0.3, 0.3) * b, random(TWO_PI), a, b, ux, uy, amp, random(1000));
  }
  finishPhoto(img, A, m);
}

// a piece 2a x 2b of the sample (its middle ux, uy - in the picture's pixels - in the sample), turned th
// and put down over (cx, cy), its edges in and out by up to amp; over what's there already
void pasteChunk(PImage img, float[] A, PImage S, float q, float cx, float cy, float th, float a, float b, float ux, float uy, float amp, float seed) {
  int iw = img.width, ih = img.height;
  float ca = cos(th), sa = sin(th), R = sqrt(a * a + b * b) + amp + 2;
  int sw = S.width, sh = S.height;
  for (int j = max(0, floor(cy - R)); j <= min(ih - 1, ceil(cy + R)); j++) {
    for (int i = max(0, floor(cx - R)); i <= min(iw - 1, ceil(cx + R)); i++) {
      float x = i + 0.5 - cx, y = j + 0.5 - cy;
      float lx = x * ca + y * sa, ly = -x * sa + y * ca;
      float d = min(a - abs(lx), b - abs(ly));
      if (d < -0.5) continue;
      if (amp > 0) {                // (torn: ragged, each side its own way)
        float ex = a - abs(lx) - amp * tornEdge(seed + (lx > 0 ? 0 : 300), ly);
        float ey = b - abs(ly) - amp * tornEdge(seed + (ly > 0 ? 600 : 900), lx);
        d = min(ex, ey);
      }
      float o = constrain(d + 0.5, 0, 1);
      if (o <= 0) continue;
      // the sample there, between its pixels
      float sx = constrain((ux + lx) * q - 0.5, 0, sw - 1), sy = constrain((uy + ly) * q - 0.5, 0, sh - 1);
      int x0 = (int) sx, y0 = (int) sy, x1 = min(x0 + 1, sw - 1), y1 = min(y0 + 1, sh - 1);
      float u = sx - x0, v = sy - y0;
      int c00 = S.pixels[x0 + y0 * sw], c10 = S.pixels[x1 + y0 * sw], c01 = S.pixels[x0 + y1 * sw], c11 = S.pixels[x1 + y1 * sw];
      int k = i + j * iw;
      float da = A[k], na = o + da * (1 - o);
      int dc = img.pixels[k];
      int rgb = 0;
      for (int sh8 = 16; sh8 >= 0; sh8 -= 8) {
        float s = lerp(lerp(c00 >> sh8 & 255, c10 >> sh8 & 255, u), lerp(c01 >> sh8 & 255, c11 >> sh8 & 255, u), v);
        float c = (s * o + (dc >> sh8 & 255) * da * (1 - o)) / na;
        rgb |= constrain(round(c), 0, 255) << sh8;
      }
      img.pixels[k] = rgb;
      A[k] = na;
    }
  }
}

// how far in a torn edge comes, 0 - 1, along it
float tornEdge(float seed, float t) {
  return 0.55 * noise(seed, t * 0.035) + 0.3 * noise(seed + 50, t * 0.14) + 0.15 * noise(seed + 90, t * 0.5);
}

// what's covered, cut to the piece
void finishPhoto(PImage img, float[] A, float[] m) {
  for (int i = 0; i < m.length; i++) img.pixels[i] = round(255 * A[i] * m[i]) << 24 | img.pixels[i] & 0xFFFFFF;
}

// a texture's height over a piece W x H (photo pixels), its lines running at angle th:
//   cross hatch, angled lines   straight across (then bent, as every one is)
//   waves        a sine wave ("wave height", "wave length"), the lines all rising and falling together
//   wood grain   the lines parting round knots - long ovals they go round, some closing into eyes ("knots")
//   swirls       the lines twisted round a few spots ("swirls", "swirl size", "twist"), into curls
//   scales       rows of overlapping leaf shapes ("size"), the lines in each running its length and
//                drawing together at its tips
//   clouds       rows of overlapping arches ("size"), each its own nest of arcs
//   bands        the piece cut into patches ("size") with their own direction ("directions vary"),
//                a seam between them - locks of hair, ribbons, the bands of a wave
class TexField {
  int kind;
  float ca, sa, gap, W, H, seed;
  float bend, off, hand, cell;
  float waveH, waveL, wavePhase;
  float[] kx, ky, kla, klb, kh;          // knots: where, how long and wide, how high
  float[] sx, sy, sr, stw;               // swirls: where, how wide, how far round
  float[] vx, vy, vca, vsa, voff;        // bands' patches: their middles, directions and heights
  float along;                           // (after at(): how far along the lines the spot is)

  TexField(int kind, float th, float gap, float W, float H) {
    this.kind = kind;
    this.gap = gap;
    this.W = W;
    this.H = H;
    ca = cos(th);
    sa = sin(th);
    seed = random(1000);
    bend = t("texBend");
    off = t("texOff");
    hand = t("texHand");
    cell = t("texCell");
    waveH = t("texWaveH");
    waveL = t("texWaveL");
    wavePhase = random(TWO_PI);
    if (kind == TEX_WOOD) {
      int n = round(t("texKnots") * W * H / (gap * gap * 60));
      kx = new float[n]; ky = new float[n]; kla = new float[n]; klb = new float[n]; kh = new float[n];
      for (int i = 0; i < n; i++) {
        kx[i] = random(-0.1, 1.1) * W - W / 2;
        ky[i] = random(-0.1, 1.1) * H - H / 2;
        kla[i] = gap * random(2.5, 7);
        klb[i] = gap * random(0.8, 2.2);
        kh[i] = gap * random(1.2, 3.5) * (random(1) < 0.5 ? -1 : 1);
      }
    }
    if (kind == TEX_SWIRLS) {
      int n = max(1, round(t("texSwirls")));
      sx = new float[n]; sy = new float[n]; sr = new float[n]; stw = new float[n];
      for (int i = 0; i < n; i++) {
        sx[i] = n == 1 ? W * random(0.4, 0.6) : random(W);
        sy[i] = n == 1 ? H * random(0.4, 0.6) : random(H);
        sr[i] = t("texSwirlSize") * max(W, H) * random(0.7, 1.3);
        stw[i] = t("texTwist") * TWO_PI * random(0.8, 1.2) * (random(1) < 0.5 ? -1 : 1);
      }
    }
    if (kind == TEX_BANDS) {
      int n = constrain(round(W * H / (cell * cell)), 2, 300);
      float spread = t("texSpread");
      vx = new float[n]; vy = new float[n]; vca = new float[n]; vsa = new float[n]; voff = new float[n];
      for (int i = 0; i < n; i++) {
        vx[i] = random(W);
        vy[i] = random(H);
        float a = th + spread * random(-1, 1) * HALF_PI * 0.9;
        vca[i] = cos(a);
        vsa[i] = sin(a);
        voff[i] = random(1000) * gap + 0.37 * gap;
      }
    }
  }

  float at(float X, float Y) {
    if (kind == TEX_SWIRLS) {
      // twisted round each swirl's middle - most at the middle, none far from it
      for (int i = 0; i < sx.length; i++) {
        float dx = X - sx[i], dy = Y - sy[i];
        float psi = stw[i] * exp(-(dx * dx + dy * dy) / (sr[i] * sr[i]));
        float cs = cos(psi), sn = sin(psi);
        X = sx[i] + dx * cs - dy * sn;
        Y = sy[i] + dx * sn + dy * cs;
      }
    }
    // big slow bends, and the hand's small wander (the same for lines next to each other)
    float bx = noise(X / bend + seed, Y / bend) - 0.5 + 0.5 * (noise(X * 2.3 / bend, Y * 2.3 / bend + seed) - 0.5);
    float warp = off * bend * 0.9 * bx;
    float wob = hand * gap * 0.35 * (noise(X / 14 + seed, Y / 14 + 50) - 0.5);
    float x = X - W / 2, y = Y - H / 2;
    float a = x * ca + y * sa, b = -x * sa + y * ca;
    along = a;
    float v = b;
    if (kind == TEX_WAVES) v = b + waveH * sin(TWO_PI * a / waveL + wavePhase) * (0.8 + 0.4 * noise(a / (waveL * 3), seed));
    else if (kind == TEX_WOOD) {
      for (int i = 0; i < kx.length; i++) {
        float ka = kx[i] * ca + ky[i] * sa, kb = -kx[i] * sa + ky[i] * ca;
        float da = (a - ka) / kla[i], db = (b - kb) / klb[i];
        float e = da * da + db * db;
        if (e < 9) v += kh[i] * exp(-e);
      }
    } else if (kind == TEX_SCALES) v = scales(a + warp * 0.3, b + warp * 0.5);
    else if (kind == TEX_CLOUDS) v = clouds(a + warp * 0.3, b + warp * 0.5);
    else if (kind == TEX_BANDS) {
      // the nearest patch - they're long the way the lines go, and their edges are bent too - its
      // lines its own way
      float px = X + warp * 0.8, py = Y + warp * 0.8;
      int best = 0;
      float bd = Float.MAX_VALUE;
      for (int i = 0; i < vx.length; i++) {
        float dx = px - vx[i], dy = py - vy[i];
        float dd = sq((dx * ca + dy * sa) / 2.5) + sq(-dx * sa + dy * ca);
        if (dd < bd) { bd = dd; best = i; }
      }
      along = x * vca[best] + y * vsa[best];
      v = -x * vsa[best] + y * vca[best] + voff[best];
    }
    return v + warp + wob;
  }

  // scales: rows of leaf shapes, each row half a leaf along from the last and overlapping the one
  // before it; inside a leaf its lines run its length, drawing together at the tips
  float scales(float a, float b) {
    float L = cell * 2.4, Hh = cell * 0.7;
    int r0 = floor(b / Hh);
    for (int r = r0 + 1; r >= r0 - 1; r--) {           // (the lower rows lie over the ones above)
      float sh = (r & 1) == 0 ? 0 : L / 2;
      float aa = a + sh;
      int cI = floor(aa / L);
      float u = (aa - cI * L) / L * 2 - 1;              // -1 .. 1 along the leaf
      float vn = (b - r * Hh) / Hh;                     // across, in rows
      float wide = 1 - u * u;
      if (abs(vn) <= wide) return vn * Hh * 0.55 / max(0.03, wide) + (r * 7919 + cI * 104729) % 9973 * gap * 1.37;
    }
    return b;
  }

  // clouds: rows of arches, each row half an arch along from the last; each arch a nest of arcs round the
  // middle of its foot, the nearer rows over the ones behind
  float clouds(float a, float b) {
    float Wc = cell * 1.6, Hr = cell * 0.6;
    int r0 = floor(b / Hr);
    for (int r = r0 + 2; r >= r0 - 1; r--) {        // (the nearer rows, lower down, first)
      float sh = (r & 1) == 0 ? 0 : Wc / 2;
      int cI = floor((a + sh) / Wc);
      float mx = (cI + 0.5) * Wc - sh, my = (r + 1) * Hr;
      float d = dist(a, b, mx, my);
      if (d <= Wc * 0.62 && b <= my) return d + (r * 7919 + cI * 104729) % 9973 * gap * 1.37;
    }
    return b;
  }
}

// shade: piece k in greys, lit by one light (see the top of this tab). (The picture's box is at bx, by,
// u of the photo's pixels in each of its own)
void shadeFill(PImage img, float[] m, int k, Paint p, float cx, float cy, float bx, float by, float u) {
  int iw = img.width, ih = img.height;
  float S = max(iw, ih);
  // how light it is: what COLOUR picks up over it, as a grey
  color c = pieceColour(k, p, cx, cy);
  float base = constrain((0.3 * red(c) + 0.59 * green(c) + 0.11 * blue(c)) / 255, 0.12, 0.95);
  float rounded = t("shadeRound"), maps = t("shadeMaps"), contrast = t("shadeContrast");
  float blotch = t("shadeBlotch"), grain = t("shadeGrain");
  // its shape as a hill: the piece blurred, highest in its middle, steepest at its edge (worked out on a
  // margin of nothing round it, so its edges at the box's sides slope down as well)
  int r = max(1, round(S * (0.04 + 0.12 * rounded)));
  int pw = iw + 2 * r, ph = ih + 2 * r;
  float[] pad = new float[pw * ph];
  for (int j = 0; j < ih; j++) for (int i = 0; i < iw; i++) pad[i + r + (j + r) * pw] = m[i + j * iw];
  float[] hill = boxBlur(pad, pw, ph, max(1, r / 2));
  float steep = (0.5 + 3 * rounded) * r;          // (how much the hill's slope tilts the surface)
  // the light: a spot over the picture, as high above it as the picture is wide
  float lx = t("lightX") * photo.width, ly = t("lightY") * photo.height, lz = 0.8 * max(photo.width, photo.height);
  if (normalImg != null) normalImg.loadPixels();
  float seed = random(1000);
  for (int j = 0; j < ih; j++) {
    for (int i = 0; i < iw; i++) {
      int at = i + j * iw;
      if (m[at] <= 0) {
        img.pixels[at] = 0;
        continue;
      }
      float px = bx + (i + 0.5) * u, py = by + (j + 0.5) * u;
      // which way the surface faces: from the hill's slope ...
      int q = i + r + (j + r) * pw;
      float gx = (hill[q + 1] - hill[q - 1]) * 0.5 * steep, gy = (hill[q + pw] - hill[q - pw]) * 0.5 * steep;
      float nx = -gx, ny = -gy, nz = 1;
      float len = sqrt(nx * nx + ny * ny + nz * nz);
      nx /= len; ny /= len; nz /= len;
      // ... turned towards the normal map's
      if (maps > 0 && normalImg != null) {
        float[] mn = normalAt(px, py);
        nx = lerp(nx, mn[0], maps); ny = lerp(ny, mn[1], maps); nz = lerp(nz, mn[2], maps);
        len = max(1e-5, sqrt(nx * nx + ny * ny + nz * nz));
        nx /= len; ny /= len; nz /= len;
      }
      // lit by how squarely it faces the light (a little wrapped round, as soft charcoal is) ...
      float dx = lx - px, dy = ly - py;
      float dl = sqrt(dx * dx + dy * dy + lz * lz);
      float facing = (nx * dx + ny * dy + nz * lz) / dl;
      float lit = constrain((facing + 0.25) / 1.25, 0, 1);
      // ... with some light thrown back into the dark side, near its edge
      float rim = 1 - constrain(hill[q] * 2, 0, 1);
      lit += 0.22 * rim * (1 - lit) * (1 - lit);
      // the maps: bumps lighter and hollows darker (curvature), the near parts a little lighter (depth)
      if (maps > 0) {
        lit += maps * 0.5 * (mapAt(2, px, py) - 0.5);
        lit += maps * 0.15 * (mapAt(3, px, py) - 0.5);
      }
      // its grey: about as light as the piece, from dark in its shadow to light where it's lit
      float v = base + (lit - 0.55) * (0.3 + 1.2 * contrast);
      // uneven, blotchy charcoal: soft patches over the whole picture (placed by the photo's pixels)
      float b1 = noise(seed + px * 0.006, seed + py * 0.006), b2 = noise(seed + 50 + px * 0.025, seed + py * 0.025);
      v += blotch * (0.32 * (b1 - 0.5) + 0.18 * (b2 - 0.5));
      v = constrain(v, 0, 1);
      // the paper's tooth: specks of paper showing through, more in the dark
      if (grain > 0) {
        float tooth = shadeTooth(px, py);
        v = lerp(v, 1, grain * 0.75 * tooth * (1 - v));
      }
      int grey = round(255 * constrain(v, 0, 1));
      img.pixels[at] = round(255 * m[at]) << 24 | grey << 16 | grey << 8 | grey;
    }
  }
}

// the paper's tooth at (x, y) on the photo, 0 .. 1 (1: a raised bit the charcoal skipped) - a fine weave,
// the same everywhere, so pieces next to each other share it
float shadeTooth(float x, float y) {
  float w = sin(x * 0.9 + 2.0 * noise(x * 0.05, y * 0.05)) * sin(y * 0.9 + 2.0 * noise(x * 0.05 + 9, y * 0.05));
  float fine = (float) (Math.sin(floor(x) * 12.9898 + floor(y) * 78.233) * 43758.5453);
  fine -= floor(fine);
  return smoothstep(0.35, 0.95, 0.6 * (w * 0.5 + 0.5) + 0.4 * fine);
}

// the normal map at (x, y) on the photo, blended between its pixels: which way the surface faces,
// { right, down, towards us }, of length 1
float[] normalAt(float x, float y) {
  PImage p = normalImg;
  int w = p.width, h = p.height;
  float mx = constrain((x + 0.5) * w / photo.width - 0.5, 0, w - 1), my = constrain((y + 0.5) * h / photo.height - 0.5, 0, h - 1);
  int i = (int) mx, j = (int) my, i1 = min(i + 1, w - 1), j1 = min(j + 1, h - 1);
  float fx = mx - i, fy = my - j;
  float[] n = new float[3];
  for (int ch = 0; ch < 3; ch++) {
    int sh = 16 - 8 * ch;
    float a = lerp(p.pixels[i + j * w] >> sh & 255, p.pixels[i1 + j * w] >> sh & 255, fx);
    float b = lerp(p.pixels[i + j1 * w] >> sh & 255, p.pixels[i1 + j1 * w] >> sh & 255, fx);
    n[ch] = lerp(a, b, fy) / 255 * 2 - 1;
  }
  n[1] = -n[1];                      // (green is up; pixels count down)
  float len = max(1e-5, sqrt(n[0] * n[0] + n[1] * n[1] + n[2] * n[2]));
  n[0] /= len; n[1] /= len; n[2] /= len;
  return n;
}

// a watercolour wash over piece k, in one colour: the piece's shape spread out a little (blurred),
// and its edge where that crosses a level that wanders ("wobbly edge") - so it follows the shape but
// bleeds past it here and there ("bleed"). Inside, the pigment is uneven: blotches and lighter blooms
// ("blotchy"), darker where it pooled along the edge ("dark rim"), with the paper's grain in it
// ("granulation"). A few drops land just outside it ("drops"). perlin: the pigment in a pattern
// of perlin noise instead ("blotchy" how strong) - placed by the photo's pixels (the picture's box is
// at bx, by, u of the photo's pixels in each of its own)
void waterFill(PImage img, float[] m, int k, Paint p, float cx, float cy, boolean perlin, float bx, float by, float u) {
  color c = pieceColour(k, p, cx, cy);
  color deep = lerpColor(c, color(0), perlin ? 0.55 : 0.35);
  color pale = lerpColor(c, color(255), 0.35);
  float nsize = max(2, t("noiseSize"));
  int iw = img.width, ih = img.height;
  float S = max(iw, ih);
  float bleed = t("bleed"), wobble = t("edgeWobble"), rim = t("rim"), blotch = t("blotch"), grain = t("grain");
  float[] wet = boxBlur(m, iw, ih, max(1, round(S * 0.012 * (1 + 2 * bleed))));
  float seed = random(1000);
  // the drops ("drops": how many), just outside the edge
  int drops = round(t("drops"));
  float[] dx = new float[drops], dy = new float[drops], dr = new float[drops];
  for (int d = 0; d < drops; d++) {
    dr[d] = -1;                      // (no place found for it: not drawn)
    for (int tries = 0; tries < 200; tries++) {
      int i = (int) random(iw), j = (int) random(ih);
      float w = wet[i + j * iw];
      if (w > 0.15 && w < 0.35) {
        float a = random(TWO_PI), out = S * random(0.01, 0.04);
        dx[d] = i + cos(a) * out;
        dy[d] = j + sin(a) * out;
        dr[d] = S * random(0.004, 0.014) + 1;
        break;
      }
    }
  }
  for (int j = 0; j < ih; j++) {
    for (int i = 0; i < iw; i++) {
      float x = i / S, y = j / S;
      // its edge
      float wander = (noise(seed + x * 4, seed + y * 4) - 0.5) * 0.5 + (noise(seed + 20 + x * 16, seed + y * 16) - 0.5) * 0.25;
      float e = wet[i + j * iw] - (0.5 - 0.25 * bleed + wobble * wander);
      float cover = smoothstep(-0.015, 0.015, e);
      for (int d = 0; d < drops; d++) cover = max(cover, constrain(dr[d] + 0.5 - dist(i, j, dx[d], dy[d]), 0, 1));
      if (cover <= 0) {
        img.pixels[i + j * iw] = 0;
        continue;
      }
      // how much pigment: blotches and blooms, the rim, the grain
      float pooled = 1 - smoothstep(0, 0.1, e);
      float blot;
      if (perlin) {
        // (the noise's own seed, the same for every piece: 777)
        float px = (bx + (i + 0.5) * u) / nsize, py = (by + (j + 0.5) * u) / nsize;
        blot = constrain(0.5 + (noise(777 + px, 777 + py) - 0.5) * 2.2, 0, 1);
      } else {
        blot = noise(seed + 40 + x * 3, seed + y * 3) * 0.6 + noise(seed + 60 + x * 9, seed + y * 9) * 0.4;
      }
      float dens = 0.5 + blotch * (blot - 0.5) * (perlin ? 1.8 : 1.4) + rim * 0.45 * pooled
        + grain * 0.35 * (random(1) - 0.5) + grain * 0.2 * (noise(seed + 80 + x * 60, seed + y * 60) - 0.5);
      dens = constrain(dens, 0.06, 1);
      color col = perlin ? (blot < 0.5 ? lerpColor(pale, c, blot * 2) : lerpColor(c, deep, (blot - 0.5) * 2 * blotch))
        : lerpColor(c, deep, constrain((dens - 0.5) * 0.8, 0, 1));
      img.pixels[i + j * iw] = round(255 * 0.92 * cover * dens) << 24 | (col & 0xFFFFFF);
    }
  }
}

// ---------------------------------------------------------------- washes that overlap
// Watercolour (and perlin noise) is see-through, so where two pieces' washes overlap, one simply laid
// over the other would come out darker. Instead the two are mixed there: the average of their colours,
// and of how solid they are (each counting for as much as there is of it). For that, every pixel's
// wash is kept, with what was on the layer under it; the mix goes over that, in place of what's there.
// A piece washed again (RUN or CARRY ON once it's been done) is a second coat over the first, and does
// go darker. If a pixel isn't as it was left - cleared, scraped, painted on by another tool - what's there
// now is what's under the next wash. (Only with APPLY's blend at "normal")
float[] washA, washR, washG, washB;   // each pixel's wash: how solid (0: none), and its colour
int[] washUnder, washLeft;            // what's under it, and the pixel as it was left (premultiplied)
int[] washCoat, washWhen;             // which coat it is, and the pass (RUN, CARRY ON) it was put down in
HashMap<String, Integer> washCoats = new HashMap<String, Integer>();     // how many coats each piece has had
PGraphics washOn;
String washFor = "";
int washPass = 0;
boolean washRead = false;             // whether the layer's pixels have been read this frame

// the picture img put down over the box bx, by, bw, bh, `solid` (0 .. 1). setup: what the pieces are;
// piece: which one this is
void washDown(PGraphics g, PImage img, float bx, float by, float bw, float bh, float solid, String setup, String piece) {
  int W = g.width, H = g.height;
  if (g != washOn || washA == null || washA.length != W * H || !setup.equals(washFor)) {
    washA = new float[W * H];
    washR = new float[W * H];
    washG = new float[W * H];
    washB = new float[W * H];
    washUnder = new int[W * H];
    washLeft = new int[W * H];
    washCoat = new int[W * H];
    washWhen = new int[W * H];
    washCoats.clear();
    washOn = g;
    washFor = setup;
  }
  if (!washRead) g.loadPixels();        // (once a frame: after that they're kept up to date here)
  washRead = true;
  Integer had = washCoats.get(piece);
  int coat = had == null ? 1 : had + 1;
  washCoats.put(piece, coat);

  int x0 = max(0, floor(bx)), y0 = max(0, floor(by)), x1 = min(W, ceil(bx + bw)), y1 = min(H, ceil(by + bh));
  if (x1 <= x0 || y1 <= y0) return;
  PImage out = createImage(x1 - x0, y1 - y0, ARGB);
  out.loadPixels();
  float[] c = new float[4];
  for (int y = y0; y < y1; y++) {
    for (int x = x0; x < x1; x++) {
      int i = x + y * W, now = g.pixels[i], o = x - x0 + (y - y0) * out.width;
      out.pixels[o] = now;
      washAt(img, (x + 0.5 - bx) * img.width / bw - 0.5, (y + 0.5 - by) * img.height / bh - 0.5, c);
      float a = c[0] * solid;
      if (a < 0.002) continue;
      float r = c[1], gr = c[2], b = c[3];
      boolean mix = washA[i] > 0 && nearly(now, washLeft[i]) && (washWhen[i] == washPass || washCoat[i] >= coat);
      if (mix) {
        float a0 = washA[i], sum = a0 + a;
        r = (washR[i] * a0 + r * a) / sum;
        gr = (washG[i] * a0 + gr * a) / sum;
        b = (washB[i] * a0 + b * a) / sum;
        a = (a0 * a0 + a * a) / sum;
        washCoat[i] = max(washCoat[i], coat);
      } else {
        washUnder[i] = now;
        washCoat[i] = coat;
      }
      washWhen[i] = washPass;
      washA[i] = a;
      washR[i] = r;
      washG[i] = gr;
      washB[i] = b;
      int u = washUnder[i];
      int left = round(255 * a + (u >>> 24) * (1 - a)) << 24 | round(r * a + (u >> 16 & 255) * (1 - a)) << 16
        | round(gr * a + (u >> 8 & 255) * (1 - a)) << 8 | round(b * a + (u & 255) * (1 - a));
      washLeft[i] = g.pixels[i] = out.pixels[o] = left;
    }
  }
  out.updatePixels();
  g.noTint();
  g.blendMode(REPLACE);
  g.image(out, x0, y0);
  g.blendMode(BLEND);
  g.removeCache(out);
}

// the picture at (x, y), between its pixels: how solid (0 .. 1), then its colour, into c
void washAt(PImage img, float x, float y, float[] c) {
  int x0 = floor(x), y0 = floor(y);
  float u = x - x0, v = y - y0, a = 0, r = 0, g = 0, b = 0;
  for (int k = 0; k < 4; k++) {
    int xx = x0 + (k & 1), yy = y0 + (k >> 1);
    if (xx < 0 || yy < 0 || xx >= img.width || yy >= img.height) continue;
    int p = img.pixels[xx + yy * img.width];
    float w = ((k & 1) == 0 ? 1 - u : u) * (k < 2 ? 1 - v : v) * (p >>> 24) / 255.0;
    a += w;
    r += w * (p >> 16 & 255);
    g += w * (p >> 8 & 255);
    b += w * (p & 255);
  }
  c[0] = a;
  if (a <= 0) return;
  c[1] = r / a;
  c[2] = g / a;
  c[3] = b / a;
}

// whether two pixels are the same, give or take the graphics card's rounding
boolean nearly(int p, int q) {
  return p == q || abs((p >>> 24) - (q >>> 24)) <= 2 && abs((p >> 16 & 255) - (q >> 16 & 255)) <= 2
    && abs((p >> 8 & 255) - (q >> 8 & 255)) <= 2 && abs((p & 255) - (q & 255)) <= 2;
}

// ---------------------------------------------------------------- noise lines
// lines along the perlin noise's flow over piece k: each starts at a spot of its own - anywhere in it,
// or ("start at the edge") just inside its edge, so they flow in from its outline - and goes both ways
// from it, turning as the noise says (the same noise as "perlin noise", placed by the photo's pixels,
// so pieces that touch carry it on). Each is faint ("line strength", some fainter), so where they crowd
// they pile up darker. In the piece's colour - or each line in the colour picked up where it starts
// ("each line its own colour") - made darker or lighter. (The picture's box is at bx, by,
// u of the photo's pixels in each of its own)
void noiseLinesFill(PImage img, float[] m, int k, Paint p, float cx, float cy, float bx, float by, float u) {
  color c = pieceColour(k, p, cx, cy);
  float tone = t("tone");
  c = tone < 0 ? lerpColor(c, color(0), -tone) : lerpColor(c, color(255), tone);
  int rgb = c & 0xFFFFFF;
  int iw = img.width, ih = img.height;
  float nsize = max(2, t("noiseSize")), strength = t("lineStrength"), half = t("lineWidth") / u / 2;
  float turns = t("curl");
  float[] acc = new float[iw * ih];
  // "each line its own colour": picked up where it starts (COLOUR's "pick up from"), so the colours
  // are kept as well - premultiplied, as they're laid over each other
  boolean own = t("lineOwn") > 0.5;
  lineCol = own ? new float[iw * ih * 3] : null;
  // how many: "lines" for every 100 x 100 of the photo's pixels in the piece
  int inside = 0;
  for (float v : m) if (v > 0.5) inside++;
  int lines = min(20000, round(t("lines") * inside * u * u / 10000));
  float steps = t("lineLength") / u;          // (in the picture's pixels, a pixel a step)
  // "start at the edge": the piece's pixels just inside its edge (one with a pixel two away that's out)
  IntList edge = null;
  if (t("fromEdge") > 0.5) {
    edge = new IntList();
    for (int j = 0; j < ih; j++) {
      for (int i = 0; i < iw; i++) {
        if (m[i + j * iw] <= 0.5) continue;
        boolean rim = i < 2 || j < 2 || i >= iw - 2 || j >= ih - 2
          || m[i - 2 + j * iw] <= 0.5 || m[i + 2 + j * iw] <= 0.5 || m[i + (j - 2) * iw] <= 0.5 || m[i + (j + 2) * iw] <= 0.5;
        if (rim) edge.append(i + j * iw);
      }
    }
    if (edge.size() == 0) edge = null;
  }
  for (int l = 0; l < lines; l++) {
    // a start inside the piece - or on its edge
    float sx = 0, sy = 0;
    boolean found = false;
    if (edge != null) {
      int e = edge.get((int) random(edge.size()));
      sx = e % iw + random(1);
      sy = e / iw + random(1);
      found = true;
    }
    for (int tries = 0; tries < 50 && !found; tries++) {
      sx = random(iw);
      sy = random(ih);
      found = m[min(iw - 1, (int) sx) + min(ih - 1, (int) sy) * iw] > 0.5;
    }
    if (!found) continue;
    float a = strength * pow(random(1), 1.5);          // (most faint, a few strong)
    if (own) {
      float px = constrain(bx + sx * u, 0, photo.width - 1), py = constrain(by + sy * u, 0, photo.height - 1);
      color lc = p.pickRaw(px, py);
      if (p.expBright && !p.accent) lc = zoneBright(lc, px, py);
      lc = withContrast(p.vary(lc), px, py);
      lc = tone < 0 ? lerpColor(lc, color(0), -tone) : lerpColor(lc, color(255), tone);
      lineR = red(lc);
      lineG = green(lc);
      lineB = blue(lc);
    }
    float len = steps * random(0.5, 1);
    for (int way = -1; way <= 1; way += 2) {
      float x = sx, y = sy;
      for (int s = 0; s < len / 2; s++) {
        float th = noise(777 + (bx + x * u) / nsize, 777 + (by + y * u) / nsize) * TWO_PI * turns;
        x += cos(th) * way;
        y += sin(th) * way;
        if (x < 0 || y < 0 || x >= iw - 1 || y >= ih - 1) break;
        lineDab(acc, iw, ih, x, y, half, a);
      }
    }
  }
  for (int i = 0; i < m.length; i++) {
    int col = rgb;
    if (own && acc[i] > 0) {
      col = constrain(round(lineCol[i * 3] / acc[i]), 0, 255) << 16 | constrain(round(lineCol[i * 3 + 1] / acc[i]), 0, 255) << 8
        | constrain(round(lineCol[i * 3 + 2] / acc[i]), 0, 255);
    }
    img.pixels[i] = round(255 * m[i] * acc[i]) << 24 | col;
  }
  lineCol = null;
}
float[] lineCol;                   // (each line its own colour) the colours laid down, premultiplied
float lineR, lineG, lineB;         // ... and the line's being drawn now

// a bit of a line at (x, y), `half` wide either side, laid over what's there with strength a
void lineDab(float[] acc, int w, int h, float x, float y, float half, float a) {
  if (half <= 0.75) {
    // thin: shared among the four pixels round it
    int x0 = (int) x, y0 = (int) y;
    float fx = x - x0, fy = y - y0, k = a * half / 0.5;
    lineAdd(acc, x0 + y0 * w, k * (1 - fx) * (1 - fy));
    lineAdd(acc, x0 + 1 + y0 * w, k * fx * (1 - fy));
    lineAdd(acc, x0 + (y0 + 1) * w, k * (1 - fx) * fy);
    lineAdd(acc, x0 + 1 + (y0 + 1) * w, k * fx * fy);
    return;
  }
  for (int j = max(0, floor(y - half - 1)); j <= min(h - 1, ceil(y + half + 1)); j++) {
    for (int i = max(0, floor(x - half - 1)); i <= min(w - 1, ceil(x + half + 1)); i++) {
      float o = constrain(half + 0.5 - dist(i + 0.5, j + 0.5, x, y), 0, 1);
      if (o > 0) lineAdd(acc, i + j * w, a * o * 0.5);        // (each spot's dabbed about twice)
    }
  }
}

void lineAdd(float[] acc, int i, float a) {
  a = min(1, a);
  acc[i] += a * (1 - acc[i]);
  if (lineCol != null) {
    lineCol[i * 3] = lineCol[i * 3] * (1 - a) + lineR * a;
    lineCol[i * 3 + 1] = lineCol[i * 3 + 1] * (1 - a) + lineG * a;
    lineCol[i * 3 + 2] = lineCol[i * 3 + 2] * (1 - a) + lineB * a;
  }
}

// v (w x h) blurred: three box blurs r across, along the rows then down the columns (nearly a Gaussian)
float[] boxBlur(float[] v, int w, int h, int r) {
  float[] a = v.clone(), b = new float[v.length];
  for (int pass = 0; pass < 3; pass++) {
    for (int y = 0; y < h; y++) {
      float sum = 0;
      for (int x = -r; x <= r; x++) sum += a[constrain(x, 0, w - 1) + y * w];
      for (int x = 0; x < w; x++) {
        b[x + y * w] = sum / (2 * r + 1);
        sum += a[min(x + r + 1, w - 1) + y * w] - a[max(x - r, 0) + y * w];
      }
    }
    for (int x = 0; x < w; x++) {
      float sum = 0;
      for (int y = -r; y <= r; y++) sum += b[x + constrain(y, 0, h - 1) * w];
      for (int y = 0; y < h; y++) {
        a[x + y * w] = sum / (2 * r + 1);
        sum += b[x + min(y + r + 1, h - 1) * w] - b[x + max(y - r, 0) * w];
      }
    }
  }
  return a;
}

// a blob of paint the shape of piece k, wobbly and spilling over a little - SPLATTER's way with its
// paint (the Splatter tab): its outline is the piece's seen from its middle, at each of BLOB_SIDES
// angles how far out it goes before it stops (so a piece with arms or a hole comes out simpler)
final int BLOB_SIDES = 72;

// "every piece at one angle": its angle, 0 degrees to the right and 90 up, as an angle on the picture
// (whose y goes down)
float fillWay() {
  return -radians(t("wayAngle"));
}

void brushFill(PGraphics g, int k, float alpha) {
  FillPieces P = fillPieces;
  float sx = photo.width / (float) P.w, sy = photo.height / (float) P.h;
  float mcx = P.mx[k], mcy = P.my[k];
  float most = dist(0, 0, P.w, P.h);
  float[] rad = new float[BLOB_SIDES];
  for (int a = 0; a < BLOB_SIDES; a++) {
    float th = TWO_PI * a / BLOB_SIDES, dx = cos(th), dy = sin(th);
    float d = 0;
    while (d < most) {
      float nd = d + 0.5;
      int x = floor(mcx + dx * nd), y = floor(mcy + dy * nd);
      if (inPiece(k, x, y) < 0.5) break;
      d = nd;
    }
    rad[a] = d + 0.5;
  }
  float cx = splatX = mcx * sx, cy = splatY = mcy * sy;
  float spill = 1 + t("blobOver"), wobble = t("blobWobble");
  float seed = random(1000);
  float[] px = new float[BLOB_SIDES], py = new float[BLOB_SIDES];
  float far = 0, mean = 0;
  for (int a = 0; a < BLOB_SIDES; a++) {
    // (smoothed a little round the outline, so its pixel steps don't show)
    float r = (rad[(a + BLOB_SIDES - 1) % BLOB_SIDES] + 2 * rad[a] + rad[(a + 1) % BLOB_SIDES]) / 4;
    float th = TWO_PI * a / BLOB_SIDES;
    float w = 1 + wobble * 0.3 * (noise(seed, cos(th) + 1, sin(th) + 1) - 0.5);    // (round the loop, so it joins up)
    px[a] = cx + cos(th) * r * spill * w * sx;
    py[a] = cy + sin(th) * r * spill * w * sy;
    float rr = dist(cx, cy, px[a], py[a]);
    far = max(far, rr);
    mean += rr / BLOB_SIDES;
  }
  if (mean < 0.5) return;
  loadSplat(mean);                                // the paint (COLOUR), picked up across the piece's size
  Paint p = splatPaint;
  if (!p.textured()) {                            // ("colour variation": once for the whole piece)
    p.c0 = dropColour(p.c0);
    p.c1 = dropColour(p.c1);
  }
  // drawn as a fan from its middle, each corner in its colour
  float axis = t("oneWay") > 0.5 ? fillWay() : random(TWO_PI), ax = cos(axis), ay = sin(axis);
  g.noStroke();
  g.beginShape(TRIANGLES);
  if (p.textured()) {
    g.textureMode(IMAGE);
    g.texture(p.tex);
  }
  splatFrom(cx, cy);
  for (int a = 0; a < BLOB_SIDES; a++) {
    int b = (a + 1) % BLOB_SIDES;
    splatInk(g, brushFillColour(cx, cy, far, ax, ay), alpha);
    splatVertex(g, cx, cy);
    splatInk(g, brushFillColour(px[a], py[a], far, ax, ay), alpha);
    splatVertex(g, px[a], py[a]);
    splatInk(g, brushFillColour(px[b], py[b], far, ax, ay), alpha);
    splatVertex(g, px[b], py[b]);
  }
  g.endShape();
  if (p.textured()) g.noTint();
}

// the paint's colour at (x, y) on the brush's blob: start to end - the middle to the edge (`far` out);
// two colours - one side to the other, across the line (ax, ay)
color brushFillColour(float x, float y, float far, float ax, float ay) {
  Paint p = splatPaint;
  if (p.carry == START_END) return lerpColor(p.c0, p.c1, constrain(dist(x, y, splatX, splatY) / far, 0, 1));
  if (p.carry == TWO) return lerpColor(p.c0, p.c1, constrain(0.5 + 0.5 * ((x - splatX) * ax + (y - splatY) * ay) / far, 0, 1));
  return p.c0;
}
