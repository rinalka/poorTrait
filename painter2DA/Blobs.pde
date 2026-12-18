// Blobs: the small pieces the masses (SETUP 2, the Masses tab) are made from - the photo is first cut
// into blobs ("blobs" on SETUP 2's slider), then neighbouring blobs close in colour are joined into the
// masses' regions. These are the blobs, before the joining (MassResult's blobOf).
//
// VIEW's "blobs" shows them: each blob in a colour of its own, with a dark line round it, so it's
// easy to see where one ends and the next starts.
//
// SPLATTER's "fill a blob": instead of a cluster of drops, each splat is one blob of paint the shape
// of a blob - every blob once, in a shuffled order (those IN AREA allows, by their middles), then it
// stops till RUN or CARRY ON (as START AT's grid does). Its outline is the blob's, seen from its middle:
// at each of BLOB_SIDES angles, how far out the blob goes before it stops (so a blob with arms or a
// hole comes out a little simpler - it mainly takes its shape), wobbling a little ("wobbly edge"),
// and reaching a little past it ("spill past the blob"). The paint is COLOUR's, as the splatter's clusters' is:
//   one colour     the colour picked up, all over
//   start to end   from the middle to the edge
//   two colours    one side of the blob to the other
//   chunk / copy   the picture round where it was picked up / under the blob
// Its thickness (the Impasto tab, APPLY's "thickness") is a ridge round the edge, lower in the middle
// ("lower in the middle": 0 flat, 1 nothing in the middle).

final int BLOB_SIDES = 72;
MassResult blobsFor;               // what the blob data below was made from
float[] blobCX, blobCY;            // each blob's middle, in the masses' pixels (one of its own pixels)
java.util.HashMap<Integer, float[]> blobOutlines = new java.util.HashMap<Integer, float[]>();
PImage blobsImg;                   // VIEW's "blobs"

// the blob data for the masses now; false if there are none yet
boolean blobsReady() {
  MassResult r = massShown;
  if (r == null || r.blobOf == null) return false;
  if (r == blobsFor) return true;
  int n = 0;
  for (int k : r.blobOf) n = max(n, k + 1);
  // each blob's middle: the pixel of its own nearest its average place (so it's inside it)
  double[] sx = new double[n], sy = new double[n];
  int[] count = new int[n];
  for (int i = 0; i < r.blobOf.length; i++) {
    int k = r.blobOf[i];
    sx[k] += i % r.w;
    sy[k] += i / r.w;
    count[k]++;
  }
  float[] best = new float[n];
  java.util.Arrays.fill(best, Float.MAX_VALUE);
  blobCX = new float[n];
  blobCY = new float[n];
  for (int i = 0; i < r.blobOf.length; i++) {
    int k = r.blobOf[i];
    float x = i % r.w, y = i / r.w;
    float d = sq((float) (x - sx[k] / count[k])) + sq((float) (y - sy[k] / count[k]));
    if (d < best[k]) {
      best[k] = d;
      blobCX[k] = x + 0.5;
      blobCY[k] = y + 0.5;
    }
  }
  blobOutlines.clear();
  blobsImg = null;
  blobsFor = r;
  return true;
}

// the blob at (x, y) on the photo, or -1
int blobAt(float x, float y) {
  if (!blobsReady()) return -1;
  MassResult r = blobsFor;
  int mx = constrain((int) (x * r.w / photo.width), 0, r.w - 1), my = constrain((int) (y * r.h / photo.height), 0, r.h - 1);
  return r.blobOf[mx + my * r.w];
}

// blob k's outline, in the photo's pixels: its middle (x, y), then how far it reaches at each of
// BLOB_SIDES angles (from straight right, going round clockwise on the screen)
float[] blobOutline(int k) {
  float[] o = blobOutlines.get(k);
  if (o != null) return o;
  MassResult r = blobsFor;
  float cx = blobCX[k], cy = blobCY[k];
  float most = dist(0, 0, r.w, r.h);
  float[] rad = new float[BLOB_SIDES];
  for (int a = 0; a < BLOB_SIDES; a++) {
    float th = TWO_PI * a / BLOB_SIDES, dx = cos(th), dy = sin(th);
    float d = 0;
    // out from the middle, half a pixel at a time, till it's off the blob
    while (d < most) {
      float nd = d + 0.5;
      int x = floor(cx + dx * nd), y = floor(cy + dy * nd);
      if (x < 0 || y < 0 || x >= r.w || y >= r.h || r.blobOf[x + y * r.w] != k) break;
      d = nd;
    }
    rad[a] = d + 0.5;
  }
  // smoothed a little round the outline, so its pixel steps don't show
  o = new float[2 + BLOB_SIDES];
  float sc = photo.width / (float) r.w;
  o[0] = cx * sc;
  o[1] = cy * photo.height / r.h;
  for (int a = 0; a < BLOB_SIDES; a++) {
    float s = rad[(a + BLOB_SIDES - 1) % BLOB_SIDES] + 2 * rad[a] + rad[(a + 1) % BLOB_SIDES];
    o[2 + a] = s / 4 * sc;
  }
  blobOutlines.put(k, o);
  return o;
}

// VIEW's "blobs": each blob a colour of its own (the same each time), with a dark line round it
PImage blobsPicture() {
  if (!blobsReady()) return null;
  if (blobsImg != null) return blobsImg;
  MassResult r = blobsFor;
  PImage img = createImage(r.w, r.h, RGB);
  img.loadPixels();
  for (int i = 0; i < r.blobOf.length; i++) {
    int k = r.blobOf[i], x = i % r.w, y = i / r.w;
    boolean edge = (x + 1 < r.w && r.blobOf[i + 1] != k) || (y + 1 < r.h && r.blobOf[i + r.w] != k);
    if (edge) {
      img.pixels[i] = 0xFF1E1E1E;
      continue;
    }
    // (a hue for each blob from its number, spread round by the golden angle so neighbours differ)
    float h = (k * 0.618034f) % 1;
    img.pixels[i] = java.awt.Color.HSBtoRGB(h, 0.35 + 0.25 * ((k * 7) % 3) / 2.0, 0.8 + 0.15 * ((k * 5) % 2)) | 0xFF000000;
  }
  img.updatePixels();
  blobsImg = img;
  return img;
}

// ---------------------------------------------------------------- SPLATTER's "fill a blob"
IntList blobOrder = new IntList();
int blobNext = 0;
MassResult blobOrderFor;

void restartBlobs() {
  blobNext = 0;
  blobOrderFor = null;      // (shuffled again too)
}

// the next blob, in the shuffled order, that IN AREA allows; -1 once every one's had its splat
int nextBlob() {
  MassResult r = blobsFor;
  int n = blobCX.length;
  if (r != blobOrderFor) {
    blobOrder.clear();
    for (int k = 0; k < n; k++) blobOrder.append(k);
    blobOrder.shuffle(this);
    blobNext = 0;
    blobOrderFor = r;
  }
  int a = areaWay();
  boolean areaOn = a > 0 && areaReady();
  while (blobNext < n) {
    int k = blobOrder.get(blobNext++);
    float x = blobCX[k] * photo.width / r.w, y = blobCY[k] * photo.height / r.h;
    if (blobCX[k] == 0 && blobCY[k] == 0) continue;            // (a number with no pixels)
    if (areaOn && inArea(x, y) != (a == 1)) continue;
    return k;
  }
  if (blobNext == n) {
    println("splatter: every blob has its splat - RUN or CARRY ON starts again");
    blobNext = n + 1;
  }
  return -1;
}

void blobSplat(PGraphics g) {
  if (!blobsReady()) return;
  int k = nextBlob();
  if (k < 0) return;
  float[] o = blobOutline(k);
  float cx = splatX = o[0], cy = splatY = o[1];
  float mean = 0;
  for (int a = 0; a < BLOB_SIDES; a++) mean += o[2 + a] / BLOB_SIDES;
  if (mean < 0.5) return;
  float alpha = toolAlpha(cx, cy);
  loadSplat(mean);                                // the paint (COLOUR), picked up across the blob's size
  Paint p = splatPaint;
  if (!p.textured()) {                            // ("drop colour variation": once for the whole blob)
    p.c0 = dropColour(p.c0);
    p.c1 = dropColour(p.c1);
  }

  // its outline: the blob's, a little wobbly and spilling over
  float spill = 1 + t("blobOver"), wobble = t("blobWobble");
  float seed = random(1000);
  float[] px = new float[BLOB_SIDES], py = new float[BLOB_SIDES];
  float far = 0;
  for (int a = 0; a < BLOB_SIDES; a++) {
    float th = TWO_PI * a / BLOB_SIDES;
    float w = 1 + wobble * 0.3 * (noise(seed, cos(th) + 1, sin(th) + 1) - 0.5);    // (round the loop, so it joins up)
    float r = o[2 + a] * spill * w;
    px[a] = cx + cos(th) * r;
    py[a] = cy + sin(th) * r;
    far = max(far, r);
  }

  // drawn as a fan from its middle, each corner in its colour
  float axis = random(TWO_PI), ax = cos(axis), ay = sin(axis);
  g.noStroke();
  g.beginShape(TRIANGLES);
  if (p.textured()) {
    g.textureMode(IMAGE);
    g.texture(p.tex);
  }
  splatFrom(cx, cy);
  for (int a = 0; a < BLOB_SIDES; a++) {
    int b = (a + 1) % BLOB_SIDES;
    splatInk(g, blobColour(cx, cy, far, ax, ay), alpha);
    splatVertex(g, cx, cy);
    splatInk(g, blobColour(px[a], py[a], far, ax, ay), alpha);
    splatVertex(g, px[a], py[a]);
    splatInk(g, blobColour(px[b], py[b], far, ax, ay), alpha);
    splatVertex(g, px[b], py[b]);
  }
  g.endShape();
  if (p.textured()) g.noTint();

  // its thickness: a ridge round the edge, lower in the middle
  if (shaping) shapeBlob(px, py, 1 - t("blobDip"), 1, alpha);
}

// the paint's colour at (x, y) on the blob: start to end - the middle to the edge (`far` out); two
// colours - one side to the other, across the line (ax, ay)
color blobColour(float x, float y, float far, float ax, float ay) {
  Paint p = splatPaint;
  if (p.carry == START_END) return lerpColor(p.c0, p.c1, constrain(dist(x, y, splatX, splatY) / far, 0, 1));
  if (p.carry == TWO) return lerpColor(p.c0, p.c1, constrain(0.5 + 0.5 * ((x - splatX) * ax + (y - splatY) * ay) / far, 0, 1));
  return p.c0;
}
