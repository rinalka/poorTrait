// SAMPLES: four photos to fill with (FILL, texture, photo - photoFill in the Fill tab). They're found
// on Openverse (openly licensed pictures - no account needed): SEARCH, in the SAMPLES box above MAPS,
// opens a window to type what to look for in; it shows what it finds, a click picks one (up to 4, a
// second click lets it go) and USE THESE downloads them into the samples folder (next to maps), as
// sample1.jpg ... sample4.jpg, in the order they were picked - so they're there next time too.
// (samples.txt there says what each one is and where it came from.) It can be done any time, setup
// or not.

PImage[] samples = new PImage[4];
volatile boolean samplesChanged = true;     // (load them again, in the painter's own thread)
int samplesVersion = 0;                      // (one more each time they're loaded: the panel's pictures of them)
SampleSearch sampleSearch;
String sampleWarned = "";

final String OPENVERSE = "https://api.openverse.org/v1/images/";
final String SAMPLE_AGENT = "PoorTrait-painter";
final int SAMPLE_MAX = 2000;                 // (bigger ones are made this big along their longer side)

String samplesFolder() {
  java.io.File maps = new java.io.File(sketchPath(mapsFolder)).getAbsoluteFile();
  return new java.io.File(maps.getParentFile(), "samples").getPath();
}

java.io.File sampleFile(int i) {
  return new java.io.File(samplesFolder(), "sample" + (i + 1) + ".jpg");
}

// (draw()) the samples, again if they've changed
void loadSamples() {
  if (!samplesChanged) return;
  samplesChanged = false;
  for (int i = 0; i < 4; i++) {
    java.io.File f = sampleFile(i);
    samples[i] = f.exists() ? loadImage(f.getPath()) : null;
    if (samples[i] != null && samples[i].width <= 0) samples[i] = null;
  }
  samplesVersion++;
}

// FILL's chosen sample (null: there isn't one there)
PImage chosenSample() {
  int i = constrain((int) t("photo"), 0, 3);
  PImage s = samples[i];
  if (s == null) {
    String w = "fill: there's no sample " + (i + 1) + " - SEARCH, in SAMPLES, finds some";
    if (!w.equals(sampleWarned)) println(w);
    sampleWarned = w;
  } else sampleWarned = "";
  return s;
}

void openSampleSearch() {
  javax.swing.SwingUtilities.invokeLater(new Runnable() {
    public void run() {
      if (sampleSearch == null) sampleSearch = new SampleSearch();
      sampleSearch.frame.setVisible(true);
      sampleSearch.frame.toFront();
      sampleSearch.words.requestFocusInWindow();
    }
  });
}

java.net.http.HttpClient sampleClient;

byte[] fetchBytes(String url) throws Exception {
  if (sampleClient == null) sampleClient = java.net.http.HttpClient.newBuilder()
    .followRedirects(java.net.http.HttpClient.Redirect.NORMAL)
    .connectTimeout(java.time.Duration.ofSeconds(15)).build();
  java.net.http.HttpRequest q = java.net.http.HttpRequest.newBuilder(java.net.URI.create(url))
    .header("User-Agent", SAMPLE_AGENT).timeout(java.time.Duration.ofSeconds(40)).GET().build();
  java.net.http.HttpResponse<byte[]> r = sampleClient.send(q, java.net.http.HttpResponse.BodyHandlers.ofByteArray());
  if (r.statusCode() == 429) {         // (Openverse lets a program without an account ask only so often)
    String wait = r.headers().firstValue("Retry-After").orElse("");
    throw new Exception("too many searches for now" + (wait.matches("\\d+") ? " - try again in " + wait + " seconds" : " - try again in a while"));
  }
  if (r.statusCode() != 200) throw new Exception("HTTP " + r.statusCode());
  return r.body();
}

// a smaller copy of the picture at url, where the site it's on makes one (Flickr's and Wikimedia's),
// for the search window's little pictures - fetched from there, not Openverse, which only lets a
// program ask it so often. (Otherwise the picture itself)
String smallerUrl(String url) {
  if (url.contains("staticflickr.com")) return url.replaceAll("_[a-z]\\.jpg$", "_n.jpg");      // (320 across)
  java.util.regex.Matcher m = java.util.regex.Pattern.compile("^(https?://upload\\.wikimedia\\.org/wikipedia/[^/]+/)([0-9a-f]/[0-9a-f]{2}/)([^/]+)$").matcher(url);
  if (m.find() && !url.toLowerCase().endsWith(".svg")) return m.group(1) + "thumb/" + m.group(2) + m.group(3) + "/320px-" + m.group(3);
  return url;
}

java.awt.image.BufferedImage fetchImage(String url) {
  if (url == null || url.equals("")) return null;
  try {
    return javax.imageio.ImageIO.read(new java.io.ByteArrayInputStream(fetchBytes(url)));
  } catch (Exception e) {
    return null;
  }
}

// one thing found: what Openverse says about it, and its little picture once it's here
class Found {
  String title, creator, page, url, thumb;
  javax.swing.JToggleButton button;
}

class SampleSearch {
  javax.swing.JFrame frame;
  javax.swing.JTextField words;
  javax.swing.JPanel grid;
  javax.swing.JLabel status;
  javax.swing.JButton use, more;
  ArrayList<Found> found = new ArrayList<Found>();
  ArrayList<Found> chosen = new ArrayList<Found>();
  String query = "";
  int page = 0, pages = 0;
  int searchNo = 0;           // (a search started while another's pictures are still coming stops those)
  final int THUMB = 170;

  SampleSearch() {
    frame = new javax.swing.JFrame("SAMPLES - find 4 photos to fill with");
    frame.setDefaultCloseOperation(javax.swing.WindowConstants.HIDE_ON_CLOSE);
    javax.swing.JPanel top = new javax.swing.JPanel(new java.awt.BorderLayout(8, 0));
    top.setBorder(javax.swing.BorderFactory.createEmptyBorder(8, 8, 8, 8));
    top.add(new javax.swing.JLabel("look for"), java.awt.BorderLayout.WEST);
    words = new javax.swing.JTextField();
    top.add(words, java.awt.BorderLayout.CENTER);
    javax.swing.JButton go = new javax.swing.JButton("SEARCH");
    top.add(go, java.awt.BorderLayout.EAST);
    grid = new javax.swing.JPanel(new java.awt.GridLayout(0, 5, 6, 6));
    grid.setBorder(javax.swing.BorderFactory.createEmptyBorder(6, 6, 6, 6));
    javax.swing.JPanel holder = new javax.swing.JPanel(new java.awt.BorderLayout());
    holder.add(grid, java.awt.BorderLayout.NORTH);
    javax.swing.JScrollPane scroll = new javax.swing.JScrollPane(holder);
    scroll.getVerticalScrollBar().setUnitIncrement(24);
    javax.swing.JPanel bottom = new javax.swing.JPanel(new java.awt.BorderLayout(8, 0));
    bottom.setBorder(javax.swing.BorderFactory.createEmptyBorder(8, 8, 8, 8));
    status = new javax.swing.JLabel("type what to look for, then SEARCH");
    bottom.add(status, java.awt.BorderLayout.CENTER);
    javax.swing.JPanel buttons = new javax.swing.JPanel(new java.awt.FlowLayout(java.awt.FlowLayout.RIGHT, 8, 0));
    more = new javax.swing.JButton("MORE");
    more.setEnabled(false);
    use = new javax.swing.JButton("USE THESE");
    use.setEnabled(false);
    buttons.add(more);
    buttons.add(use);
    bottom.add(buttons, java.awt.BorderLayout.EAST);
    frame.getContentPane().add(top, java.awt.BorderLayout.NORTH);
    frame.getContentPane().add(scroll, java.awt.BorderLayout.CENTER);
    frame.getContentPane().add(bottom, java.awt.BorderLayout.SOUTH);
    java.awt.event.ActionListener search = new java.awt.event.ActionListener() {
      public void actionPerformed(java.awt.event.ActionEvent e) { search(words.getText().trim(), 1); }
    };
    go.addActionListener(search);
    words.addActionListener(search);
    more.addActionListener(new java.awt.event.ActionListener() {
      public void actionPerformed(java.awt.event.ActionEvent e) { search(query, page + 1); }
    });
    use.addActionListener(new java.awt.event.ActionListener() {
      public void actionPerformed(java.awt.event.ActionEvent e) { download(); }
    });
    frame.setSize(5 * (THUMB + 16) + 40, 760);
    frame.setLocationRelativeTo(null);
  }

  // page p of what Openverse finds for q (page 1: a new search, the old ones cleared away)
  void search(final String q, final int p) {
    if (q.equals("")) return;
    final int no = ++searchNo;
    if (p == 1) {
      found.clear();
      chosen.clear();
      grid.removeAll();
      grid.revalidate();
      grid.repaint();
    }
    query = q;
    more.setEnabled(false);
    use.setEnabled(false);
    status.setText("looking for \"" + q + "\" ...");
    new Thread(new Runnable() {
      public void run() {
        try {
          String url = OPENVERSE + "?q=" + java.net.URLEncoder.encode(q, "UTF-8") + "&page_size=20&page=" + p;
          JSONObject j = parseJSONObject(new String(fetchBytes(url), "UTF-8"));
          JSONArray rs = j.getJSONArray("results");
          final int count = j.getInt("result_count", 0), pc = j.getInt("page_count", 0);
          final ArrayList<Found> got = new ArrayList<Found>();
          for (int i = 0; i < rs.size(); i++) {
            JSONObject r = rs.getJSONObject(i);
            Found f = new Found();
            f.title = r.getString("title", "");
            f.creator = r.getString("creator", "");
            f.page = r.getString("foreign_landing_url", "");
            f.url = r.getString("url", "");
            f.thumb = r.getString("thumbnail", "");
            got.add(f);
          }
          javax.swing.SwingUtilities.invokeLater(new Runnable() {
            public void run() {
              if (no != searchNo) return;
              page = p;
              pages = pc;
              for (Found f : got) addFound(f);
              grid.revalidate();
              more.setEnabled(page < pages);
              status.setText(count == 0 ? "nothing found for \"" + q + "\"" : count + " found - click up to 4");
              update();
            }
          });
          // their little pictures, four at a time, from the sites they're on
          java.util.concurrent.ExecutorService pool = java.util.concurrent.Executors.newFixedThreadPool(4);
          for (final Found f : got) {
            pool.submit(new Runnable() {
              public void run() {
                if (no != searchNo) return;
                String small = smallerUrl(f.url);
                java.awt.image.BufferedImage im = fetchImage(small);
                if (im == null && !small.equals(f.url)) im = fetchImage(f.url);
                if (im == null) {
                  javax.swing.SwingUtilities.invokeLater(new Runnable() {
                    public void run() { if (f.button.getIcon() == null) f.button.setText("(no picture)"); }
                  });
                  return;
                }
                float s = min(1, THUMB / (float) max(im.getWidth(), im.getHeight()));
                final javax.swing.ImageIcon icon = new javax.swing.ImageIcon(im.getScaledInstance(max(1, round(im.getWidth() * s)), max(1, round(im.getHeight() * s)), java.awt.Image.SCALE_SMOOTH));
                javax.swing.SwingUtilities.invokeLater(new Runnable() {
                  public void run() {
                    f.button.setText(null);
                    f.button.setIcon(icon);
                  }
                });
              }
            });
          }
          pool.shutdown();
        } catch (final Exception e) {
          javax.swing.SwingUtilities.invokeLater(new Runnable() {
            public void run() {
              if (no == searchNo) status.setText("couldn't search: " + e.getMessage());
            }
          });
        }
      }
    }).start();
  }

  void addFound(final Found f) {
    found.add(f);
    f.button = new javax.swing.JToggleButton("...");
    f.button.setPreferredSize(new java.awt.Dimension(THUMB + 10, THUMB + 10));
    f.button.setToolTipText(f.title + (f.creator.equals("") ? "" : "  -  " + f.creator));
    f.button.setFocusPainted(false);
    f.button.addActionListener(new java.awt.event.ActionListener() {
      public void actionPerformed(java.awt.event.ActionEvent e) {
        if (chosen.contains(f)) chosen.remove(f);
        else if (chosen.size() < 4) chosen.add(f);
        update();
      }
    });
    grid.add(f.button);
  }

  // the buttons as they're chosen: a thick border, and its number, on the chosen ones
  void update() {
    for (Found f : found) {
      int k = chosen.indexOf(f);
      f.button.setSelected(k >= 0);
      f.button.setBorder(k >= 0 ? javax.swing.BorderFactory.createLineBorder(new java.awt.Color(0x14, 0x28, 0x5A), 5)
        : javax.swing.BorderFactory.createLineBorder(java.awt.Color.LIGHT_GRAY, 1));
      if (f.button.getIcon() == null) f.button.setText(k >= 0 ? (k + 1) + "" : "...");
    }
    use.setEnabled(chosen.size() > 0);
    use.setText(chosen.size() == 0 ? "USE THESE" : "USE THESE " + chosen.size());
    if (!found.isEmpty()) {
      String s = "";
      for (int k = 0; k < chosen.size(); k++) s += "  " + (k + 1) + ": " + shorten(chosen.get(k).title);
      status.setText(chosen.isEmpty() ? "click up to 4" : "chosen -" + s);
    }
  }

  String shorten(String s) {
    return s.length() > 22 ? s.substring(0, 20) + "..." : s;
  }

  // the chosen ones into the samples folder, as samples 1, 2 ... (the others there stay as they were)
  void download() {
    final ArrayList<Found> list = new ArrayList<Found>(chosen);
    use.setEnabled(false);
    status.setText("downloading ...");
    new Thread(new Runnable() {
      public void run() {
        new java.io.File(samplesFolder()).mkdirs();
        String[] about = new String[4];
        java.io.File info = new java.io.File(samplesFolder(), "samples.txt");
        if (info.exists()) {
          String[] old = loadStrings(info.getPath());
          for (int i = 0; i < 4 && old != null && i < old.length; i++) about[i] = old[i];
        }
        String failed = "";
        for (int k = 0; k < list.size(); k++) {
          final int kk = k;
          javax.swing.SwingUtilities.invokeLater(new Runnable() {
            public void run() { status.setText("downloading " + (kk + 1) + " of " + list.size() + " ..."); }
          });
          Found f = list.get(k);
          java.awt.image.BufferedImage im = fetchImage(f.url);
          if (im == null) im = fetchImage(f.thumb);      // (the original's gone, or isn't a picture Java can read)
          if (im == null) {
            failed += " " + (k + 1);
            continue;
          }
          float s = min(1, SAMPLE_MAX / (float) max(im.getWidth(), im.getHeight()));
          int w = max(1, round(im.getWidth() * s)), h = max(1, round(im.getHeight() * s));
          java.awt.image.BufferedImage rgb = new java.awt.image.BufferedImage(w, h, java.awt.image.BufferedImage.TYPE_INT_RGB);
          java.awt.Graphics2D g = rgb.createGraphics();
          g.setRenderingHint(java.awt.RenderingHints.KEY_INTERPOLATION, java.awt.RenderingHints.VALUE_INTERPOLATION_BICUBIC);
          g.setColor(java.awt.Color.WHITE);
          g.fillRect(0, 0, w, h);
          g.drawImage(im, 0, 0, w, h, null);
          g.dispose();
          try {
            javax.imageio.ImageIO.write(rgb, "jpg", sampleFile(k));
            about[k] = (k + 1) + ": " + f.title + "  -  " + f.creator + "  -  " + f.page;
          } catch (Exception e) {
            failed += " " + (k + 1);
          }
        }
        for (int i = 0; i < 4; i++) if (about[i] == null) about[i] = (i + 1) + ":";
        saveStrings(info.getPath(), about);
        samplesChanged = true;
        final String bad = failed;
        javax.swing.SwingUtilities.invokeLater(new Runnable() {
          public void run() {
            update();
            status.setText(bad.equals("") ? "done - they're samples 1 to " + list.size() + " (FILL, texture, photo)"
              : "couldn't download" + bad + " - pick another and USE THESE again");
          }
        });
      }
    }).start();
  }
}
