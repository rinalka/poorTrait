// RUN, in a little window of its own under the output window, about the middle of its width (placeRunWindow,
// in the main tab, puts it there, and again whenever the output window moves or changes size): RUN (STOP
// while it runs), PAUSE (CARRY ON while paused) and SAVE, in a box with a navy border. Its buttons are
// the panel's, hidden there - they're drawn here as the panel has them (their words, colours, and locked
// or not), and a click here is a click on them (Panel.runPressed).
// (A plain window without a title bar, not a sketch: Processing makes its windows at least 128 high)

RunWindow runWindow;

class RunWindow {
  final int W = 380, H = 88, EDGE = 5;
  final java.awt.Color NAVY = new java.awt.Color(0x14, 0x28, 0x5A);
  String[] names = { "runStop", "pauseRun", "saveNow" };
  int[][] at = { { 70, 22, 100, 44 }, { 182, 22, 116, 44 }, { 310, 22, 58, 44 } };    // x, y, w, h
  javax.swing.JWindow win;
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
    win = new javax.swing.JWindow();
    box = new javax.swing.JPanel() {
      protected void paintComponent(java.awt.Graphics g0) {
        paintBox((java.awt.Graphics2D) g0);
      }
    };
    box.setPreferredSize(new java.awt.Dimension(W, H));
    java.awt.event.MouseAdapter m = new java.awt.event.MouseAdapter() {
      public void mouseMoved(java.awt.event.MouseEvent e) { mx = e.getX(); my = e.getY(); }
      public void mouseExited(java.awt.event.MouseEvent e) { mx = my = -1; }
      public void mouseReleased(java.awt.event.MouseEvent e) { clicked(e.getX(), e.getY()); }
    };
    box.addMouseListener(m);
    box.addMouseMotionListener(m);
    win.setContentPane(box);
    win.setSize(W, H);
    win.setVisible(true);
    // drawn again five times a second: the buttons change as the painter does
    new javax.swing.Timer(200, new java.awt.event.ActionListener() {
      public void actionPerformed(java.awt.event.ActionEvent e) { box.repaint(); }
    }).start();
  }

  void setLocation(final int x, final int y) {
    javax.swing.SwingUtilities.invokeLater(new Runnable() {
      public void run() {
        if (win != null) win.setLocation(x, y);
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
    g.drawString("RUN", 20, H / 2 + fm.getAscent() / 2 - 2);
    if (!ready) return;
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
