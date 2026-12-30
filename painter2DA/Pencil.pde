// Pencil: LINES' kinds that grow a little every frame, as if someone were sketching - all but the
// creases (the Lines tab). Each line is put down by the pen, brush or knife (the Nib tab).
//
// A few pencils are on the paper at once, and each moves on by "speed" pixels a frame until its
// line is "line length" long; then it lifts, and (with "passes" above 1) goes down again close to
// where that line began and goes over it again, a little off - the searching, repeated lines of a
// sketch. How each one steers:
//
//   trace the edges   it walks along the edge of the dark parts of the chosen map - where the map
//                     crosses "level" - the way you'd draw round a shape: across the slope of the
//                     map, not down into the dark. Where it drifts off the edge it's turned back
//                     towards it, as tightly as "hold" says
//   flow              postContemp's continuous flow: the map's value where the pencil is gives a
//                     direction (dark 0 degrees, light all the way round), and the pencil keeps
//                     turning towards it - swirls that follow the map's light and dark
//   wander            postContemp's random walk: a new direction to turn towards every so often,
//                     how far round as "wander" says, and pulled along the form as much as
//                     MOVEMENT's "follow the form" says. "broken": now and then it lifts for a bit
//   trace the area's  as "trace the edges", but round the edges of IN AREA's part of the picture (the
//   edges             objects, masses ... picked) instead of a map's. Each line starts somewhere on
//                     those edges that hasn't been drawn yet, so every piece picked gets drawn
//                     round; once they've all been gone round once (and the last lines are done)
//                     the pass is over and it pauses - CARRY ON goes round again. (With IN AREA's
//                     All there are no such edges: it traces the map's)
//
// The pen's line is grainy (paperGrain below; the Nib tab uses it): how much colour it leaves is broken up by a paper grain that stays
// put, so lines going over the same place catch the same grain, and it changes with pressure as
// the hand presses harder and lighter.
// "Hatching" adds groups of short parallel strokes in the dark parts.

ArrayList<Pencil> pencils = new ArrayList<Pencil>();
float[] pencilMap;                 // the chosen map, blurred so the pencils steer smoothly
String pencilMapFor = "";          // which picture and map pencilMap was made from
final float PENCIL_STEP = 2;       // pixels a pencil moves at a time
boolean pencilOnArea;              // tracing the area's edges this frame (they're in pencilArea)
float[] pencilArea;                // the area, 1 in it and 0 out, blurred the same way
String pencilAreaFor = "";
IntList pencilEdge;                // the area's edge: its pixels (in the area's own size) next to one outside
String pencilEdgeFor = "";
int[] pencilEdgeSlot;              // for each of the area's pixels, which of pencilEdge it is (-1: not one)
boolean[] pencilEdgeDone;          // which of them a line has gone past this round
IntList pencilEdgeTodo;            // those that may not have been yet (the done ones are taken out as they're met)
int pencilEdgeLeft;                // how many haven't

void paintPencils(PGraphics g) {
  pencilOnArea = t("kind") == LK_AREA && areaWay() > 0 && areaReady() && areaIn != null;
  smoothPencilMap();
  if (pencilOnArea) findPencilEdge();
  // finished lines go round again, or make way for new ones
  for (int i = pencils.size() - 1; i >= 0; i--) {
    Pencil p = pencils.get(i);
    if (p.nib.kind != nibNow) p.done = true;       // ("draw with" changed: those lines end)
    if (!p.done) continue;
    pencils.remove(i);
    if (p.passesLeft > 0) pencils.add(p.again());
  }
  int want = (int) t("count");
  for (int tries = 0; pencils.size() < want && tries < want; tries++) {
    Pencil p = newPencil();
    if (p != null) pencils.add(p);
  }
  while (pencils.size() > want) pencils.remove(pencils.size() - 1);

  int steps = max(1, round(t("speed") / PENCIL_STEP));
  for (Pencil p : pencils) {
    for (int s = 0; s < steps && !p.done; s++) p.step(g);
  }
  int groups = countFor(t("hatch"));
  for (int k = 0; k < groups; k++) hatchGroup(g);
}

// a new pencil going down, or null if there's nowhere for it this time
Pencil newPencil() {
  int kind = (int) t("kind");
  if (pencilOnArea && t("startAt") != 3) return newEdgePencil();
  float[] s = startPoint();
  if (s == null) return null;
  if (kind == LK_TRACE && t("startAt") != 3) {
    // tracing: it has to start on an edge - try spots until one is
    for (int k = 0; k < 40 && !onEdge(s[0], s[1]); k++) {
      s = startPoint();
      if (s == null) return null;
    }
    if (!onEdge(s[0], s[1])) return null;
  }
  Pencil p = new Pencil(s[0], s[1], 0);
  if (kind == LK_TRACE || kind == LK_AREA) {
    float[] gr = pencilSlope(p.x, p.y);
    p.heading = atan2(gr[0], -gr[1]) + (random(1) < 0.5 ? PI : 0);   // along the edge, either way
  } else if (kind == LK_FLOW) p.heading = flowAngle(p.x, p.y);
  else p.heading = oneAngle ? oneAngleNow() - oneTurnNow() / 2 : random(TWO_PI);     // (MOVEMENT's "one angle": see steer)
  p.firstHeading = p.wanderTo = p.heading;
  p.passesLeft = (int) t("passes") - 1;
  return p;
}

// tracing the area's edges: a line starting at a spot on them that hasn't been drawn yet this
// round (null once they all have)
Pencil newEdgePencil() {
  if (pencilEdge == null || pencilEdgeTodo == null) return null;
  int slot = -1;
  while (pencilEdgeTodo.size() > 0) {
    int r = (int) random(pencilEdgeTodo.size());
    int s = pencilEdgeTodo.get(r);
    if (!pencilEdgeDone[s]) { slot = s; break; }
    pencilEdgeTodo.set(r, pencilEdgeTodo.get(pencilEdgeTodo.size() - 1));      // (done: out of the list)
    pencilEdgeTodo.remove(pencilEdgeTodo.size() - 1);
  }
  if (slot < 0) return null;
  int e = pencilEdge.get(slot);
  float x = (e % areaW + random(1)) * photo.width / areaW, y = (e / areaW + random(1)) * photo.height / areaH;
  markPencilEdge(x, y);
  Pencil p = new Pencil(x, y, 0);
  float[] gr = pencilSlope(x, y);
  p.heading = atan2(gr[0], -gr[1]) + (random(1) < 0.5 ? PI : 0);   // along the edge, either way
  p.firstHeading = p.wanderTo = p.heading;
  p.passesLeft = (int) t("passes") - 1;
  return p;
}

// the area's edge pixels: in the area, with a neighbour that isn't (made again when the area changes)
void findPencilEdge() {
  if (areaFor.equals(pencilEdgeFor) && pencilEdge != null) return;
  IntList e = new IntList();
  int w = areaW, h = areaH;
  for (int j = 0; j < h; j++) {
    for (int i = 0; i < w; i++) {
      int k = i + j * w;
      if (!areaIn[k]) continue;
      if (i == 0 || j == 0 || i == w - 1 || j == h - 1) continue;      // (the picture's own edge isn't one)
      if (!areaIn[k - 1] || !areaIn[k + 1] || !areaIn[k - w] || !areaIn[k + w]) e.append(k);
    }
  }
  pencilEdge = e;
  pencilEdgeFor = areaFor;
  pencilEdgeSlot = new int[w * h];
  java.util.Arrays.fill(pencilEdgeSlot, -1);
  for (int s = 0; s < e.size(); s++) pencilEdgeSlot[e.get(s)] = s;
  newPencilRound();
}

// a new round of the area's edges: none of them drawn yet (CARRY ON, or a new area)
void newPencilRound() {
  if (pencilEdge == null) return;
  int n = pencilEdge.size();
  pencilEdgeDone = new boolean[n];
  pencilEdgeTodo = new IntList(n);
  for (int s = 0; s < n; s++) pencilEdgeTodo.append(s);
  pencilEdgeLeft = n;
}

// a line tracing the area's edges is at (x, y): the edge there's been drawn
void markPencilEdge(float x, float y) {
  if (pencilEdgeDone == null || pencilEdgeSlot.length != areaW * areaH) return;
  int r = max(1, ceil(3.0 * areaW / photo.width));
  int ax = (int) (x * areaW / photo.width), ay = (int) (y * areaH / photo.height);
  for (int j = max(0, ay - r); j <= min(areaH - 1, ay + r); j++) {
    for (int i = max(0, ax - r); i <= min(areaW - 1, ax + r); i++) {
      int s = pencilEdgeSlot[i + j * areaW];
      if (s >= 0 && !pencilEdgeDone[s]) {
        pencilEdgeDone[s] = true;
        pencilEdgeLeft--;
      }
    }
  }
}

// tracing the area's edges, whether they've all been gone round this round and the last lines are done
boolean pencilRoundOver() {
  return pencilEdge != null && pencilEdge.size() > 0 && pencilEdgeLeft <= 0 && pencils.isEmpty();
}

// the level the pencils trace: the map's "level", or halfway across the area's edge
float pencilLevel() {
  return pencilOnArea ? 0.5 : t("level");
}

boolean onEdge(float x, float y) {
  float[] gr = pencilSlope(x, y);
  return abs(edgeAt(x, y) - pencilLevel()) < 0.05 && gr[2] > 0.0004;
}

class Pencil {
  float x, y, heading, firstHeading, x0, y0;
  float turning = 0, seed = random(1000), drawn = 0, len;
  int passesLeft = 0, lost = 0, sinceTurn = 0;
  float wanderTo;
  Nib nib;                         // what puts it down (the Nib tab)
  boolean done = false, straight = false, down = false, gap = false;

  Pencil(float x, float y, float heading) {
    this.x = x0 = x;
    this.y = y0 = y;
    this.heading = wanderTo = heading;
    len = t("length") * random(0.7, 1.15);
    nib = new Nib(x, y, len, true);
  }

  // the same line again: down a little off where it started, the same colour
  Pencil again() {
    float off = 1.5 + t("width") + 6 * t("wobble");
    Pencil p = new Pencil(constrain(x0 + randomGaussian() * off, 0, photo.width - 1),
                          constrain(y0 + randomGaussian() * off, 0, photo.height - 1), 0);
    p.heading = p.firstHeading = firstHeading + (oneAngle && t("kind") == LK_WANDER ? 0 : randomGaussian() * 0.1);
    p.wanderTo = p.heading;
    p.nib.c = nib.c;
    p.nib.alpha = nib.alpha;
    p.passesLeft = passesLeft - 1;
    return p;
  }

  void step(PGraphics g) {
    if (!straight) steer();
    x += cos(heading) * PENCIL_STEP;
    y += sin(heading) * PENCIL_STEP;
    drawn += PENCIL_STEP;
    if (x < 2 || y < 2 || x >= photo.width - 3 || y >= photo.height - 3 || drawn > len) {
      done = true;
      return;
    }
    // the hand: pressing harder and lighter, and lighter still where it goes down and lifts off
    float ends = min(1, min(drawn, len - drawn) / 16 + 0.15);
    float press = lerp(1, 0.25 + 1.1 * noise(seed, drawn * 0.006), t("pressure")) * ends;
    float half = max(0.25, t("width") / 2 * (0.6 + 0.4 * press));
    float nx = -sin(heading), ny = cos(heading);
    if (pencilOnArea && !straight) markPencilEdge(x, y);
    // "broken": now and then a gap starts, and each gap ends after a few steps
    if (!straight) {
      if (gap) gap = random(1) > 0.25;
      else gap = random(1) < t("broken") * 0.06;
    }
    nib.to(g, x, y, nx, ny, half, drawn, down && !gap, 0.35 + 0.65 * min(1, press));
    down = true;
  }

  // which way to go next, for the kind of line, with the hand's wobble on top
  void steer() {
    int kind = (int) t("kind");
    float hold = t("hold");
    if (kind == LK_TRACE || kind == LK_AREA) {
      float m = edgeAt(x, y);
      float[] gr = pencilSlope(x, y);
      if (gr[2] > 0.0004) {
        // along the edge (across the slope), keeping on the way it's going ...
        float ux = gr[0] / gr[2], uy = gr[1] / gr[2];          // uphill: towards the light
        float tx = -uy, ty = ux;
        if (tx * cos(heading) + ty * sin(heading) < 0) { tx = -tx; ty = -ty; }
        // ... and back towards the edge: downhill where it's too light, uphill where too dark
        float pull = constrain((m - pencilLevel()) / 0.08, -1, 1) * (0.3 + 1.5 * hold);
        float target = atan2(ty - uy * pull, tx - ux * pull);
        heading += angleBetween(heading, target) * (0.08 + 0.4 * hold);
      }
      // wandered off into flat or far-off parts: lift
      lost = gr[2] < 0.0004 || abs(m - pencilLevel()) > 0.2 ? lost + 1 : 0;
      if (lost > 40) done = true;
    } else if (kind == LK_FLOW) {
      heading += angleBetween(heading, flowAngle(x, y)) * (0.03 + 0.3 * hold);
    } else if (oneAngle) {
      // MOVEMENT's "one angle": no wandering and no wobble - straight, or turning evenly by its
      // turn over the line's length, from half of it one side of the angle to half the other
      heading += oneTurnNow() * PENCIL_STEP / len;
      return;
    } else {
      // a new direction to turn towards every 20 steps or so ...
      if (++sinceTurn > 20 * random(0.5, 1.5)) {
        wanderTo = heading + random(-PI, PI) * 1.6 * t("wander");
        sinceTurn = 0;
      }
      heading += angleBetween(heading, wanderTo) * 0.08;
      // ... and pulled along the form (whichever way along it is nearer)
      float follow = t("follow");
      if (follow > 0) {
        float[] f = fieldAt(x, y);
        float d = angleBetween(heading, atan2(f[1], f[0]));
        if (abs(d) > HALF_PI) d = angleBetween(heading, atan2(f[1], f[0]) + PI);
        heading += d * 0.2 * follow * f[2];
      }
    }
    // the wobble of a hand: a turning that drifts, so it curves one way then the other
    turning = turning * 0.9 + randomGaussian() * t("wobble") * 0.035;
    heading += turning;
  }
}

// flow: the direction the map gives at (x, y) - dark 0, light all the way round - turned by "turn"
float flowAngle(float x, float y) {
  return pencilAt(x, y) * TWO_PI + radians(t("turn"));
}

// a group of short parallel strokes somewhere darker than "level", closer together, longer and
// more of them the darker it is
void hatchGroup(PGraphics g) {
  float level = t("level");
  float x = 0, y = 0, m = 1;
  for (int k = 0; k < 30 && m >= level; k++) {
    float[] s = startPoint();
    if (s == null) return;
    x = s[0];
    y = s[1];
    m = pencilAt(x, y);
  }
  if (m >= level) return;
  float dark = constrain((level - m) / max(level, 0.05), 0, 1);
  float ang = radians(t("hatchAngle")) + randomGaussian() * 0.08;
  float ca = cos(ang), sa = sin(ang);
  int n = 3 + (int) random(3 + 6 * dark);
  float gap = t("width") * 1.5 + 2 + (1 - dark) * 5;
  float L = (10 + 30 * dark) * random(0.7, 1.2);
  color c = t("one") > 0.5 ? nibInk : systemColour(x, y);
  float a = toolAlpha(x, y);
  for (int k = 0; k < n; k++) {
    float o = (k - n / 2.0) * gap;
    float cx = x - sa * o + ca * randomGaussian() * 2, cy = y + ca * o + sa * randomGaussian() * 2;
    if (pencilAt(cx, cy) >= level) continue;            // the strokes stay in the dark part
    float l = L * random(0.7, 1.1);
    Pencil p = new Pencil(cx - ca * l / 2, cy - sa * l / 2, ang + randomGaussian() * 0.04);
    p.straight = true;
    p.len = p.nib.len = l;
    p.nib.c = c;
    p.nib.alpha = a;
    while (!p.done) p.step(g);
  }
}

// paper grain at (x, y), 0 .. 1 - fixed in place, so every line over a spot catches the same tooth
float paperGrain(float x, float y) {
  float k = t("grain");
  if (k <= 0) return 1;
  float fine = (float) (Math.sin(floor(x) * 12.9898 + floor(y) * 78.233) * 43758.5453);
  fine -= floor(fine);
  float tooth = 0.55 * noise(x * 0.45, y * 0.45, 77) + 0.45 * fine;
  return lerp(1, smoothstep(0.3, 0.7, tooth), k);
}

// the chosen map at (x, y), 0 .. 1, blurred, smooth between pixels - turned over with
// "follow the light parts", so the light parts count as the dark
float pencilAt(float x, float y) {
  float m = sampleSmooth(pencilMap, x, y);
  return t("inv") > 0.5 ? 1 - m : m;
}

// what the tracing pencils go round: the map, or the area (1 in it, 0 out) when it's the area's edges
float edgeAt(float x, float y) {
  return pencilOnArea ? sampleSmooth(pencilArea, x, y) : pencilAt(x, y);
}

// one of these blurred, photo-sized arrays at (x, y), smooth between pixels
float sampleSmooth(float[] a, float x, float y) {
  int w = photo.width, h = photo.height;
  x = constrain(x, 0, w - 1.001);
  y = constrain(y, 0, h - 1.001);
  int i = (int) x, j = (int) y, k = i + j * w;
  float fx = x - i, fy = y - j;
  return lerp(lerp(a[k], a[k + 1], fx), lerp(a[k + w], a[k + w + 1], fx), fy);
}

// which way is uphill (towards the light, or into the area) at (x, y) on what the tracing pencils
// go round, and how steeply: { x, y, steepness }
float[] pencilSlope(float x, float y) {
  float gx = (edgeAt(x + 2, y) - edgeAt(x - 2, y)) / 4, gy = (edgeAt(x, y + 2) - edgeAt(x, y - 2)) / 4;
  return new float[] { gx, gy, sqrt(gx * gx + gy * gy) };
}

// the chosen map, blurred, made again when the map or the picture changes - and the area, the same,
// when the pencils trace its edges
void smoothPencilMap() {
  int w = photo.width, h = photo.height;
  if (pencilOnArea && !(areaFor.equals(pencilAreaFor) && pencilArea != null && pencilArea.length == w * h)) {
    float[] a = new float[w * h];
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) a[x + y * w] = inArea(x, y) ? 1 : 0;
    for (int pass = 0; pass < 2; pass++) {
      boxBlur(a, w, h, 4, true);
      boxBlur(a, w, h, 4, false);
    }
    pencilArea = a;
    pencilAreaFor = areaFor;
  }
  int m = (int) t("map") + 1;                    // the list leaves out "none"
  String key = faceName + " " + m + (m == MAP_ZONE ? " " + zoneKey() : "");     // (the zone: made again when it changes)
  if (key.equals(pencilMapFor) && pencilMap != null) return;
  float[] a = new float[w * h];
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) a[x + y * w] = mapAt(m, x, y);
  for (int pass = 0; pass < 2; pass++) {
    boxBlur(a, w, h, 4, true);
    boxBlur(a, w, h, 4, false);
  }
  pencilMap = a;
  pencilMapFor = key;
}

// a box blur of radius r along the rows (or down the columns), in place
void boxBlur(float[] a, int w, int h, int r, boolean rows) {
  int n = rows ? w : h, lines = rows ? h : w;
  float[] line = new float[n];
  for (int l = 0; l < lines; l++) {
    for (int i = 0; i < n; i++) line[i] = a[rows ? i + l * w : l + i * w];
    float sum = 0;
    for (int i = -r; i <= r; i++) sum += line[constrain(i, 0, n - 1)];
    for (int i = 0; i < n; i++) {
      a[rows ? i + l * w : l + i * w] = sum / (2 * r + 1);
      sum += line[min(i + r + 1, n - 1)] - line[max(i - r, 0)];
    }
  }
}
