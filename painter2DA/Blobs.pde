// Blobs: the small pieces the masses (SETUP 2, the Masses tab) are made from - the photo is first cut
// into blobs ("blobs" on SETUP 2's slider), then neighbouring blobs close in colour are joined into the
// masses' regions. These are the blobs, before the joining (MassResult's blobOf).
//
// VIEW's "blobs" shows them: each blob in a colour of its own, with a dark line round it, so it's
// easy to see where one ends and the next starts. (FILL's "fill each blob" fills them - the Fill tab.)

MassResult blobsFor;               // what blobsImg was made from
PImage blobsImg;                   // VIEW's "blobs"

// whether there are blobs yet (and blobsImg is for the masses now)
boolean blobsReady() {
  MassResult r = massShown;
  if (r == null || r.blobOf == null) return false;
  if (r == blobsFor) return true;
  blobsImg = null;
  blobsFor = r;
  return true;
}

// VIEW's "blobs": each blob a colour of its own (the same each time), with a dark line round it
PImage blobsPicture() {
  if (!blobsReady()) return null;
  if (blobsImg != null) return blobsImg;
  MassResult r = blobsFor;
  PImage img = createImage(r.w, r.h, RGB);
  img.loadPixels();
  for (int i = 0; i < r.blobOf.length; i++) {
    int k = r.blobOf[i], x = i % r.w, y = i / r.w;
    boolean edge = (x + 1 < r.w && r.blobOf[i + 1] != k) || (y + 1 < r.h && r.blobOf[i + r.w] != k);
    if (edge) {
      img.pixels[i] = 0xFF1E1E1E;
      continue;
    }
    // (a hue for each blob from its number, spread round by the golden angle so neighbours differ)
    float h = (k * 0.618034f) % 1;
    img.pixels[i] = java.awt.Color.HSBtoRGB(h, 0.35 + 0.25 * ((k * 7) % 3) / 2.0, 0.8 + 0.15 * ((k * 5) % 2)) | 0xFF000000;
  }
  img.updatePixels();
  blobsImg = img;
  return img;
}
