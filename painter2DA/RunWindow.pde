// RUN, in a little window of its own, always over the others, under the output window, about the middle of
// its width (placeRunWindow, in the main tab, puts it there, and again whenever the output window moves or
// changes size - till it's dragged somewhere else by its title bar): the painting speed along the top (the
// panel's "pace", hidden there; drag it), then RUN (STOP while it runs - it asks first), PAUSE (CARRY
// ON while paused) and SAVE, in a box with a navy border. Its buttons are the panel's, hidden there - they're
// drawn here as the panel has them (their words, colours, and locked or not), and a click here is a click
// on them (Panel.runPressed). Closing the output window or the panel closes it too, and everything else.
// (A Swing window, not a sketch: Processing makes its windows at least 128 high)

RunWindow runWindow;

class RunWindow {
  final int W = 380, H = 124, EDGE = 5;
  final int[] SPEED = { 70, 14, 190, 22 };      // the speed bar: x, y, w, h
  boolean speedDrag = false;
  final java.awt.Color NAVY = new java.awt.Color(0x14, 0x28, 0x5A);
  String[] names = { "runStop", "pauseRun", "saveNow" };
  int[][] at = { { 70, 58, 100, 44 }, { 182, 58, 116, 44 }, { 310, 58, 58, 44 } };    // x, y, w, h
  javax.swing.JDialog win;
  volatile boolean dragged = false;   // moved by hand: it stays where it's put
  java.awt.Point placed;              // where it was last put (so a move that isn't that one was by hand)
  javax.swing.JPanel box;
  int mx = -1, my = -1;               // where the mouse is over it (-1: not)

  RunWindow() {
    javax.swing.SwingUtilities.invokeLater(new Runnable() {
      public void run() {
        build();
      }
    });
  }

  void build() {
    win = new javax.swing.JDialog((java.awt.Frame) null, "RUN");
    win.setType(java.awt.Window.Type.UTILITY);            // (a thin title bar, nothing on the taskbar)
    win.setResizable(false);
    win.setDefaultCloseOperation(javax.swing.WindowConstants.DO_NOTHING_ON_CLOSE);   // (it's needed while the painter's open)
    win.addComponentListener(new java.awt.event.ComponentAdapter() {
      public void componentMoved(java.awt.event.ComponentEvent e) {
        if (placed != null && !win.getLocation().equals(placed)) dragged = true;
      }
    });
    box = new javax.swing.JPanel() {
      protected void paintComponent(java.awt.Graphics g0) {
        paintBox((java.awt.Graphics2D) g0);
      }
    };
    box.setPreferredSize(new java.awt.Dimension(W, H));
    java.awt.event.MouseAdapter m = new java.awt.event.MouseAdapter() {
      public void mouseMoved(java.awt.event.MouseEvent e) { mx = e.getX(); my = e.getY(); }
      public void mouseExited(java.awt.event.MouseEvent e) { mx = my = -1; }
      public void mousePressed(java.awt.event.MouseEvent e) {
        int[] r = SPEED;
        speedDrag = e.getX() >= r[0] - 4 && e.getX() <= r[0] + r[2] + 4 && e.getY() >= r[1] - 4 && e.getY() <= r[1] + r[3] + 4;
        if (speedDrag) setSpeed(e.getX());
      }
      public void mouseDragged(java.awt.event.MouseEvent e) {
        mx = e.getX(); my = e.getY();
        if (speedDrag) setSpeed(e.getX());
      }
      public void mouseReleased(java.awt.event.MouseEvent e) {
        if (speedDrag) speedDrag = false;
        else clicked(e.getX(), e.getY());
      }
    };
    box.addMouseListener(m);
    box.addMouseMotionListener(m);
    win.setContentPane(box);
    win.pack();
    // (over the other windows: when the picture's too tall to leave room under it, RUN goes over its
    // bottom - and it has no button on the taskbar to bring it back with if it's behind)
    win.setAlwaysOnTop(true);
    // till it's put under the picture (placeRunWindow): the bottom middle of the screen
    java.awt.Rectangle s = java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
    placed = new java.awt.Point(s.x + (s.width - win.getWidth()) / 2, s.y + s.height - win.getHeight() - 10);
    win.setLocation(placed);
    win.setVisible(true);
    // drawn again five times a second: the buttons change as the painter does. And once the output
    // window's closed, everything goes
    new javax.swing.Timer(200, new java.awt.event.ActionListener() {
      public void actionPerformed(java.awt.event.ActionEvent e) {
        box.repaint();
        if (outputClosed()) {
          ((javax.swing.Timer) e.getSource()).stop();
          win.dispose();
          exit();      // (the painter's own way out: it stops its drawing first, which shutting down waits for)
        }
      }
    }).start();
  }

  // gone at once, for when the painter's closing: it takes a while to shut down, and RUN shouldn't be left
  // on the screen meanwhile, doing nothing (the panel's exit())
  void hide() {
    javax.swing.SwingUtilities.invokeLater(new Runnable() {
      public void run() {
        if (win != null) win.dispose();
      }
    });
  }

  void setLocation(final int x, final int y) {
    javax.swing.SwingUtilities.invokeLater(new Runnable() {
      public void run() {
        if (win == null || dragged) return;
        placed = new java.awt.Point(x, y);
        win.setLocation(placed);
      }
    });
  }

  void paintBox(java.awt.Graphics2D g) {
    g.setRenderingHint(java.awt.RenderingHints.KEY_ANTIALIASING, java.awt.RenderingHints.VALUE_ANTIALIAS_ON);
    g.setRenderingHint(java.awt.RenderingHints.KEY_TEXT_ANTIALIASING, java.awt.RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
    g.setColor(NAVY);
    g.fillRect(0, 0, W, H);
    boolean ready = panel != null && panel.ready;
    g.setColor(new java.awt.Color(ready && panel.runSection >= 0 ? panel.blockColour[panel.runSection] : 0xFFC8C8C8, true));
    g.fillRoundRect(EDGE, EDGE, W - 2 * EDGE, H - 2 * EDGE, 12, 12);
    g.setFont(new java.awt.Font("Arial", java.awt.Font.PLAIN, 15));
    java.awt.FontMetrics fm = g.getFontMetrics();
    g.setColor(new java.awt.Color(20, 20, 20));
    g.drawString("RUN", 20, at[0][1] + at[0][3] / 2 + fm.getAscent() / 2 - 2);
    if (!ready) return;
    // the painting speed: a bar like the panel's sliders, how fast written in it, its name beside it
    Slider ps = panel.paceSlider;
    if (ps != null) {
      int[] r = SPEED;
      float v = constrain(panel.value("pace"), 0, 1);
      boolean over = speedDrag || (mx >= r[0] && mx <= r[0] + r[2] && my >= r[1] && my <= r[1] + r[3]);
      g.setColor(new java.awt.Color(ps.getColor().getBackground(), true));
      g.fillRect(r[0], r[1], r[2], r[3]);
      g.setColor(new java.awt.Color(over ? ps.getColor().getActive() : ps.getColor().getForeground(), true));
      g.fillRect(r[0], r[1], round(r[2] * v), r[3]);
      g.setFont(new java.awt.Font("Arial", java.awt.Font.PLAIN, 13));
      java.awt.FontMetrics sm = g.getFontMetrics();
      g.setColor(java.awt.Color.WHITE);
      g.drawString(paceText(paceRate(v)), r[0] + 6, r[1] + r[3] / 2 + sm.getAscent() / 2 - 2);
      g.setColor(new java.awt.Color(20, 20, 20));
      g.drawString("painting speed", r[0] + r[2] + 8, r[1] + r[3] / 2 + sm.getAscent() / 2 - 2);
      g.setFont(new java.awt.Font("Arial", java.awt.Font.PLAIN, 15));
    }
    for (int k = 0; k < names.length; k++) {
      Button b = panel.buttons.get(names[k]);
      if (b == null) continue;
      int[] r = at[k];
      boolean over = !b.isLock() && mx >= r[0] && mx <= r[0] + r[2] && my >= r[1] && my <= r[1] + r[3];
      g.setColor(new java.awt.Color(over ? b.getColor().getForeground() : b.getColor().getBackground(), true));
      g.fillRoundRect(r[0], r[1], r[2], r[3], 8, 8);
      String s = b.getCaptionLabel().getText();
      g.setColor(new java.awt.Color(b.getCaptionLabel().getColor(), true));
      g.drawString(s, r[0] + (r[2] - fm.stringWidth(s)) / 2, r[1] + r[3] / 2 + fm.getAscent() / 2 - 2);
    }
  }

  // the speed bar dragged to x: the panel's pace set from it
  void setSpeed(int x) {
    if (panel == null || !panel.ready || panel.paceSlider == null) return;
    panel.paceSlider.setValue(constrain((x - SPEED[0]) / (float) SPEED[2], 0, 1));
    box.repaint();
  }

  void clicked(int x, int y) {
    if (panel == null || !panel.ready) return;
    for (int k = 0; k < names.length; k++) {
      int[] r = at[k];
      if (x < r[0] || x > r[0] + r[2] || y < r[1] || y > r[1] + r[3]) continue;
      Button b = panel.buttons.get(names[k]);
      if (b != null && !b.isLock()) panel.runPressed(names[k]);
    }
    box.repaint();
  }
}
