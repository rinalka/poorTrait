// AUTOMATION (the box at the bottom of column 2): the painting speed (shown in the RUN window), then a
// tool's settings moved up and down by themselves while it paints, and last NUDGE (the panel's
// nudgeAll), which moves every slider that can change while running a random bit.
//
// Each tool has two waves, each switched on by itself, with its own setting to move (size, length,
// width, or FLOW's degrees), kind and speed; switched on, that setting follows the wave around what
// the tool's own slider is set to - from "% smaller" than that at the wave's lowest to "% bigger"
// at its highest (FLOW's degrees: "degrees back" to "degrees on") - in real time, one of two kinds:
//   sine wave          smoothly up and down, at "speed" waves a second
//   random, smoothed   a line straight from one random height to the next, about "average speed"
//                      of them a second (each a little sooner or later), put through a low-pass
//                      filter: "smoothing filter" is where it starts cutting - low, and the corners
//                      round off and the smaller, quicker moves go; high, and it's nearly the bare line
// It takes the place of the tool's own slider while it's on (the panel hides that slider) - once a
// frame, just after the panel is read, the wave's value is written over the setting in params, so
// every tool picks it up without knowing about it. The waves only move while the painting is going
// (paused, they hold still).

// what each tool's waves can move (in the TOOLS order - FILL (none) and COPY, the last, have none):
// a slider's name after the tool's ("sizeRange" is the sponge's range, both ends set to one size;
// "turn" is FLOW's "turn the flow", in degrees - the wave moves it some degrees either way, not %)
String[][] AUTO_TARGETS = {
  { "size", "width" }, { "size", "width" }, { "size" }, { "length", "width" }, { "length", "turn" },
  { "width" }, { "sizeRange" }, { }, { "length" } };
// each tool has two waves, each with its own on / off, setting, kind and speed: 1 and 2
int AUTO_WAVES = 2;

// what a target is called on the panel
String autoWord(String target) {
  return target.equals("turn") ? "degrees" : target.equals("sizeRange") ? "size" : target;
}

// which setting tool i's wave moves, its "Target" radio at `choice`
String autoTarget(int i, float choice) {
  String[] ts = AUTO_TARGETS[i];
  if (ts.length == 0) return "";
  return ts[constrain(round(choice), 0, ts.length - 1)];
}

// (sized by AUTO_TARGETS, not TOOLS: this tab's variables are made before the Marks tab's;
// wave w of tool i is at i * AUTO_WAVES + w - 1)
int AUTO_N = AUTO_TARGETS.length * AUTO_WAVES;
float[] autoPhase = new float[AUTO_N];   // how far along each sine wave (in waves)
int autoLast = -1;
// the random kind's line, for each wave: the point it's coming from and going to (0 - 1), how far
// along it is and how long it takes (seconds), and what's come out of the filter
float[] randFrom = new float[AUTO_N], randTo = new float[AUTO_N];
float[] randAt = new float[AUTO_N], randLong = new float[AUTO_N];
float[] randOut = new float[AUTO_N];
boolean[] randStarted = new boolean[AUTO_N];

// after the panel's been read: each tool's waves that are on set what they move. Two on the same
// setting both act on it - the %s multiply, the degrees add
void applyAutomation() {
  int now = millis();
  float dt = autoLast < 0 ? 0 : min(0.5, (now - autoLast) / 1000.0);
  autoLast = now;
  boolean painting = isRunning && !isPaused;
  for (int i = 0; i < AUTO_TARGETS.length; i++) {
    String n = TOOLS[i];
    if (AUTO_TARGETS[i].length == 0) continue;
    HashMap<String, Float> moved = new HashMap<String, Float>();
    for (int w = 1; w <= AUTO_WAVES; w++) {
      String a = n + "_auto" + w;
      int k = i * AUTO_WAVES + w - 1;
      float s;
      if (v(a + "Kind") == 1) s = randomWave(k, painting ? dt : 0, v(a + "Rate"), v(a + "Filter"));
      else {
        if (painting) autoPhase[k] = (autoPhase[k] + dt * v(a + "Speed")) % 1;
        // from the lowest (at the start) up to the highest and back
        s = autoShape(autoPhase[k]);
      }
      if (v(a + "On") < 0.5) continue;
      String target = autoTarget(i, v(a + "Target"));
      // around the tool's own setting (the sponge's: the middle of its range), kept as
      // "<target>_autoBase" - SPLATTER's drops on the mesh go by it (the Splatter tab)
      boolean range = target.equals("sizeRange");
      Float value = moved.get(target);
      if (value == null) {
        float base = range ? (v(n + "_sizeRange_lo") + v(n + "_sizeRange_hi")) / 2 : v(n + "_" + target);
        params.put(n + "_" + target + "_autoBase", base);
        value = base;
      }
      if (target.equals("turn")) value += lerp(-v(a + "DegDown"), v(a + "DegUp"), s);
      else value *= lerp(1 - v(a + "Down") / 100, 1 + v(a + "Up") / 100, s);
      moved.put(target, value);
    }
    for (String target : moved.keySet()) {
      float value = moved.get(target);
      if (target.equals("sizeRange")) {
        params.put(n + "_sizeRange_lo", value);
        params.put(n + "_sizeRange_hi", value);
      } else {
        params.put(n + "_" + target, value);
      }
    }
  }
}

// the random kind, for wave k, dt seconds on: the line goes on from point to point - about `rate`
// points a second, each gap between half and one and a half times the average - and the filter
// (one pole, cutting from `cutoff` Hz) follows it. 0 - 1
float randomWave(int k, float dt, float rate, float cutoff) {
  if (!randStarted[k]) {
    randStarted[k] = true;
    randFrom[k] = randTo[k] = randOut[k] = random(1);
    randAt[k] = randLong[k] = 0;
  }
  randAt[k] += dt;
  while (randAt[k] >= randLong[k]) {
    randAt[k] -= randLong[k];
    randFrom[k] = randTo[k];
    randTo[k] = random(1);
    randLong[k] = random(0.5, 1.5) / max(0.01, rate);
  }
  float line = lerp(randFrom[k], randTo[k], randAt[k] / randLong[k]);
  randOut[k] += (line - randOut[k]) * (1 - exp(-TWO_PI * cutoff * dt));
  return constrain(randOut[k], 0, 1);
}

// the wave at `phase` (0 - 1): 0 at the start, 1 half way, 0 again at the end
float autoShape(float phase) {
  return 0.5 - 0.5 * cos(TWO_PI * phase);
}
