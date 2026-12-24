// Drawing: the photo turned into a line drawing - the panel's LINE DRAWING tool.
//
// The lines are found once for the picture, in the photo itself (no maps needed):
//   - the photo in grey, stretched so its darkest and lightest parts go from black to white
//   - blurred a little and a little more ("line size": how fine or broad the lines it finds are);
//     the first take away from the second leaves the thin dark lines and the dark side of every
//     edge - an eyelid, the line of the lips, a curl, a fold, the edge of a face against the wall
//   - kept where that's dark enough ("how much detail": more lets fainter lines in), and where
//     it's fainter but carries on a line that is
//   - thinned to lines one pixel wide, and those followed into strokes, end to end
//   - strokes shorter than "leave out lines under" left out, the rest smoothed ("smoothness")
// The strokes are then drawn one after another, from the longest, each time going on to the
// nearest one not drawn yet - by a pen, "speed" pixels a frame, with the hand's wobble and
// pressure as OUTLINE's (the Outline tab). The darker a line is in the photo, the thicker it's drawn
// ("darker lines thicker"), and each one thins at its ends. It draws only in its IN AREA.
// The colour is COLOUR's "one colour" (on to start with: a dark ink), or picked up where each stroke
// starts. "passes" draws it all again, a little off; "start again when done" keeps on going.

float[] drawX, drawY;              // every stroke, one after another, a point every 2 pixels
int[] drawFirst, drawLast;         // for each point, the first and last points of its stroke
float[] drawStrength;              // how dark the line is, at the working size below
int drawW, drawH;
float drawK = 1;                   // working size / photo size
String drawFor = "";               // which picture and settings it was found for
float drawAt = 0;
int drawPass = 0;
float drawSeed, drawAlpha, drawOffX, drawOffY;
color drawColour;
boolean drawDown = false;
boolean drawRestart = true;
float dpax, dpay, dpbx, dpby;
final float DRAW_STEP = 2;

void resetDrawing() {
  drawAt = 0;
  drawPass = 0;
  drawDown = false;
  drawNewPass();
}

// the lines found again if the picture or the settings that find them have changed
void drawingPlanned() {
  String key = faceName + " " + nf(t("scale"), 0, 2) + " " + nf(t("detail"), 0, 3) + " " + round(t("shortest")) + " " + nf(t("smooth"), 0, 2);
  if (!key.equals(drawFor)) {
    drawFor = key;
    planDrawing(photo);
    drawRestart = true;
  }
}

void paintDrawing(PGraphics g) {
  drawingPlanned();
  if (drawRestart) {
    drawRestart = false;
    resetDrawing();
  }
  if (drawX == null || drawX.length < 2) return;
  if (drawPass >= (int) t("passes")) {
    if (t("loop") < 0.5) return;            // finished
    resetDrawing();
  }
  g.noStroke();
  g.beginShape(TRIANGLES);
  int steps = max(1, round(t("speed") / DRAW_STEP));
  for (int s = 0; s < steps; s++) {
    if (!drawStep(g)) {
      drawPass++;
      drawAt = 0;
      drawDown = false;
      if (drawPass >= (int) t("passes")) break;
      drawNewPass();
    }
  }
  g.endShape();
}

boolean drawingOver() {
  return drawX != null && drawX.length >= 2 && t("loop") < 0.5 && drawPass >= (int) t("passes");
}

// a new pass: a new wobble, a little off the last
void drawNewPass() {
  drawSeed = random(1000);
  float off = drawPass == 0 ? 0 : 1 + 2.5 * t("wobble");
  drawOffX = randomGaussian() * off;
  drawOffY = randomGaussian() * off;
}

// how dark the photo's line is at (x, y): about 1 where it's only just dark enough to be a line
float drawStrengthAt(float x, float y) {
  if (drawStrength == null) return 1;
  int mx = constrain(round(x * drawK), 0, drawW - 1), my = constrain(round(y * drawK), 0, drawH - 1);
  return drawStrength[mx + my * drawW];
}

// one step of the pen; false once it's got to the end of the last stroke
boolean drawStep(PGraphics g) {
  int n = drawX.length;
  int i = (int) drawAt;
  if (i >= n - 1) return false;
  drawAt += 1;
  float x = drawX[i], y = drawY[i];
  int first = drawFirst[i], last = drawLast[i];
  int j = i < last ? i + 1 : max(first, i - 1);
  float dx = (drawX[j] - x) * (j > i ? 1 : -1), dy = (drawY[j] - y) * (j > i ? 1 : -1);
  float d = max(0.001, sqrt(dx * dx + dy * dy));
  float nx = -dy / d, ny = dx / d;
  // only in its IN AREA: outside it the pen lifts
  int a = areaWay();
  if (a != 0 && areaReady() && inArea(x, y) != (a == 1)) {
    drawDown = false;
    return true;
  }
  if (!drawDown) {                         // the pen going down: the colour for this stroke
    drawColour = t("one") > 0.5 ? panel.colour("draw_ink") : systemColour(x, y);
    drawAlpha = toolAlpha(x, y);
  }
  float wob = t("wobble") * 5 * (noise(drawSeed, i * 0.015) - 0.5) * 2;
  x += nx * wob + drawOffX;
  y += ny * wob + drawOffY;
  float press = lerp(1, 0.4 + 1.0 * noise(drawSeed + 50, i * 0.01), t("pressure"));
  float ends = min(1, min(i - first, last - i) / 6.0 + 0.25);
  float dark = lerp(1, constrain(0.35 + 0.4 * drawStrengthAt(drawX[i], drawY[i]), 0.5, 2.2), t("weight"));
  float half = max(0.25, t("width") / 2 * press * ends * dark);
  float ax = x + nx * half, ay = y + ny * half, bx = x - nx * half, by = y - ny * half;
  if (drawDown) {
    g.fill(drawColour, drawAlpha);
    g.vertex(dpax, dpay); g.vertex(dpbx, dpby); g.vertex(ax, ay);
    g.vertex(dpbx, dpby); g.vertex(bx, by); g.vertex(ax, ay);
    markCount++;
  }
  drawDown = i < last;                     // at the end of a stroke the pen lifts
  dpax = ax; dpay = ay; dpbx = bx; dpby = by;
  return true;
}


// ---------------------------------------------------------------- finding the lines

void planDrawing(PImage src) {
  int t0 = millis();
  int W = src.width, H = src.height;
  drawK = min(1, 1000.0 / max(W, H));
  int w = max(8, round(W * drawK)), h = max(8, round(H * drawK));
  PImage s = src.copy();
  if (w != W || h != H) s.resize(w, h);
  s.loadPixels();
  float[] grey = new float[w * h];
  int[] hist = new int[256];
  for (int i = 0; i < w * h; i++) {
    int c = s.pixels[i];
    grey[i] = (0.299 * (c >> 16 & 255) + 0.587 * (c >> 8 & 255) + 0.114 * (c & 255)) / 255;
    hist[constrain(round(grey[i] * 255), 0, 255)]++;
  }
  // stretched: the darkest and lightest 1% to black and white
  int lo = 0, hi = 255, cnt = 0;
  while (lo < 255 && (cnt += hist[lo]) < w * h / 100) lo++;
  cnt = 0;
  while (hi > 0 && (cnt += hist[hi]) < w * h / 100) hi--;
  float span = max(0.1, (hi - lo) / 255.0), base = lo / 255.0;
  for (int i = 0; i < w * h; i++) grey[i] = constrain((grey[i] - base) / span, 0, 1);

  float sig = t("scale") * max(w, h) / 700.0;
  float[] fine = gaussianBlur(grey, w, h, sig), broad = gaussianBlur(grey, w, h, sig * 1.6);
  float thr = lerp(0.05, 0.006, t("detail"));
  boolean[] ink = new boolean[w * h], faint = new boolean[w * h];
  drawStrength = new float[w * h];
  IntList grow = new IntList();
  for (int y = 1; y < h - 1; y++) for (int x = 1; x < w - 1; x++) {
    int i = x + y * w;
    float d = broad[i] - fine[i];            // darker than round about
    drawStrength[i] = d / thr;
    faint[i] = d > thr * 0.4;
    if (d > thr) { ink[i] = true; grow.append(i); }
  }
  // the fainter parts kept where they carry a line on from one dark enough
  while (grow.size() > 0) {
    int i = grow.remove(grow.size() - 1);
    for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) {
      int q = i + dx + dy * w;
      if (faint[q] && !ink[q]) { ink[q] = true; grow.append(q); }
    }
  }
  drawW = w;
  drawH = h;
  thinLines(ink, w, h);

  // followed into strokes: from the ends first, then whatever goes round
  int[] dx8 = { 1, 0, -1, 0, 1, -1, -1, 1 }, dy8 = { 0, 1, 0, -1, 1, 1, -1, -1 };   // (straight on first)
  boolean[] done = new boolean[w * h];
  ArrayList<OutlinePart> parts = new ArrayList<OutlinePart>();
  float shortest = t("shortest") * drawK;
  for (int pass = 0; pass < 2; pass++) {
    for (int i = 0; i < w * h; i++) {
      if (!ink[i] || done[i]) continue;
      if (pass == 0 && inkAround(ink, i, w) != 1) continue;
      OutlinePart p = new OutlinePart();
      int cur = i, steps = 0;
      while (true) {
        done[cur] = true;
        if (steps % 2 == 0) {                // (every other pixel: the curve smooths the rest)
          p.x.append((cur % w + 0.5) / drawK);
          p.y.append((cur / w + 0.5) / drawK);
        }
        steps++;
        int next = -1;
        for (int k = 0; k < 8 && next < 0; k++) {
          int q = cur + dx8[k] + dy8[k] * w;
          if (ink[q] && !done[q]) next = q;
        }
        if (next < 0) break;
        cur = next;
      }
      if (p.size() == 0 || p.x.get(p.size() - 1) != (cur % w + 0.5) / drawK) {
        p.x.append((cur % w + 0.5) / drawK);
        p.y.append((cur / w + 0.5) / drawK);
      }
      // (back next to where it started: it goes round)
      if (pass == 1 && abs(cur % w - i % w) <= 1 && abs(cur / w - i / w) <= 1 && steps > 6) p.closed = true;
      if (steps < max(3, shortest)) continue;
      parts.add(p);
    }
  }

  ArrayList<OutlinePart> smooth = new ArrayList<OutlinePart>();
  for (OutlinePart p : parts) {
    OutlinePart sm = p.size() >= 2 ? smoothPart(p) : p;
    if (sm.size() >= 2) smooth.add(sm);
  }
  int count = smooth.size();
  ArrayList<FloatList[]> strokes = new ArrayList<FloatList[]>();
  joinParts(smooth, strokes, false);
  FloatList lx = new FloatList(), ly = new FloatList();
  IntList firsts = new IntList(), lasts = new IntList();
  for (FloatList[] st : strokes) {
    resampleInto(st[0], st[1], DRAW_STEP);
    if (st[0].size() < 2) continue;
    int a = lx.size(), b = a + st[0].size() - 1;
    for (int q = a; q <= b; q++) { firsts.append(a); lasts.append(b); }
    lx.append(st[0].array());
    ly.append(st[1].array());
  }
  drawX = lx.array();
  drawY = ly.array();
  drawFirst = firsts.array();
  drawLast = lasts.array();
  println("line drawing: " + count + " lines, " + round(drawX.length * DRAW_STEP) + " pixels of line (" + (millis() - t0) + " ms)");
}

// how many of the 8 pixels round pixel i are lines
int inkAround(boolean[] ink, int i, int w) {
  int n = 0;
  for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) if ((dx != 0 || dy != 0) && ink[i + dx + dy * w]) n++;
  return n;
}

// the picture blurred, sideways then up and down, by a bell curve `sigma` pixels wide
float[] gaussianBlur(float[] src, int w, int h, float sigma) {
  int r = max(1, ceil(sigma * 3));
  float[] k = new float[2 * r + 1];
  float sum = 0;
  for (int i = -r; i <= r; i++) sum += k[i + r] = exp(-i * i / (2 * sigma * sigma));
  for (int i = 0; i < k.length; i++) k[i] /= sum;
  float[] tmp = new float[w * h], out = new float[w * h];
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
    float v = 0;
    for (int i = -r; i <= r; i++) v += k[i + r] * src[constrain(x + i, 0, w - 1) + y * w];
    tmp[x + y * w] = v;
  }
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
    float v = 0;
    for (int i = -r; i <= r; i++) v += k[i + r] * tmp[x + constrain(y + i, 0, h - 1) * w];
    out[x + y * w] = v;
  }
  return out;
}

// the lines worn down to one pixel wide, keeping their ends and how they join (Zhang and Suen's
// way: pixels taken off the edges, two sides at a time, till nothing more can go)
void thinLines(boolean[] ink, int w, int h) {
  IntList gone = new IntList();
  boolean changed = true;
  while (changed) {
    changed = false;
    for (int step = 0; step < 2; step++) {
      gone.clear();
      for (int y = 1; y < h - 1; y++) for (int x = 1; x < w - 1; x++) {
        int i = x + y * w;
        if (!ink[i]) continue;
        boolean p2 = ink[i - w], p3 = ink[i - w + 1], p4 = ink[i + 1], p5 = ink[i + w + 1];
        boolean p6 = ink[i + w], p7 = ink[i + w - 1], p8 = ink[i - 1], p9 = ink[i - w - 1];
        int b = (p2?1:0) + (p3?1:0) + (p4?1:0) + (p5?1:0) + (p6?1:0) + (p7?1:0) + (p8?1:0) + (p9?1:0);
        if (b < 2 || b > 6) continue;
        int a = (!p2&&p3?1:0) + (!p3&&p4?1:0) + (!p4&&p5?1:0) + (!p5&&p6?1:0) + (!p6&&p7?1:0) + (!p7&&p8?1:0) + (!p8&&p9?1:0) + (!p9&&p2?1:0);
        if (a != 1) continue;
        if (step == 0 ? (p2 && p4 && p6) || (p4 && p6 && p8) : (p2 && p4 && p8) || (p2 && p6 && p8)) continue;
        gone.append(i);
      }
      for (int i = 0; i < gone.size(); i++) ink[gone.get(i)] = false;
      if (gone.size() > 0) changed = true;
    }
  }
}
