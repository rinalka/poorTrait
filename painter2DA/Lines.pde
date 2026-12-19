// LINES: the line tools as one family - four slots, A to D (TOOLS' lineA .. lineD), any of them on at
// once, each with its own settings: a pen (its box in column 2), a path (MOVEMENT) and its COLOUR and
// APPLY, like any tool.
//
// The pen is the same whatever the path: a line "width" wide that presses harder and lighter
// ("width changes"), thinner where it goes down and lifts off, with a hand's "wobble", skips
// ("broken"), "passes" over each line (going down again a little off where it began), and a paper
// "grain" that stays put, so lines over the same place catch the same tooth (0: ink, solid).
//
// The path is the way each line goes (MOVEMENT's PATH):
//   wander        a random walk whose turning drifts, so it curves one way then the other ("wander"),
//                 pulled along the form as much as "follow the form" says (around it, across ...)
//   trace edges   along the edge of the dark parts of a map - where it crosses "level" - the way you'd
//                 draw round a shape; turned back to the edge as tightly as "how tightly it steers"
//   flow          postContemp's continuous flow: a picture's value where the line is gives a direction
//                 (0 to 360 degrees, plus "turn"), and the line keeps adding a push that way to the way
//                 it's going, as hard as "how hard it turns" says (the Flow tab)
//   creases       from spot to spot along the light map's darkest creases, or the boundaries between
//                 the zone's levels, always to the nearest not drawn yet (the Creases tab)
//   outline       SETUP 3's outline, part by part, the pen lifting between parts - or one unbroken line
//                 (the Outline tab)
//   hatch         groups of short parallel strokes where the map is darker than "level"
// HOW MUCH: so many lines at once, each going on "speed" pixels a frame till it's "length" long (the
// outline: one pen going round it; hatch: so many groups a frame, each drawn at once).
//
// Each line is one colour, picked where it starts (COLOUR) - or COLOUR's "one colour", or ("colour
// changes along the line") picked up again as it goes (ColourAlong, the Flow tab).

final int PATH_WANDER = 0, PATH_TRACE = 1, PATH_FLOW = 2, PATH_CREASES = 3, PATH_OUTLINE = 4, PATH_HATCH = 5;
String[] pathNames = { "wander", "trace edges", "flow", "creases", "outline", "hatch" };
final float LINE_STEP = 2;          // pixels a line moves at a time
final int FIRST_LINE = 3, LINE_SLOTS = 4;     // lineA .. lineD in TOOLS

// whether tool i is one of the line slots
boolean isLineSlot(int i) {
  return i >= FIRST_LINE && i < FIRST_LINE + LINE_SLOTS;
}

boolean isLineSlot(String n) {
  return isLineSlot(java.util.Arrays.asList(TOOLS).indexOf(n));
}

// what a slot keeps between frames
class LineSlot {
  ArrayList<LineWalker> walkers = new ArrayList<LineWalker>();
  int path = -1;
  float[] edgeMap;                  // trace edges, hatch: the chosen map, blurred
  String edgeFor = "";
  float[] flowMap;                  // flow: the chosen picture's channel, blurred
  String flowFor = "";
  CreaseSpots creases = new CreaseSpots();
  boolean outlineDone = false;      // the outline gone round as many times as "passes" says
}

HashMap<String, LineSlot> lineSlots = new HashMap<String, LineSlot>();
color lineInk;                      // COLOUR's "one colour" of the slot painting now

// the slot painting now's
LineSlot slot() {
  LineSlot s = lineSlots.get(tool);
  if (s == null) {
    s = new LineSlot();
    lineSlots.put(tool, s);
  }
  return s;
}

// RUN, CLEAR ...: every slot starts again
void resetLines() {
  lineSlots.clear();
}

void paintLineSlot(PGraphics g) {
  LineSlot s = slot();
  int path = constrain((int) t("path"), 0, pathNames.length - 1);
  if (path != s.path) {
    s.walkers.clear();
    s.path = path;
    s.outlineDone = false;
  }
  lineInk = panel.colour(tool + "_ink");
  // what the path steers by
  if (path == PATH_TRACE || path == PATH_HATCH) {
    smoothPencilMap(s);
    pencilMap = s.edgeMap;
  }
  if (path == PATH_FLOW) {
    makeFlowMap(s);
    flowMap = s.flowMap;
  }
  if (path == PATH_CREASES) creasesReady(s.creases);
  g.noStroke();
  g.beginShape(TRIANGLES);
  if (path == PATH_HATCH) {
    int groups = countFor(t("groups"));
    for (int k = 0; k < groups; k++) hatchGroup(g);
  } else {
    // finished lines go over again (passes), or make way for new ones
    for (int i = s.walkers.size() - 1; i >= 0; i--) {
      LineWalker w = s.walkers.get(i);
      if (!w.done) continue;
      s.walkers.remove(i);
      if (w.passesLeft > 0) s.walkers.add(i, w.again());
      else if (path == PATH_OUTLINE && t("loop") < 0.5) s.outlineDone = true;
    }
    int want = path == PATH_OUTLINE ? (s.outlineDone ? 0 : 1) : (int) t("count");
    for (int tries = 0; s.walkers.size() < want && tries < want; tries++) {
      LineWalker w = newWalker(s, path);
      if (w != null) s.walkers.add(w);
    }
    while (s.walkers.size() > want) s.walkers.remove(s.walkers.size() - 1);
    int steps = max(1, round(t("speed") / LINE_STEP));
    for (LineWalker w : s.walkers) {
      for (int k = 0; k < steps && !w.done; k++) w.step(g);
    }
  }
  g.endShape();
}

// a new line on the path, or null if there's nowhere for it this time
LineWalker newWalker(LineSlot s, int path) {
  if (path == PATH_OUTLINE) {
    float[][] o = outlineLine(t("join") > 0.5);
    if (o == null || o[0].length < 2) return null;
    LineWalker w = new LineWalker(o[0][0], o[1][0]);
    w.follow(o);
    w.passesLeft = (int) t("passes") - 1;
    return w;
  }
  if (path == PATH_CREASES) {
    float[][] chain = creaseChain(s.creases);
    if (chain == null) return null;
    LineWalker w = new LineWalker(chain[0][0], chain[1][0]);
    w.follow(chain);
    w.passesLeft = (int) t("passes") - 1;
    return w;
  }
  float[] p = startPoint();
  if (p == null) return null;
  if (path == PATH_TRACE && t("startAt") != 3) {
    // tracing: it has to start on an edge - try spots until one is
    for (int k = 0; k < 40 && !onEdge(p[0], p[1]); k++) {
      p = startPoint();
      if (p == null) return null;
    }
    if (!onEdge(p[0], p[1])) return null;
  }
  LineWalker w = new LineWalker(p[0], p[1]);
  w.path = path;
  if (path == PATH_TRACE) {
    float[] gr = pencilSlope(w.x, w.y);
    w.heading = atan2(gr[0], -gr[1]) + (random(1) < 0.5 ? PI : 0);   // along the edge, either way
  } else if (path == PATH_FLOW) w.heading = flowDirection(w.x, w.y);
  else {
    // wander: along the form if it's followed, either way, or any way at all
    float[] f = fieldAt(w.x, w.y);
    w.heading = t("follow") > 0 && f[2] > 0.05 ? atan2(f[1], f[0]) + (random(1) < 0.5 ? PI : 0) : random(TWO_PI);
  }
  w.firstHeading = w.heading;
  w.passesLeft = (int) t("passes") - 1;
  return w;
}

boolean onEdge(float x, float y) {
  float[] gr = pencilSlope(x, y);
  return abs(pencilAt(x, y) - t("level")) < 0.05 && gr[2] > 0.0004;
}

// one line: where it is, which way it's going, and the pen on it. A free one steers itself (wander,
// trace edges, flow); a following one goes along a line laid out for it (creases, the outline)
class LineWalker {
  int path;
  float x, y, heading, firstHeading, x0, y0;
  float turning = 0, seed = random(1000), drawn = 0, len;
  int passesLeft = 0, lost = 0;
  color c;
  float alpha;
  ColourAlong along;
  boolean done = false, down = false, gap = false, straight = false;
  float pax, pay, pbx, pby;        // the last step's two edge points
  // following: the line's points (every LINE_STEP), each one's part's first and last, and how far along
  float[] fx, fy;
  int[] first, last;
  float at = 0, offX = 0, offY = 0;

  LineWalker(float x, float y) {
    this.x = x0 = x;
    this.y = y0 = y;
    len = t("length") * random(0.7, 1.15);
    c = t("one") > 0.5 ? lineInk : systemColour(x, y);
    alpha = toolAlpha(x, y);
  }

  // to go along o: { x, y } or { x, y, first, last } (as floats)
  void follow(float[][] o) {
    fx = o[0];
    fy = o[1];
    int n = fx.length;
    first = new int[n];
    last = new int[n];
    for (int i = 0; i < n; i++) {
      first[i] = o.length > 2 ? (int) o[2][i] : 0;
      last[i] = o.length > 2 ? (int) o[3][i] : n - 1;
    }
    len = Float.MAX_VALUE;
  }

  // the same line again: down a little off where it started, the same colour
  LineWalker again() {
    float off = 1.5 + t("width") + 6 * t("wobble");
    LineWalker w;
    if (fx != null) {
      w = new LineWalker(fx[0], fy[0]);
      w.fx = fx; w.fy = fy; w.first = first; w.last = last;
      w.len = Float.MAX_VALUE;
      w.offX = randomGaussian() * off * 0.5;
      w.offY = randomGaussian() * off * 0.5;
    } else {
      w = new LineWalker(constrain(x0 + randomGaussian() * off, 0, photo.width - 1),
                         constrain(y0 + randomGaussian() * off, 0, photo.height - 1));
      w.path = path;
      w.heading = w.firstHeading = firstHeading + randomGaussian() * 0.1;
    }
    w.c = c;
    w.alpha = alpha;
    w.passesLeft = passesLeft - 1;
    return w;
  }

  void step(PGraphics g) {
    float nx, ny, ends;
    boolean lifts = false;
    if (fx != null) {
      // following: on to the next point, a little off it by the hand's wobble
      int i = (int) at, n = fx.length;
      if (i >= n - 1) {
        done = true;
        return;
      }
      at += 1;
      int j = i < last[i] ? i + 1 : max(first[i], i - 1);      // the way the line goes here
      float dx = (fx[j] - fx[i]) * (j > i ? 1 : -1), dy = (fy[j] - fy[i]) * (j > i ? 1 : -1);
      float d = max(0.001, sqrt(dx * dx + dy * dy));
      nx = -dy / d;
      ny = dx / d;
      heading = atan2(dy, dx);
      float wob = t("wobble") * 7 * (noise(seed, i * 0.012) - 0.5) * 2;
      x = fx[i] + nx * wob + offX;
      y = fy[i] + ny * wob + offY;
      drawn += LINE_STEP;
      ends = min(1, min(i - first[i], last[i] - i) / 10.0 + 0.2);
      lifts = i >= last[i];                 // at the end of a part the pen lifts
    } else {
      if (!straight) steer();
      x += cos(heading) * LINE_STEP;
      y += sin(heading) * LINE_STEP;
      drawn += LINE_STEP;
      if (x < 2 || y < 2 || x >= photo.width - 3 || y >= photo.height - 3 || drawn > len) {
        done = true;
        return;
      }
      nx = -sin(heading);
      ny = cos(heading);
      ends = min(1, min(drawn, len - drawn) / 16 + 0.15);
    }
    // the colour: one of your own, or changing along the line
    if (t("one") > 0.5) c = lineInk;
    else if (t("along") > 0.5) {
      if (along == null) along = new ColourAlong(c);
      c = along.step(x, y, LINE_STEP);
    }
    // skips: now and then a gap starts, and each gap ends after a few steps
    float broken = t("broken");
    if (gap) gap = random(1) > 0.2;
    else gap = broken > 0 && random(1) < broken * 0.04;
    // the hand: pressing harder and lighter, and lighter still where it goes down and lifts off
    float press = lerp(1, 0.3 + 1.1 * noise(seed + 50, drawn * 0.005), t("pressure")) * ends;
    float half = max(0.25, t("width") / 2 * press);
    float ax = x + nx * half, ay = y + ny * half, bx = x - nx * half, by = y - ny * half;
    if (down && !gap) {
      // (a grainy pen's colour comes and goes with the pressure too)
      float a = alpha * lerp(1, 0.35 + 0.65 * min(1, press), t("grain"));
      grainVertex(g, pax, pay, a);
      grainVertex(g, pbx, pby, a);
      grainVertex(g, ax, ay, a);
      grainVertex(g, pbx, pby, a);
      grainVertex(g, bx, by, a);
      grainVertex(g, ax, ay, a);
      markCount++;
    }
    down = !lifts;
    pax = ax; pay = ay; pbx = bx; pby = by;
  }

  void grainVertex(PGraphics g, float vx, float vy, float a) {
    g.fill(c, a * paperGrain(vx, vy));
    g.vertex(vx, vy);
  }

  // which way to go next, for the path, with the hand's wobble on top
  void steer() {
    if (path == PATH_TRACE) {
      float hold = t("hold");
      float m = pencilAt(x, y);
      float[] gr = pencilSlope(x, y);
      if (gr[2] > 0.0004) {
        // along the edge (across the slope), keeping on the way it's going ...
        float ux = gr[0] / gr[2], uy = gr[1] / gr[2];          // uphill: towards the light
        float tx = -uy, ty = ux;
        if (tx * cos(heading) + ty * sin(heading) < 0) { tx = -tx; ty = -ty; }
        // ... and back towards the edge: downhill where it's too light, uphill where too dark
        float pull = constrain((m - t("level")) / 0.08, -1, 1) * (0.3 + 1.5 * hold);
        float target = atan2(ty - uy * pull, tx - ux * pull);
        heading += angleBetween(heading, target) * (0.08 + 0.4 * hold);
      }
      // wandered off into flat or far-off parts: lift
      lost = gr[2] < 0.0004 || abs(m - t("level")) > 0.2 ? lost + 1 : 0;
      if (lost > 40) done = true;
    } else if (path == PATH_FLOW) {
      // postContemp's move: the push towards the picture's direction is added to the way it's going
      float a = flowDirection(x, y), k = 0.02 * pow(100, t("steer"));
      heading = atan2(sin(heading) + k * sin(a), cos(heading) + k * cos(a));
    } else {
      // wander: the turning drifts, so the line curves smoothly one way then another ...
      turning = turning * 0.85 + randomGaussian() * t("wander") * 0.05;
      heading += turning;
      // ... and pulled along the form (whichever way along it is nearer)
      float follow = t("follow");
      if (follow > 0) {
        float[] f = fieldAt(x, y);
        float d = angleBetween(heading, atan2(f[1], f[0]));
        if (abs(d) > HALF_PI) d = angleBetween(heading, atan2(f[1], f[0]) + PI);
        heading += d * 0.2 * follow * f[2];
      }
      return;
    }
    // the wobble of a hand: a turning that drifts, so it curves one way then the other
    turning = turning * 0.9 + randomGaussian() * t("wobble") * 0.035;
    heading += turning;
  }
}

// hatch: a group of short parallel strokes somewhere darker than "level", closer together, longer and
// more of them the darker it is - each drawn at once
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
  color c = t("one") > 0.5 ? lineInk : systemColour(x, y);
  float a = toolAlpha(x, y);
  for (int k = 0; k < n; k++) {
    float o = (k - n / 2.0) * gap;
    float cx = x - sa * o + ca * randomGaussian() * 2, cy = y + ca * o + sa * randomGaussian() * 2;
    if (pencilAt(cx, cy) >= level) continue;            // the strokes stay in the dark part
    float l = L * random(0.7, 1.1);
    LineWalker w = new LineWalker(cx - ca * l / 2, cy - sa * l / 2);
    w.heading = ang + randomGaussian() * 0.04;
    w.straight = true;
    w.len = l;
    w.c = c;
    w.alpha = a;
    while (!w.done) w.step(g);
  }
}


// ---------------------------------------------------------------- the maps the paths steer by

float[] pencilMap;                 // the slot painting now's edge map (trace edges, hatch)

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
  int w = photo.width, h = photo.height;
  x = constrain(x, 0, w - 1.001);
  y = constrain(y, 0, h - 1.001);
  int i = (int) x, j = (int) y, k = i + j * w;
  float fx = x - i, fy = y - j;
  float a = lerp(pencilMap[k], pencilMap[k + 1], fx), b = lerp(pencilMap[k + w], pencilMap[k + w + 1], fx);
  float m = lerp(a, b, fy);
  return t("inv") > 0.5 ? 1 - m : m;
}

// which way is uphill (towards the light) at (x, y), and how steeply: { x, y, steepness }
float[] pencilSlope(float x, float y) {
  float gx = (pencilAt(x + 2, y) - pencilAt(x - 2, y)) / 4, gy = (pencilAt(x, y + 2) - pencilAt(x, y - 2)) / 4;
  return new float[] { gx, gy, sqrt(gx * gx + gy * gy) };
}

// the slot's chosen map, blurred, made again when the map or the picture changes
void smoothPencilMap(LineSlot s) {
  int m = (int) t("map") + 1;                    // the list leaves out "none"
  String key = faceName + " " + photo.width + " " + m + (m == MAP_ZONE ? " " + zoneKey() : "");     // (the zone: made again when it changes)
  if (key.equals(s.edgeFor) && s.edgeMap != null) return;
  int w = photo.width, h = photo.height;
  float[] a = new float[w * h];
  for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) a[x + y * w] = mapAt(m, x, y);
  for (int pass = 0; pass < 2; pass++) {
    boxBlur(a, w, h, 4, true);
    boxBlur(a, w, h, 4, false);
  }
  s.edgeMap = a;
  s.edgeFor = key;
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


// ---------------------------------------------------------------- shared by the tools

// the smallest turn from angle a to angle b, -PI .. PI
float angleBetween(float a, float b) {
  return atan2(sin(b - a), cos(b - a));
}

// how many to make this frame from a rate that can be a fraction: 0.3 gives one about 3 frames
// in 10, 2.5 gives two or three
int countFor(float rate) {
  return (int) rate + (random(1) < rate - (int) rate ? 1 : 0);
}

// the colour for a line, splatter ... from the tool's COLOUR settings: the accent now and
// then (accent chance) or always (pick up from random), otherwise picked up where it lands,
// jittered - then pushed away from the photo's lightness there by "contrast", so dark spots get
// light marks and light spots dark ones
color systemColour(float x, float y) {
  return withContrast(pickedColour(x, y), x, y);
}

color pickedColour(float x, float y) {
  return pickedColour(x, y, false);
}

// (exp: in the expanded zone's brightness there - carry expTwo, the Zone tab)
color pickedColour(float x, float y, boolean exp) {
  if ((int) t("pickup") == PICK_RANDOM || random(1) < t("accentChance")) return randomAccent();
  Paint p = new Paint();
  p.pickup = (int) t("pickup");
  p.mix = t("mix");
  color c = p.pickRaw(x, y);
  return jitter(exp ? zoneBright(c, x, y) : c);
}

color withContrast(color c, float x, float y) {
  float k = t("contrast");
  if (k > 0) c = lerpColor(c, brightness(photoAt(x, y)) > 128 ? color(0) : color(255), k * 0.85);
  return c;
}

// how solid a mark at (x, y) is, from the tool's APPLY settings: its opacity (turned up and down
// by a map if it has one), and now and then a thin see-through wash
float toolAlpha(float x, float y) {
  float a = 255 * modulated("opacity", x, y);
  if (random(1) < t("washes")) a *= random(0.28, 0.5);
  return a;
}
