// Deciding one mark: where it goes, how big it is, which way the form pulls it, how see-through
// it is, and what paint it carries - then handing it to a brush (the Strokes or Knife tab).
//
// Most amounts can be "modulated": the slider sets the amount, and a map chosen in the "by" list
// under it (importance, curvature, depth ...) turns it down from place to place - see modulated().

final int ONE = 0, START_END = 1, TWO = 2, CHUNK = 3, COPY = 4, EXP_CHUNK = 5, EXP_TWO = 6;   // the panel's "carry" choices
final int PICK_MESH = 6;     // "pick up from: mesh" (the Mesh tab)
final int PICK_ZONE_PHOTO = 8, PICK_ZONE_PALETTE = 9;   // "pick up from: zone (photo) / (palette)" - the zone in colours (the Zone tab)
final int PICK_RANDOM = 4;   // "pick up from: random" - each mark an accent colour (COLOUR's accent ranges)
HashMap<String, Integer> gridAt = new HashMap<String, Integer>();   // how far each tool's grid start has got

boolean gridOver = false;    // the tool painting asked its grid for a spot this frame and there were none left

// the grid starts (MOVEMENT's "start at: grid") back at the top left, for another pass
void restartGrid() {
  gridAt.clear();
  restartFill();       // (and FILL's pieces - the Fill tab)
  newPencilRound();    // (and LINES' round of the area's edges - the Pencil tab)
}

// The tools (the panel's column 2), in the order they paint. Each has its own settings - its
// shape in its box, and its MOVEMENT, COLOUR and APPLY - named with the tool's name in front:
// "knife_size", "splat_drops" ... `tool` is the one painting now, and t("size") reads its setting.
String[] TOOLS = { "brush", "knife", "splat", "line", "flow", "outline", "sponge", "fill", "scrape", "copy" };
String[] toolTitles = { "BRUSH", "PALETTE KNIFE", "SPLATTER", "LINES", "FLOW", "OUTLINE", "SPONGE", "FILL", "SCRAPE", "COPY" };
// the first PAINT_TOOLS of them put paint on. SCRAPE takes it off, and COPY (first on the panel) isn't
// a mark maker at all: it lays a map on a layer when its button's pressed (the Copy tab)
final int PAINT_TOOLS = 8, T_SCRAPE = 8, T_COPY = 9;
// the kinds of the tools that have them (each its "kind" setting, chosen at the top of its box)
String[] FILL_KINDS = { "solid colour", "brush", "knife", "texture", "watercolour", "perlin noise", "noise lines", "shade" };
String[] LINE_KINDS = { "wander", "darkest creases", "trace the edges", "flow from the map", "trace the area's edges" };
String[] OUTLINE_KINDS = { "face", "objects" };     // (SETUP 3's: what the outline is of)
String[] OUTLINE_FROM = { "the outline  (SETUP 3)", "line drawing" };

// which kind tool i is set to, or "" for a tool without kinds
String toolKind(int i) {
  String n = TOOLS[i];
  if (n.equals("outline") && v("outline_from") == 1) return "line drawing";
  String[] names = n.equals("fill") ? FILL_KINDS : n.equals("line") ? LINE_KINDS
    : n.equals("outline") ? OUTLINE_KINDS : n.equals("scrape") ? scrapeNames : null;
  int k = (int) v(n + "_kind");
  return names == null || k < 0 || k >= names.length ? "" : names[k];
}
String tool = "brush";

float t(String name) {
  return v(tool + "_" + name);
}

void paintMark(PGraphics g) {
  float[] s = startPoint();
  if (s == null) return;
  float x = s[0], y = s[1];
  float len = max(3, modulated("size", x, y) * random(0.5, 1));
  float wid = max(1, len * t("width") * random(0.7, 1.3));
  float follow = modulated("follow", x, y);
  Paint p = newPaint(toolAlpha(x, y));
  if (tool.equals("brush")) paintStroke(g, x, y, len, wid, follow, p);
  else paintKnife(g, x, y, len, wid, follow, p);
  markCount++;
}

// the tool's slider `name` at (x, y). Its map (if it has one) turns it down where the map is dark -
// or where it's light, with invert on. "amount" is how far down: at 1, black on the map takes it
// all the way to 0; at 0 the map does nothing
float modulated(String name, float x, float y) {
  float base = t(name);
  int by = (int) t(name + "_by");
  if (by <= 0) return base;
  float m = mapAt(by, x, y);
  if (t(name + "_inv") > 0.5) m = 1 - m;
  return base * lerp(1, m, t(name + "_amt"));
}

float smoothstep(float e0, float e1, float x) {
  float t = constrain((x - e0) / (e1 - e0), 0, 1);
  return t * t * (3 - 2 * t);
}

// where the next mark starts, or null for no mark this time - before IN AREA has its say (see
// startPoint() in the Area tab)
float[] startPointAnywhere() {
  int mode = (int) t("startAt");
  if (mode == 1) {
    // weighted by a map: try spots until the map says yes - light places get more marks (400 tries,
    // so even a map that's dark nearly everywhere - a few small features - is kept to)
    int by = (int) t("startMap");
    boolean inv = t("startInv") > 0.5;
    float x = 0, y = 0;
    for (int k = 0; k < 400; k++) {
      x = random(photo.width);
      y = random(photo.height);
      float m = by <= 0 ? 1 : mapAt(by, x, y);
      if (inv) m = 1 - m;
      if (random(1) < m) break;
    }
    return new float[] { x, y };
  }
  if (mode == 2) {
    // a grid, row by row like reading a page from the top left, each mark a little off its spot.
    // Its spacing goes with the tool's size, times "grid spacing". One pass, then the tool stops
    // until RUN or CARRY ON starts it again at the top left (restartGrid)
    float size = tool.equals("sponge") ? (t("sizeRange_lo") + t("sizeRange_hi")) / 2 : t("size");
    float step = max(3, max(size, 30) * 0.35 * t("gridSize"));
    int cols = ceil(photo.width / step), rows = ceil(photo.height / step);
    Integer at = gridAt.get(tool);
    int i = at == null ? 0 : at;
    if (i >= cols * rows) {
      if (i == cols * rows) println(tool + ": the grid is done - RUN or CARRY ON starts it again");
      gridAt.put(tool, cols * rows + 1);
      gridOver = true;
      return null;
    }
    gridAt.put(tool, i + 1);
    return new float[] { constrain((i % cols + random(1)) * step, 0, photo.width - 1),
                         constrain((i / cols + random(1)) * step, 0, photo.height - 1) };
  }
  if (mode == 3) {
    // round the mouse, only while a button is held down in the output window
    if (!mousePressed || pickClick) return null;
    float sc = width / (float) photo.width;
    return new float[] { constrain(mouseX / sc + randomGaussian() * t("spread"), 0, photo.width - 1),
                         constrain(mouseY / sc + randomGaussian() * t("spread"), 0, photo.height - 1) };
  }
  if (mode == 4) {
    // on the outline (SETUP 3): exactly on its line, anywhere along it - every bit of the line as
    // likely as any other. Its points are every 2 pixels, so a random one is a random spot on it
    String was = tool;
    tool = "outline";
    outlinePlanned();
    tool = was;
    if (outlineX == null || outlineX.length == 0) return null;   // no parts chosen: no marks
    int i = (int) random(outlineX.length);
    return new float[] { constrain(outlineX[i], 0, photo.width - 1), constrain(outlineY[i], 0, photo.height - 1) };
  }
  if (mode == 8) return zoneStart();      // in the zone (the Zone tab)
  if (mode >= 5 && mode <= 7) {
    // a mesh corner, the middle of a mesh triangle, or the middle of a mass: any one of them as
    // likely as any other, so marks crowd where the shapes are small (where there's detail)
    float[] pts = mode == 5 ? meshVertices() : mode == 6 ? meshTriangleMiddles() : blobMiddles();
    if (pts == null || pts.length == 0) {
      String why = mode == 7 ? "the masses aren't ready - SETUP 2" : "the mesh isn't ready - SETUP 4";
      if (!why.equals(startWarned)) println(tool + ": start at " + (mode == 5 ? "vertex" : mode == 6 ? "tri" : "blob") + " - " + why);
      startWarned = why;
      return null;
    }
    startWarned = "";
    int i = (int) random(pts.length / 2);
    return new float[] { constrain(pts[i * 2], 0, photo.width - 1), constrain(pts[i * 2 + 1], 0, photo.height - 1) };
  }
  return new float[] { random(photo.width), random(photo.height) };
}
String startWarned = "";

Paint newPaint(float alpha) {
  Paint p = new Paint();
  p.alpha = alpha;
  p.carry = (int) t("carry");
  if (p.carry == EXP_TWO) {          // two colours, in the expanded zone's brightness (the Zone tab)
    p.carry = TWO;
    p.expBright = true;
  }
  p.pickup = (int) t("pickup");
  p.mix = t("mix");
  if (p.pickup == PICK_RANDOM || random(1) < t("accentChance")) {
    p.accent = true;
    p.accentColour = randomAccent();
    if (p.textured()) p.carry = ONE;
  }
  if (p.textured()) {
    boolean fromCanvas = p.pickup == 1 || (p.pickup == 2 && random(1) < p.mix);
    p.tex = chunkSource(p.pickup, fromCanvas);
    if (p.carry == EXP_CHUNK) p.tex = expandedTex(p.tex, fromCanvas);     // (the Zone tab)
  }
  return p;
}

// the picture a chunk of paint is taken from, for "pick up from" (fromCanvas: the canvas, for the
// canvas or - this time - the mix)
PImage chunkSource(int pickup, boolean fromCanvas) {
  if (pickup == PICK_PALETTE) {
    PImage m = paletteMatchedMasses();
    return m != null ? m : massesImg != null ? massesImg : photo;
  }
  if (pickup == PICK_MESH_PALETTE) {
    PImage m = paletteMatchedMesh();
    return m != null ? m : meshImg != null ? meshImg : photo;
  }
  if (pickup == PICK_ZONE_PHOTO || pickup == PICK_ZONE_PALETTE) {
    int shade = pickup == PICK_ZONE_PHOTO ? ZONE_PHOTO : ZONE_PALETTE;
    return zoneTintReady(shade) ? zoneTintPick[shade] : photo;
  }
  return fromCanvas && canvasSnap != null ? canvasSnap : pickup == 3 && massesImg != null ? massesImg
    : pickup == PICK_MESH && meshImg != null ? meshImg : photo;
}

// What a brush carries, and how it puts it down.
//   one colour     picked up once
//   start to end   the colour where the mark starts, sliding into the colour where it ends
//   two colours    two colours side by side, as if the brush was loaded twice
//   chunk          a strip of the picture where the brush landed, smeared along the mark
//   copy           the picture right under the mark, as if seen through a hole in the shape of it
//   expChunk       chunk, from the picture with its brightness moved to the expanded zone's (the Zone tab)
//   expTwo         two colours, each with the expanded zone's brightness where it's picked up (the Zone tab)
// The paint is picked up from the photo, from what's already on the canvas (wet paint), a mix of
// the two, from the masses (the Masses tab), from the masses matched to SETUP 5's palette (the
// Palette Gen tab) - or "random": a colour from the accent ranges for
// each mark, carried as one colour, like an accent.
class Paint {
  int carry, pickup;
  float mix, alpha;
  boolean accent;
  boolean expBright;         // expTwo: its colours in the expanded zone's brightness
  color accentColour;
  PImage tex;                // chunk and copy: the picture the paint comes from
  color c0, c1;              // the colours the brush loaded (the brush sets these)

  boolean textured() {
    return carryTextured(carry);
  }

  // the colour at (x, y) where this paint is picked up from
  color pickRaw(float x, float y) {
    if (accent) return accentColour;
    if (pickup == 1) return canvasAt(x, y);
    if (pickup == 2) return lerpColor(photoAt(x, y), canvasAt(x, y), mix);
    if (pickup == 3) return massesAt(x, y);
    if (pickup == PICK_PALETTE) return paletteAt(x, y);
    if (pickup == PICK_MESH) return meshAt(x, y);
    if (pickup == PICK_MESH_PALETTE) return meshPaletteAt(x, y);
    if (pickup == PICK_ZONE_PHOTO) return zoneTintAt(ZONE_PHOTO, x, y);
    if (pickup == PICK_ZONE_PALETTE) return zoneTintAt(ZONE_PALETTE, x, y);
    return photoAt(x, y);
  }

  color pick(float x, float y) {
    color c = pickRaw(x, y);
    return vary(expBright && !accent ? zoneBright(c, x, y) : c);
  }

  color vary(color c) {
    return jitter(c);
  }

  // one plain colour (the knife's streaks and ridge)
  Paint flat(color c) {
    Paint p = new Paint();
    p.carry = ONE;
    p.c0 = p.c1 = c;
    return p;
  }

  void begin(PGraphics g) {
    g.noStroke();
    g.beginShape(TRIANGLE_STRIP);
    if (textured()) {
      g.textureMode(IMAGE);
      g.texture(tex);
    }
  }

  // One corner of the mark, at (x, y). t is how far along the mark it is (0 .. 1) and side which
  // edge (0 = one, 1 = the other). For chunk the paint comes from (pickX, pickY), where the brush
  // picked it up; for copy from right under the corner.
  void vertex(PGraphics g, float x, float y, float pickX, float pickY, float t, float side, float a) {
    if (textured()) {
      g.tint(255, a);
      if (carry == CHUNK || carry == EXP_CHUNK) g.vertex(x, y, pickX, pickY);
      else g.vertex(x, y, x, y);
      return;
    }
    color c = carry == START_END ? lerpColor(c0, c1, t) : carry == TWO ? lerpColor(c0, c1, side) : c0;
    g.fill(c, a);
    g.vertex(x, y);
  }

  void end(PGraphics g) {
    g.endShape();
    if (textured()) g.noTint();
  }
}

// whether a carry (the panel's number) puts down a picture - chunk, copy, expChunk - rather than colours
boolean carryTextured(int carry) {
  return carry == CHUNK || carry == COPY || carry == EXP_CHUNK;
}

// a little lighter or darker, a little off in hue and saturation, as much as the jitter sliders say
color jitter(color c) {
  float[] hsb = java.awt.Color.RGBtoHSB(c >> 16 & 255, c >> 8 & 255, c & 255, null);
  float h = hsb[0] + random(-1, 1) * t("jitterH");
  float s = constrain(hsb[1] + random(-1, 1) * t("jitterS"), 0, 1);
  float b = constrain(hsb[2] + random(-1, 1) * t("jitterB"), 0, 1);
  return java.awt.Color.HSBtoRGB(h - floor(h), s, b) | 0xFF000000;
}
