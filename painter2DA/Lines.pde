// LINES: lines drawn a bit at a time, by a pen, a brush or a knife ("draw with": the Nib tab) - the
// panel's LINES box. Its kinds:
//
//   wander                  lines that wander about the way a hand does (the Pencil tab)
//   darkest creases         along the light map's darkest creases, or the zone's boundaries (the Creases tab)
//   trace the edges         round the edges of a map's dark parts (the Pencil tab)
//   flow from the map       turning towards the way the map's light and dark says (the Pencil tab)
//   trace the area's edges  round the edges of IN AREA's pieces (the Pencil tab)

final int LK_WANDER = 0, LK_CREASES = 1, LK_TRACE = 2, LK_FLOW = 3, LK_AREA = 4;

void paintLines(PGraphics g) {
  if (t("on") < 0.5) return;
  nibBegin(g);
  if (t("kind") == LK_CREASES) paintCreases(g);
  else paintPencils(g);
  nibEnd(g);
}

// the smallest turn from angle a to angle b, -PI .. PI
float angleBetween(float a, float b) {
  return atan2(sin(b - a), cos(b - a));
}

// how many to make this frame from a rate that can be a fraction: 0.3 gives one about 3 frames
// in 10, 2.5 gives two or three
int countFor(float rate) {
  return (int) rate + (random(1) < rate - (int) rate ? 1 : 0);
}

// the colour for a line, pencil, flow ... from the tool's COLOUR settings: the accent now and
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
