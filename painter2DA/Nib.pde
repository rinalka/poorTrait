// What LINES and OUTLINE draw their lines with - "draw with" in their boxes:
//
//   pen     a line of colour: COLOUR's "one colour", or picked up where the line starts - and, with
//           "colour changes along the line", picked up again as it goes, as FLOW's is (ColourAlong,
//           the Flow tab). LINES' pen is on paper grain ("paper grain")
//   brush   a chunk of the picture COLOUR picks up from, grabbed where the line starts and spread
//           along the whole line to its end: in bristle lanes, each laying it on a little heavier or
//           lighter, blunt where it lands, running dry and narrowing towards the end
//   knife   the same chunk, spread flat and even: square where it lands, one edge straight (the
//           knife's) and the other ragged, torn off at the end where the paint ran out
//
// Each line has a Nib. The tool's own code says where the line has got to - its middle, which way
// is sideways, how wide the pen would be, how far along it is - and the Nib lays down the bit since
// the last time. The brush and knife are as wide as the tool's "width". A frame's lines all go into
// one shape (nibBegin .. nibEnd): for the brush and knife, textured with the picture the chunks come from.

final int NIB_PEN = 0, NIB_BRUSH = 1, NIB_KNIFE = 2;
String[] NIB_NAMES = { "pen", "brush", "knife" };
int nibNow;               // this frame's: pen, brush or knife
PImage nibTex;            // ... the picture the brushes and knives take their chunks from
color nibInk;             // ... COLOUR's "one colour"

// before the tool draws this frame's lines
void nibBegin(PGraphics g) {
  nibNow = constrain((int) t("drawWith"), 0, 2);
  nibInk = panel.colour(tool + "_ink");
  g.noStroke();
  g.beginShape(TRIANGLES);
  if (nibNow != NIB_PEN) {
    int pickup = (int) t("pickup");
    nibTex = chunkSource(pickup, pickup == 1 || (pickup == 2 && random(1) < t("mix")));
    g.textureMode(IMAGE);
    g.texture(nibTex);
  }
}

// ... and after
void nibEnd(PGraphics g) {
  g.endShape();
  if (nibNow != NIB_PEN) g.noTint();
}

class Nib {
  int kind, lanes;                 // pen, brush or knife; how many strips across it's drawn in
  float len, alpha, seed = random(1000);
  color c;                         // the pen's colour now
  ColourAlong along;
  boolean grain;                   // on paper grain (the pen)
  boolean started = false, have = false;
  float x0, y0, n0x, n0y, at0, lastAt;      // where it landed, which way was sideways there, how far along that was
  float[] px, py, pu, pv, pa;      // the last step's edges (one each side of every strip): where, where their paint comes from, how strong
  float[] qx, qy, qu, qv, qa;      // ... and this step's

  // a line starting at (x, y), about `len` pixels long (how far the chunk is spread)
  Nib(float x, float y, float len, boolean grain) {
    kind = nibNow;
    this.len = len;
    this.grain = grain;
    alpha = toolAlpha(x, y);
    c = t("one") > 0.5 ? nibInk : systemColour(x, y);
    along = new ColourAlong(c);
    lanes = kind == NIB_PEN ? 1 : kind == NIB_BRUSH ? 7 : 6;
    px = new float[lanes + 1]; py = new float[lanes + 1]; pu = new float[lanes + 1]; pv = new float[lanes + 1]; pa = new float[lanes + 1];
    qx = new float[lanes + 1]; qy = new float[lanes + 1]; qu = new float[lanes + 1]; qv = new float[lanes + 1]; qa = new float[lanes + 1];
  }

  // the line has got to (x, y), sideways (nx, ny) - the pen `half` wide either side - `at` pixels
  // along. Drawn from the last step if `draw` (not where the pen's lifted); `strength` makes it fainter
  void to(PGraphics g, float x, float y, float nx, float ny, float half, float at, boolean draw, float strength) {
    if (!started) {
      started = true;
      x0 = x;
      y0 = y;
      n0x = nx;
      n0y = ny;
      at0 = lastAt = at;
    }
    float u = constrain((at - at0) / max(1, len - at0), 0, 1);       // how far along, 0 .. 1
    float w = max(0.5, t("width") / 2);
    float hw;
    if (kind == NIB_PEN) {
      if (t("one") < 0.5 && t("along") > 0.5) c = along.step(x, y, max(0, at - lastAt));
      hw = half;
    } else if (kind == NIB_BRUSH) {
      hw = w * (0.8 + 0.2 * min(1, u * 8)) * (1 - 0.45 * pow(u, 3)) * (1 + 0.25 * (noise(seed, at * 0.02) - 0.5));
    } else {
      hw = w * (0.92 + 0.08 * min(1, u * 12));
    }
    lastAt = at;
    // the chunk: as wide as the brush and two widths long, where it landed - stretched along the
    // whole line, so the end of the line has the end of the chunk
    float d0x = n0y, d0y = -n0x, into = u * 2 * w;
    for (int j = 0; j <= lanes; j++) {
      float s = -1 + 2.0 * j / lanes, o = s;
      if (kind == NIB_KNIFE && j == lanes) o *= 1 + 0.35 * (noise(seed + 9, at * 0.04) - 0.5);       // the ragged edge
      if (kind == NIB_KNIFE && j == 0) o *= 1 + 0.04 * (noise(seed + 19, at * 0.04) - 0.5);          // the knife's
      qx[j] = x + nx * hw * o;
      qy[j] = y + ny * hw * o;
      float a = alpha * strength;
      if (kind == NIB_PEN) {
        if (grain) a *= paperGrain(qx[j], qy[j]);
      } else {
        qu[j] = constrain(x0 + n0x * w * s + d0x * into, 0, nibTex.width - 1);
        qv[j] = constrain(y0 + n0y * w * s + d0y * into, 0, nibTex.height - 1);
        if (kind == NIB_BRUSH) a *= (0.5 + 0.5 * noise(seed + j * 3.1, at * 0.025)) * (1 - 0.75 * pow(u, 2.5));
        else if (u > 0.78 + 0.25 * noise(seed + 50, j * 0.5)) a = 0;       // torn off where the paint ran out
      }
      qa[j] = a;
    }
    if (draw && have) {
      for (int j = 0; j < lanes; j++) {
        corner(g, px[j], py[j], pu[j], pv[j], pa[j]);
        corner(g, px[j + 1], py[j + 1], pu[j + 1], pv[j + 1], pa[j + 1]);
        corner(g, qx[j], qy[j], qu[j], qv[j], qa[j]);
        corner(g, px[j + 1], py[j + 1], pu[j + 1], pv[j + 1], pa[j + 1]);
        corner(g, qx[j + 1], qy[j + 1], qu[j + 1], qv[j + 1], qa[j + 1]);
        corner(g, qx[j], qy[j], qu[j], qv[j], qa[j]);
      }
      markCount++;
    }
    float[] k;
    k = px; px = qx; qx = k;
    k = py; py = qy; qy = k;
    k = pu; pu = qu; qu = k;
    k = pv; pv = qv; qv = k;
    k = pa; pa = qa; qa = k;
    have = true;
  }

  void corner(PGraphics g, float x, float y, float u, float v, float a) {
    if (kind == NIB_PEN) {
      g.fill(c, a);
      g.vertex(x, y);
    } else {
      g.tint(255, a);
      g.vertex(x, y, u, v);
    }
  }
}
