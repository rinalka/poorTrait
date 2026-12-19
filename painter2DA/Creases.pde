// LINES' path "creases" (TEST1's black line, brought back): the very darkest parts of the light map - its
// creases: eyelids, nostrils, the mouth, the hair's curls - as spots a few pixels apart along the middle
// of each crease. Or ("zone boundaries") the lines between the zone's levels (the ZONE box, the Zone
// tab): wherever one level meets another, or the zone meets what's outside it. Each line starts where
// MOVEMENT's START AT says: it goes to the nearest spot not drawn yet, then on from spot to spot, always
// to the nearest not drawn yet, till it's "length" long - and the pen goes along it (the Lines tab). So
// bit by bit the creases fill in, and once every spot's been drawn the slot stops. Each slot has its own.
//
// "lift it between parts": at 0 a line goes straight on to the next crease, however far; turned up, it
// stops at a gap - a long one at first, at 1 any gap over a few pixels - so the parts stay apart.

final float CREASE_STEP = 3;            // the spots' grid (pixels)

// a slot's spots
class CreaseSpots {
  float[] x, y;                         // (null: not made yet)
  boolean[] used;
  int left;                             // how many aren't drawn yet
  String key = "";                      // what they were made from: darkest, the zone, the area
}

// whether (x, y) is where the spots may be: in the picture, and in IN AREA's area or out of it
boolean creaseInside(float x, float y) {
  if (x < 0 || y < 0 || x >= photo.width || y >= photo.height) return false;
  int a = areaWay();
  return a == 0 || !areaReady() || inArea(x, y) == (a == 1);
}

// the slot's spots, made again if what they're made from has changed
void creasesReady(CreaseSpots cs) {
  boolean zone = t("creaseSrc") == 1;
  String key = (zone ? "zone " + zoneKey() : nf(t("darkest"), 0, 2)) + " " + areaWay() + " " + System.identityHashCode(areaIn) + " " + photo.width;
  if (cs.x != null && key.equals(cs.key)) return;
  makeCreases(cs);
  cs.key = key;
}

// the spots: the light map's darkest share (darkest, %) in the area, only along a crease's middle -
// or the zone's boundaries
void makeCreases(CreaseSpots cs) {
  if (t("creaseSrc") == 1) {
    keepCreases(cs, zoneCreases(), "zone boundaries");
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
  cs.x = new float[0];
  cs.y = new float[0];
  cs.used = new boolean[0];
  cs.left = 0;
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
  keepCreases(cs, spots, "darkest creases");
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
void keepCreases(CreaseSpots cs, ArrayList<float[]> spots, String what) {
  // fewer of them, farther apart, if there are very many
  while (spots.size() > 6000) {
    ArrayList<float[]> fewer = new ArrayList<float[]>();
    for (int i = 0; i < spots.size(); i += 2) fewer.add(spots.get(i));
    spots = fewer;
  }
  int n = spots.size();
  cs.x = new float[n];
  cs.y = new float[n];
  cs.used = new boolean[n];
  cs.left = n;
  for (int i = 0; i < n; i++) {
    cs.x[i] = spots.get(i)[0];
    cs.y[i] = spots.get(i)[1];
  }
  println("LINES " + tool + ": " + what + ", " + n + " spots");
}

// the nearest spot to (x, y) not drawn yet, and how far it is squared (-1: none left)
int nearestCrease(CreaseSpots cs, float x, float y, float[] far) {
  int best = -1;
  float bd = Float.MAX_VALUE;
  for (int j = 0; j < cs.x.length; j++) {
    if (cs.used[j]) continue;
    float dd = sq(cs.x[j] - x) + sq(cs.y[j] - y);
    if (dd < bd) { bd = dd; best = j; }
  }
  far[0] = bd;
  return best;
}

// one line's way: from START AT's spot to the nearest crease, then on along them - smoothed (each
// spot pulled a little towards its neighbours when they're close) and laid out a point every
// LINE_STEP, for the pen to go along. null: no spots left, or nowhere to start
float[][] creaseChain(CreaseSpots cs) {
  if (cs.x == null || cs.left == 0) return null;
  float[] s = startPoint();
  if (s == null) return null;
  float[] far = new float[1];
  int at = nearestCrease(cs, s[0], s[1], far);
  if (at < 0) return null;
  float lift = t("lift");
  float gap = lift <= 0 ? Float.MAX_VALUE : CREASE_STEP * 2 * pow(50, 1 - lift);
  float most = t("length") * random(0.7, 1.3), went = 0;
  FloatList px = new FloatList(), py = new FloatList();
  while (at >= 0) {
    cs.used[at] = true;
    cs.left--;
    px.append(cs.x[at]);
    py.append(cs.y[at]);
    if (went >= most) break;
    int next = nearestCrease(cs, cs.x[at], cs.y[at], far);
    if (next < 0) break;
    float d = sqrt(far[0]);
    if (d > gap) break;
    went += d;
    at = next;
  }
  int n = px.size();
  if (n < 2) return null;
  float near = CREASE_STEP * 4;
  FloatList sx = new FloatList(), sy = new FloatList();
  for (int k = 0; k < n; k++) {
    int a = max(0, k - 1), b = min(n - 1, k + 1);
    float x = px.get(k), y = py.get(k);
    if (dist(px.get(a), py.get(a), x, y) < near && dist(px.get(b), py.get(b), x, y) < near) {
      x = (px.get(a) + 2 * x + px.get(b)) / 4;
      y = (py.get(a) + 2 * y + py.get(b)) / 4;
    }
    sx.append(x);
    sy.append(y);
  }
  resampleInto(sx, sy, LINE_STEP);
  if (sx.size() < 2) return null;
  return new float[][] { sx.array(), sy.array() };
}
