// SETUP 6, FIELD: a direction field of your own, for MOVEMENT's fourth choice, "the field".
//
// It's made of pieces, added up, each as much as its slider in the box says:
//   the form          around it or across it, from normal.png (as MOVEMENT's first two choices)
//   the photo's edges  along the edges in the photo itself - folds, strands of hair, the grain of things
//   a wave            one direction, bending to and fro - so the spaces between the swirls flow
//   swirls            dropped on the picture: round in circles, or winding one way or the other
//   guides            lines drawn on the picture: marks nearby go along them, less the further away
// A direction has no front or back, so they're added as twice their angle (as along the outline is).
// Where pieces disagree they cancel - the field is weak there, and marks keep going the way they were.
//
// With the box open, the picture shows the field (VIEW's MAPS "field") with the swirls (orange) and
// guides (blue) on it, and the mouse on the picture edits them:
//   drop swirls   click and drag out a swirl (its size). Drag a swirl's middle to move it, its ring to
//                 size it. Middle-click its middle to wind it the other way; right-click it to take it away
//   draw guides   drag to draw a line. Right-click a line to take it away
// (For a line field which way round a swirl turns makes no difference - only how it winds does: its
// "spiral", from -1, winding one way, through 0, circles, to 1, winding the other.)
//
// The swirls and guides are kept as shares of the photo's width, so they stay put on the picture, and
// SAVE writes them in the .json ("field") - LOAD SETTINGS and scripts put them back.
//
// The field is made on a coarse grid (the longest side 512 cells, 256 while a swirl or guide is being
// dragged), and made again whenever a piece or one of the box's sliders changes.

class FieldSwirl {
  float x, y, r;          // the middle and the size, as shares of the photo's width (y too, so it's round)
  float spiral;           // -1 .. 1: winding one way, circles (0), the other way
}

// (each replaced whole when one's added or taken away - other threads may be reading them)
ArrayList<FieldSwirl> fieldSwirls = new ArrayList<FieldSwirl>();
ArrayList<float[]> fieldGuides = new ArrayList<float[]>();     // each x0, y0, x1, y1 ... as shares of the width
int fieldVersion = 0;             // changed whenever a piece changes
int formVersion = 0;              // changed whenever the form's field is made (the Field tab)
boolean alongDesigned = false;    // MOVEMENT's fourth choice (set by useTool)
boolean fieldDragging = false;    // a swirl or guide is being dragged: the coarser grid

float[] dfCos, dfSin;             // twice each cell's angle, as much as the field says
int dfW, dfH;
float dfCell;
String dfFor = "";

// what the field is made from now - when it changes, it's made again
String designedKey() {
  String k = faceName + " " + photo.width + "x" + photo.height + " " + formVersion + " " + fieldVersion + (fieldDragging ? " d" : "");
  for (String n : new String[] { "form", "formWay", "edges", "wave", "waveSize", "waveAngle", "swirl", "guide", "reach" }) k += " " + v("field_" + n);
  return k;
}

void designedFieldReady() {
  String key = designedKey();
  if (dfCos != null && key.equals(dfFor)) return;
  dfFor = key;
  int t0 = millis();
  float cell = max(1, max(photo.width, photo.height) / (fieldDragging ? 256.0 : 512.0));
  int gw = max(1, ceil(photo.width / cell)), gh = max(1, ceil(photo.height / cell)), n = gw * gh;
  float[] c2 = new float[n], s2 = new float[n];
  float pw = photo.width;

  // the form: the normal map's slope, turned a quarter to go around it
  float wf = v("field_form");
  boolean across = v("field_formWay") > 0.5;
  if (wf > 0) {
    for (int gy = 0; gy < gh; gy++) for (int gx = 0; gx < gw; gx++) {
      float x = (gx + 0.5) * cell, y = (gy + 0.5) * cell;
      int i = constrain((int) (x * fieldW / photo.width), 0, fieldW - 1) + constrain((int) (y * fieldH / photo.height), 0, fieldH - 1) * fieldW;
      float dx = slopeX[i], dy = slopeY[i];
      if (!across) { float t = dx; dx = -dy; dy = t; }
      addDirection(c2, s2, gx + gy * gw, dx, dy, wf * fieldStrength[i]);
    }
  }

  // the photo's edges (already weighted by how clear they are)
  float we = v("field_edges");
  if (we > 0) {
    photoEdges(gw, gh);
    for (int k = 0; k < n; k++) {
      c2[k] += we * edgeC[k];
      s2[k] += we * edgeS[k];
    }
  }

  // the wave: its direction (0 across the picture, 90 up and down), bending to and fro
  float ww = v("field_wave");
  if (ww > 0) {
    float len = max(4, v("field_waveSize") / 100 * pw), a0 = radians(v("field_waveAngle"));
    for (int gy = 0; gy < gh; gy++) for (int gx = 0; gx < gw; gx++) {
      float x = (gx + 0.5) * cell, y = (gy + 0.5) * cell;
      float a = a0 + 0.6 * sin(TWO_PI * x / len + 0.6 * sin(TWO_PI * y / (1.4 * len)));
      c2[gx + gy * gw] += ww * cos(2 * a);
      s2[gx + gy * gw] += ww * sin(2 * a);
    }
  }

  // the swirls: round the middle, turned out by the spiral, strong inside and fading beyond the ring
  float wsw = v("field_swirl");
  ArrayList<FieldSwirl> sw = fieldSwirls;
  if (wsw > 0) {
    for (FieldSwirl s : sw) {
      float cx = s.x * pw, cy = s.y * pw, r = max(2, s.r * pw), phi = s.spiral * radians(60);
      float cp = cos(phi), sp = sin(phi);
      int x0 = max(0, (int) ((cx - 3 * r) / cell)), x1 = min(gw - 1, (int) ((cx + 3 * r) / cell));
      int y0 = max(0, (int) ((cy - 3 * r) / cell)), y1 = min(gh - 1, (int) ((cy + 3 * r) / cell));
      for (int gy = y0; gy <= y1; gy++) for (int gx = x0; gx <= x1; gx++) {
        float dx = (gx + 0.5) * cell - cx, dy = (gy + 0.5) * cell - cy, d2 = dx * dx + dy * dy;
        if (d2 < 1e-4) continue;
        float d = sqrt(d2), rx = dx / d, ry = dy / d;
        addDirection(c2, s2, gx + gy * gw, -ry * cp + rx * sp, rx * cp + ry * sp, wsw * 2 * exp(-d2 / (2 * r * r)));
      }
    }
  }

  // the guides: out from each line, every cell taking the direction of the bit of line nearest it
  float wg = v("field_guide");
  ArrayList<float[]> gl = fieldGuides;
  if (wg > 0 && gl.size() > 0) {
    float reach = max(1, v("field_reach") / 100 * pw);
    int far = ceil(3 * reach / cell);
    int[] dist = new int[n];
    java.util.Arrays.fill(dist, -1);
    float[] gc = new float[n], gs = new float[n];
    IntList queue = new IntList();
    for (float[] g : gl) {
      for (int i = 0; i + 3 < g.length; i += 2) {
        float ax = g[i] * pw, ay = g[i + 1] * pw, bx = g[i + 2] * pw, by = g[i + 3] * pw;
        float len = dist(ax, ay, bx, by);
        if (len < 1e-3) continue;
        float a = 2 * atan2(by - ay, bx - ax);
        int steps = max(1, ceil(len / (cell * 0.5)));
        for (int q = 0; q <= steps; q++) {
          int gx = (int) (lerp(ax, bx, q / (float) steps) / cell), gy = (int) (lerp(ay, by, q / (float) steps) / cell);
          if (gx < 0 || gy < 0 || gx >= gw || gy >= gh) continue;
          int k = gx + gy * gw;
          if (dist[k] >= 0) continue;
          dist[k] = 0;
          gc[k] = cos(a);
          gs[k] = sin(a);
          queue.append(k);
        }
      }
    }
    for (int h = 0; h < queue.size(); h++) {
      int k = queue.get(h), x = k % gw, y = k / gw;
      if (dist[k] >= far) continue;
      for (int oy = -1; oy <= 1; oy++) for (int ox = -1; ox <= 1; ox++) {
        int nx = x + ox, ny = y + oy;
        if (nx < 0 || ny < 0 || nx >= gw || ny >= gh) continue;
        int m = nx + ny * gw;
        if (dist[m] >= 0) continue;
        dist[m] = dist[k] + 1;
        gc[m] = gc[k];
        gs[m] = gs[k];
        queue.append(m);
      }
    }
    for (int k = 0; k < n; k++) {
      if (dist[k] < 0) continue;
      float d = dist[k] * cell, w = wg * 1.5 * exp(-d * d / (2 * reach * reach));
      c2[k] += w * gc[k];
      s2[k] += w * gs[k];
    }
  }

  // a little smoothing, so where pieces meet they blend
  boxBlur(c2, gw, gh, 1, true);
  boxBlur(c2, gw, gh, 1, false);
  boxBlur(s2, gw, gh, 1, true);
  boxBlur(s2, gw, gh, 1, false);
  dfW = gw;
  dfH = gh;
  dfCell = cell;
  dfCos = c2;
  dfSin = s2;
  if (!fieldDragging) println("the field (SETUP 6) made in " + (millis() - t0) + " ms: " + sw.size() + " swirls, " + gl.size() + " guides");
}

// a direction (dx, dy), `w` of it, added to cell k as twice its angle
void addDirection(float[] c2, float[] s2, int k, float dx, float dy, float w) {
  if (w <= 0) return;
  float a = 2 * atan2(dy, dx);
  c2[k] += w * cos(a);
  s2[k] += w * sin(a);
}

// the field at (x, y), as fieldAt gives it: { dx, dy, strength }
float[] designedFieldAt(float x, float y) {
  int i = constrain((int) (x / dfCell), 0, dfW - 1) + constrain((int) (y / dfCell), 0, dfH - 1) * dfW;
  float c = dfCos[i], s = dfSin[i];
  float a = atan2(s, c) / 2;
  return new float[] { cos(a), sin(a), min(1, sqrt(c * c + s * s)) };
}


// ---------------------------------------------------------------- the photo's edges

// along the photo's edges, on a gw x gh grid: the direction of least change in its lightness (from the
// structure tensor), as twice its angle - as long as the clearest edges, less where it's flat or muddled.
// Kept until the picture or the grid changes
float[] edgeC, edgeS;
String edgesFor = "";

void photoEdges(int gw, int gh) {
  String key = faceName + " " + photo.width + " " + gw + "x" + gh;
  if (key.equals(edgesFor)) return;
  edgesFor = key;
  int n = gw * gh;
  float[] L = gridLightness(gw, gh);
  float[] jxx = new float[n], jxy = new float[n], jyy = new float[n];
  for (int y = 1; y < gh - 1; y++) for (int x = 1; x < gw - 1; x++) {
    int k = x + y * gw;
    float gx = L[k + 1] - L[k - 1], gy = L[k + gw] - L[k - gw];
    jxx[k] = gx * gx;
    jxy[k] = gx * gy;
    jyy[k] = gy * gy;
  }
  for (float[] a : new float[][] { jxx, jxy, jyy }) {
    for (int pass = 0; pass < 2; pass++) {
      boxBlur(a, gw, gh, 3, true);
      boxBlur(a, gw, gh, 3, false);
    }
  }
  float mean = 0;
  for (int k = 0; k < n; k++) mean += (jxx[k] + jyy[k]) / n;
  edgeC = new float[n];
  edgeS = new float[n];
  for (int k = 0; k < n; k++) {
    float e = jxx[k] + jyy[k], dd = jxx[k] - jyy[k], oo = 2 * jxy[k], mag = sqrt(dd * dd + oo * oo);
    if (mag < 1e-9) continue;
    float strength = mag / (e + 1e-9) * min(1, e / (2 * mean + 1e-9));
    // (the gradient's twice-angle turned half round: along the edge, not across it)
    edgeC[k] = -dd / mag * strength;
    edgeS[k] = -oo / mag * strength;
  }
}

// the photo's lightness (0 .. 1) on a gw x gh grid
float[] gridLightness(int gw, int gh) {
  PImage p = photo.copy();
  p.resize(gw, gh);
  p.loadPixels();
  float[] L = new float[gw * gh];
  for (int k = 0; k < L.length; k++) {
    int c = p.pixels[k];
    L[k] = (0.299 * (c >> 16 & 255) + 0.587 * (c >> 8 & 255) + 0.114 * (c & 255)) / 255.0;
  }
  return L;
}


// ---------------------------------------------------------------- VIEW's "field"

// the field as a picture: streaks along it (white noise smeared along the field - line integral
// convolution), coloured by which way they go, over the photo, faintly - more of the photo where
// the field is weak. At the field's grid size
PImage fieldImg;
String fieldImgFor = "";
float[] fieldNoise;

PImage fieldPicture() {
  designedFieldReady();
  if (fieldImg != null && fieldImgFor.equals(dfFor)) return fieldImg;
  fieldImgFor = dfFor;
  int gw = dfW, gh = dfH, n = gw * gh;
  if (fieldNoise == null || fieldNoise.length != n) {
    java.util.Random r = new java.util.Random(7);
    fieldNoise = new float[n];
    for (int k = 0; k < n; k++) fieldNoise[k] = r.nextFloat();
  }
  float[] L = gridLightness(gw, gh);
  float[] ux = new float[n], uy = new float[n], st = new float[n];
  for (int k = 0; k < n; k++) {
    float a = atan2(dfSin[k], dfCos[k]) / 2;
    ux[k] = cos(a);
    uy[k] = sin(a);
    st[k] = min(1, sqrt(dfCos[k] * dfCos[k] + dfSin[k] * dfSin[k]));
  }
  PImage out = createImage(gw, gh, RGB);
  out.loadPixels();
  int steps = 12;
  for (int y = 0; y < gh; y++) for (int x = 0; x < gw; x++) {
    int k = x + y * gw;
    float sum = fieldNoise[k];
    int count = 1;
    for (int way = -1; way <= 1; way += 2) {
      float px = x + 0.5, py = y + 0.5, dx = ux[k] * way, dy = uy[k] * way;
      for (int s = 0; s < steps; s++) {
        px += dx;
        py += dy;
        int qx = (int) px, qy = (int) py;
        if (qx < 0 || qy < 0 || qx >= gw || qy >= gh) break;
        int q = qx + qy * gw;
        sum += fieldNoise[q];
        count++;
        // (the next step the way this cell's line goes, keeping on in the same direction)
        float nx = ux[q], ny = uy[q];
        if (nx * dx + ny * dy < 0) { nx = -nx; ny = -ny; }
        dx = nx;
        dy = ny;
      }
    }
    float streak = constrain(0.5 + (sum / count - 0.5) * 4.5, 0, 1);
    float hue = (atan2(dfSin[k], dfCos[k]) + PI) / TWO_PI;
    int c = java.awt.Color.HSBtoRGB(hue, 0.38, 0.25 + 0.75 * streak);
    float g = 255 * (0.35 + 0.65 * L[k]), mix = 0.2 + 0.55 * st[k];
    out.pixels[k] = color(lerp(g, c >> 16 & 255, mix), lerp(g, c >> 8 & 255, mix), lerp(g, c & 255, mix));
  }
  out.updatePixels();
  fieldImg = out;
  return out;
}


// ---------------------------------------------------------------- editing it with the mouse

FieldSwirl fieldGrab;             // the swirl being dragged
boolean fieldSizing = false;      // ... by its ring (or a new one being drawn out), not its middle
boolean fieldNew = false;
FloatList fieldLine;              // the guide being drawn (photo pixels: x, y, x, y ...)

// how near the mouse has to be to something on the picture, in photo pixels (10 on the screen)
float fieldNear() {
  return 10 * photo.width / (float) width;
}

// a press on the painting's window with the FIELD box open, at (px, py) on the photo
void fieldPressed(float px, float py, int button) {
  float pw = photo.width, near = fieldNear();
  boolean swirls = v("field_mouse") < 0.5;
  if (swirls) {
    // the swirl whose middle is nearest - or whose ring is, or that the press is in
    FieldSwirl mid = null, ring = null, in = null;
    float best = near * 1.5, bestRing = near, bestIn = 1e9;
    for (FieldSwirl s : fieldSwirls) {
      float d = dist(px, py, s.x * pw, s.y * pw);
      if (d < best) { best = d; mid = s; }
      if (abs(d - s.r * pw) < bestRing) { bestRing = abs(d - s.r * pw); ring = s; }
      if (d < s.r * pw && d < bestIn) { bestIn = d; in = s; }
    }
    if (button == RIGHT) {
      FieldSwirl gone = mid != null ? mid : in;
      if (gone != null) {
        ArrayList<FieldSwirl> l = new ArrayList<FieldSwirl>(fieldSwirls);
        l.remove(gone);
        fieldSwirls = l;
        fieldVersion++;
      }
    } else if (button == CENTER) {
      if (mid != null) {
        mid.spiral = -mid.spiral;
        fieldVersion++;
      }
    } else if (mid != null) {
      fieldGrab = mid;
      fieldSizing = false;
    } else if (ring != null) {
      fieldGrab = ring;
      fieldSizing = true;
    } else {
      FieldSwirl s = new FieldSwirl();
      s.x = px / pw;
      s.y = py / pw;
      s.r = 0;
      s.spiral = v("field_spiral");
      ArrayList<FieldSwirl> l = new ArrayList<FieldSwirl>(fieldSwirls);
      l.add(s);
      fieldSwirls = l;
      fieldGrab = s;
      fieldSizing = true;
      fieldNew = true;
    }
    fieldDragging = fieldGrab != null;
    return;
  }
  if (button == RIGHT) {
    // the guide with a point nearest the press
    float[] gone = null;
    float best = near * 1.5;
    for (float[] g : fieldGuides) {
      for (int i = 0; i + 1 < g.length; i += 2) {
        float d = dist(px, py, g[i] * pw, g[i + 1] * pw);
        if (d < best) { best = d; gone = g; }
      }
    }
    if (gone != null) {
      ArrayList<float[]> l = new ArrayList<float[]>(fieldGuides);
      l.remove(gone);
      fieldGuides = l;
      fieldVersion++;
    }
  } else if (button == LEFT) {
    fieldLine = new FloatList();
    fieldLine.append(px);
    fieldLine.append(py);
  }
}

void fieldDragged(float px, float py) {
  float pw = photo.width;
  if (fieldGrab != null) {
    if (fieldSizing) fieldGrab.r = dist(px, py, fieldGrab.x * pw, fieldGrab.y * pw) / pw;
    else {
      fieldGrab.x = px / pw;
      fieldGrab.y = py / pw;
    }
    fieldVersion++;
  } else if (fieldLine != null) {
    int n = fieldLine.size();
    if (dist(px, py, fieldLine.get(n - 2), fieldLine.get(n - 1)) >= fieldNear() * 0.6) {
      fieldLine.append(px);
      fieldLine.append(py);
    }
  }
}

void fieldReleased() {
  float pw = photo.width;
  if (fieldGrab != null && fieldNew && fieldGrab.r * pw < fieldNear() * 3) fieldGrab.r = 0.08;   // a click: a middling swirl
  if (fieldLine != null && fieldLine.size() >= 4) {
    float[] g = fieldLine.array();
    for (int i = 0; i < g.length; i++) g[i] /= pw;
    ArrayList<float[]> l = new ArrayList<float[]>(fieldGuides);
    l.add(g);
    fieldGuides = l;
  }
  if (fieldGrab != null || fieldLine != null) fieldVersion++;
  fieldGrab = null;
  fieldNew = false;
  fieldLine = null;
  fieldDragging = false;
}

// CLEAR SWIRLS, CLEAR GUIDES
void fieldClear(String what) {
  if (what.equals("swirls")) fieldSwirls = new ArrayList<FieldSwirl>();
  else fieldGuides = new ArrayList<float[]>();
  fieldVersion++;
}

// the swirls and guides over the picture, s: the window's pixels for one of the photo's
void drawFieldPieces(float s) {
  float pw = photo.width;
  noFill();
  strokeWeight(2);
  for (FieldSwirl sw : fieldSwirls) {
    float cx = sw.x * pw * s, cy = sw.y * pw * s, r = sw.r * pw * s;
    stroke(0, 120);
    ellipse(cx, cy, 2 * r + 2, 2 * r + 2);
    stroke(255, 150, 40);
    ellipse(cx, cy, 2 * r, 2 * r);
    // which way it winds: a short line across the ring on its right, the way the field goes there
    float phi = sw.spiral * radians(60);
    line(cx + r - 14 * sin(phi), cy - 14 * cos(phi), cx + r + 14 * sin(phi), cy + 14 * cos(phi));
    fill(255, 150, 40);
    noStroke();
    ellipse(cx, cy, 9, 9);
    noFill();
  }
  stroke(70, 200, 255);
  for (float[] g : fieldGuides) {
    beginShape();
    for (int i = 0; i + 1 < g.length; i += 2) vertex(g[i] * pw * s, g[i + 1] * pw * s);
    endShape();
  }
  if (fieldLine != null) {
    beginShape();
    for (int i = 0; i + 1 < fieldLine.size(); i += 2) vertex(fieldLine.get(i) * s, fieldLine.get(i + 1) * s);
    endShape();
  }
}

// what the box says under its title
String fieldStatus() {
  return fieldSwirls.size() + " swirls, " + fieldGuides.size() + " guides" + (panel.fieldOpen ? "   (on the picture: "
    + (v("field_mouse") < 0.5 ? "drag out swirls, right-click one to take it away)" : "drag to draw, right-click to take one away)")
    : "   -  MOVEMENT's \"the field\" follows it");
}


// ---------------------------------------------------------------- saving it

JSONObject fieldJSON() {
  JSONObject j = new JSONObject();
  JSONArray sw = new JSONArray();
  for (FieldSwirl s : fieldSwirls) {
    JSONArray a = new JSONArray();
    a.append(s.x);
    a.append(s.y);
    a.append(s.r);
    a.append(s.spiral);
    sw.append(a);
  }
  j.setJSONArray("swirls", sw);
  JSONArray gl = new JSONArray();
  for (float[] g : fieldGuides) {
    JSONArray a = new JSONArray();
    for (float f : g) a.append(f);
    gl.append(a);
  }
  j.setJSONArray("guides", gl);
  return j;
}

// a saved field's swirls and guides ({ "swirls": [[x, y, r, spiral] ...], "guides": [[x0, y0, x1, y1 ...] ...] },
// all as shares of the photo's width) in place of these
void fieldFromJSON(JSONObject j) {
  ArrayList<FieldSwirl> sl = new ArrayList<FieldSwirl>();
  if (j.hasKey("swirls")) {
    JSONArray sw = j.getJSONArray("swirls");
    for (int i = 0; i < sw.size(); i++) {
      JSONArray a = sw.getJSONArray(i);
      FieldSwirl s = new FieldSwirl();
      s.x = a.getFloat(0);
      s.y = a.getFloat(1);
      s.r = a.getFloat(2);
      s.spiral = a.size() > 3 ? a.getFloat(3) : 0;
      sl.add(s);
    }
  }
  ArrayList<float[]> gl = new ArrayList<float[]>();
  if (j.hasKey("guides")) {
    JSONArray g = j.getJSONArray("guides");
    for (int i = 0; i < g.size(); i++) {
      JSONArray a = g.getJSONArray(i);
      float[] f = new float[a.size()];
      for (int k = 0; k < f.length; k++) f[k] = a.getFloat(k);
      if (f.length >= 4) gl.add(f);
    }
  }
  fieldSwirls = sl;
  fieldGuides = gl;
  fieldVersion++;
}
