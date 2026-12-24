// Wet paint: a layer box's WET switch. While it's on, everything on the layer is wet - all of it,
// however long ago it went on (and switched off, all of it is dry again at once). Only BRUSH and
// PALETTE KNIFE notice: on a wet layer each of their marks still puts down the paint it loaded
// (COLOUR's pick up and carry, as on a dry one), but as it moves it picks up the wet paint under it
// and drags it along, so the mark turns from its own paint into a smear of what it went through:
//
//   picks up          how much of the wet paint it takes on (0: none - as if the layer were dry)
//   own paint lasts   how far it goes before the paint it loaded has mostly given way to the wet
//                     paint it's picked up (a few pixels .. 400)
//
// So the share of wet paint in what it lays down, `d` pixels along the mark, is
//   picks up * (1 - 0.5 ^ (d / lasts)).
// The wet paint comes from behind the brush - part from just behind it, part from further back
// (as far as "lasts") - so it's smeared, colour and texture both, along the way the mark went.
// Where it picks up, it also thins the layer's paint (lifts it off: picks up's share of it) before
// it lays its own. The paint's thickness (APPLY's thickness, the Impasto tab) is smeared the
// same way, so ridges under the mark are dragged along it.
//
// What the mark picks up is the layer as it was at the start of the frame (as COLOUR's canvas is) -
// so marks made in the same frame don't smear each other.

boolean wetNow = false;          // the tool painting now is BRUSH or KNIFE, on a wet layer
boolean wetThick = false;        // ... and lays paint with a thickness: smear the height too
float wetPick, wetLasts;
PGraphics wetSnap, wetHSnap, wetHMap;      // the layer and its height at the start of the frame; the height's smears
ArrayList<float[]> wetStrips = new ArrayList<float[]>();   // the smears drawn: x, y, from x, from y, share, for each corner

boolean layerWet(int L) {
  return L >= 0 && L < LAYERS && v("layerWet" + L) > 0.5;
}

// before tool i paints on layer L (and before it's drawn on): whether its marks are wet ones, and if so
// a copy of the layer (and its height) to pick the wet paint up from
void wetBegin(int i, int L, boolean thick) {
  wetNow = (TOOLS[i].equals("brush") || TOOLS[i].equals("knife")) && layerWet(L) && t("wetPick") > 0;
  if (!wetNow) return;
  wetPick = t("wetPick");
  wetLasts = lerp(6, 400, pow(t("wetLasts"), 2));
  wetSnap = copyOf(layers[L], wetSnap);
  wetThick = thick;
  if (thick) wetHSnap = copyOf(heights[L], wetHSnap);
  wetStrips.clear();
}

PGraphics copyOf(PGraphics from, PGraphics to) {
  to = photoSized(to);
  to.beginDraw();
  to.clear();
  to.blendMode(REPLACE);
  to.image(from, 0, 0);
  to.blendMode(BLEND);
  to.endDraw();
  return to;
}

// how much of what's laid down `d` pixels along the mark is wet paint picked up on the way
float wetShare(float d) {
  return wetPick * (1 - pow(0.5, d / wetLasts));
}

// Before a mark is drawn: lift some of the wet paint off under it. The mark is given by its middle
// line (px, py), which way is sideways at each point (sx, sy), and how far its two edges are out
// that way (wl) and the other way (wr)
void wetLift(PGraphics g, float[] px, float[] py, float[] sx, float[] sy, float[] wl, float[] wr) {
  PGL pgl = g.beginPGL();
  pgl.blendEquation(PGL.FUNC_ADD);
  pgl.blendFuncSeparate(PGL.ZERO, PGL.ONE_MINUS_SRC_ALPHA, PGL.ZERO, PGL.ONE_MINUS_SRC_ALPHA);   // takes paint off
  g.noStroke();
  g.fill(0, 255 * 0.6 * wetPick);
  g.beginShape(TRIANGLE_STRIP);
  for (int s = 0; s < px.length; s++) {
    g.vertex(px[s] + sx[s] * wl[s], py[s] + sy[s] * wl[s]);
    g.vertex(px[s] - sx[s] * wr[s], py[s] - sy[s] * wr[s]);
  }
  g.endShape();
  g.flush();
  g.endPGL();          // (back to the tool's blend)
}

// After it's drawn: the wet paint it picked up, over it - from far behind each point (as far as "lasts"),
// then from just behind it, half as strong. `dist` is how far along the mark each point is, `alpha` how
// solid the mark is
void wetSmear(PGraphics g, float[] px, float[] py, float[] sx, float[] sy, float[] wl, float[] wr, float[] dist, float alpha) {
  PGL pgl = g.beginPGL();
  blendLayer(pgl, 0);            // the copy's colours are premultiplied, as the layer's are
  g.noStroke();
  g.textureMode(IMAGE);
  float[] lags = { wetLasts, wetLasts * 0.25 }, strength = { 1, 0.5 };
  for (int k = 0; k < 2; k++) {
    float[] strip = new float[px.length * 10];
    g.beginShape(TRIANGLE_STRIP);
    g.texture(wetSnap);
    for (int s = 0; s < px.length; s++) {
      float[] f = alongMark(px, py, sx, sy, dist, max(0, dist[s] - lags[k]));
      float a = constrain(wetShare(dist[s]) * strength[k] * alpha / 255, 0, 1);
      float[] c = {
        px[s] + sx[s] * wl[s], py[s] + sy[s] * wl[s], f[0] + f[2] * wl[s], f[1] + f[3] * wl[s], a,
        px[s] - sx[s] * wr[s], py[s] - sy[s] * wr[s], f[0] - f[2] * wr[s], f[1] - f[3] * wr[s], a };
      for (int e = 0; e < 10; e += 5) {
        g.tint(255 * c[e + 4], 255 * c[e + 4]);
        g.vertex(c[e], c[e + 1], constrain(c[e + 2], 0, photo.width - 1), constrain(c[e + 3], 0, photo.height - 1));
      }
      arrayCopy(c, 0, strip, s * 10, 10);
    }
    g.endShape();
    if (wetThick) wetStrips.add(strip);
  }
  g.flush();
  g.noTint();
  g.endPGL();
}

// the mark's middle `d` pixels along it, and which way is sideways there: x, y, sx, sy
float[] alongMark(float[] px, float[] py, float[] sx, float[] sy, float[] dist, float d) {
  int n = px.length;
  if (d <= 0 || n < 2) return new float[] { px[0], py[0], sx[0], sy[0] };
  int j = 1;
  while (j < n - 1 && dist[j] < d) j++;
  float f = constrain((d - dist[j - 1]) / max(1e-4, dist[j] - dist[j - 1]), 0, 1);
  return new float[] { lerp(px[j - 1], px[j], f), lerp(py[j - 1], py[j], f), lerp(sx[j - 1], sx[j], f), lerp(sy[j - 1], sy[j], f) };
}

// after the tool has painted on layer L (and its marks' thickness is on the height): the height under the
// smears dragged along with the paint, as strongly as the paint was
void wetEnd(int L) {
  if (!wetNow) return;
  wetNow = false;
  if (!wetThick || wetStrips.isEmpty()) return;
  wetHMap = photoSized(wetHMap);
  wetHMap.beginDraw();
  wetHMap.clear();
  PGL pgl = wetHMap.beginPGL();
  blendLayer(pgl, 0);
  wetHMap.noStroke();
  wetHMap.textureMode(IMAGE);
  for (float[] strip : wetStrips) {
    wetHMap.beginShape(TRIANGLE_STRIP);
    wetHMap.texture(wetHSnap);
    for (int e = 0; e < strip.length; e += 5) {
      wetHMap.tint(255 * strip[e + 4], 255 * strip[e + 4]);
      wetHMap.vertex(strip[e], strip[e + 1], constrain(strip[e + 2], 0, photo.width - 1), constrain(strip[e + 3], 0, photo.height - 1));
    }
    wetHMap.endShape();
  }
  wetHMap.flush();
  wetHMap.noTint();
  wetHMap.endPGL();
  wetHMap.endDraw();
  wetStrips.clear();
  areaClipMask(wetHMap);              // IN AREA (the Area tab)
  PGraphics h = heights[L];
  h.beginDraw();
  pgl = h.beginPGL();
  blendLayer(pgl, 0);
  h.image(wetHMap, 0, 0);
  h.flush();
  h.endPGL();
  h.endDraw();
}
