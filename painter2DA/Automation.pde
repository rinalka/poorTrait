// AUTOMATION (the box above VIEW, at the bottom of column 1): at its top the painting speed, then a
// tool's size or length moved up and down by itself while it paints, and last NUDGE (the panel's
// nudgeAll), which moves every slider that can change while running a random bit.
//
// Each tool has its own: switched on, its size (or length, or width) follows a wave around what
// the tool's own slider is set to - from "% smaller" than that at the wave's lowest to "% bigger"
// at its highest - in real time, one of two kinds:
//   sine wave          smoothly up and down, at "speed" waves a second
//   random, smoothed   a line straight from one random height to the next, about "average speed"
//                      of them a second (each a little sooner or later), put through a low-pass
//                      filter: "smoothing filter" is where it starts cutting - low, and the corners
//                      round off and the smaller, quicker moves go; high, and it's nearly the bare line
// It takes the place of the
// tool's own size slider while it's on - once a frame, just after the panel is read, the wave's
// value is written over that setting, so every tool picks it up without knowing about it.
// The wave only moves while the painting is going (paused, it holds still).

// what each tool's wave moves (in the TOOLS order - FILL ("") and COPY, the last, have none)
String[] AUTO_TARGET = { "size", "size", "size", "length", "length", "width", "sizeRange", "", "length" };

// (sized by AUTO_TARGET, not TOOLS: this tab's variables are made before the Marks tab's)
float[] autoPhase = new float[AUTO_TARGET.length];   // how far along each tool's wave (in waves)
int autoLast = -1;
// the random kind's line, for each tool: the point it's coming from and going to (0 - 1), how far
// along it is and how long it takes (seconds), and what's come out of the filter
float[] randFrom = new float[AUTO_TARGET.length], randTo = new float[AUTO_TARGET.length];
float[] randAt = new float[AUTO_TARGET.length], randLong = new float[AUTO_TARGET.length];
float[] randOut = new float[AUTO_TARGET.length];
boolean[] randStarted = new boolean[AUTO_TARGET.length];

// after the panel's been read: each tool with its automation on has its size set from its wave
void applyAutomation() {
  int now = millis();
  float dt = autoLast < 0 ? 0 : min(0.5, (now - autoLast) / 1000.0);
  autoLast = now;
  boolean painting = isRunning && !isPaused;
  for (int i = 0; i < AUTO_TARGET.length; i++) {
    String n = TOOLS[i];
    if (AUTO_TARGET[i].equals("")) continue;
    float s;
    if (v(n + "_autoKind") == 1) s = randomWave(i, painting ? dt : 0, v(n + "_autoRate"), v(n + "_autoFilter"));
    else {
      if (painting) autoPhase[i] = (autoPhase[i] + dt * v(n + "_autoSpeed")) % 1;
      // from the shortest (at the start) up to the longest and back
      s = autoShape(autoPhase[i]);
    }
    if (v(n + "_autoOn") < 0.5) continue;
    // around the tool's own setting (the sponge's: the middle of its range), kept as "autoBase" -
    // SPLATTER's drops on the mesh go by it (the Splatter tab)
    boolean range = AUTO_TARGET[i].equals("sizeRange");
    float base = range ? (v(n + "_sizeRange_lo") + v(n + "_sizeRange_hi")) / 2 : v(n + "_" + AUTO_TARGET[i]);
    params.put(n + "_autoBase", base);
    float value = base * lerp(1 - v(n + "_autoDown") / 100, 1 + v(n + "_autoUp") / 100, s);
    if (range) {
      params.put(n + "_sizeRange_lo", value);
      params.put(n + "_sizeRange_hi", value);
    } else {
      params.put(n + "_" + AUTO_TARGET[i], value);
    }
  }
}

// the random kind, for tool i, dt seconds on: the line goes on from point to point - about `rate`
// points a second, each gap between half and one and a half times the average - and the filter
// (one pole, cutting from `cutoff` Hz) follows it. 0 - 1
float randomWave(int i, float dt, float rate, float cutoff) {
  if (!randStarted[i]) {
    randStarted[i] = true;
    randFrom[i] = randTo[i] = randOut[i] = random(1);
    randAt[i] = randLong[i] = 0;
  }
  randAt[i] += dt;
  while (randAt[i] >= randLong[i]) {
    randAt[i] -= randLong[i];
    randFrom[i] = randTo[i];
    randTo[i] = random(1);
    randLong[i] = random(0.5, 1.5) / max(0.01, rate);
  }
  float line = lerp(randFrom[i], randTo[i], randAt[i] / randLong[i]);
  randOut[i] += (line - randOut[i]) * (1 - exp(-TWO_PI * cutoff * dt));
  return constrain(randOut[i], 0, 1);
}

// the wave at `phase` (0 - 1): 0 at the start, 1 half way, 0 again at the end
float autoShape(float phase) {
  return 0.5 - 0.5 * cos(TWO_PI * phase);
}
