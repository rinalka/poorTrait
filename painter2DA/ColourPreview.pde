// The pictures at the top of the panel's COLOUR box, showing what COLOUR FROM and CARRYING mean for
// the tool being set:
//   colour from   a strip of the picture across its middle, as the tool would pick its colours up
//                 from it - the photo, the paint on the canvas, the masses, the palette, the mesh,
//                 the zone - or, for random, a row of colours from the accent ranges
//   carrying      one mark, left to right, loaded the way CARRYING says, from that same strip
// Both are made here, on the painter's side (where the pictures they come from are), every time the
// tool or those two settings change - and every second for the canvas, which changes as it's painted -
// and the panel just shows them (drawColourPreview in the Gui tab).

final int PREVIEW_W = 240, PREVIEW_H = 44, CARRY_W = 240, CARRY_H = 30;
volatile PImage pickPreview, carryPreview;
volatile String pickPreviewText = "", carryPreviewText = "";
String previewFor = "";
int previewAt = -100000;

String[] PICKUP_SAYS = {
  "the photo's colours, where each mark lands",
  "the paint already on the canvas  (changes as you paint)",
  "the photo and the canvas mixed",
  "the masses' flat colours  (SETUP 2)",
  "a random colour from the accent ranges, each mark",
  "the palette's colours, matched to the masses  (SETUP 5)",
  "the mesh's flat colours  (SETUP 4)",
  "the mesh in the palette's colours",
  "the zone's levels, coloured from the photo",
  "the zone's levels, in the palette's colours" };
String[] CARRY_SAYS = {
  "one colour for the whole mark",
  "the colour where it starts, sliding into where it ends",
  "two colours side by side, as if loaded twice",
  "a strip of the picture where it lands, smeared along",
  "the picture right under the mark",
  "chunk, its lightness moved to the expanded zone's",
  "two colours, their lightness the expanded zone's" };

void updateColourPreview() {
  if (panel == null || !panel.ready || photo == null) return;
  String ed = panel.editing;
  int ti = java.util.Arrays.asList(TOOLS).indexOf(ed);
  if (ti < 0 || ti >= PAINT_TOOLS || params.get(ed + "_pickup") == null) return;
  int pickup = (int) v(ed + "_pickup");
  int carry = params.get(ed + "_carry") == null ? -1 : (int) v(ed + "_carry");
  float mix = v(ed + "_mix");
  String key = ed + " " + pickup + " " + carry + " " + nf(mix, 0, 2) + " " + faceName + " "
    + v("accentHue_lo") + v("accentHue_hi") + v("accentSat_lo") + v("accentSat_hi") + v("accentBri_lo") + v("accentBri_hi");
  boolean live = pickup == 1 || pickup == 2;           // (the canvas changes as it's painted)
  if (key.equals(previewFor) && !(live && millis() - previewAt > 1000)) return;
  previewFor = key;
  previewAt = millis();

  Paint p = new Paint();
  p.pickup = pickup;
  p.mix = mix;
  // the strip: across the middle of the picture, a third of its width
  float rw = photo.width * 0.42, rh = rw * PREVIEW_H / PREVIEW_W;
  float rx = (photo.width - rw) / 2, ry = constrain(photo.height * 0.45 - rh / 2, 0, max(0, photo.height - rh));
  PImage a = createImage(PREVIEW_W, PREVIEW_H, ARGB);
  a.loadPixels();
  if (pickup == PICK_RANDOM) {
    int n = 12;
    for (int k = 0; k < n; k++) {
      color c = randomAccent();
      for (int y = 0; y < PREVIEW_H; y++) for (int x = k * PREVIEW_W / n + 1; x < (k + 1) * PREVIEW_W / n - 1; x++) a.pixels[x + y * PREVIEW_W] = c;
    }
  } else {
    for (int y = 0; y < PREVIEW_H; y++) for (int x = 0; x < PREVIEW_W; x++) {
      a.pixels[x + y * PREVIEW_W] = p.pickRaw(rx + (x + 0.5) * rw / PREVIEW_W, ry + (y + 0.5) * rh / PREVIEW_H) | 0xFF000000;
    }
  }
  a.updatePixels();
  pickPreview = a;
  pickPreviewText = pickup == 2 ? "the photo and the canvas mixed:  " + round(mix * 100) + "% canvas" : PICKUP_SAYS[constrain(pickup, 0, PICKUP_SAYS.length - 1)];

  if (carry < 0) {
    carryPreview = null;
    carryPreviewText = "";
    return;
  }
  // the mark: blunt at the start, thinning to the end, along the middle of the strip
  boolean accent = pickup == PICK_RANDOM;
  int shown = accent ? ONE : carry;                      // (random: one accent colour, whatever it carries)
  boolean zone = carry == EXP_CHUNK || carry == EXP_TWO;
  if (carry == EXP_CHUNK) shown = CHUNK;
  if (carry == EXP_TWO) shown = TWO;
  color accentC = randomAccent();
  float sx = rx + rw * 0.06, sy = ry + rh / 2, ex = rx + rw * 0.94;
  float span = ex - sx, halfW = rh * 0.3;
  color c0 = accent ? accentC : p.pickRaw(sx, sy), c1 = accent ? accentC : p.pickRaw(ex, sy);
  color t0 = p.pickRaw(sx, sy - halfW / 2), t1 = p.pickRaw(sx, sy + halfW / 2);
  if (zone) {
    c0 = zoneBright(c0, sx, sy);
    t0 = zoneBright(t0, sx, sy - halfW / 2);
    t1 = zoneBright(t1, sx, sy + halfW / 2);
  }
  PImage b = createImage(CARRY_W, CARRY_H, ARGB);
  b.loadPixels();
  float seed = random(100);
  for (int x = 0; x < CARRY_W; x++) {
    float u = (x - 6) / (float) (CARRY_W - 12);
    if (u < 0 || u > 1) continue;
    float wid = (CARRY_H / 2 - 2) * (1 - 0.65 * u) * (0.9 + 0.2 * noise(seed, u * 6));
    for (int y = 0; y < CARRY_H; y++) {
      float off = (y + 0.5 - CARRY_H / 2.0) / wid;      // -1 .. 1 across the mark
      float cover = constrain((1 - abs(off)) * wid, 0, 1) * constrain(u * 40, 0, 1);
      if (cover <= 0) continue;
      float side = (off + 1) / 2;
      float px = sx + u * span, py = sy + off * halfW;
      color c;
      if (shown == START_END) c = lerpColor(c0, c1, u);
      else if (shown == TWO) c = lerpColor(t0, t1, side);
      else if (shown == CHUNK) {
        c = p.pickRaw(sx, py);                          // (the start's strip, dragged along)
        if (zone) c = zoneBright(c, sx, py);
      } else if (shown == COPY) c = p.pickRaw(px, py);
      else c = c0;
      b.pixels[x + y * CARRY_W] = round(255 * cover) << 24 | (c & 0xFFFFFF);
    }
  }
  b.updatePixels();
  carryPreview = b;
  carryPreviewText = accent ? "one accent colour  (random picks one for each mark)" : CARRY_SAYS[constrain(carry, 0, CARRY_SAYS.length - 1)];
}
