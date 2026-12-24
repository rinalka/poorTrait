// Palette Gen: a palette of 24 colours built on a colour scheme - the panel's SETUP 5 box.
//
// Choose the scheme - complementary (two hues opposite each other), triad (three hues a third of
// the way round from each other) or split complementary (one hue and the two either side of its
// opposite) - and GENERATE makes a palette on it, from a hue picked at random: each of the
// scheme's hues as a run of tones from dark to light, the first hue with the most colours, and a
// few greys tinted by the scheme. Choosing another scheme generates a new palette straight away.
//
// Then, as in RECOLOUR: the "whole palette" sliders turn the hue and change the saturation and
// brightness of every colour, and clicking swatches chooses them so the "chosen colours" sliders
// change just those. Each swatch shows the colour as it was generated on the left and as it is now
// on the right.
//
// There's always a second masses picture (VIEW's "masses (palette)"): the masses
// (SETUP 2) always have 24 paints, and each is given one of the palette's 24 colours - every colour
// used once, shared out so the picture changes as little as it can (a paint may get a colour a
// little off its own). Which colour each paint gets is worked out from the palette as it was generated, so
// changing the colours afterwards (here, or in RECOLOUR's "masses" and "mesh" while a run is going)
// never swaps them about. "keep the masses' lightness" keeps how light or dark each paint was (so the
// picture stays readable even with a palette that hasn't the right darks and lights).
//
// Each tool can paint in the palette's colours: COLOUR's "pick up from: palette" (see further down).
//
// The palette and what's been done to it are kept on the panel (Gui's paletteBase and paletteAdj)
// and saved with the settings.

final int PALETTE_SIZE = 24;
String[] schemeNames = { "complementary", "triad", "split complementary" };

PImage paletteMassesImg;       // the masses in the palette's colours (null until there are masses and a palette)
String paletteMassesKey = "";

// a new palette on scheme `scheme`, from a random hue. Returns the colours and, last, the base hue
// (in degrees) as a number of its own
int[] generatePalette(int scheme, java.util.Random rnd) {
  float base = rnd.nextFloat() * 360;
  float[] hues;
  int[] counts;
  if (scheme == 1) {
    hues = new float[] { base, base + 120, base + 240 };
    counts = new int[] { 9, 6, 6 };
  } else if (scheme == 2) {
    hues = new float[] { base, base + 150, base + 210 };
    counts = new int[] { 11, 5, 5 };
  } else {
    hues = new float[] { base, base + 180 };
    counts = new int[] { 12, 9 };
  }
  int[] out = new int[PALETTE_SIZE + 1];
  int n = 0;
  for (int g = 0; g < hues.length; g++) {
    // this hue's own character: how strong its colours are, and how far they wander from it
    float sat = 0.45 + 0.45 * rnd.nextFloat();
    float wander = 6 + 10 * rnd.nextFloat();
    int k = counts[g];
    for (int j = 0; j < k; j++) {
      float t = (j + 0.2 + 0.6 * rnd.nextFloat()) / k;           // dark .. light
      float b = 0.16 + 0.8 * t;
      // strongest in the middle tones, paler in the lights and duller in the darks
      float s = sat * (0.45 + 0.55 * sin(PI * min(1, t * 1.15))) * (0.8 + 0.4 * rnd.nextFloat());
      // the lights lean a little towards yellow and the darks away from it, as paint does
      float h = hues[g] + (rnd.nextFloat() - 0.5) * 2 * wander + towardsYellow(hues[g]) * (t - 0.5) * 16;
      out[n++] = hsbColour(h, s, b);
    }
  }
  // greys tinted by the scheme: a near black, a middle and a near white
  float[] greyB = { 0.12, 0.5, 0.93 };
  for (int j = 0; j < 3; j++) {
    float h = hues[j % hues.length] + (rnd.nextFloat() - 0.5) * 20;
    out[n++] = hsbColour(h, 0.05 + 0.1 * rnd.nextFloat(), greyB[j] + (rnd.nextFloat() - 0.5) * 0.06);
  }
  out[PALETTE_SIZE] = round(base);
  return out;
}

// +1 if turning hue h up moves it towards yellow (60 degrees), -1 if turning it down does
float towardsYellow(float h) {
  float d = ((60 - h) % 360 + 540) % 360 - 180;
  return d >= 0 ? 1 : -1;
}

// a colour from hue (degrees, any number), saturation and brightness (0 .. 1). java.awt's, not
// color() - this is called from the panel's thread
int hsbColour(float h, float s, float b) {
  h = h / 360;
  return java.awt.Color.HSBtoRGB(h - floor(h), constrain(s, 0, 1), constrain(b, 0, 1)) | 0xFF000000;
}

// Every frame: the masses in the palette's colours, made again when the masses, the palette or the
// two sliders change
void updatePaletteMasses() {
  if (massShown == null) {
    paletteMassesImg = null;
    paletteMassesKey = "";
    return;
  }
  int[] pal = panel.paletteFinal();
  if (pal.length == 0) {
    paletteMassesImg = null;
    return;
  }
  String key = System.identityHashCode(massShown) + " " + java.util.Arrays.toString(lookShown) + " "
    + java.util.Arrays.toString(pal) + " " + v("paletteKeepLight");
  if (key.equals(paletteMassesKey) && paletteMassesImg != null) return;
  if (paletteMassesImg != null && recolourHeld()) return;
  paletteMassesKey = key;
  int[] paints = adjustedPalette(massShown.rgb), choice = paletteMassChoice(massShown, pal);
  float keep = v("paletteKeepLight");
  float[] ml = new float[3], pl = new float[3];
  int[] mapped = new int[paints.length];
  for (int m = 0; m < paints.length; m++) {
    // the palette colour, moved back towards the paint's own lightness as much as "keep" says
    toLab(paints[m], ml);
    toLab(pal[choice[m]], pl);
    mapped[m] = fromLab(lerp(pl[0], ml[0], keep), pl[1], pl[2]);
  }
  paletteMassesImg = massesPicture(massShown, mapped);
}

// which palette colour each of the masses' (r's) paints is given, for the masses in the
// palette's colours and IN AREA's Masses Color. It goes by the palette as it was
// generated, not as it is now (pal), so reworking the colours leaves each with the masses it has;
// it's only worked out again for a new palette, or when the masses or their colours change. The
// same array is given back until then
int[] massChoice, massChoiceBase, massChoicePaints;
MassResult massChoiceFor;

int[] paletteMassChoice(MassResult r, int[] pal) {
  int[] base = panel.paletteBase, paints = adjustedPalette(r.rgb);
  if (base.length != pal.length) base = pal;
  if (r == massChoiceFor && java.util.Arrays.equals(base, massChoiceBase)
    && java.util.Arrays.equals(paints, massChoicePaints)) return massChoice;
  int[] size = new int[r.rgb.length];
  for (int p : r.paintOf) size[p]++;
  massChoice = paletteMassPaints(paints, size, base);
  massChoiceFor = r;
  massChoiceBase = base.clone();
  massChoicePaints = paints;
  return massChoice;
}

// each of the masses' paints given a palette colour (its number), one each: the masses have as many
// paints as the palette has colours (MASS_PAINTS), and each palette colour goes to one paint, so
// every one of them is used. They're shared out so the paints, all together, change as little as
// possible (in Lab, where distance matches how different colours look - lightness counting a
// little less, as "keep the masses' lightness" can put it back; a big paint's change counting
// more than a small one's). So a paint may get its second or third nearest colour, a little off,
// when another paint needs its nearest more
int[] paletteMassPaints(int[] paints, int[] size, int[] pal) {
  float[][] pl = new float[pal.length][3], ml = new float[paints.length][3];
  for (int p = 0; p < pal.length; p++) toLab(pal[p], pl[p]);
  for (int m = 0; m < paints.length; m++) toLab(paints[m], ml[m]);
  long total = 0;
  for (int s : size) total += s;
  // the cost of each paint taking each colour; a square table, with empty rows or columns if
  // there are more of one than the other
  int n = max(paints.length, pal.length);
  double[][] cost = new double[n][n];
  for (int m = 0; m < paints.length; m++) {
    double weight = 0.5 + 0.5 * paints.length * size[m] / (double) max(1, total);   // bigger paints count more
    for (int p = 0; p < pal.length; p++) {
      double d = sqrt(0.6 * sq(ml[m][0] - pl[p][0]) + sq(ml[m][1] - pl[p][1]) + sq(ml[m][2] - pl[p][2]));
      cost[m][p] = d * weight;
    }
  }
  int[] given = assignment(cost);
  int[] out = new int[paints.length];
  for (int m = 0; m < paints.length; m++) {
    int p = given[m];
    if (p >= pal.length) {
      // more paints than colours (only with a palette of fewer colours): the nearest
      float best = Float.MAX_VALUE;
      for (int q = 0; q < pal.length; q++) {
        float d = 0.6 * sq(ml[m][0] - pl[q][0]) + sq(ml[m][1] - pl[q][1]) + sq(ml[m][2] - pl[q][2]);
        if (d < best) { best = d; p = q; }
      }
    }
    out[m] = p;
  }
  return out;
}

// the cheapest way to give each row of a square table of costs its own column (the Hungarian
// method). Returns each row's column
int[] assignment(double[][] a) {
  int n = a.length;
  double[] u = new double[n + 1], v = new double[n + 1];
  int[] p = new int[n + 1], way = new int[n + 1];
  for (int i = 1; i <= n; i++) {
    p[0] = i;
    int j0 = 0;
    double[] minv = new double[n + 1];
    java.util.Arrays.fill(minv, Double.MAX_VALUE);
    boolean[] used = new boolean[n + 1];
    do {
      used[j0] = true;
      int i0 = p[j0], j1 = 0;
      double delta = Double.MAX_VALUE;
      for (int j = 1; j <= n; j++) {
        if (used[j]) continue;
        double cur = a[i0 - 1][j - 1] - u[i0] - v[j];
        if (cur < minv[j]) { minv[j] = cur; way[j] = j0; }
        if (minv[j] < delta) { delta = minv[j]; j1 = j; }
      }
      for (int j = 0; j <= n; j++) {
        if (used[j]) { u[p[j]] += delta; v[j] -= delta; }
        else minv[j] -= delta;
      }
      j0 = j1;
    } while (p[j0] != 0);
    do {
      int j1 = way[j0];
      p[j0] = p[j1];
      j0 = j1;
    } while (j0 != 0);
  }
  int[] rowCol = new int[n];
  for (int j = 1; j <= n; j++) if (p[j] > 0) rowCol[p[j] - 1] = j - 1;
  return rowCol;
}

// Every frame: how much of the picture each palette colour covers in the masses in the palette's
// colours (for IN AREA's strip, which shows it - a colour no mass is given has no area),
// worked out again when the masses or the palette change
String paletteUseFor = "";

void updatePaletteUse() {
  int[] pal = panel.paletteFinal();
  String key = massShown == null || pal.length == 0 ? "" : System.identityHashCode(massShown) + " "
    + java.util.Arrays.toString(paletteMassChoice(massShown, pal));
  if (key.equals(paletteUseFor)) return;
  paletteUseFor = key;
  if (key.equals("")) {
    panel.paletteUse = new float[0];
    return;
  }
  MassResult r = massShown;
  int[] choice = paletteMassChoice(r, pal);
  float[] use = new float[pal.length];
  for (int p : r.paintOf) use[choice[p]]++;
  for (int i = 0; i < use.length; i++) use[i] /= r.paintOf.length;
  panel.paletteUse = use;
}

// the palette colour the masses are given at (x, y) on the photo, or -1 (with why, on the console)
int paletteColourAt(float x, float y) {
  int[] pal = panel.paletteFinal();
  if (pal.length == 0) { println("no palette yet - make one in SETUP 5"); return -1; }
  MassResult r = massShown;
  if (r == null) { println("the masses aren't ready yet"); return -1; }
  int mx = constrain((int) (x * r.w / photo.width), 0, r.w - 1);
  int my = constrain((int) (y * r.h / photo.height), 0, r.h - 1);
  return paletteMassChoice(r, pal)[r.paintOf[mx + my * r.w]];
}

// CIE Lab (D65) back to an sRGB colour - toLab (the Masses tab) the other way
int fromLab(float L, float A, float B) {
  float fy = (L + 16) / 116, fx = fy + A / 500, fz = fy - B / 200;
  float x = labFInv(fx) * 0.95047, y = labFInv(fy), z = labFInv(fz) * 1.08883;
  float r = 3.2406 * x - 1.5372 * y - 0.4986 * z;
  float g = -0.9689 * x + 1.8758 * y + 0.0415 * z;
  float b = 0.0557 * x - 0.2040 * y + 1.0570 * z;
  return rgbOf(gamma8(r), gamma8(g), gamma8(b));
}
float labFInv(float t) { return t > 0.206893 ? t * t * t : (t - 16.0 / 116) / 7.787; }
int gamma8(float v) {
  v = constrain(v, 0, 1);
  v = v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055;
  return round(v * 255);
}

// ---------------------------------------------------------------- pick up from: palette
// A tool's COLOUR "pick up from: palette": the palette colour of the mass under the point. Each of
// the masses' 24 paints is given one of SETUP 5's 24 colours, one each (paletteMassChoice above -
// the same as VIEW's "masses (palette)" and IN AREA's Masses Color), and the tool takes
// that colour exactly as it is in the palette - nothing is matched or blended.
// It's worked out as a picture like the masses' own, and made again when the masses or the
// palette change.

final int PICK_PALETTE = 5;
PImage paletteMatched;         // the masses, each paint in its palette colour (null: make it again)
String paletteMatchedFor = "";

// Every frame: forget the pictures (the mesh's too, the Mesh tab) if the masses, the mesh or the
// palette have changed - but not until a RECOLOUR slider is let go
void updatePaletteMatch() {
  if (recolourHeld()) return;
  String meshKey = System.identityHashCode(meshPalIndex) + " " + java.util.Arrays.toString(panel.paletteFinal());
  if (!meshKey.equals(meshMatchedFor)) {
    meshMatchedFor = meshKey;
    meshMatched = null;
  }
  String key = massShown == null ? "" : System.identityHashCode(massShown) + " " + java.util.Arrays.toString(lookShown)
    + " " + java.util.Arrays.toString(panel.paletteFinal());
  if (!key.equals(paletteMatchedFor)) {
    paletteMatchedFor = key;
    paletteMatched = null;
  }
}

// the masses in the palette's colours (null if there are no masses yet). A tool picking up from
// the palette before SETUP 5 has made one makes one, as clicking SETUP 5 does - otherwise it would
// quietly paint the masses' colours, which look like the photo's
boolean paletteMassesWarned = false;

PImage paletteMatchedMasses() {
  if (massShown == null) {
    if (!paletteMassesWarned) println("palette: the masses aren't ready yet - using the photo's colours until they are");
    paletteMassesWarned = true;
    return null;
  }
  paletteMassesWarned = false;
  if (panel.paletteBase.length == 0) {
    panel.newPalette();
    println("palette: SETUP 5 hadn't made one yet - made one (open SETUP 5 to change it)");
  }
  if (paletteMatched == null) {
    int[] pal = panel.paletteFinal();
    if (pal.length == 0) return null;
    int[] choice = paletteMassChoice(massShown, pal), mapped = new int[choice.length];
    for (int m = 0; m < choice.length; m++) mapped[m] = pal[choice[m]];
    paletteMatched = massesPicture(massShown, mapped);
  }
  return paletteMatched;
}

color paletteAt(float x, float y) {
  PImage m = paletteMatchedMasses();
  return m == null ? massesAt(x, y) : m.pixels[pixelIndex(x, y)];
}

// the palette as a picture, for SAVE: the 24 colours as they are now, 6 to a row
PImage palettePicture() {
  int[] pal = panel.paletteFinal();
  if (pal.length == 0) return null;
  int cell = 80, cols = 6, rows = (pal.length + cols - 1) / cols;
  PImage img = createImage(cols * cell, rows * cell, RGB);
  img.loadPixels();
  for (int y = 0; y < img.height; y++) {
    for (int x = 0; x < img.width; x++) {
      int i = (y / cell) * cols + x / cell;
      img.pixels[y * img.width + x] = i < pal.length ? pal[i] : 0xFF202020;
    }
  }
  img.updatePixels();
  return img;
}


// ---------------------------------------------------------------- all of the palette used
// Colours (in Lab, each with a weight - how much of the picture it is) each given one of the palette's
// colours (its number): its nearest (lightness counting a little less - or as much as lightWeight says), but shifted so that every palette
// colour gets at least SPREAD_LEAST of an even share of the picture. Nearest alone ends up using only the
// few palette colours closest to the photo's; here a colour that's short takes the colours that lose least
// by moving to it, till it has enough. So each colour still goes where it fits best, and none goes unused
final float SPREAD_LEAST = 0.5;

int[] spreadOverPalette(float[][] lab, float[] weight, int[] pal) {
  return spreadOverPalette(lab, weight, pal, 0.6);
}

int[] spreadOverPalette(float[][] lab, float[] weight, int[] pal, float lightWeight) {
  int n = lab.length, P = pal.length;
  float[][] pl = new float[P][3];
  for (int p = 0; p < P; p++) toLab(pal[p], pl[p]);
  float[] d = new float[n * P];
  float total = 0;
  for (int i = 0; i < n; i++) {
    total += weight[i];
    for (int p = 0; p < P; p++) {
      d[i * P + p] = sqrt(lightWeight * sq(lab[i][0] - pl[p][0]) + sq(lab[i][1] - pl[p][1]) + sq(lab[i][2] - pl[p][2]));
    }
  }
  float least = SPREAD_LEAST * total / P;
  // first each to its nearest
  int[] choice = new int[n];
  float[] share = new float[P];
  for (int i = 0; i < n; i++) {
    int best = 0;
    for (int p = 1; p < P; p++) if (d[i * P + p] < d[i * P + best]) best = p;
    choice[i] = best;
    share[best] += weight[i];
  }
  // then each colour that's short, the scarcest first, takes the colours that lose least by moving to it -
  // never from a colour that would be left short itself, and never one another short colour has taken
  boolean[] taken = new boolean[n];
  Integer[] order = new Integer[P];
  for (int p = 0; p < P; p++) order[p] = p;
  final float[] sh = share;
  java.util.Arrays.sort(order, (u, v) -> Float.compare(sh[u], sh[v]));
  for (int p : order) {
    if (share[p] >= least) continue;
    Integer[] cand = new Integer[n];
    int m = 0;
    for (int i = 0; i < n; i++) if (choice[i] != p && !taken[i]) cand[m++] = i;
    final int q = p;
    final int[] ch = choice;
    java.util.Arrays.sort(cand, 0, m, (u, v) -> Float.compare(d[u * P + q] - d[u * P + ch[u]], d[v * P + q] - d[v * P + ch[v]]));
    for (int k = 0; k < m && share[p] < least; k++) {
      int i = cand[k], from = choice[i];
      if (share[from] - weight[i] < least) continue;
      share[from] -= weight[i];
      share[p] += weight[i];
      choice[i] = p;
      taken[i] = true;
    }
    for (int i = 0; i < n; i++) if (choice[i] == p) taken[i] = true;
  }
  return choice;
}

// VIEW's "photo (palette)": the photo, each pixel in a palette colour - its nearest, spread so every one of
// them is used (spreadOverPalette). The photo's colours are first gathered into 32 x 32 x 32 boxes (each
// box's colours averaged), so it's those that are matched. Made again when the palette or the photo changes
PImage photoPalImg;
String photoPalFor = "";

PImage photoPalettePicture() {
  if (photo == null) return null;
  if (panel.paletteBase.length == 0) panel.newPalette();
  int[] pal = panel.paletteFinal();
  if (pal.length == 0) return photo;
  String key = System.identityHashCode(photo) + " " + java.util.Arrays.toString(pal);
  if (key.equals(photoPalFor) && photoPalImg != null) return photoPalImg;
  photo.loadPixels();
  int B = 32 * 32 * 32;
  float[] sr = new float[B], sg = new float[B], sb = new float[B], count = new float[B];
  int[] boxOf = new int[photo.pixels.length];
  for (int i = 0; i < photo.pixels.length; i++) {
    int c = photo.pixels[i], r = c >> 16 & 255, g = c >> 8 & 255, b = c & 255;
    int k = (r >> 3) << 10 | (g >> 3) << 5 | (b >> 3);
    boxOf[i] = k;
    sr[k] += r;
    sg[k] += g;
    sb[k] += b;
    count[k]++;
  }
  // the boxes in use, as colours to match
  int[] item = new int[B];
  int n = 0;
  for (int k = 0; k < B; k++) item[k] = count[k] > 0 ? n++ : -1;
  float[][] lab = new float[n][3];
  float[] weight = new float[n];
  for (int k = 0; k < B; k++) {
    if (item[k] < 0) continue;
    float m = count[k];
    toLab(0xFF000000 | round(sr[k] / m) << 16 | round(sg[k] / m) << 8 | round(sb[k] / m), lab[item[k]]);
    weight[item[k]] = m;
  }
  int[] choice = spreadOverPalette(lab, weight, pal);
  PImage img = createImage(photo.width, photo.height, RGB);
  img.loadPixels();
  for (int i = 0; i < boxOf.length; i++) img.pixels[i] = pal[choice[item[boxOf[i]]]] | 0xFF000000;
  img.updatePixels();
  photoPalImg = img;
  photoPalFor = key;
  return img;
}
