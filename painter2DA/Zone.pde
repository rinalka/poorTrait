// Zone: a picture made from two of the maps, set in the panel's ZONE box (in column 1, under MERGE) - used by IN
// AREA's "Zone" (the Area tab), MOVEMENT's "start at: in zone" (the Marks tab), carry's expChunk and
// expTwo, and as a map of its own, "zone", in the map lists: LINES' and FLOW's (to steer them),
// the "by" rows and START AT's "weighted by map" - in its greys as the ZONE box shows it (mapAt,
// zoneValue below).
//
// Each of the two maps (importance, curvature, depth or light) is cut to 24 greys, levels 0 .. 23,
// from its darkest to its lightest - the depth map's from black, the background, to white, the
// nearest. Wherever the depth map is at 0 (the background), every map is at 0. Each map has a range
// of levels in the zone, and a transparency; the second lies on top of the first. A pixel is in the
// zone if its level on either map is in that map's range (and the map isn't wholly see-through) -
// level 0, black, too. While the ZONE box is open, the output window shows the zone instead of the
// painting: what's in it in its greys (the two maps' blended by their transparency,
// from black to a light grey - never white), and everything that isn't in it white.
//
// There's one zone, shared by every tool.
//
// "expand": the levels left in the zone (each pixel's grey, to the nearest level) spread out so the
// darkest of them is 1 and the lightest 24, the ones between where they fall in proportion - gaps and
// all. Ten levels left, 5 to 15: 5 becomes 1, 15 becomes 24, 6 about 3, and so on. (Just one level
// left: it stays as it was.) Then the zone shows in its expanded greys, and COLOUR's carry "expand"
// (brush, knife, splatter) paints in them: chunk, picked up from a copy of the picture whose
// brightness, level by level of the zone, is moved so its average is the expanded level's (level E:
// E / 24) - its ups and downs within the level kept. Outside the zone the picture is as it was.
// Its carry "expTwo" is two colours, each one's brightness the expanded level's where it's picked up.

final int ZONE_LEVELS = 24;
final int ZONE_LIGHTEST = 200;     // the grey the lightest level shows as (white is "not in the zone")
String[] zoneMapNames = { "importance", "curvature", "depth", "light" };   // (mapNames 1 .. 4)
byte[][] zoneLevel = new byte[zoneMapNames.length][];   // each map's level at each photo pixel
String zoneLevelsFor = "";
boolean[] zoneLeft;          // which levels are left in the zone
boolean[] zoneOn;            // whether each photo pixel is in the zone
byte[] zoneGrey;             // each photo pixel's level in the zone (0 .. 23, the nearest), -1 if not in it
int[] zoneExpanded;          // with expand on: each level's expanded level (1 .. 24); null: not expanded
PImage expandedImg;          // carry expChunk's picture, and what it was made from
String expandedFor = "";
PImage zoneImage;            // the zone, to see
String zoneFor = "";
volatile String zoneStatus = "";
float zoneShare = 0;

// a map's value (0 .. 1) as one of the levels
int zoneLevelOf(float v) {
  return constrain(floor(v * ZONE_LEVELS), 0, ZONE_LEVELS - 1);
}

// map k's levels (k: 0 .. 3, zoneMapNames), for the picture now
byte[] zoneLevels(int k) {
  if (!zoneLevelsFor.equals(faceName + " " + photo.width + "x" + photo.height)) {
    for (int i = 0; i < zoneLevel.length; i++) zoneLevel[i] = null;
    zoneLevelsFor = faceName + " " + photo.width + "x" + photo.height;
  }
  int depth = 2;
  if (zoneLevel[depth] == null) zoneLevel[depth] = mapLevels(3, null);
  if (zoneLevel[k] == null) zoneLevel[k] = mapLevels(k + 1, zoneLevel[depth]);
  return zoneLevel[k];
}

// map m (mapNames) in levels, 0 wherever `background` is (if there is one)
byte[] mapLevels(int m, byte[] background) {
  int w = photo.width, h = photo.height;
  byte[] out = new byte[w * h];
  for (int y = 0; y < h; y++) {
    for (int x = 0; x < w; x++) {
      int i = x + y * w;
      out[i] = (byte) (background != null && background[i] == 0 ? 0 : zoneLevelOf(mapAt(m, x + 0.5, y + 0.5)));
    }
  }
  return out;
}

// the zone, made again if its settings (or the picture) have changed. Returns whether there is one
boolean zoneReady() {
  if (photo == null) return false;
  int a = constrain((int) v("zoneMapA"), 0, 3), b = constrain((int) v("zoneMapB"), 0, 3);
  int aLo = round(v("zoneALevels_lo")), aHi = round(v("zoneALevels_hi"));
  int bLo = round(v("zoneBLevels_lo")), bHi = round(v("zoneBLevels_hi"));
  float aA = 1 - v("zoneAClear"), bA = 1 - v("zoneBClear");
  boolean expand = v("zoneExpand") > 0.5;
  String key = faceName + " " + photo.width + " " + a + " " + aLo + "-" + aHi + " " + nf(aA, 0, 3) + " " + b + " " + bLo + "-" + bHi + " " + nf(bA, 0, 3)
    + (expand ? " expanded" : "");
  if (key.equals(zoneFor)) return true;
  byte[] la = zoneLevels(a), lb = zoneLevels(b);
  int n = photo.width * photo.height, count = 0;
  zoneOn = new boolean[n];
  zoneGrey = new byte[n];
  boolean[] left = new boolean[ZONE_LEVELS];
  zoneLeft = left;
  for (int i = 0; i < n; i++) {
    int da = la[i], db = lb[i];
    float a1 = da >= aLo && da <= aHi ? aA : 0, a2 = db >= bLo && db <= bHi ? bA : 0;
    float al = a2 + a1 * (1 - a2);
    zoneGrey[i] = -1;
    if (al <= 0) continue;                   // not in the zone
    // in it: the second map's level over the first's
    int lv = constrain(round((db * a2 + da * a1 * (1 - a2)) / al), 0, ZONE_LEVELS - 1);
    zoneGrey[i] = (byte) lv;
    left[lv] = true;
    zoneOn[i] = true;
    count++;
  }
  // expand: the lowest level left to 1, the highest to 24, the rest in proportion
  int lo = -1, hi = -1, kinds = 0;
  for (int lv = 0; lv < ZONE_LEVELS; lv++) {
    if (!left[lv]) continue;
    if (lo < 0) lo = lv;
    hi = lv;
    kinds++;
  }
  zoneExpanded = null;
  if (expand && kinds > 0) {
    zoneExpanded = new int[ZONE_LEVELS];
    for (int lv = 0; lv < ZONE_LEVELS; lv++) {
      zoneExpanded[lv] = hi > lo ? 1 + round((lv - lo) * (ZONE_LEVELS - 1) / (float) (hi - lo)) : lv + 1;
    }
  }
  // to see: the levels in greys (expanded ones 1 .. 24 as 0 .. 23), the lightest a light grey
  // (ZONE_LIGHTEST), and white where it isn't in the zone
  PImage img = createImage(photo.width, photo.height, ARGB);
  img.loadPixels();
  for (int i = 0; i < n; i++) {
    int lv = zoneGrey[i];
    if (lv < 0) {
      img.pixels[i] = 0xFFFFFFFF;
      continue;
    }
    if (zoneExpanded != null) lv = zoneExpanded[lv] - 1;
    int g = round(lv * ZONE_LIGHTEST / (float) (ZONE_LEVELS - 1));
    img.pixels[i] = 0xFF000000 | g << 16 | g << 8 | g;
  }
  img.updatePixels();
  zoneImage = img;
  zoneFor = key;
  zoneShare = count / (float) n;
  String levels = kinds == 0 ? "" : zoneExpanded != null && hi > lo ? ",  levels " + (lo + 1) + " .. " + (hi + 1) + " expanded to 1 .. 24"
    : ",  levels " + (lo + 1) + " .. " + (hi + 1);
  zoneStatus = "the zone:  " + nf(100 * zoneShare, 0, 1) + "% of the picture,  " + kinds + " levels left" + levels;
  expandedFor = "";
  return true;
}

// carry expTwo: colour c, picked up at (x, y), with the expanded level's brightness there (E / 24) -
// as it is outside the zone, or without an expanded one
color zoneBright(color c, float x, float y) {
  if (!zoneReady() || zoneExpanded == null) return c;
  int lv = zoneGrey[pixelIndex(constrain(x, 0, photo.width - 1), constrain(y, 0, photo.height - 1))];
  if (lv < 0) return c;
  float[] hsb = java.awt.Color.RGBtoHSB(c >> 16 & 255, c >> 8 & 255, c & 255, null);
  return (c & 0xFF000000) | (java.awt.Color.HSBtoRGB(hsb[0], hsb[1], zoneExpanded[lv] / (float) ZONE_LEVELS) & 0xFFFFFF);
}

// carry expChunk: a copy of `tex` (the picture paint is picked up from) with, in the zone, each level's
// brightness moved so its average is the expanded level's (E / 24) - each pixel's difference from that
// average kept. Without an expanded zone, tex as it is (so it's chunk). Made again when the zone or the
// picture changes - and every frame for the wet canvas, which does
PImage expandedTex(PImage tex, boolean wet) {
  if (!zoneReady() || zoneExpanded == null) return tex;
  String key = zoneFor + " " + System.identityHashCode(tex) + " " + tex.width + "x" + tex.height + (wet ? " " + frameCount : "");
  if (key.equals(expandedFor) && expandedImg != null) return expandedImg;
  int w = tex.width, h = tex.height, pw = photo.width, ph = photo.height;
  tex.loadPixels();
  int[] lvAt = new int[w * h];
  float[] bright = new float[w * h], sum = new float[ZONE_LEVELS];
  int[] count = new int[ZONE_LEVELS];
  float[] hsb = new float[3];
  for (int y = 0; y < h; y++) {
    int py = min(ph - 1, y * ph / h);
    for (int x = 0; x < w; x++) {
      int i = x + y * w, lv = zoneGrey[min(pw - 1, x * pw / w) + py * pw];
      lvAt[i] = lv;
      if (lv < 0) continue;
      int c = tex.pixels[i];
      java.awt.Color.RGBtoHSB(c >> 16 & 255, c >> 8 & 255, c & 255, hsb);
      bright[i] = hsb[2];
      sum[lv] += hsb[2];
      count[lv]++;
    }
  }
  if (expandedImg == null || expandedImg.width != w || expandedImg.height != h) expandedImg = createImage(w, h, ARGB);
  expandedImg.loadPixels();
  for (int i = 0; i < w * h; i++) {
    int c = tex.pixels[i], lv = lvAt[i];
    if (lv < 0) {
      expandedImg.pixels[i] = c;
      continue;
    }
    java.awt.Color.RGBtoHSB(c >> 16 & 255, c >> 8 & 255, c & 255, hsb);
    float b = constrain(bright[i] - sum[lv] / count[lv] + zoneExpanded[lv] / (float) ZONE_LEVELS, 0, 1);
    expandedImg.pixels[i] = (c & 0xFF000000) | (java.awt.Color.HSBtoRGB(hsb[0], hsb[1], b) & 0xFFFFFF);
  }
  expandedImg.updatePixels();
  expandedFor = key;
  return expandedImg;
}

// the zone as a map (mapNames' "zone"): its greys as the ZONE box shows them, 0 .. 1 - its levels from
// black to a light grey (expanded, with expand on), and white where it isn't in the zone. (Checked
// once a frame: whole maps are made from it a pixel at a time)
int zoneValueFrame = -1;
boolean zoneValueOK;

float zoneValue(float x, float y) {
  if (zoneValueFrame != frameCount) {
    zoneValueOK = zoneReady();
    zoneValueFrame = frameCount;
  }
  if (!zoneValueOK) return 1;
  int lv = zoneGrey[pixelIndex(constrain(x, 0, photo.width - 1), constrain(y, 0, photo.height - 1))];
  if (lv < 0) return 1;
  if (zoneExpanded != null) lv = zoneExpanded[lv] - 1;
  return lv * ZONE_LIGHTEST / (float) (ZONE_LEVELS - 1) / 255;
}

// what the zone is now, for the maps made from it to know when to be made again
String zoneKey() {
  zoneReady();
  return zoneFor;
}

// the zone's level at (x, y) (0 .. 23), or -1 where it isn't in the zone - after zoneReady()
int zoneLevelAt(float x, float y) {
  return zoneGrey[pixelIndex(constrain(x, 0, photo.width - 1), constrain(y, 0, photo.height - 1))];
}

boolean inZone(float x, float y) {
  return zoneOn != null && zoneOn[pixelIndex(x, y)];
}

// START AT "in zone": a spot at random in the zone (null if none is found - an empty zone, or a tiny one)
float[] zoneStart() {
  if (!zoneReady() || zoneShare <= 0) return null;
  for (int k = 0; k < 200; k++) {
    float x = random(photo.width), y = random(photo.height);
    if (inZone(x, y)) return new float[] { x, y };
  }
  return null;
}

// ZONE's picture on the panel: a strip across the middle of the zone, as the output window shows it
// (greys, or the shades), the same part of the picture as COLOUR's strip. Made again when the zone or
// its shades change; the panel draws it (drawZonePreview in the Gui tab)
volatile PImage zonePreview;
String zonePreviewFor = "";

void updateZonePreview() {
  if (panel == null || !panel.ready || photo == null) return;
  for (int m = 1; m <= 4; m++) if (maps[m] == null) return;     // (the maps it's made from)
  if (!zoneReady() || zoneImage == null) return;
  int shade = constrain((int) v("zoneShade"), ZONE_GREYS, ZONE_PALETTE);
  boolean tinted = shade != ZONE_GREYS && zoneTintReady(shade);
  PImage src = tinted ? zoneTintView[shade] : zoneImage;
  String key = zoneFor + " " + shade + " " + (tinted ? zoneTintFor[shade] : "");
  if (key.equals(zonePreviewFor)) return;
  zonePreviewFor = key;
  int rw = max(1, round(photo.width * 0.42)), rh = max(1, round(rw * PREVIEW_H / (float) PREVIEW_W));
  int rx = (photo.width - rw) / 2, ry = round(constrain(photo.height * 0.45 - rh / 2.0, 0, max(0, photo.height - rh)));
  PImage a = src.get(rx, ry, rw, rh);
  a.resize(PREVIEW_W, PREVIEW_H);
  zonePreview = a;
}

// whether the output window shows the zone: while the ZONE box is open
boolean zoneShowing() {
  return v("zoneOpen") > 0.5;
}

void drawZone() {
  if (!zoneReady()) return;
  int shade = constrain((int) v("zoneShade"), ZONE_GREYS, ZONE_PALETTE);
  image(shade != ZONE_GREYS && zoneTintReady(shade) ? zoneTintView[shade] : zoneImage, 0, 0, width, height);
}

// The zone in colours (ZONE's "shades"): instead of its greys, the masses' colours - their own, from
// the photo (VIEW's "masses (photo)"), or SETUP 5's palette ("masses (palette)"). Every one of the 24 is
// used (spreadOverPalette, the Palette Gen tab): each pixel of the zone gets the colour nearest the
// brightness (Lab lightness) of its level's grey (expanded, with expand on) - lightness counting most,
// and the photo's own colour there choosing between colours of much the same lightness - but spread, so
// that a colour that would hardly be used takes the pixels nearest it till it has its share. So there are
// as many colours (and areas) as the palette has, however many levels are left. Both are maps of their
// own - VIEW's "zone (photo)" and "zone (palette)" - and can be picked up from (COLOUR's pick up) and
// chosen in (IN AREA's Zone Photo / Zone Palette: each colour of the zone is one of SETUP 5's, through the
// masses' paint it is, for the strip and PICK ON THE ZONE). Outside the zone: white to see, the photo to
// pick up from.
final int ZONE_GREYS = 0, ZONE_PHOTO = 1, ZONE_PALETTE = 2;
final float ZONE_LIGHT_WEIGHT = 4;       // how much more the lightness counts than the colour, matching the zone's pixels
int[][] zoneTintPix = new int[3][];      // [shades]: each photo pixel's palette colour, -1 outside the zone
PImage[] zoneTintView = new PImage[3], zoneTintPick = new PImage[3], zoneTintCopy = new PImage[3];
String[] zoneTintFor = { "", "", "" };
int[] zoneTintFrame = { -1, -1, -1 };
boolean[] zoneTintOK = new boolean[3];

// whether the zone in colours (shades 1 or 2) is ready, made again if the zone, the masses or the
// palette have changed (checked once a frame)
boolean zoneTintReady(int shade) {
  if (zoneTintFrame[shade] != frameCount) {
    zoneTintFrame[shade] = frameCount;
    zoneTintOK[shade] = makeZoneTint(shade);
  }
  return zoneTintOK[shade];
}

boolean makeZoneTint(int shade) {
  if (!zoneReady()) return false;
  MassResult r = massShown;
  int[] pal = panel.paletteFinal(), cols, palOf = null;
  if (shade == ZONE_PHOTO) {
    if (r == null || r.rgb == null) return false;
    cols = adjustedPalette(r.rgb);
    if (pal.length > 0) palOf = paletteMassChoice(r, pal);
  } else {
    if (pal.length == 0) return false;
    cols = pal;
  }
  String key = zoneFor + " " + java.util.Arrays.toString(cols) + " " + java.util.Arrays.toString(palOf);
  if (key.equals(zoneTintFor[shade])) return true;
  // what's matched: each level with each of the photo's colours in it (in boxes, 8 to a channel) - its
  // lightness the level's grey's, its colour (Lab's a and b) the photo's there, how much of the zone it is
  int w = photo.width, h = photo.height, B = 512;
  photo.loadPixels();
  float[] sr = new float[ZONE_LEVELS * B], sg = new float[ZONE_LEVELS * B], sb = new float[ZONE_LEVELS * B], count = new float[ZONE_LEVELS * B];
  int[] keyOf = new int[w * h];
  for (int i = 0; i < w * h; i++) {
    int lv = zoneGrey[i];
    if (lv < 0) continue;
    int c = photo.pixels[i], cr = c >> 16 & 255, cg = c >> 8 & 255, cb = c & 255;
    int k = lv * B + ((cr >> 5) << 6 | (cg >> 5) << 3 | (cb >> 5));
    keyOf[i] = k;
    sr[k] += cr;
    sg[k] += cg;
    sb[k] += cb;
    count[k]++;
  }
  float[] levelL = new float[ZONE_LEVELS], lab = new float[3];
  for (int lv = 0; lv < ZONE_LEVELS; lv++) {
    int e = zoneExpanded != null ? zoneExpanded[lv] - 1 : lv;
    int g = round(e * 255 / (float) (ZONE_LEVELS - 1));
    toLab(0xFF000000 | g << 16 | g << 8 | g, lab);
    levelL[lv] = lab[0];
  }
  int[] item = new int[ZONE_LEVELS * B];
  int n = 0;
  for (int k = 0; k < item.length; k++) item[k] = count[k] > 0 ? n++ : -1;
  float[][] labs = new float[n][3];
  float[] weight = new float[n];
  for (int k = 0; k < item.length; k++) {
    if (item[k] < 0) continue;
    float m = count[k];
    toLab(0xFF000000 | round(sr[k] / m) << 16 | round(sg[k] / m) << 8 | round(sb[k] / m), labs[item[k]]);
    labs[item[k]][0] = levelL[k / B];
    weight[item[k]] = m;
  }
  int[] choice = n > 0 ? spreadOverPalette(labs, weight, cols, ZONE_LIGHT_WEIGHT) : new int[0];
  // its pictures: to see (white outside), to pick up from (the photo outside), to COPY (nothing outside)
  PImage see = createImage(w, h, ARGB), pick = createImage(w, h, ARGB), copy = createImage(w, h, ARGB);
  int[] pix = new int[w * h];
  see.loadPixels();
  pick.loadPixels();
  copy.loadPixels();
  boolean[] used = new boolean[cols.length];
  for (int i = 0; i < w * h; i++) {
    if (zoneGrey[i] < 0) {
      pix[i] = -1;
      see.pixels[i] = 0xFFFFFFFF;
      pick.pixels[i] = photo.pixels[i];
      copy.pixels[i] = 0;
      continue;
    }
    int j = choice[item[keyOf[i]]], c = 0xFF000000 | cols[j];
    used[j] = true;
    pix[i] = palOf != null ? palOf[j] : j;
    see.pixels[i] = c;
    pick.pixels[i] = c;
    copy.pixels[i] = c;
  }
  see.updatePixels();
  pick.updatePixels();
  copy.updatePixels();
  zoneTintPix[shade] = pix;
  zoneTintView[shade] = see;
  zoneTintPick[shade] = pick;
  zoneTintCopy[shade] = copy;
  zoneTintFor[shade] = key;
  int kinds = 0, colours = 0;
  for (int lv = 0; lv < ZONE_LEVELS; lv++) if (zoneLeft[lv]) kinds++;
  for (boolean u : used) if (u) colours++;
  println("zone in " + (shade == ZONE_PHOTO ? "the masses' colours" : "the palette's colours") + ": " + kinds + " levels, " + colours + " colours");
  return true;
}

// pick up from "zone (photo)" / "zone (palette)": the zone's colour at (x, y), the photo outside it
color zoneTintAt(int shade, float x, float y) {
  if (!zoneTintReady(shade)) return photoAt(x, y);
  return zoneTintPick[shade].pixels[pixelIndex(constrain(x, 0, photo.width - 1), constrain(y, 0, photo.height - 1))];
}

// PICK ON THE ZONE: the palette colour the zone is at (x, y), or -1 (outside it, or not ready)
int zoneTintPaletteAt(int shade, float x, float y) {
  if (!zoneTintReady(shade)) { println("the zone in colours isn't ready"); return -1; }
  return zoneTintPix[shade][pixelIndex(constrain(x, 0, photo.width - 1), constrain(y, 0, photo.height - 1))];
}

// Every frame, for IN AREA's strip on Zone Photo / Zone Palette: each palette colour's colour in the
// zone (the masses' paint it goes with, for photo) and how much of the picture it covers there
void updateZoneUse() {
  int a = (int) v(panel.editing + "_inArea");
  int shade = a == AREA_ZONE_PHOTO ? ZONE_PHOTO : a == AREA_ZONE_PALETTE ? ZONE_PALETTE : -1;
  if (shade < 0 || !panel.applyOpen || !zoneTintReady(shade)) return;
  String key = shade + " " + zoneTintFor[shade];
  if (key.equals(zoneUseFor)) return;
  zoneUseFor = key;
  int[] pal = panel.paletteFinal();
  int[] cols = pal.clone();
  if (shade == ZONE_PHOTO && massShown != null && pal.length > 0) {
    int[] paints = adjustedPalette(massShown.rgb), choice = paletteMassChoice(massShown, pal);
    for (int m = 0; m < paints.length; m++) if (choice[m] >= 0 && choice[m] < cols.length) cols[choice[m]] = 0xFF000000 | paints[m];
  }
  float[] use = new float[pal.length];
  int[] pix = zoneTintPix[shade];
  for (int p : pix) if (p >= 0 && p < use.length) use[p]++;
  for (int i = 0; i < use.length; i++) use[i] /= pix.length;
  panel.zoneStripColours = cols;
  panel.zoneUse = use;
}
String zoneUseFor = "";
