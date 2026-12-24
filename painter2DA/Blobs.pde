// Blobs: the small pieces the masses (SETUP 2, the Masses tab) are made from - the photo is first cut
// into blobs ("blobs" on SETUP 2's slider), then neighbouring blobs close in colour are joined into the
// masses' regions. These are the blobs, before the joining (MassResult's blobOf).
//
// VIEW has two pictures of them, each blob with a dark line round it, so it's easy to see where one ends
// and the next starts:
//   blobs (photo)     each blob the photo's average colour over it
//   blobs (palette)   each blob a colour from SETUP 5's palette - its nearest, spread so all of the
//                     palette's colours are used (spreadOverPalette, the Palette Gen tab)
// (FILL's "fill each blob" fills them - the Fill tab.)

MassResult blobsFor;               // what the pictures were made from
PImage blobsImg, blobsPalImg;      // VIEW's "blobs (photo)" and "blobs (palette)"
int[] blobsPal;                    // ... and the palette that was made from
int[] blobAvg;                     // each blob's average colour (the photo's)
float[] blobArea;                  // ... and how many pixels it has

// whether there are blobs yet (and the pictures are for the masses now)
boolean blobsReady() {
  MassResult r = massShown;
  if (r == null || r.blobOf == null) return false;
  if (r == blobsFor) return true;
  blobsImg = blobsPalImg = null;
  blobAvg = null;
  blobsFor = r;
  return true;
}

// each blob's average colour and size (the photo, at the size the blobs were made at)
void blobAverages() {
  if (blobAvg != null) return;
  MassResult r = blobsFor;
  int n = 0;
  for (int k : r.blobOf) n = max(n, k + 1);
  float[] sr = new float[n], sg = new float[n], sb = new float[n];
  blobArea = new float[n];
  for (int i = 0; i < r.blobOf.length; i++) {
    int k = r.blobOf[i];
    if (k < 0) continue;
    int c = photo.pixels[min(photo.height - 1, (i / r.w) * photo.height / r.h) * photo.width + min(photo.width - 1, (i % r.w) * photo.width / r.w)];
    sr[k] += c >> 16 & 255;
    sg[k] += c >> 8 & 255;
    sb[k] += c & 255;
    blobArea[k]++;
  }
  blobAvg = new int[n];
  for (int k = 0; k < n; k++) {
    float m = max(1, blobArea[k]);
    blobAvg[k] = 0xFF000000 | round(sr[k] / m) << 16 | round(sg[k] / m) << 8 | round(sb[k] / m);
  }
}

// VIEW's "blobs (photo)": each blob the photo's average colour over it
PImage blobsPicture() {
  if (!blobsReady()) return null;
  if (blobsImg != null) return blobsImg;
  blobAverages();
  blobsImg = blobsDrawn(blobAvg);
  return blobsImg;
}

// VIEW's "blobs (palette)": each blob in a palette colour, the nearest to its own but spread so every one of
// the palette's colours is used. Made again when the masses or the palette change. (Without a palette yet,
// SETUP 5 makes one)
PImage blobsPalettePicture() {
  if (!blobsReady()) return null;
  if (panel.paletteBase.length == 0) panel.newPalette();
  int[] pal = panel.paletteFinal();
  if (pal.length == 0) return blobsPicture();
  if (blobsPalImg != null && java.util.Arrays.equals(pal, blobsPal)) return blobsPalImg;
  blobAverages();
  float[][] lab = new float[blobAvg.length][3];
  for (int k = 0; k < blobAvg.length; k++) toLab(blobAvg[k], lab[k]);
  int[] choice = spreadOverPalette(lab, blobArea, pal), colourOf = new int[blobAvg.length];
  for (int k = 0; k < blobAvg.length; k++) colourOf[k] = pal[choice[k]] | 0xFF000000;
  blobsPalImg = blobsDrawn(colourOf);
  blobsPal = pal.clone();
  return blobsPalImg;
}

// the blobs, each in its colour, with a dark line round each
PImage blobsDrawn(int[] colourOf) {
  MassResult r = blobsFor;
  PImage img = createImage(r.w, r.h, RGB);
  img.loadPixels();
  for (int i = 0; i < r.blobOf.length; i++) {
    int k = r.blobOf[i], x = i % r.w, y = i / r.w;
    boolean edge = (x + 1 < r.w && r.blobOf[i + 1] != k) || (y + 1 < r.h && r.blobOf[i + r.w] != k);
    img.pixels[i] = edge || k < 0 ? 0xFF1E1E1E : colourOf[k];
  }
  img.updatePixels();
  return img;
}
