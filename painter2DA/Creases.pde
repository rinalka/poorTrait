// LINES' kind "darkest creases" (TEST1's black line, brought back): the very darkest parts of the
// light map - its creases: eyelids, nostrils, the mouth, the hair's curls - as spots a few pixels apart
// along the middle of each crease. Or ("zone boundaries") the lines between the zone's levels (the ZONE
// box, the Zone tab): wherever one level meets another, or the zone meets what's outside it. Then, like the other lines, so many a frame (lines per frame), each
// starting where MOVEMENT's START AT says: it goes to the nearest spot not drawn yet, then on from spot
// to spot, always to the nearest not drawn yet, till it's "length" long. So bit by bit the creases fill
// in, and once every spot's been drawn the tool stops. The colour and opacity are COLOUR's and
// APPLY's, as for the other lines; "follow the form" doesn't come into it - the creases steer.
//
// "lift it between parts": at 0 a line goes straight on to the next crease, however far; turned up, it
// stops at a gap - a long one at first, at 1 any gap over a few pixels - so the parts stay apart.

final float CREASE_STEP = 3;            // the spots' grid (pixels)
float[] creaseX, creaseY;               // the spots, made at a run's first frame (null: not yet)
boolean[] creaseUsed;
int creaseLeft;                         // how many aren't drawn yet
String creaseKey = "";                  // what they were made from: darkest, the area

void resetCreases() {
  creaseX = null;
}

// whether (x, y) is where the spots may be: in the picture, and in IN AREA's area or out of it
boolean creaseInside(float x, float y) {
  if (x < 0 || y < 0 || x >= photo.width || y >= photo.height) return false;
  int a = areaWay();
  return a == 0 || !areaReady() || inArea(x, y) == (a == 1);
}

void paintCreases(PGraphics g) {
  boolean zone = t("creaseSrc") == 1;
  String key = (zone ? "zone " + zoneKey() : nf(t("darkest"), 0, 2)) + " " + areaWay() + " " + System.identityHashCode(areaIn) + " " + photo.width;
  if (creaseX == null || !key.equals(creaseKey)) {
    makeCreases();
    creaseKey = key;
  }
  if (creaseLeft == 0) return;
  int n = countFor(t("rate"));
  if (n == 0) return;
  for (int i = 0; i < n && creaseLeft > 0; i++) creaseLine(g);
}

// the spots: the light map's darkest share (darkest, %) in the area, only along a crease's middle -
// or the zone's boundaries
void makeCreases() {
  if (t("creaseSrc") == 1) {
    keepCreases(zoneCreases(), "zone boundaries");
    return;
  }
  int[] count = new int[256];
  int total = 0;
  float step = CREASE_STEP;
  for (float y = step / 2; y < photo.height; y += step) {
    for (float x = step / 2; x < photo.width; x += step) {
      if (!creaseInside(x, y)) continue;
      count[constrain(round(mapAt(4, x, y) * 255), 0, 255)]++;
      total++;
    }
  }
  creaseX = new float[0];
  creaseY = new float[0];
  creaseUsed = new boolean[0];
  creaseLeft = 0;
  if (total == 0) return;
  // how dark is dark enough: the level under which the darkest share lies
  int cut = 0;
  for (int sum = 0; cut < 255; cut++) {
    sum += count[cut];
    if (sum >= total * t("darkest") / 100) break;
  }
  ArrayList<float[]> spots = new ArrayList<float[]>();
  for (float y = step / 2; y < photo.height; y += step) {
    for (float x = step / 2; x < photo.width; x += step) {
      if (!creaseInside(x, y)) continue;
      float v = mapAt(4, x, y);
      if (v * 255 > cut) continue;
      // darker than either side of it, across or down
      boolean across = v <= mapAt(4, x - 3, y) && v <= mapAt(4, x + 3, y);
      boolean down = v <= mapAt(4, x, y - 3) && v <= mapAt(4, x, y + 3);
      if (across || down) spots.add(new float[] { x + random(-0.7, 0.7), y + random(-0.7, 0.7) });
    }
  }
  keepCreases(spots, "darkest creases");
}

// the zone's boundaries: on the spots' grid, half way between two spots on different levels (or one in
// the zone and one not) - across and down
ArrayList<float[]> zoneCreases() {
  ArrayList<float[]> spots = new ArrayList<float[]>();
  if (!zoneReady()) return spots;
  float step = CREASE_STEP;
  for (float y = step / 2; y < photo.height; y += step) {
    for (float x = step / 2; x < photo.width; x += step) {
      int lv = zoneLevelAt(x, y);
      if (x + step < photo.width && zoneLevelAt(x + step, y) != lv && creaseInside(x + step / 2, y)) {
        spots.add(new float[] { x + step / 2 + random(-0.5, 0.5), y + random(-0.5, 0.5) });
      }
      if (y + step < photo.height && zoneLevelAt(x, y + step) != lv && creaseInside(x, y + step / 2)) {
        spots.add(new float[] { x + random(-0.5, 0.5), y + step / 2 + random(-0.5, 0.5) });
      }
    }
  }
  return spots;
}

// the spots kept, for the lines to go along
void keepCreases(ArrayList<float[]> spots, String what) {
  // fewer of them, farther apart, if there are very many
  while (spots.size() > 6000) {
    ArrayList<float[]> fewer = new ArrayList<float[]>();
    for (int i = 0; i < spots.size(); i += 2) fewer.add(spots.get(i));
    spots = fewer;
  }
  int n = spots.size();
  creaseX = new float[n];
  creaseY = new float[n];
  creaseUsed = new boolean[n];
  creaseLeft = n;
  for (int i = 0; i < n; i++) {
    creaseX[i] = spots.get(i)[0];
    creaseY[i] = spots.get(i)[1];
  }
  println("LINES: " + what + ", " + n + " spots");
}

// the nearest spot to (x, y) not drawn yet, and how far it is squared (-1: none left)
int nearestCrease(float x, float y, float[] far) {
  int best = -1;
  float bd = Float.MAX_VALUE;
  for (int j = 0; j < creaseX.length; j++) {
    if (creaseUsed[j]) continue;
    float dd = sq(creaseX[j] - x) + sq(creaseY[j] - y);
    if (dd < bd) { bd = dd; best = j; }
  }
  far[0] = bd;
  return best;
}

// one line: from START AT's spot to the nearest crease, then on along them
void creaseLine(PGraphics g) {
  float[] s = startPoint();
  if (s == null) return;
  float[] far = new float[1];
  int at = nearestCrease(s[0], s[1], far);
  if (at < 0) return;
  float lift = t("lift");
  float gap = lift <= 0 ? Float.MAX_VALUE : CREASE_STEP * 2 * pow(50, 1 - lift);
  float most = t("length") * random(0.7, 1.3), went = 0;
  FloatList px = new FloatList(), py = new FloatList();
  while (at >= 0) {
    creaseUsed[at] = true;
    creaseLeft--;
    px.append(creaseX[at]);
    py.append(creaseY[at]);
    if (went >= most) break;
    int next = nearestCrease(creaseX[at], creaseY[at], far);
    if (next < 0) break;
    float d = sqrt(far[0]);
    if (d > gap) break;
    went += d;
    at = next;
  }
  int n = px.size();
  if (n < 2) return;              // (a spot on its own: nothing to draw along)
  // a smooth line, each spot pulled a little towards its neighbours when they're close ...
  float near = CREASE_STEP * 4;
  float[] sx = new float[n], sy = new float[n];
  for (int k = 0; k < n; k++) {
    int a = max(0, k - 1), b = min(n - 1, k + 1);
    float x = px.get(k), y = py.get(k);
    if (dist(px.get(a), py.get(a), x, y) < near && dist(px.get(b), py.get(b), x, y) < near) {
      x = (px.get(a) + 2 * x + px.get(b)) / 4;
      y = (py.get(a) + 2 * y + py.get(b)) / 4;
    }
    sx[k] = x;
    sy[k] = y;
  }
  // ... gone along a couple of pixels at a time by the pen, brush or knife (the Nib tab)
  FloatList lx = new FloatList(), ly = new FloatList();
  lx.append(sx[0]);
  ly.append(sy[0]);
  float total = 0;
  for (int k = 1; k < n; k++) {
    float d = dist(sx[k - 1], sy[k - 1], sx[k], sy[k]);
    int m = max(1, ceil(d / 2));
    for (int q = 1; q <= m; q++) {
      lx.append(lerp(sx[k - 1], sx[k], q / (float) m));
      ly.append(lerp(sy[k - 1], sy[k], q / (float) m));
    }
    total += d;
  }
  Nib nib = new Nib(sx[0], sy[0], total, false);
  int m = lx.size();
  float gone = 0;
  for (int k = 0; k < m; k++) {
    int a = max(0, k - 1), b = min(m - 1, k + 1);
    float dx = lx.get(b) - lx.get(a), dy = ly.get(b) - ly.get(a), d = max(0.001, sqrt(dx * dx + dy * dy));
    if (k > 0) gone += dist(lx.get(k - 1), ly.get(k - 1), lx.get(k), ly.get(k));
    nib.to(g, lx.get(k), ly.get(k), -dy / d, dx / d, t("width") / 2, gone, k > 0, 1);
  }
}
