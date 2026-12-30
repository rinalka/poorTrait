// The control panel: a second window, built with controlP5.
//
// Four columns:
//   SETUP 1 - 5                   source, masses, outline, mesh, palette: a box
//                                 each, two lines (a square, red until it's done and then green,
//                                 with the title; and where it's got to). Clicking one opens it
//                                 over the boxes below; clicking its title closes it and marks it
//                                 done. Until all five are done the rest of the panel (but VIEW) is greyed
//                                 out and locked
//   the tools                     COPY, which lays a map on a layer (the Copy tab), and SCRAPE, which
//                                 takes paint off one, then what does the drawing: brush, palette
//                                 knife, sponge, splatter (purples), lines, flow, outline
//                                 (blues) - one at a time, with its shape settings. At the bottom,
//                                 above RUN and coloured like VIEW: LIGHT, each layer's light (its
//                                 shadow and lit edges) and the thick paint's; and RECOLOUR, changing
//                                 the painting's colours a few at a time (a layer's, or the palette's
//                                 on the masses or the mesh)
//   APPLY, MOVEMENT, COLOUR       two steps to be done first - ON LAYER, which layer the chosen tool
//                                 paints on and how solid it is, and IN AREA, where on it - then
//                                 how it moves, and where its colour comes from
//   LAYER 1 - 5, A, B             a box for each layer, the layers floating apart, each lit from
//                                 one side by its own light (in LIGHT)
// and along the bottom, AUTOMATION (the painting speed, the chosen tool's size or length moved up and
// down by a wave - the Automation tab - and NUDGE) and under it VIEW (MAPS, and LAYERS with the outline
// and the direction field under it) under column 1, and RUN at the very bottom of column 2.
//
// VIEW's MAPS starts with PAINTING, with a box like the tools': green while the painting shows, red
// while a map does. While it's red nothing runs, and the rest of the panel is greyed out and locked
// as it is before SETUP is done - but not when it was RECOLOUR (on the masses or the mesh) or a PICK
// ON button that showed the map, as those are used with it showing.
//
// Every tool has its own MOVEMENT, COLOUR and APPLY settings, named with the tool in front
// ("knife_follow", "splat_opacity" ...). Only one tool is on at a time: switching one on (its
// box turns from red to green) switches the others off and chooses it (`editing`) - its box
// opens and column 3 shows its settings. With every tool off (as at the start), it shows the last
// one's under a grey cover. The painter reads them with t("follow") while that tool paints (the Marks tab).
//
// Every control has a name (its first argument below), and the painter asks for values by that
// name with v("name") - sliders give their value, toggles 0 or 1, lists and radio buttons the
// number of the chosen item (counting from 0). A slider with a "by" row under it can also be
// turned up and down by a map: see modulated() in the Marks tab.
//
// The controls are laid out in rows, and a row (or one control in it) can be shown only when
// it means something - the chosen tool's settings, the map row only for "weighted by map", and
// so on: see onlyWhen() and shown(). Hidden rows take no space; the rows under them move up.
//
// The panel runs in its own window and thread. It never touches the canvas itself: buttons
// send a command() to the painter, which does it at the start of its next frame.
//
// To add a control: make it in setup() below with slider() / radio() / list() etc. and read it
// in the painter with v("its name"). It's saved, loaded and nudged with everything else.

import controlP5.*;

public class Panel extends PApplet {
  ControlP5 cp5;
  volatile boolean ready = false;
  HashMap<String, ControllerInterface> all = new HashMap<String, ControllerInterface>();
  ArrayList<String> setupNames = new ArrayList<String>();   // fixed while running
  ArrayList<String> liveNames = new ArrayList<String>();    // can change while running
  ArrayList<ScrollableList> lists = new ArrayList<ScrollableList>();
  ArrayList<ArrayList<Row>> columns = new ArrayList<ArrayList<Row>>();
  IntList colAt = new IntList();       // which column each one is laid out in, counting from 0
  IntList colBottom = new IntList();   // 1 for the ones along the bottom of the window, 2 for those just above RUN
  IntList colLevel = new IntList();    // a bottom column whose top this one's is level with, or -1
  int topColumns = 0;
  Row cur;                   // the row being built
  int curBand = 0;           // the band rows being built go in (Row's band)
  boolean live;              // whether the controls being built can change while running
  volatile boolean layoutWanted = true;
  boolean shownRunning = false;
  boolean listOpen = false;  // one of the dropdown lists is open
  Button runButton, pauseButton;
  Slider paceSlider;
  Row mapsRow, layerRow;                          // VIEW's MAPS list, and LAYERS' tick boxes
  Row samplesRow;                                 // SAMPLES' row, with the four photos on it
  int samplesSection;
  PImage[] sampleThumbs = new PImage[4];
  int thumbsVersion = -1;
  int[] layerItem = new int[LAYERS];              // each layer's tick box in layerRow's items
  String shownOrder = "";
  final int LAYER_TOP = 4;                        // how far down that row the layers start
  // the tools' boxes, in the order of TOOLS: the brushes, sponge and splatter purples, the lines blues, and
  // SCRAPE and COPY alike
  int[] TOOL_COLOURS = { 0xFFD8C8EE, 0xFFCCB9E7, 0xFFB29AD6, 0xFFC3D8F0, 0xFFA5C2E2, 0xFF91B3D8, 0xFFC1ABE0, 0xFFBCA6DA, 0xFFCFABA2, 0xFFCFABA2 };
  int viewBase = 0xFFDCE6F2, mapsBlue = 0xFF9FC1E8, layersBlue = 0xFFC3DAF3;   // VIEW, and its two columns
  int[] layerSection = new int[LAYERS];         // each layer's box
  // its title line: its place in the stack, its name in the middle,
  // and the tool that last painted on it, on the right (that one's moved as its width changes)
  Textlabel[] layerToolText = new Textlabel[LAYERS];
  Row[] layerTitleRow = new Row[LAYERS];
  String[] layerTitleShown = new String[LAYERS];
  // their colours: reds, LAYER 1 (the top) the lightest to LAYER 7 (the bottom) the darkest
  // a layer box's colour shows how the layer is: its own mild red while it's empty, a soft green once
  // it has paint on it, grey while it isn't shown
  int layerFull = 0xFFBCCFB6, layerHidden = 0xFFB4B4B4;
  int layerDrag = -1;                // the layer whose box is being dragged by its title bar (-1: none)
  float layerDragY0;
  boolean layerDragMoved;            // (not moved: a click, which shows or hides it)
  String layerSwapSent = "";         // the stack when a move was sent, till the painter has made it
  int runColumn;                     // RUN's column, at the bottom of column 3
  int[] LAYER_COLOURS = { 0xFFFBE2E0, 0xFFF3CECB, 0xFFEBB9B7, 0xFFE3A5A2, 0xFFDB918D, 0xFFD37C79, 0xFFCB6864 };
  // ... and the soft green each one turns once it has paint on it: as light or dark as its own red
  int[] LAYER_GREENS = { 0xFFE1EADE, 0xFFCCDBC8, 0xFFB7CBB1, 0xFFA2BC9C, 0xFF8DAD86, 0xFF789E70, 0xFF64905B };
  int runGreen = 0xFF2E9E48, runGreenHover = 0xFF45B860, runRed = 0xFFCC3B2E, runRedHover = 0xFFE26A5E;
  int orange = 0xFFE08A1E, orangeHover = 0xFFF0A040;
  // the setup boxes (1 SOURCE, 2 MASSES, 3 OUTLINE, 4 MESH, 5 PALETTE GEN, 6 FIELD): their colour blocks, the line under each title, and whether each is done.
  // S_SRC ... are their numbers (SETUP 1 is 0); one at a time is open (openSetup, -1: none)
  final int S_SRC = 0, S_MASS = 1, S_OUTL = 2, S_MESH = 3, S_PAL = 4, S_FLD = 5, S_COUNT = 6;
  int sourceBox, massBox, meshBox;
  int[] boxRowFrom = new int[S_COUNT + 1], boxContentFrom = new int[S_COUNT];   // their rows in column 1
  Textlabel[] boxTitles = new Textlabel[S_COUNT], boxTexts = new Textlabel[S_COUNT];
  String[] boxNames = new String[S_COUNT];
  volatile int openSetup = -1;
  volatile boolean meshOpen = false, meshDone = false, paletteDone = false;
  boolean inSetup = false;            // the controls being built are in a setup box
  boolean inView = false;             // ... or in VIEW, which is never greyed out
  java.util.HashSet<String> viewGroup = new java.util.HashSet<String>();
  boolean gated = false;              // the rest of the panel is greyed out (not every box done yet, or a map showing)
  HashMap<String, Button> buttons = new HashMap<String, Button>();
  // ... but for these, which work (and show) all the same
  String[] alwaysButtons = { "saveNow", "samplesSearch" };
  java.util.HashSet<String> setupGroup = new java.util.HashSet<String>();
  int setupBarSection;                // SETUP DONE: the bar the setup boxes fold away under
  Row setupBarRow;                    // ... its row (WIZARD: under RUN, at the bottom of column 1)
  int zoneColumn = -1;                // (WIZARD) ZONE, LIGHT, RECOLOUR and MERGE, along the bottom of column 2
  Textlabel setupBarText;
  volatile boolean setupFolded = true; // (only once they're all done)
  boolean wasComplete = false;
  int viewSection, layersSection, autoSection, recolourSection, lightSection, mergeSection, zoneSection;      // (all coloured like VIEW)
  Textlabel mergeText;                // MERGE: what it did last
  float shownFor = -1;                // the view an open box switched to
  int boxRed = 0xFFD9B8B4, boxGreen = 0xFFBBD3B6;   // a setup box's block: not done, done
  Textlabel boxTitle, sourceText, massText, meshText;
  Textlabel copyText;                 // COPY: what it did last
  Textlabel zoneText;                 // the zone: how much of the picture it is
  Row zonePreviewRow;                 // ZONE's strip of the zone, under its title (drawZonePreview)
  volatile boolean sourceDone, massesDone;
  volatile boolean massesOpen = false;
  float showBefore;                   // put back when the masses box closes
  int pressedIn = -1;                 // the setup box a click started in
  ScrollableList picked;              // a setup list an item was just picked from
  volatile boolean sourcesChanged = false;   // SETUP 1's list wants its items again (a new picture)
  volatile int sourceWanted = -1;     // ... and this item chosen
  final String OPEN_PICTURE = "open a picture ...";
  int doneGreen = 0xFF2E9E48, notDoneRed = 0xFFCC3B2E;   // a setup box's square

  // RECOLOUR (the Recolour tab): the palette's colours, what's been done to each (hue shift in
  // degrees, saturation and brightness multiplied by), and which are chosen. Replaced whole, never
  // changed in place, as the painter reads them from its own thread
  volatile int[] recolourBase = new int[0];
  volatile float[][] recolourAdj = new float[0][];
  boolean[] recolourPicked = new boolean[0];
  // ... those are the chosen layer's (recolourL); every layer's are kept here
  volatile int[][] recolourBases = new int[LAYERS][0];
  volatile float[][][] recolourAdjs = new float[LAYERS][0][];
  boolean[][] recolourPickeds = new boolean[LAYERS][0];
  int recolourL = 0;
  Row recolourGrid, recolourPalGrid;  // the rows the swatches are drawn in: a layer's, the palette's
  // 0: a layer, 1: the masses, 2: the mesh - for those two the swatches are SETUP 5's palette
  volatile int recolourKind = 0;
  int recolourShown = -1;             // the map VIEW was switched to for that (-1: none)
  float recolourShowBefore = 0;       // ... and what it showed before
  Row accentBar;                      // the row COLOUR's accent wheel is drawn in
  // the accents: hues from accentFrom on, clockwise (degrees; it can go past red), and saturations (%)
  volatile float accentFrom = 0, accentSpan = 25, accentIn = 70, accentOut = 95;
  final int WHEEL = 98;               // the wheel's width
  PImage wheelImg;
  String wheelFor = "";
  // what's being dragged on it: 0 nothing, 1 a new choice, 2 all of it, 3 / 4 where the hues start / end,
  // 5 / 6 the inner / outer edge
  int wheelDrag = 0;
  float wheelX0, wheelY0, wheelHue0, wheelSat0, wheelLast, wheelTurn;     // where it started, and how far round it's gone
  float[] wheelWas = new float[4];    // the choice as it was then
  Textlabel recolourText;
  boolean recolourSyncing = false;    // the sliders are being set to show a swatch, not moved
  final int SWATCH_COLS = 5, SWATCH_H = 35;
  final int SWATCH_PAL_COLS = 8;      // ... the palette's 24, in fewer rows

  // SETUP 5, PALETTE GEN (the Palette Gen tab): the palette's colours as generated, what's been
  // done to each (hue shift in degrees, saturation and brightness multiplied by), which are chosen,
  // and the scheme and hue it was made from. Replaced whole, never changed in place, as the painter
  // reads them from its own thread
  int paletteBox;
  volatile boolean paletteOpen = false;
  // SETUP 6, FIELD (the FieldDesign tab): done from the start - there's always a field (the form, to begin with)
  int fieldBox;
  volatile boolean fieldOpen = false, fieldDone = false;
  Textlabel fieldText;
  // SETUP 3, OUTLINE: done once it's been looked at
  int outlineBox;
  volatile boolean outlineOpen = false, outlineDone = false;
  Textlabel outlineText;
  volatile int[] paletteBase = new int[0];
  volatile float[][] paletteAdj = new float[0][];
  boolean[] palettePicked = new boolean[0];
  int paletteSchemeMade = 0, paletteHueMade = 0;
  java.util.Random paletteRnd = new java.util.Random();
  Row paletteGrid;                    // the row the palette's swatches are drawn in
  Textlabel paletteText;
  boolean paletteSyncing = false;     // the chosen-colour sliders are being set to show a swatch
  final int PAL_COLS = 6, PAL_H = 34;
  // IN AREA's colours can be picked by clicking the masses in the output window: PICK ON THE MASSES
  // shows them there, and each click turns the colour under it on or off (the output window's
  // mousePressed) until the button is pressed again; then the view goes back. `picking` is whether
  // clicks there are for that (or for IN AREA's blobs, tris ...)
  // (never give a variable here the same name as a control: controlP5 sets a variable with a
  // control's name whenever that control is used)
  final int PICK_NONE = 0, PICK_AREA = 1;
  volatile int picking = PICK_NONE;
  int pickingShown = PICK_NONE;       // what the panel has switched the view for
  float viewBeforePick;
  String afterPicking = null;         // RUN or CARRY ON pressed while picking: sent once the view's back
  int pickMapShown = -1;              // ... to this map
  Button areaPickButton;
  Textlabel eraseText;                // SCRAPE's ERASE: what it did last
  Textlabel patchText, partsText1, partsText2;     // IN AREA's Masses, Tris ...: how many are picked - and which, of the face parts
  // IN AREA (APPLY, the Area tab): the palette colours it's made of - the places the masses in
  // the palette's colours are one of them. Each tool can draw only in it, or only outside it
  volatile boolean[] areaPick = new boolean[PALETTE_SIZE];
  Row areaStrip;
  volatile float[] zoneUse = new float[0];          // ... and on the zone in colours (the Zone tab)
  volatile int[] zoneStripColours = new int[0];
  volatile float[] paletteUse = new float[0];   // each palette colour's share of the masses (from the painter)
  volatile float[] meshPaletteUse = new float[0];   // ... and of the mesh in palette colours
  final int STRIP_COLS = 12, STRIP_H = 22;
  int colW = 340;            // width of a column
  final int STEP_INDENT = 28;    // (WIZARD) how far the boxes in column 3 are in from the steps over them
  int runSection = -1;       // RUN's box, at the bottom of column 2
  int sections = 0;          // SETUP, RUN, VIEW ... each gets a block of colour behind it
  int[] blockColour = new int[0];
  float[][] block = new float[0][];   // each section's x, top, bottom as laid out, or null if hidden
  int dark = 0xFF232323;     // text on the coloured blocks (dark grey)
  volatile String editing = "knife";   // the tool switched on in column 2, whose settings columns 3 - 4 show
  String shownEditing = "";
  // (an experiment) the panel as steps: column 2 is a box for each choice, one under another - ON LAYER,
  // IN AREA, USING TOOL, STARTING AT, COLOUR FROM, CARRYING. Column 3 starts empty; once a choice is made,
  // what goes with it comes up beside it, and the steps after move down to make room: the layer's box
  // (out of column 4, which keeps its place empty), APPLY, the tool's box, MOVEMENT, COLOUR (layoutSteps).
  // Each list shows, and sets, the chosen tool's own setting (wizardEvent, wizardSync). false: the panel
  // as it was
  final boolean WIZARD = true;
  final String[] WZ = { "wz_layer", "wz_area", "wz_tool", "wz_start", "wz_pickup", "wz_carry" };
  ScrollableList[] wzLists = new ScrollableList[WZ.length];
  String[][] wzItems = new String[WZ.length][];
  String[] wzNone = { "choose a layer", "choose an area", "choose a tool", "choose", "choose", "choose" };
  int[] wzShown = { -2, -2, -2, -2, -2, -2 };
  boolean wzSyncing = false;
  boolean wzWasOpen = false;
  final int WZ_GROUPS = 5;            // the steps with what's beside them: layer, area, tool, start, colour
  int wzColumn = -1, boxColumn = -1, layerColumn = -1;     // made as columns 2, 3 and 4, shown as 3, 4 and 2
  int[] wzSection = new int[WZ.length];
  final String[] START_NAMES = { "random", "weighted by map", "grid", "mouse (2D, hold button)",
    "on the outline  (SETUP 3)", "at vertex  (mesh)", "at tri  (mesh)", "at blob  (masses)", "in zone  (ZONE)" };
  final String[] PICKUP_NAMES = { "photo", "canvas (wet)", "mix", "masses", "random  (accent ranges)", "palette  (SETUP 5)", "mesh", "mesh  (palette)", "zone  (photo)", "zone  (palette)" };
  final String[] CARRY_NAMES = { "one colour", "start to end", "two colours", "chunk", "copy", "expChunk  (zone)", "expTwo  (zone)" };
  int toolOff = 0xFFCC3B2E, toolOffHover = 0xFFE26A5E, toolOn = 0xFF2E9E48;   // a tool's on / off box
  int[] toolSection = new int[TOOLS.length];   // each tool box's colour block
  String curTool;            // the tool whose box is being built
  boolean inTools = false;   // ... and the rows being made are its settings
  boolean toolFolded = false;         // there's no room for the chosen tool's settings: AUTOMATION is open
  Textlabel moveHeader, colourHeader, applyHeader;
  int applySection, moveSection, colourSection;      // APPLY's, MOVEMENT's and COLOUR's colour blocks
  int colourBlue = 0xFFB4CCEA;          // COLOUR's block, and COLOUR FROM's and CARRYING's
  int layerTitleRed = 0xFFFEF3F2;      // the title bar of each layer box (lighter than layer 1's red)
  boolean[] moveFolded = new boolean[TOOLS.length];   // each tool's MOVEMENT: folded, by clicking its title
  boolean movePressed = false;        // its title has been pressed (it folds or opens on letting go)
  Textlabel moveText;                 // what's chosen in it, while it's folded
  volatile boolean applyOpen = false; // opened by its title (it's open anyway till both its steps are done)
  boolean applyPressed = false;       // its title has been pressed (it opens or closes on letting go)
  volatile boolean layerClicked = false;   // a layer or an area's been clicked: APPLY may close on letting go
  Row pickRow, carryRow;     // the rows COLOUR FROM's and CARRYING's pictures are drawn in
  int viewColumn;
  int autoColumn;            // AUTOMATION, along the bottom of column 2 above RUN            // the column along the bottom of column 1: AUTOMATION, then VIEW

  // one row of controls, and when it's shown (see shown())
  class Row {
    String when = "";
    float h;
    float y = -1;            // where layout() put it, or -1 if it's hidden
    int section;
    boolean autoSetting;     // one of AUTOMATION's
    boolean toolSetting;     // one of a tool's settings, in its box in column 2
    int group = -1;          // (WIZARD) which step it goes with, 0 .. WZ_GROUPS - 1
    int band;                // 0, or a part of its section drawn a shade lighter or darker (drawBands)
    ArrayList<ControllerInterface> items = new ArrayList<ControllerInterface>();
    ArrayList<String> itemWhen = new ArrayList<String>();
    FloatList dx = new FloatList(), dy = new FloatList();
  }

  public void settings() {
    size(PANEL_WIDTH, 1400);      // (WIZARD: two columns, the second a little wider - its boxes are indented under the steps: 16 + 2 * colW + STEP_INDENT - 12)
  }

  public void setup() {
    surface.setTitle("painter2DA - controls");
    // just to the right of the output window. Window positions are in the screen's scaled
    // units (half the pixels on a screen at 200%), but the output window's size is in pixels
    double scale = java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getDefaultScreenDevice()
      .getDefaultConfiguration().getDefaultTransform().getScaleX();
    // ... but not off the right of the screen
    java.awt.Rectangle screen = java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
    // (WIZARD: at the top left of the screen, the output window against its right side - besidePanel)
    if (WIZARD) surface.setLocation(screen.x - 5, screen.y);       // (its window's invisible left edge off the screen)
    else surface.setLocation(min((int) ((40 + painter2DA.this.width) / scale) + 30, screen.x + screen.width - width - 16), 40);
    textFont(createFont("Arial", 12, true));
    cp5 = new ControlP5(this);
    cp5.setAutoDraw(false);    // drawn in draw(), so the cover over column 3 can go on top
    cp5.setFont(createFont("Arial", 12, true), 12);
    cp5.setColorForeground(color(70, 130, 200));
    cp5.setColorActive(color(110, 170, 240));
    cp5.setColorBackground(color(60));

    // ---------------------------------------------------- column 1: SETUP 1 - 5
    // Five boxes, each two lines - a square (red, then green once it's done) with the title, and
    // a line saying where it's got to. They all start not done. Clicking a box opens it, over the
    // boxes below it (and VIEW); clicking its title again closes it and marks it done (SOURCE
    // closes itself once a choice is made). Until every box is done, the rest of the
    // panel is greyed out. While a run is going they're all locked (and can't be opened). See
    // openBox() and closeBox()
    column();
    // Once every box is done they fold away under one green bar at the top, SETUP DONE: a click on it
    // shows them again, another folds them (setupFolded). Done, they're seldom changed - the room is
    // VIEW's, and ZONE's, LIGHT's, RECOLOUR's and MERGE's under it
    sections++;
    setupBarSection = sections - 1;
    row(31);
    setupBarRow = cur;
    setupBarText = cp5.addTextlabel("setupBar").setText("SETUP DONE").setColorValue(color(255));
    put(setupBarText, 20, 10);
    onlyWhen("setupDone");
    live = false;
    inSetup = true;
    setupStart(S_SRC);
    sourceBox = setupBox("SETUP 1   SOURCE");
    boxTitles[S_SRC] = boxTitle;
    sourceText = boxText("source");
    boxTexts[S_SRC] = sourceText;
    setupList("source", sourceItems());
    setupContent(S_SRC);

    // the masses (the Masses tab): opening the box shows them. They're made again when one of the
    // sliders is let go, and RUN waits for them
    setupStart(S_MASS);
    massBox = setupBox("SETUP 2   MASSES");
    boxTitles[S_MASS] = boxTitle;
    massText = boxText("");
    boxTexts[S_MASS] = massText;
    setupContent(S_MASS);
    massSlider("massBlobs", "blobs", 200, 6000, 1500).setDecimalPrecision(0);
    massSlider("massRound", "roundness", 1, 40, 10).setDecimalPrecision(1);
    massSlider("massJoin", "join similar neighbours", 0, 40, 8).setDecimalPrecision(1);
    massSlider("massSmooth", "smooth edges", 0, 16, 3).setDecimalPrecision(1);
    // (always 24 colours, one for each of SETUP 5's - see MASS_PAINTS in the Masses tab)
    live = true;
    massSlider("massHue", "palette hue", -0.5, 0.5, 0);
    massSlider("massSat", "palette saturation", 0, 2, 1);
    massSlider("massBri", "palette brightness", 0, 2, 1);
    row(6);
    // for later: laying the masses on during a run, and textured paint (never shown for now)
    row(32);
    button("layMasses", "LAY ON NOW", 0, 110);
    sliderAt("layOpacity", "opacity", 0, 1, 0.5, 120, 5, 110);
    onlyWhen("later");
    row(30);
    toggle("massTexture", "textured paint", false, 0);
    button("massSeed", "NEW TEXTURE", 170, 110);
    onlyWhen("later");

    // SETUP 3, OUTLINE (the Outline tab plans it): the face in one line - which parts of the parts
    // map and the face landmarks it traces, and how smooth. The OUTLINE tool draws it, and
    // MOVEMENT's "along the outline" follows it. Open, the line is drawn over the picture
    setupStart(S_OUTL);
    outlineBox = setupBox("SETUP 3   OUTLINE");
    boxTitles[S_OUTL] = boxTitle;
    outlineText = boxText("");
    boxTexts[S_OUTL] = outlineText;
    setupContent(S_OUTL);
    // a face (its parts, from parts.png and the landmarks) or the objects (objects.png) - only
    // the chosen one's options show
    radio("outline_kind", OUTLINE_KINDS, 2, 0);
    row(24);
    toggle("outline_sil", "silhouette", true, 0);
    toggle("outline_hair", "hairline", true, 100);
    toggle("outline_clothes", "neck & clothes", true, 190);
    onlyWhen("outlineFace");
    row(24);
    toggle("outline_face", "face", true, 0);
    toggle("outline_brows", "brows", true, 60);
    toggle("outline_eyes", "eyes", true, 128);
    toggle("outline_nose", "nose", true, 190);
    toggle("outline_mouth", "mouth", true, 252);
    onlyWhen("outlineFace");
    // objects bigger than "over" (the sky, a field) or smaller than "under" are left out
    slider("outline_bigObj", "leave out over  (% of picture)", 1, 100, 30).setDecimalPrecision(0);
    onlyWhen("outlineObjects");
    slider("outline_smallObj", "leave out under  (% of picture)", 0, 5, 0.1);
    onlyWhen("outlineObjects");
    slider("outline_smooth", "smoothness", 0, 1, 0.5);
    row(2);

    // SETUP 4, the mesh (the Mesh tab): triangles, made beside the masses - opening the box shows
    // it, with the triangles' sides. It comes after the outline, which it can put points along
    live = false;
    setupStart(S_MESH);
    meshBox = setupBox("SETUP 4   MESH");
    boxTitles[S_MESH] = boxTitle;
    meshText = boxText("");
    boxTexts[S_MESH] = meshText;
    setupContent(S_MESH);
    slider("meshSpacing", "point spacing  (pixels)", 3, 40, 10).setDecimalPrecision(0);
    slider("meshStrength", "edge strength  (fewer points)", 0, 100, 20).setDecimalPrecision(0);
    slider("meshFill", "points in flat places", 0, 1, 0.3);
    row(24);
    toggle("meshOutline", "points along the outline  (SETUP 3: face or objects)", false, 0);
    slider("meshEdgePoints", "points on the edges", 0, 4000, 800).setDecimalPrecision(0);
    onlyWhen("meshEdges");
    slider("meshJoin", "join similar neighbours", 0, 40, 0).setDecimalPrecision(1);
    row(6);
    live = true;

    // SETUP 5, PALETTE GEN (the Palette Gen tab): a palette of 24 colours on a colour scheme.
    // Opening it the first time makes one, and shows the masses in its colours. Choosing a scheme
    // or GENERATE makes a new palette; the "whole palette" sliders change every colour, and the
    // "chosen colours" ones the swatches clicked
    setupStart(S_PAL);
    paletteBox = setupBox("SETUP 5   PALETTE GEN");
    boxTitles[S_PAL] = boxTitle;
    paletteText = boxText("");
    boxTexts[S_PAL] = paletteText;
    setupContent(S_PAL);
    radio("paletteScheme", schemeNames, 2, 0);
    row(32);
    button("paletteGenerate", "GENERATE", 0, 100);
    row(PAL_H * ((PALETTE_SIZE + PAL_COLS - 1) / PAL_COLS) + 6);
    paletteGrid = cur;
    row(20);
    label("whole palette", 0);
    slider("paletteHue", "hue  (degrees)", -180, 180, 0).setDecimalPrecision(0);
    slider("paletteSat", "saturation", 0, 2, 1);
    slider("paletteBri", "brightness", 0, 2, 1);
    row(20);
    label("chosen colours  (click the swatches)", 0);
    slider("paletteHueC", "hue  (degrees)", -180, 180, 0).setDecimalPrecision(0);
    slider("paletteSatC", "saturation", 0, 2, 1);
    slider("paletteBriC", "brightness", 0, 2, 1);
    row(32);
    button("paletteAll", "ALL", 0, 50);
    button("paletteNone", "NONE", 56, 60);
    button("paletteResetPicked", "RESET CHOSEN", 122, 112);
    button("paletteResetAll", "RESET ALL", 240, 80);
    // there's always a second masses picture in the palette's colours (VIEW's "masses (palette)")
    slider("paletteKeepLight", "keep the masses' lightness", 0, 1, 0.5);
    row(2);

    // SETUP 6, FIELD (the FieldDesign tab): a direction field of your own, for MOVEMENT's "the field" -
    // what the mouse does on the picture, then how much of each piece goes into it. Open, the picture
    // shows the field (VIEW's "field") with its swirls and guides
    live = false;
    setupStart(S_FLD);
    fieldBox = setupBox("SETUP 6   FIELD");
    boxTitles[S_FLD] = boxTitle;
    fieldText = boxText("");
    boxTexts[S_FLD] = fieldText;
    setupContent(S_FLD);
    radio("field_mouse", new String[] { "drop swirls", "draw guides" }, 2, 0);
    slider("field_spiral", "new swirls' spiral  (-1 .. circles .. 1)", -1, 1, 0.3);
    onlyWhen("fieldSwirls");
    row(32);
    button("fieldClearSwirls", "CLEAR SWIRLS", 0, 110);
    button("fieldClearGuides", "CLEAR GUIDES", 120, 110);
    row(20);
    label("how much of each", 0);
    slider("field_form", "the form", 0, 1, 1);
    radio("field_formWay", new String[] { "around it", "across it" }, 2, 0);
    slider("field_edges", "the photo's edges", 0, 1, 0);
    slider("field_wave", "a wave", 0, 1, 0);
    slider("field_waveSize", "its length  (% of width)", 2, 60, 15).setDecimalPrecision(0);
    onlyWhen("fieldWave");
    slider("field_waveAngle", "its direction  (degrees, 90 up)", 0, 180, 90).setDecimalPrecision(0);
    onlyWhen("fieldWave");
    slider("field_swirl", "the swirls", 0, 1, 1);
    slider("field_guide", "the guides", 0, 1, 1);
    slider("field_reach", "their reach  (% of width)", 1, 40, 8).setDecimalPrecision(0);
    row(2);
    live = true;

    setupStart(S_COUNT);
    inSetup = false;
    // each box's title and line show unless a box above it is open; the rest only while it's open
    ArrayList<Row> col1 = columns.get(columns.size() - 1);
    for (int k = 0; k < S_COUNT; k++) {
      for (int i = boxRowFrom[k]; i < boxRowFrom[k + 1]; i++) {
        Row r = col1.get(i);
        String w = i < boxContentFrom[k] ? "boxShown " + k : "boxOpen " + k;
        r.when = r.when.equals("") ? w : r.when + "&" + w;
      }
    }

    // ---------------------------------------------------- along the bottom: VIEW and RUN
    // VIEW, under column 1 at the very bottom (hidden while a SETUP box is open over it): two boxes,
    // MAPS (the painting, or a map in place of it, and the outline and the direction field over it)
    // and under it LAYERS (which layers show), each on its own blue (drawn in draw())
    viewColumn = bottomColumn(0, -1);
    inView = true;
    // SAMPLES, over MAPS: SEARCH finds photos to fill with (the Samples tab), and the four there are
    // shown beside it, numbered as FILL's "photo" has them (drawn in draw()). Any time, setup or not
    sections++;
    samplesSection = sections - 1;
    row(66);
    samplesRow = cur;
    Textlabel st = cp5.addTextlabel("header SAMPLES").setText("SAMPLES").setColorValue(color(20));
    put(st, -4, 8);
    button("samplesSearch", "SEARCH", 0, 72);
    cur.dy.set(cur.dy.size() - 1, 30);
    header("MAPS");
    viewSection = sections - 1;
    row(10 * 22 + 10);
    mapsRow = cur;
    // PAINTING up on the title line, with a box like the tools' (green "PAINTING" while it's showing,
    // red "VIEWING" while a map is - set in draw()); then two columns: what the map maker made and the
    // field (SETUP 6), with the outline, the direction field and its smoothing under them; the masses,
    // the mesh and the zone
    RadioButton r = cp5.addRadioButton("showWhat").setSize(16, 16).setItemsPerRow(1).setSpacingRow(6);
    for (int i = 0; i < showNames.length; i++) {
      r.addItem("showWhat " + i, i);
      r.getItem(i).setCaptionLabel(i == VIEW_PAINTING ? "PAINTING" : showNames[i]);
    }
    // (once they're all there: each one added lays them all out again)
    // (left: the photo, the photo in the palette's colours, the map maker's and the field; right: the masses,
    // the mesh, the blobs and the zone)
    int[] leftOrder = { VIEW_PHOTO, VIEW_PAL_PHOTO, 2, 3, 4, 5, VIEW_FIELD };
    int[] rightOrder = { VIEW_MASSES, VIEW_PAL_MASSES, VIEW_MESH, VIEW_PAL_MESH, VIEW_MESH_LINES, VIEW_BLOBS, VIEW_PAL_BLOBS, VIEW_ZONE_PHOTO, VIEW_ZONE_PALETTE };
    r.getItem(VIEW_PAINTING).setPosition(58, -33);
    for (int k = 0; k < leftOrder.length; k++) r.getItem(leftOrder[k]).setPosition(0, 22 * k);
    for (int k = 0; k < rightOrder.length; k++) r.getItem(rightOrder[k]).setPosition(158, 22 * k);
    Toggle pt = r.getItem(VIEW_PAINTING);
    pt.setSize(20, 20).setColorBackground(toolOff).setColorForeground(toolOffHover).setColorActive(toolOn);
    pt.getCaptionLabel().setPaddingX(8);
    r.activate(VIEW_PAINTING);
    r.setNoneSelectedAllowed(false);
    register("showWhat", r);
    put(r, 2, 6);
    // under the field: SETUP 3's outline in red over whatever's showing (the painting or a map),
    // and the direction field (the Field tab) over it, and how smooth that is
    toggle("viewOutline", "outline  (SETUP 3)", false, 2);
    cur.dy.set(cur.dy.size() - 1, 6 + 22 * 7);
    toggle("fieldOverlay", "direction field", false, 2);
    cur.dy.set(cur.dy.size() - 1, 6 + 22 * 8);
    Slider sm = sliderAt("smoothing", "smoothing", 0, 24, 4, 2, 6 + 22 * 9, 70);
    sm.setNumberOfTickMarks(13).snapToTickMarks(true).showTickMarks(false);
    sm.setTriggerEvent(Slider.RELEASE);          // rebuilding the field takes a moment - only on letting go

    header("LAYERS");
    layersSection = sections - 1;
    row(22 * LAYERS + 10);
    layerRow = cur;
    // the stack, top first, as in Photoshop: the seven layers, each "shown", "hidden" or "empty" (set in
    // draw()), which can be hidden and moved up and down (layerOrder, the Layers tab). A layer's tick box
    // moves to its place in draw(); the up / down buttons stay put. (An empty layer's box is white, and
    // the one the tool that's on paints on has a green frame)
    for (int i = 0; i < LAYERS; i++) {
      toggle("layerOn" + i, LAYER_NAMES[i], true, 2);
      layerItem[i] = cur.items.size() - 1;
    }
    for (int k = 0; k < LAYERS; k++) {
      int pos = LAYERS - 1 - k;                  // the place in the stack shown on line k
      if (k > 0) moveButton("layerUp" + pos, "^", 100, LAYER_TOP + 22 * k);
      if (k < LAYERS - 1) moveButton("layerDown" + pos, "v", 128, LAYER_TOP + 22 * k);
    }
    row(4);
    // (for now LAYERS isn't shown: the layer boxes in column 2 show which layers are shown and empty,
    // a click on a box's title bar shows or hides it, and dragging it moves it up or down the stack)
    for (Row lr : columns.get(columns.size() - 1)) if (lr.section == layersSection) lr.when = "later";
    inView = false;

    // ZONE, LIGHT, RECOLOUR and MERGE: in column 1 under VIEW (and, like it, hidden while a SETUP box is open).
    // RECOLOUR (the Recolour tab): one layer at a time - READ COLOURS divides its paint into 40 colours;
    // click swatches to choose them, and the sliders change those. Each title line has a box like the
    // tools' (red shut, green open)
    // ZONE, above LIGHT (the Zone tab): two maps in levels, the second on top - which levels of each show,
    // and how see-through each is. One zone for every tool: IN AREA's Zone, START AT's "in zone", carry's
    // expChunk / expTwo, and "zone" in the map lists (LINES', FLOW's, the "by" rows). While it's open
    // the output window shows the zone instead of the painting. Its title line has a box like LIGHT's
    sections++;
    zoneSection = sections - 1;
    row(31);
    Toggle zo = cp5.addToggle("zoneOpen").setSize(20, 20).setValue(false);
    zo.setColorBackground(toolOff).setColorForeground(toolOffHover).setColorActive(toolOn);
    zo.setCaptionLabel("ZONE");
    zo.getCaptionLabel().align(ControlP5.RIGHT_OUTSIDE, ControlP5.CENTER).setPaddingX(8);
    register("zoneOpen", zo);
    put(zo, 0, 6);
    // a strip across the middle of the zone as it is now, with how much of the picture it is under it - like
    // COLOUR's (made on the painter's side: updateZonePreview, the Zone tab; drawn in drawZonePreview())
    row(82);
    zonePreviewRow = cur;
    row(20);
    label("two maps in 24 greys, the second on top", 0);
    onlyWhen("zone");
    for (int k = 0; k < 2; k++) {
      String z = k == 0 ? "zoneA" : "zoneB";
      row(24);
      label(k == 0 ? "map 1" : "map 2", 0);
      list(k == 0 ? "zoneMapA" : "zoneMapB", zoneMapNames, k == 0 ? 2 : 3, 60, 130);
      onlyWhen("zone");
      range(z + "Levels", "levels shown", 0, ZONE_LEVELS - 1, 0, ZONE_LEVELS - 1);
      onlyWhen("zone");
      slider(z + "Clear", "transparency", 0, 1, k == 0 ? 0 : 0.4);
      onlyWhen("zone");
    }
    // expand: the levels left in the zone spread over 1 .. 24, gaps and all (COLOUR's carry "expand" uses them)
    row(24);
    toggle("zoneExpand", "expand  (the levels left, spread over 1 .. 24)", false, 0);
    onlyWhen("zone");
    // shades: the greys, or the masses' colours (from the photo, or SETUP 5's palette) by brightness,
    // each level a colour of its own (the Zone tab). What the output window shows; both are maps too
    row(20);
    label("shades", 0);
    onlyWhen("zone");
    radio("zoneShade", new String[] { "greys", "masses (photo)", "masses (palette)" }, 3, 0);
    onlyWhen("zone");
    row(22);
    zoneText = cp5.addTextlabel("zoneText").setText("").setColorValue(dark);
    put(zoneText, -4, 2);
    onlyWhen("later");      // (it's under the strip now)
    row(6);
    onlyWhen("zone");

    // LIGHT, above RECOLOUR (in the same column along the bottom of column 2). Each layer has a light of
    // its own: where it's from and how high, which casts that layer's shadow and lights its edges (the
    // Layers tab's composite), and the shadow's colour - the layer buttons choose whose show. The thick
    // paint has one light for all of it, as its heights are combined first (the Impasto tab - how thick
    // each tool's paint is is in its APPLY). Its title line has a box like RECOLOUR's (red shut, green open)
    sections++;
    lightSection = sections - 1;
    row(31);
    Toggle lightBox = cp5.addToggle("lightOpen").setSize(20, 20).setValue(false);
    lightBox.setColorBackground(toolOff).setColorForeground(toolOffHover).setColorActive(toolOn);
    lightBox.setCaptionLabel("LIGHT");
    lightBox.getCaptionLabel().align(ControlP5.RIGHT_OUTSIDE, ControlP5.CENTER).setPaddingX(8);
    register("lightOpen", lightBox);
    put(lightBox, 0, 6);
    row(26);
    label("layer", 0);
    radioAt("lightLayer", LAYER_NAMES, 0, 60, 36);
    onlyWhen("light");
    for (int i = 0; i < LAYERS; i++) {
      slider("lightFrom" + i, "from  (90 = above)", 0, 360, 135).setDecimalPrecision(0);
      onlyWhen("light&lightLayer " + i);
      slider("lightHeight" + i, "height", 10, 80, 35).setDecimalPrecision(0);
      onlyWhen("light&lightLayer " + i);
      colourPicker("shadowColour" + i, "its shadow's colour", color(0));
      onlyWhen("light&lightLayer " + i);
    }
    row(20);
    label("THICK PAINT  (all the layers)", 0);
    onlyWhen("light");
    slider("lightFrom", "from  (90 = above)", 0, 360, 135).setDecimalPrecision(0);
    onlyWhen("light");
    slider("lightHeight", "height", 10, 80, 35).setDecimalPrecision(0);
    onlyWhen("light");
    slider("lightShine", "shine", 0, 1, 0.3);
    onlyWhen("light");
    slider("lightMatte", "matte  (soft edges, light shadows)", 0, 1, 0);
    onlyWhen("light");
    row(6);
    onlyWhen("light");

    sections++;
    recolourSection = sections - 1;
    row(31);
    Toggle ro = cp5.addToggle("recolourOpen").setSize(20, 20).setValue(false);
    ro.setColorBackground(toolOff).setColorForeground(toolOffHover).setColorActive(toolOn);
    ro.setCaptionLabel("RECOLOUR");
    ro.getCaptionLabel().align(ControlP5.RIGHT_OUTSIDE, ControlP5.CENTER).setPaddingX(8);
    register("recolourOpen", ro);
    put(ro, 0, 6);
    toggle("recolourOn", "on", true, 240);
    cur.dy.set(cur.dy.size() - 1, 8);
    cur.itemWhen.set(cur.itemWhen.size() - 1, "recolour&recolourLayers");
    // (on the masses or the mesh: the output window shows the palette without its changes)
    toggle("recolourAsMade", "as generated", false, 180);
    cur.dy.set(cur.dy.size() - 1, 8);
    cur.itemWhen.set(cur.itemWhen.size() - 1, "recolourPal");
    row(6);
    onlyWhen("recolour");
    row(48);
    label("layer", 0);
    radioAt("recolourLayer", concat(LAYER_NAMES, new String[] { "masses", "mesh" }), 0, 60, 36);
    RadioButton rl = (RadioButton) all.get("recolourLayer");
    rl.getItem(LAYERS).setPosition(0, 24);          // the palette's two on a line of their own
    rl.getItem(LAYERS + 1).setPosition(88, 24);
    Textlabel rp = cp5.addTextlabel("recolourPalLabel").setText("palette").setColorValue(dark);
    put(rp, -4, 26);
    onlyWhen("recolour");
    row(32);
    button("recolourNew", "READ COLOURS", 0, 100);
    cur.itemWhen.set(cur.itemWhen.size() - 1, "recolourLayers");
    button("recolourRandom", "RANDOM NUDGE", 106, 110);
    recolourText = cp5.addTextlabel("recolourText").setText("").setColorValue(dark);
    put(recolourText, 222, 6);
    onlyWhen("recolour");
    row(SWATCH_H * ((RECOLOURS + SWATCH_COLS - 1) / SWATCH_COLS) + 6);
    recolourGrid = cur;
    onlyWhen("recolour&recolourLayers");
    row(SWATCH_H * ((PALETTE_SIZE + SWATCH_PAL_COLS - 1) / SWATCH_PAL_COLS) + 6);
    recolourPalGrid = cur;
    onlyWhen("recolour&recolourPal");
    slider("recolourHue", "hue  (degrees)", -180, 180, 0).setDecimalPrecision(0);
    onlyWhen("recolour");
    slider("recolourSat", "saturation", 0, 2, 1);
    onlyWhen("recolour");
    slider("recolourBri", "brightness", 0, 2, 1);
    onlyWhen("recolour");
    slider("recolourReach", "reach  (how far it spreads)", 0.02, 0.3, 0.08);
    onlyWhen("recolour&recolourLayers");
    row(32);
    button("recolourAll", "ALL", 0, 50);
    button("recolourNone", "NONE", 56, 60);
    button("recolourResetPicked", "RESET CHOSEN", 122, 112);
    button("recolourResetAll", "RESET ALL", 240, 80);
    onlyWhen("recolour");
    row(4);

    // MERGE, under RECOLOUR (the Layers tab's mergeLayers): the first layer's paint put into the second,
    // over or under it as they're stacked, and the first left empty. Its title line has a box like LIGHT's
    sections++;
    mergeSection = sections - 1;
    row(31);
    Toggle mo = cp5.addToggle("mergeOpen").setSize(20, 20).setValue(false);
    mo.setColorBackground(toolOff).setColorForeground(toolOffHover).setColorActive(toolOn);
    mo.setCaptionLabel("MERGE");
    mo.getCaptionLabel().align(ControlP5.RIGHT_OUTSIDE, ControlP5.CENTER).setPaddingX(8);
    register("mergeOpen", mo);
    put(mo, 0, 6);
    row(26);
    label("first", 0);
    radioAt("mergeFrom", LAYER_NAMES, -1, 60, 36);
    onlyWhen("merge");
    row(26);
    label("into", 0);
    radioAt("mergeInto", LAYER_NAMES, -1, 60, 36);
    onlyWhen("merge");
    row(32);
    button("mergeNow", "MERGE", 0, 80);
    mergeText = cp5.addTextlabel("mergeText").setText("").setColorValue(dark);
    put(mergeText, 88, 6);
    onlyWhen("merge");
    row(4);
    onlyWhen("merge");
    for (Row vr : columns.get(columns.size() - 1)) vr.when = vr.when.equals("") ? "noSetupOpen" : vr.when + "&noSetupOpen";

    // RUN: at the very bottom of the steps' column (shown as column 3), so no box above can grow over it. One row: RUN (STOP while
    // it runs), PAUSE (CARRY ON while paused) and SAVE. (WIZARD: the painting speed is along the top of the RUN window.)
    runColumn = bottomColumn(1, -1);
    sections++;
    runSection = sections - 1;
    row(44);
    Textlabel runTitle = cp5.addTextlabel("header RUN").setText("RUN").setColorValue(color(20));
    put(runTitle, -4, 19);
    runButton = button("runStop", "RUN", 40, 76);
    pauseButton = button("pauseRun", "PAUSE", 122, 90);
    button("saveNow", "SAVE", 222, 66);
    for (int k = 1; k < cur.items.size(); k++) cur.dy.set(k, 11);
    if (WIZARD) cur.when = "later";      // (WIZARD: shown in a window of its own, under the output window - the RunWindow tab)

    // AUTOMATION (the Automation tab), at the very bottom of column 1, under VIEW (if column 1 doesn't leave
    // room for its sliders, they're folded away: see layout(); like VIEW it's hidden while a SETUP box is open). At the top the painting speed (WIZARD: in the RUN window instead; how fast it
    // paints - the window and the panel keep going at full speed). Then the chosen tool's size (or
    // length) moved up and down by a sine wave while it paints, between its shortest and longest -
    // each tool has its own; only the chosen one's shows, with an on / off box like the tools' (red
    // off, green on). Last NUDGE, which moves every slider that can change while running a random bit
    autoColumn = bottomColumn(0, -1);
    colBottom.set(colBottom.size() - 1, 3);
    inView = true;                       // (not greyed out)
    // (its title line has a box like LIGHT's, red shut, green open: everything under it shows while it's open)
    sections++;
    autoSection = sections - 1;
    row(31);
    Row autoTitle = cur;
    Toggle ao = cp5.addToggle("autoOpen").setSize(20, 20).setValue(false);
    ao.setColorBackground(toolOff).setColorForeground(toolOffHover).setColorActive(toolOn);
    ao.setCaptionLabel("AUTOMATION");
    ao.getCaptionLabel().align(ControlP5.RIGHT_OUTSIDE, ControlP5.CENTER).setPaddingX(8);
    register("autoOpen", ao);
    put(ao, 0, 6);
    paceSlider = slider("pace", "painting speed", 0, 1, 1);
    if (WIZARD) cur.when = "later";    // (WIZARD: it's along the top of the RUN window - the RunWindow tab)
    for (int i = 0; i <= T_SCRAPE; i++) {
      String n = TOOLS[i];
      if (AUTO_TARGET[i].equals("")) continue;          // (FILL: nothing to move)
      String what = AUTO_TARGET[i].equals("length") ? "length" : AUTO_TARGET[i].equals("width") ? "width" : "size";
      String lo = what.equals("length") ? "shorter" : what.equals("width") ? "thinner" : "smaller";
      String hi = what.equals("length") ? "longer" : what.equals("width") ? "thicker" : "bigger";
      row(31);
      Toggle on = cp5.addToggle(n + "_autoOn").setSize(20, 20).setValue(false);
      on.setColorBackground(toolOff).setColorForeground(toolOffHover).setColorActive(toolOn);
      on.setCaptionLabel(toolTitles[i].toLowerCase() + "  (" + what + " follows a wave)");
      on.getCaptionLabel().align(ControlP5.RIGHT_OUTSIDE, ControlP5.CENTER).setPaddingX(8);
      register(n + "_autoOn", on);
      put(on, 0, 6);
      onlyWhen("edit " + n + "&notErase&toolThere");
      // how far it goes either way from what the tool's own slider is set to, in %
      slider(n + "_autoDown", "% " + lo + "  (at its lowest)", 0, 95, 50).setDecimalPrecision(0);
      onlyWhen("edit " + n + "&autoOn");
      slider(n + "_autoUp", "% " + hi + "  (at its highest)", 0, 300, 50).setDecimalPrecision(0);
      onlyWhen("edit " + n + "&autoOn");
      // the kind of wave: a sine at "speed", or a random line - straight from one random point to
      // the next, about "average speed" of them a second - smoothed by a low-pass filter (the
      // Automation tab)
      radio(n + "_autoKind", new String[] { "sine wave", "random, smoothed" }, 2, 0);
      onlyWhen("edit " + n + "&autoOn");
      slider(n + "_autoSpeed", "speed  (waves a second)", 0.01, 3, 0.25);
      onlyWhen("edit " + n + "&autoSine " + n + "&autoOn");
      slider(n + "_autoRate", "average speed  (turns a second)", 0.05, 10, 1);
      onlyWhen("edit " + n + "&autoRandom " + n + "&autoOn");
      slider(n + "_autoFilter", "smoothing filter  (Hz: low is smoother)", 0.02, 10, 0.5);
      onlyWhen("edit " + n + "&autoRandom " + n + "&autoOn");
    }
    for (Row ar : columns.get(columns.size() - 1)) ar.autoSetting = ar.when.endsWith("autoOn");
    row(32);
    button("nudge", "NUDGE", 0, 66);
    sliderAt("nudgeAmount", "how far", 0, 1, 0.2, 76, 5, 100);
    row(6);
    for (Row ar : columns.get(columns.size() - 1)) if (ar != autoTitle) ar.when = ar.when.equals("") ? "autoBox" : ar.when + "&autoBox";
    for (Row ar : columns.get(columns.size() - 1)) ar.when = ar.when.equals("") ? "noSetupOpen" : ar.when + "&noSetupOpen";
    inView = false;

    // ---------------------------------------------------- column 2: the tools
    // Each tool's box: switched on or off (only one at a time), and - while it's on - its shape
    // settings
    column();
    // (the experiment: the steps here, and the tools' boxes in column 3 - see WIZARD)
    if (WIZARD) {
      wzColumn = columns.size() - 1;
      String[] layerItems = new String[LAYERS];
      for (int i = 0; i < LAYERS; i++) layerItems[i] = "layer " + LAYER_NAMES[i];
      String[] areaItems = new String[AREA_ORDER.length];
      for (int i = 0; i < AREA_ORDER.length; i++) areaItems[i] = inAreaNames[AREA_ORDER[i]] + (areaSite(AREA_ORDER[i]) ? "  (splatter)" : "");
      wzList(0, "ON LAYER", layerItems, "");
      wzList(1, "IN AREA", areaItems, "");
      wzList(2, "USING TOOL", toolTitles, "");
      wzList(3, "STARTING AT", START_NAMES, "wzStart");
      wzList(4, "COLOUR FROM", PICKUP_NAMES, "toolOn&hasColour");
      wzList(5, "CARRYING", CARRY_NAMES, "wzCarry&hasColour");
      column();
      boxColumn = columns.size() - 1;
    }
    // COPY (the Copy tab): a map and a layer. (The button that lays the one on the other is in MOVEMENT)
    toolBox(T_COPY, false);
    row(20);
    label("map", 0);
    onlyWhen("on copy");
    radio("copyWhat", java.util.Arrays.copyOfRange(showNames, VIEW_PHOTO, showNames.length), 2, 0);
    onlyWhen("on copy");
    // (in VIEW's two groups, side by side)
    // (left: the photo and the map maker's, then the field and the photo in the palette's colours; right: the
    // masses and the mesh, then the blobs; the zone's two under those)
    for (int i = 0; i < showNames.length - 1; i++) {
      int m = i + VIEW_PHOTO;
      float px = i / 5 * 150, py = i % 5 * 22;
      if (m == VIEW_FIELD) { px = 0; py = 110; }
      if (m == VIEW_PAL_PHOTO) { px = 0; py = 132; }
      if (m == VIEW_BLOBS) { px = 150; py = 110; }
      if (m == VIEW_PAL_BLOBS) { px = 150; py = 132; }
      if (m == VIEW_ZONE_PHOTO || m == VIEW_ZONE_PALETTE) { px = (m - VIEW_ZONE_PHOTO) * 150; py = 154; }
      ((RadioButton) all.get("copyWhat")).getItem(i).setPosition(px, py);
    }
    // (the grey maps: in shades of one colour)
    row(24);
    toggle("copyTint", "tint the grey", false, 0);
    onlyWhen("on copy&copyGrey");
    colourPicker("copyInk", "the colour", color(40, 90, 150));
    onlyWhen("on copy&copyGrey&copyTint");

    toolBox(T_SCRAPE, false);
    radio("scrape_kind", scrapeNames, 3, 0);
    onlyWhen("on scrape");
    toolSlider("rate", "scrapes per frame", 0.05, 20, 1);
    onlyWhen("on scrape&notErase");
    toolSlider("length", "length", 10, 500, 140).setDecimalPrecision(0);
    onlyWhen("on scrape&notErase&byHand scrape");
    toolSlider("width", "width", 2, 150, 40).setDecimalPrecision(0);
    onlyWhen("on scrape&notErase");
    toolSlider("ragged", "ragged edges", 0, 1, 0.5);
    onlyWhen("on scrape&notErase");
    toolSlider("strength", "how much comes off", 0, 1, 0.8);
    onlyWhen("on scrape&notErase");
    // erase: all that's in IN AREA's area, at once (Scrape tab, eraseArea), by MOVEMENT's button

    toolBox(0, false);
    toolSlider("perFrame", "marks per frame", 1, 400, 20).setDecimalPrecision(0);
    toolSlider("size", "size (pixels, longest)", 4, 400, 110).setDecimalPrecision(0);
    onlyWhen("on brush&byHand brush");
    toolModRow("size", 1, 0.8, true);
    toolSlider("width", "width (share of length)", 0.05, 1, 0.35);
    toolSlider("ragged", "ragged edges", 0, 1, 0.5);
    toolSlider("taper", "pointed end", 0, 1, 1);
    toolSlider("curving", "bend along the form", 0, 1, 0.5);
    onlyWhen("on brush&follows brush");      // (no following, no bending)
    wetSliders();

    toolBox(1, false);
    toolSlider("perFrame", "marks per frame", 1, 400, 20).setDecimalPrecision(0);
    toolSlider("size", "size (pixels, longest)", 4, 400, 110).setDecimalPrecision(0);
    onlyWhen("on knife&byHand knife");
    toolModRow("size", 1, 0.8, true);
    toolSlider("width", "width (share of length)", 0.05, 1, 0.35);
    toolSlider("ragged", "ragged edges", 0, 1, 0.5);
    toolSlider("streaks", "streaks of a second colour", 0, 1, 0.4);
    onlyWhen("on knife&flat knife");
    toolSlider("leaf", "leaf shapes", 0, 1, 0.35);
    toolSlider("ridge", "ridge along the edge", 0, 1, 0.5);
    wetSliders();

    // the sponge (the Sponge tab): the chunk, and how it's dabbed
    toolBox(6, false);
    toolSlider("rate", "stamps per frame", 0.05, 20, 2);
    // its size: one picked from this range - kept, or a new one every dip
    range("sponge_sizeRange", "size range  (pixels across)", 10, 300, 50, 90);
    onlyWhen("on sponge&byHand sponge");
    // or where in the range by a map at the dip: dark the small end, light the big end
    toolModRow("size", 0, 1, false);
    onlyWhen("on sponge&spongeRange");
    row(24);
    toggle("sponge_sizeEachDip", "a new size each dip", false, 0);
    onlyWhen("on sponge&spongeRange&spongeNoMap");    // (with a map every dip has its own anyway)
    toolSlider("ragged", "torn edges", 0, 1, 0.5);
    toolSlider("pores", "pore size", 1, 12, 3);
    toolSlider("open", "how open  (holes even when full)", 0, 1, 0.4);
    toolSlider("load", "picks up  (% of the picture)", 10, 100, 85).setDecimalPrecision(0);
    toolSlider("stamps", "stamps per dip", 1, 40, 8).setDecimalPrecision(0);
    // copy: every stamp prints the picture right under it (COLOUR's "pick up from"), not paint carried
    row(24);
    toggle("sponge_copy", "copy  (each stamp prints the picture under it)", false, 0);
    onlyWhen("on sponge&spongeStamps");
    // (all these are about the stamps after the first)
    toolSlider("smear", "smearing  (each stamp)", 0, 8, 2);
    onlyWhen("on sponge&spongeStamps&spongeCarries");
    toolSlider("loss", "paint lost each stamp  (%)", 1, 80, 20).setDecimalPrecision(0);
    onlyWhen("on sponge&spongeStamps");
    toolSlider("step", "distance between stamps", 0, 3, 0.7);
    onlyWhen("on sponge&spongeStamps");
    toolSlider("turn", "rotation  (degrees either way)", 0, 180, 180).setDecimalPrecision(0);
    onlyWhen("on sponge&spongeStamps");
    row(24);
    toggle("sponge_fresh", "a new chunk each dip", false, 0);
    onlyWhen("on sponge&spongeKeeps");                // (a new size is a new chunk)

    // the splatter: what its drops are - any mix of round splatter drops, dots, dashes and
    // triangles - then the cluster settings they all share
    toolBox(2, false);
    row(26);
    toggle("splat_kSplat", "splatter", true, 0);
    toggle("splat_kDots", "dots", false, 84);
    toggle("splat_kDashes", "dashes", false, 150);
    toggle("splat_kTris", "triangles", false, 230);
    onlyWhen("on splat");
    toolSlider("rate", "clusters per frame", 0.05, 10, 0.5);
    toolSlider("drops", "drops per cluster", 0, 200, 40).setDecimalPrecision(0);
    onlyWhen("on splat");
    toolSlider("size", "size (biggest splat)", 2, 120, 24).setDecimalPrecision(0);
    onlyWhen("on splat&splatFree&byHand splat");
    // (IN AREA's Tri Centers and Vertices: how big a drop is beside its triangle)
    toolSlider("triSize", "size  (1 = fits its tri)", 0.1, 4, 1);
    onlyWhen("on splat&splatSites");
    toolSlider("big", "how many big drops", 0, 1, 0.3);
    onlyWhen("on splat&splatFree&splatDrops");
    toolSlider("scatter", "scatter", 5, 400, 60).setDecimalPrecision(0);
    onlyWhen("on splat");
    toolSlider("trails", "flung trails", 0, 1, 0.3);
    onlyWhen("on splat&splatFree");
    toolSlider("vary", "drop colour variation", 0, 0.5, 0.1);
    onlyWhen("on splat&flat splat");
    toolSlider("drip", "drips", 0, 1, 0);
    onlyWhen("on splat");
    toolSlider("dripLength", "drip length", 10, 400, 120).setDecimalPrecision(0);
    onlyWhen("on splat&splatDrips");

    // FILL (the Fill tab): every piece filled with one thing - which pieces, and what with
    toolBox(7, false);
    row(20);
    label("fill each", 0);
    onlyWhen("on fill");
    radio("fill_each", new String[] { "piece of the area", "blob", "mass", "mesh shape" }, 2, 0);
    onlyWhen("on fill");
    row(20);
    label("with", 0);
    onlyWhen("on fill");
    radio("fill_kind", FILL_KINDS, 2, 0);
    onlyWhen("on fill");
    toolSlider("rate", "pieces per frame", 0.05, 20, 1);
    // the brush and knife: every piece at one angle - the knife's drag, the brush's two colours'
    // split - instead of each its own (0 to the right, 90 up)
    row(24);
    toggle("fill_oneWay", "every piece at one angle", false, 0);
    onlyWhen("on fill&fillDrag");
    slider("fill_wayAngle", "the angle  (degrees)", 0, 360, 45).setDecimalPrecision(0);
    onlyWhen("on fill&fillDrag&fillOneWay");
    toolSlider("blobOver", "spill past the edge", 0, 0.5, 0.06);
    onlyWhen("on fill&fillBrush");
    toolSlider("blobWobble", "wobbly edge", 0, 1, 0.4);
    onlyWhen("on fill&fillBrush");
    toolSlider("vary", "colour variation", 0, 0.5, 0.1);
    onlyWhen("on fill&fillBrush&flat fill");
    toolSlider("smear", "drag  (how far the paint's pulled)", 0, 1, 0.6);
    onlyWhen("on fill&fillKnife&picksUp fill");       // (one random colour: nothing to drag)
    toolSlider("streaks", "streaks", 0, 1, 0.4);
    onlyWhen("on fill&fillKnife");
    toolSlider("ragged", "ragged end", 0, 1, 0.5);
    onlyWhen("on fill&fillKnife");
    radio("fill_tex", new String[] { "cross hatch", "angled lines", "scratches", "waves", "wood grain", "swirls", "scales", "clouds", "bands", "photo" }, 3, 0);
    onlyWhen("on fill&fillTex");
    // (photo: one of the SAMPLES, torn up and pasted down - photoFill)
    row(26);
    label("sample", 0);
    radioAt("fill_photo", new String[] { "1", "2", "3", "4" }, 0, 70, 40);
    onlyWhen("on fill&tex 9");
    toolSlider("photoScale", "photo size  (x its own)", 0.1, 3, 1);
    onlyWhen("on fill&tex 9");
    toolSlider("photoTear", "torn piece size", 0.15, 1, 0.5);
    onlyWhen("on fill&tex 9");
    toolSlider("photoRough", "torn edges", 0, 1, 0.5);
    onlyWhen("on fill&tex 9");
    toolSlider("spacing", "spacing  (pixels)", 2, 60, 10).setDecimalPrecision(0);
    onlyWhen("on fill&fillPattern");
    toolSlider("lineWidth", "line width", 0.5, 8, 1.5);
    onlyWhen("on fill&fillLines");
    toolSlider("angle", "angle  (degrees)", 0, 180, 45).setDecimalPrecision(0);
    onlyWhen("on fill&fillPattern");
    // (each pattern's own)
    toolSlider("texWaveH", "wave height  (pixels)", 0, 100, 12).setDecimalPrecision(0);
    onlyWhen("on fill&tex 3");
    toolSlider("texWaveL", "wave length  (pixels)", 10, 400, 80).setDecimalPrecision(0);
    onlyWhen("on fill&tex 3");
    toolSlider("texKnots", "knots", 0, 1, 0.4);
    onlyWhen("on fill&tex 4");
    toolSlider("texSwirls", "swirls", 1, 12, 3).setDecimalPrecision(0);
    onlyWhen("on fill&tex 5");
    toolSlider("texSwirlSize", "swirl size", 0.05, 1, 0.3);
    onlyWhen("on fill&tex 5");
    toolSlider("texTwist", "twist", 0, 1, 0.6);
    onlyWhen("on fill&tex 5");
    toolSlider("texCell", "size  (pixels)", 10, 400, 60).setDecimalPrecision(0);
    onlyWhen("on fill&tex 6,7,8");
    toolSlider("texSpread", "directions vary", 0, 1, 0.35);
    onlyWhen("on fill&tex 8");
    // (every pattern: how it's bent, and the hand that draws it)
    toolSlider("texOff", "how far off straight", 0, 1, 0.2);
    onlyWhen("on fill&fillPattern");
    toolSlider("texBend", "bend size  (pixels)", 20, 800, 150).setDecimalPrecision(0);
    onlyWhen("on fill&fillTex&tex 0,1,3,4,5,6,7,8");
    toolSlider("texHand", "hand wobble", 0, 1, 0.4);
    onlyWhen("on fill&fillTex&tex 0,1,3,4,5,6,7,8");
    toolSlider("texPressure", "line weight changes", 0, 1, 0.4);
    onlyWhen("on fill&fillTex&tex 0,1,3,4,5,6,7,8");
    toolSlider("texBreaks", "breaks in the lines", 0, 1, 0.05);
    onlyWhen("on fill&fillTex&tex 0,1,3,4,5,6,7,8");
    toolSlider("tone", "darker  -  lighter", -1, 1, -0.4);
    onlyWhen("on fill&fillLines");
    toolSlider("bleed", "bleed past the edge", 0, 1, 0.3);
    onlyWhen("on fill&fillWash");
    toolSlider("edgeWobble", "wobbly edge", 0, 1, 0.5);
    onlyWhen("on fill&fillWash");
    toolSlider("rim", "dark rim", 0, 1, 0.5);
    onlyWhen("on fill&fillWash");
    toolSlider("blotch", "blotchy", 0, 1, 0.6);
    onlyWhen("on fill&fillWash");
    toolSlider("grain", "granulation", 0, 1, 0.3);
    onlyWhen("on fill&fillWash");
    toolSlider("drops", "drops round the edge", 0, 20, 2).setDecimalPrecision(0);
    onlyWhen("on fill&fillWash");
    // (shade: where the light is - it can be off the picture - and how the pieces are shaded)
    toolSlider("lightX", "light  left  -  right", -0.5, 1.5, 0.15);
    onlyWhen("on fill&fillShade");
    toolSlider("lightY", "light  top  -  bottom", -0.5, 1.5, 0.1);
    onlyWhen("on fill&fillShade");
    toolSlider("shadeRound", "how rounded", 0, 1, 0.6);
    onlyWhen("on fill&fillShade");
    toolSlider("shadeMaps", "follow the depth and curvature maps", 0, 1, 0.5);
    onlyWhen("on fill&fillShade");
    toolSlider("shadeContrast", "light - dark contrast", 0, 1, 0.6);
    onlyWhen("on fill&fillShade");
    toolSlider("shadeBlotch", "uneven  /  blotchy", 0, 1, 0.4);
    onlyWhen("on fill&fillShade");
    toolSlider("shadeGrain", "paper grain", 0, 1, 0.5);
    onlyWhen("on fill&fillShade");
    toolSlider("noiseSize", "noise size  (pixels)", 5, 400, 60).setDecimalPrecision(0);
    onlyWhen("on fill&fillNoise");
    toolSlider("lines", "lines  (for each 100 x 100 pixels)", 1, 200, 25).setDecimalPrecision(0);
    onlyWhen("on fill&fillNoiseLines");
    toolSlider("lineLength", "line length  (pixels)", 20, 2000, 400).setDecimalPrecision(0);
    onlyWhen("on fill&fillNoiseLines");
    toolSlider("lineStrength", "line strength", 0.02, 1, 0.25);
    onlyWhen("on fill&fillNoiseLines");
    toolSlider("curl", "how much they turn", 0.5, 4, 2);
    onlyWhen("on fill&fillNoiseLines");
    row(24);
    toggle("fill_fromEdge", "start at the edge", false, 0);
    onlyWhen("on fill&fillNoiseLines");
    row(24);
    toggle("fill_lineOwn", "each line its colour from where it starts", true, 0);
    onlyWhen("on fill&fillNoiseLines");

    // LINES (the Lines tab): lines drawn a bit at a time - wandering, along the creases, round the
    // edges, flowing - and what they're drawn with
    toolBox(3, false);
    radio("line_kind", LINE_KINDS, 2, 0);
    onlyWhen("on line");
    // (the creases: the light map's darkest parts, or the lines between the zone's levels - the ZONE box)
    radio("line_creaseSrc", new String[] { "light map's darkest", "zone boundaries" }, 2, 0);
    onlyWhen("on line&lineCreases");
    toolSlider("darkest", "darkest  (% of light map)", 0.5, 15, 4);
    onlyWhen("on line&lineCreases&creaseLight");
    toolSlider("lift", "lift it between parts", 0, 1, 0);
    onlyWhen("on line&lineCreases");
    // (above the map and level, which hatching needs even when the lines wander)
    toolSlider("hatch", "hatching  (groups a frame)", 0, 5, 0);
    onlyWhen("on line&lineGrows");
    toolSlider("hatchAngle", "hatching angle", 0, 180, 45).setDecimalPrecision(0);
    onlyWhen("on line&lineGrows&lineHatch");
    row(28);
    label("map", 0);
    list("line_map", java.util.Arrays.copyOfRange(mapNames, 1, mapNames.length), 3, 34, 130);
    toggle("line_inv", "follow the light parts", false, 176);
    onlyWhen("on line&lineMap");
    toolSlider("level", "level  (where the edge is)", 0, 1, 0.45);
    onlyWhen("on line&lineLevel");
    toolSlider("hold", "how tightly it steers", 0, 1, 0.5);
    onlyWhen("on line&lineSteers");
    toolSlider("turn", "turn the flow  (degrees)", 0, 360, 0).setDecimalPrecision(0);
    onlyWhen("on line&lineFlow");
    toolSlider("wander", "wander", 0, 1, 0.5);
    onlyWhen("on line&lineWander");
    toolSlider("broken", "broken", 0, 1, 0);
    onlyWhen("on line&lineGrows");
    toolSlider("rate", "lines per frame", 0.05, 20, 1);
    onlyWhen("on line&lineCreases");
    toolSlider("count", "lines at once", 1, 40, 10).setDecimalPrecision(0);
    onlyWhen("on line&lineGrows");
    toolSlider("speed", "speed  (pixels a frame)", 2, 80, 24).setDecimalPrecision(0);
    onlyWhen("on line&lineGrows");
    toolSlider("length", "line length", 10, 3000, 400).setDecimalPrecision(0);
    onlyWhen("on line&byHand line");
    toolSlider("passes", "passes over each line", 1, 6, 2).setDecimalPrecision(0);
    onlyWhen("on line&lineGrows");
    toolSlider("wobble", "wobble", 0, 1, 0.35);
    onlyWhen("on line&lineGrows");
    toolSlider("pressure", "pressure changes", 0, 1, 0.6);
    onlyWhen("on line&lineGrows");
    drawWithRows(1.8, false, true);

    // flow (the Flow tab): postContemp's continuous flow - which picture steers it, and the line
    toolBox(4, false);
    row(28);
    label("steered by", 0);
    list("flow_src", flowSources, 0, 70, 120);
    onlyWhen("on flow");
    radio("flow_channel", flowChannels, 3, 0);
    onlyWhen("on flow&flowColour");
    toolSlider("smooth", "smoothing", 0, 30, 2).setDecimalPrecision(0);
    toolSlider("turn", "turn the flow  (degrees)", 0, 360, 0).setDecimalPrecision(0);
    toolSlider("steer", "how hard it turns", 0, 1, 0.4);
    toolSlider("count", "lines at once", 1, 40, 4).setDecimalPrecision(0);
    toolSlider("speed", "speed  (pixels a frame)", 2, 120, 30).setDecimalPrecision(0);
    toolSlider("length", "line length", 10, 1000, 300).setDecimalPrecision(0);
    onlyWhen("on flow&byHand flow");
    toolSlider("width", "width", 0.3, 20, 2);
    toolSlider("pressure", "width changes", 0, 1, 0.3);
    row(24);
    toggle("flow_along", "colour changes along the line", true, 0);
    onlyWhen("on flow&picksColour flow");
    toolSlider("every", "pixels till a new colour", 2, 500, 24).setDecimalPrecision(0);
    onlyWhen("on flow&along flow&picksColour flow");
    toolSlider("blendOver", "blend  (0: at once)", 0, 1, 1);
    onlyWhen("on flow&along flow&picksColour flow");

    // OUTLINE: the outline SETUP 3 plans (the Outline tab), or the photo's own lines found and thinned
    // (the line drawing, the Drawing tab) - drawn along, and what with
    toolBox(5, false);
    radio("outline_from", OUTLINE_FROM, 2, 0);
    onlyWhen("on outline");
    row(20);
    label("the line itself: SETUP 3  OUTLINE", 0);
    onlyWhen("on outline&outlineLine");
    row(24);
    toggle("outline_join", "one unbroken line", false, 0);
    onlyWhen("on outline&outlineLine");
    toolSlider("detail", "how much detail", 0, 1, 0.65);
    onlyWhen("on outline&outlineDrawing");
    toolSlider("scale", "line size  (fine - broad)", 0.5, 4, 1.2);
    onlyWhen("on outline&outlineDrawing");
    toolSlider("shortest", "leave out lines under  (pixels)", 0, 200, 8).setDecimalPrecision(0);
    onlyWhen("on outline&outlineDrawing");
    toolSlider("drawSmooth", "smoothness", 0, 1, 0.5);
    onlyWhen("on outline&outlineDrawing");
    toolSlider("weight", "darker lines thicker", 0, 1, 0.5);
    onlyWhen("on outline&outlineDrawing");
    toolSlider("speed", "speed  (pixels a frame)", 2, 600, 40).setDecimalPrecision(0);
    toolSlider("passes", "passes", 1, 6, 1).setDecimalPrecision(0);
    toolSlider("wobble", "wobble", 0, 1, 0.25);
    toolSlider("pressure", "pressure changes", 0, 1, 0.4);
    row(24);
    toggle("outline_loop", "start again when done", false, 0);
    onlyWhen("on outline");
    drawWithRows(2, true, false);

    // ---------------------------------------------------- column 3: APPLY, MOVEMENT, COLOUR
    // ... of the tool chosen in column 2. Every tool has its own set; only the chosen one's shows
    // (with WIZARD, under the tool's box, already in column 3)
    if (!WIZARD) column();
    // APPLY first, in two steps: ON LAYER, which layer the tool paints on, and IN AREA, where on it
    // (on a slightly darker strip). Both have to be done before its MOVEMENT and COLOUR show, and it
    // doesn't paint till they are. With IN AREA's All, the box then closes to one line saying which layer
    // and area; with the others it stays open to choose the colours or pieces, and its title (or the PICK
    // button) closes it. Clicking its title opens it again, over the others (see applyShut()). SCRAPE and COPY only
    // have the layer in ON LAYER - the one paint comes off, or the map goes on
    int applyFrom = columns.get(columns.size() - 1).size();
    applyHeader = header("APPLY");
    cur.dx.set(0, 20);                   // room for the square before it (drawn in draw())
    applySection = sections - 1;
    float[] opacityDefault = { 0.9, 0.9, 0.9, 0.85, 0.9, 0.95, 0.9, 0.9 };
    float[] washesDefault = { 0.15, 0.15, 0, 0, 0, 0, 0, 0 };
    float[] thicknessDefault = { 0.5, 0.6, 0.5, 0.1, 0.2, 0, 0.4, 0 };
    for (int i = 0; i < TOOLS.length; i++) {
      String n = TOOLS[i], when = "edit " + n + "&applyOpen";
      row(24);
      label("ON LAYER", 0);
      radioAt(n + "_layer", LAYER_NAMES, -1, 90, 33);
      onlyWhen(when + "&wizardOff");
      closesApply(n + "_layer");
      if (i >= PAINT_TOOLS) continue;
      slider(n + "_opacity", "opacity", 0, 1, opacityDefault[i]);
      onlyWhen(when);
      modRow(n + "_opacity", 0, 0.5, false);
      onlyWhen(when);
      slider(n + "_washes", "see-through washes", 0, 1, washesDefault[i]);
      onlyWhen(when);
      slider(n + "_thickness", "thickness  (impasto)", 0, 1, thicknessDefault[i]);
      onlyWhen(when);
      row(28);
      label("blend", 0);
      list(n + "_blend", blendNames, 0, 50, 140);
      onlyWhen(when);
    }
    // IN AREA (the Area tab): each tool's choice, and the colours' own settings - the colours
    // themselves are shared by every tool, chosen in the strip or on the masses (or the mesh)
    int areaFrom = columns.get(columns.size() - 1).size();
    curBand = 2;
    row(24);
    label("IN AREA", 0);
    cur.dy.set(0, 6);
    onlyWhen("applyOpen&wizardOff");
    for (int i = 0; i < TOOLS.length; i++) {
      String n = TOOLS[i], when = "edit " + n + "&applyOpen";
      // (Tri Centers and Vertices are only the splatter's: the others have them, hidden and locked,
      // so every tool's choices are the same numbers. Shown in AREA_ORDER, two to a line after All)
      boolean splat = n.equals("splat");
      radio(n + "_inArea", inAreaNames, 3, -1);
      onlyWhen(when + "&wizardOff");
      RadioButton a = (RadioButton) all.get(n + "_inArea");
      int shownCount = 0;
      for (int k : AREA_ORDER) {
        if (areaSite(k) && !splat) {
          a.getItem(k).setVisible(false).lock();
          continue;
        }
        a.getItem(k).setPosition(shownCount == 0 ? 0 : shownCount % 2 == 1 ? 70 : 190, max(0, (shownCount - 1) / 2) * 22);
        shownCount++;
      }
      cur.h = ((shownCount - 2) / 2 + 1) * 22 + 6;
      closesApply(n + "_inArea");
      row(24);
      radioAt(n + "_areaSide", new String[] { "in the area", "outside it" }, 0, 0, 88);
      toggle(n + "_areaClip", "clip at its edge  (slow)", true, 170);
      cur.dy.set(cur.dy.size() - 1, 2);
      cur.itemWhen.set(cur.itemWhen.size() - 1, "makesMarks");      // (erase and COPY always stop at the edge)
      onlyWhen(when + "&areaUsed");
    }
    row(20);
    label("in these colours", 0);
    onlyWhen("applyOpen&areaColours");
    row(2 * STRIP_H + 4);
    areaStrip = cur;
    onlyWhen("applyOpen&areaColours");
    // (Masses, Tris, Objects, Face Parts: the ones clicked in the output window - the Picks tab)
    row(26);
    patchText = cp5.addTextlabel("patchText").setText("").setColorValue(dark);
    put(patchText, -4, 4);
    onlyWhen("applyOpen&areaPatches");
    row(36);
    partsText1 = cp5.addTextlabel("partsText1").setText("").setColorValue(dark);
    put(partsText1, -4, 0);
    partsText2 = cp5.addTextlabel("partsText2").setText("").setColorValue(dark);
    put(partsText2, -4, 16);
    onlyWhen("applyOpen&areaParts");
    // (Zone Bands: a click picks one band, or every band of its level; specks smaller than this go into
    // the band round them - the Picks tab)
    row(24);
    toggle("bandWhole", "a click picks the whole level", false, 0);
    onlyWhen("applyOpen&areaBands");
    slider("bandSmallest", "smallest band  (pixels)", 0, 3000, 300).setDecimalPrecision(0);
    onlyWhen("applyOpen&areaBands");
    row(34);
    areaPickButton = button("areaPickMasses", "PICK ON THE MASSES", 0, 222);
    button("areaClear", "CLEAR", 230, 80);
    onlyWhen("applyOpen&areaPickable");
    int areaTo = columns.get(columns.size() - 1).size();
    curBand = 0;
    row(5);
    onlyWhen("applyOpen");
    int applyRows = columns.get(columns.size() - 1).size();

    float[] followDefault = { 0.6, 0.6, 0, 0.4, 0, 0, 0, 0, 0.5 };
    moveHeader = header("MOVEMENT");
    moveSection = sections - 1;
    onlyWhen("hasMove");
    // clicking its title folds it to that and a line saying what's chosen, or opens it again
    row(24);
    moveText = cp5.addTextlabel("moveText").setText("").setColorValue(dark);
    put(moveText, -4, 2);
    onlyWhen("hasMove&makesMarks&moveFolded");
    // COPY and SCRAPE's erase do the whole area at once: all they have here is the button that does it
    row(34);
    button("copyMap", "COPY", 0, 76);
    copyText = cp5.addTextlabel("copyText").setText("").setColorValue(dark);
    put(copyText, 82, 6);
    onlyWhen("on copy");
    row(34);
    button("scrapeEraseNow", "ERASE", 0, 76);
    eraseText = cp5.addTextlabel("eraseText").setText("").setColorValue(dark);
    put(eraseText, 82, 6);
    onlyWhen("on scrape&erase");
    // ... and, with an area, how wide the fade at its border is, and which side of it
    for (String n : new String[] { "copy", "scrape" }) {
      String when = n.equals("copy") ? "on copy&areaUsed" : "on scrape&erase&areaUsed";
      row(20);
      label("fade at the area's border", 0);
      onlyWhen(when);
      slider(n + "_edgeFade", "", -FADE_MOST, FADE_MOST, -10).setDecimalPrecision(0).setSliderMode(Slider.FLEXIBLE).setHandleSize(8);
      onlyWhen(when);
      row(20);
      label("inside", 0);
      label("none", 70);
      label("outside", 126);
      onlyWhen(when);
    }
    int moveRows = columns.get(columns.size() - 1).size();
    // its two parts - which way marks go, and where they start - each on a slightly different shade of the box's colour (Row's band, drawn in drawBands)
    for (int i = 0; i <= T_SCRAPE; i++) {
      String n = TOOLS[i];
      if (n.equals("outline")) continue;       // it goes where its lines are
      curBand = 1;
      if (!n.equals("splat") && !n.equals("flow") && !n.equals("sponge") && !n.equals("fill")) {
        // (LINES' creases go where the creases do, and its lines follow the form only when they wander)
        String steers = "edit " + n + "&formSteers";
        // (marks go every which way at 0, so which way the form goes, and a map turning it down, do
        // nothing then)
        String followed = steers + "&follows " + n;
        // ("one angle" lays every mark exactly at it, so how closely they follow means nothing then)
        String loose = "&notOneAngle " + n;
        slider(n + "_follow", "follow the form", 0, 1, followDefault[i]);
        onlyWhen(steers + loose);
        if (i <= 1) {
          modRow(n + "_follow", 0, 0.5, false);
          onlyWhen(followed + loose);
        }
        radio(n + "_around", new String[] { "around the form", "across it", "along the outline", "the field  (SETUP 6)", "one angle" }, 2, 0);
        onlyWhen(followed);
        // "one angle": every mark goes the same way - 0 to the right, 90 up. The turn bends each
        // one by that much along its length, the same for all of them
        slider(n + "_angle", "the angle  (degrees)", 0, 360, 45).setDecimalPrecision(0);
        onlyWhen(followed + "&oneAngle " + n);
        // (_oneTurn: LINES' "turn" is its flow's)
        slider(n + "_oneTurn", "turn along each mark  (degrees)", -120, 120, 0).setDecimalPrecision(0);
        onlyWhen(followed + "&oneAngle " + n);
      }
      curBand = 2;
      row(20);
      label("START AT", 0);
      onlyWhen("edit " + n + "&wizardOff");
      // vertex / tri: a corner or the middle of a triangle of the mesh (SETUP 4); blob: the middle
      // of one of the masses (SETUP 2) - each one as likely as any other (Marks tab)
      radio(n + "_startAt", START_NAMES, 2, 0);
      onlyWhen("edit " + n + "&wizardOff");
      // the grid: one pass from the top left, started again by RUN and CARRY ON
      slider(n + "_gridSize", "grid spacing  (x the usual)", 0.2, 5, 1);
      onlyWhen("edit " + n + "&grid " + n);
      row(28);
      label("map", 12);
      list(n + "_startMap", mapNames, 1, 50, 120);
      toggle(n + "_startInv", "invert", false, 182);
      cur.itemWhen.set(cur.itemWhen.size() - 1, "startMapped " + n);   // (nothing to invert with no map)
      onlyWhen("edit " + n + "&weighted " + n);
      slider(n + "_spread", "spread round the mouse", 0, 300, 60).setDecimalPrecision(0);
      onlyWhen("edit " + n + "&mouse " + n);
    }
    ArrayList<Row> moveCol = columns.get(columns.size() - 1);
    for (int i = moveRows; i < moveCol.size(); i++) moveCol.get(i).when += "&makesMarks&moveOpen&hasMove";
    curBand = 0;
    row(6);
    onlyWhen("hasMove");

    int colourFrom = columns.get(columns.size() - 1).size();
    colourHeader = header("COLOUR");
    colourSection = sections - 1;
    onlyWhen("hasColour");
    // what COLOUR FROM and CARRYING mean for it: pictures made by the painter (the ColourPreview tab),
    // drawn in drawColourPreview()
    row(82);
    pickRow = cur;
    onlyWhen("hasColour&toolOn");
    row(66);
    carryRow = cur;
    onlyWhen("hasColour&wzCarry");
    float[] contrastDefault = { 0, 0, 0.5, 0.6, 0, 0.9, 0, 0 };
    for (int i = 0; i < PAINT_TOOLS; i++) {
      String n = TOOLS[i];
      // flow, lines and outline can draw in one colour of your own instead (with a pen: a brush or
      // knife takes a chunk of the picture - the Nib tab)
      if (n.equals("flow") || n.equals("outline") || n.equals("line")) {
        row(24);
        toggle(n + "_one", "one colour", false, 0);
        onlyWhen("edit " + n + "&pen " + n);
        colourPicker(n + "_ink", "the colour", color(35, 30, 28));
        onlyWhen("edit " + n + "&one " + n + "&pen " + n);
      }
      row(20);
      label("pick up from", 0);
      onlyWhen("edit " + n + "&wizardOff");
      radio(n + "_pickup", PICKUP_NAMES, 2, 0);
      onlyWhen("edit " + n + "&wizardOff");
      // (palette: the palette colour of the mass under the point, exactly - the Palette Gen tab;
      // mesh (palette): of the mesh's shape under it - the Mesh tab)
      slider(n + "_mix", "mix: share from the canvas", 0, 1, 0.5);
      onlyWhen("edit " + n + "&mix " + n);
      if (i <= 2 || n.equals("fill")) {
        // (picking up "random", every brush or knife mark is one accent colour, whatever it carries)
        String carries = "edit " + n + (i <= 1 ? "&picksUp " + n : "");
        row(20);
        label("carry", 0);
        onlyWhen(carries + "&wizardOff");
        radio(n + "_carry", CARRY_NAMES, 3, n.equals("splat") || n.equals("fill") ? 0 : 1);
        onlyWhen(carries + "&wizardOff");
      }
      if (n.equals("splat")) {
        // a cluster's paint from one spot, the cluster at another (the Splatter tab)
        row(24);
        toggle("splat_elsewhere", "put it down somewhere else", true, 0);
        onlyWhen("edit splat&picksUp splat");      // (a random colour isn't from anywhere)
      }
      if (i >= 2) {
        slider(n + "_contrast", "contrast with the photo", 0, 1, contrastDefault[i]);
        onlyWhen("edit " + n + "&contrasts " + n);
      }
      // (not where the picture's put down as it is, or every colour's a random one: see jitters())
      String jitters = "edit " + n + "&jitters " + n;
      slider(n + "_jitterH", "hue jitter", 0, 0.2, 0.02);
      onlyWhen(jitters);
      slider(n + "_jitterS", "saturation jitter", 0, 0.5, 0.06);
      onlyWhen(jitters);
      slider(n + "_jitterB", "brightness jitter", 0, 0.5, 0.08);
      onlyWhen(jitters);
      // (picking up "random", every mark is an accent already)
      slider(n + "_accentChance", "accent chance", 0, 1, 0);
      onlyWhen("edit " + n + "&picksUp " + n + "&picksColour " + n);
    }
    // (none of it where there's no colour to pick up: COPY, SCRAPE, FILL's photo)
    ArrayList<Row> colourRows = columns.get(columns.size() - 1);
    for (int i = colourFrom; i < colourRows.size(); i++) {
      Row cr = colourRows.get(i);
      if (!cr.when.contains("hasColour")) cr.when = cr.when.equals("") ? "hasColour" : cr.when + "&hasColour";
    }
    // the accent colours: each accent is a new colour, picked at random between these limits. (Shared
    // by every tool, but only shown while the tool chosen makes accents)
    row(WHEEL + 4);                      // (the wheel: drawAccentWheel)
    accentBar = cur;
    rangeAt("accentBri", "brightness", 0, 100, 60, 85, WHEEL + 14, 80, 130);
    onlyWhen("hasColour&accents");
    row(6);
    onlyWhen("hasColour");

    // MOVEMENT and COLOUR only show while APPLY is closed
    ArrayList<Row> col3 = columns.get(columns.size() - 1);
    for (int i = applyRows; i < col3.size(); i++) {
      Row cr = col3.get(i);
      cr.when = cr.when.equals("") ? "applyShut" : cr.when + "&applyShut";
    }
    if (WIZARD) {
      // each row goes with its step, and all but the area's own wait for a tool. APPLY comes before the
      // tool's box, as its step does, and what's the area's comes first in it
      for (int i = 0; i < col3.size(); i++) {
        Row br = col3.get(i);
        br.group = i < applyFrom ? 2 : i < applyRows ? 1 : i < colourFrom ? 3 : 4;
        boolean areas = i == applyFrom || i >= areaFrom && i < applyRows;
        br.when += (br.when.equals("") ? "" : "&") + (areas ? "areaSet" : br.group == 1 ? "areaSet&toolOn" : "toolOn");
      }
      ArrayList<Row> now = new ArrayList<Row>();
      now.add(col3.get(applyFrom));
      now.addAll(col3.subList(areaFrom, areaTo));
      now.addAll(col3.subList(applyFrom + 1, areaFrom));
      now.addAll(col3.subList(areaTo, applyRows));
      now.addAll(col3.subList(0, applyFrom));
      now.addAll(col3.subList(applyRows, col3.size()));
      columns.set(boxColumn, now);
    }

    // ---------------------------------------------------- column 4 (shown as column 2): LAYER 1 - 5, A, B
    column();
    layerColumn = columns.size() - 1;

    // a box for each of the layers (the Layers tab), each its own red (LAYER_COLOURS):
    // its title line has its place in the stack, its name and the tool last used on it (updateLayerTitles);
    // the red CLEAR at the bottom right empties it; how see-through it is and how it's combined with the layers under it; how far
    // it floats above them (its gap - 0 is not at all), its shadow, softness and lit edges; and how
    // much its thick paint catches the light (impasto). The boxes are in the stack's order, the top layer
    // first, coloured by how the layer is (red empty, green painted, grey hidden): a click on a title bar
    // shows or hides the layer, and dragging it moves the layer up or down (layerTitlePressed). Which layer
    // each tool paints on is in ON LAYER, and that one's box has a green frame
    // (the boxes are kept tight so the column fits the window)
    for (int i = 0; i < LAYERS; i++) {
      layerSection[i] = layerHeader("LAYER " + LAYER_NAMES[i], i);
      row(24);
      sliderAt("layerSeeThrough" + i, "transparency", 0, 1, 0, 0, 1, 100);
      list("layerBlend" + i, layerBlendNames, 0, 200, 110);
      row(34);
      boxSlider("layerGap" + i, "gap", 0, 60, 0, 0).setDecimalPrecision(0);
      boxSlider("boxShadow" + i, "shadow", 0, 1, 0.6, 80);
      boxSlider("boxSoftness" + i, "softness", 0, 1, 0.4, 160);
      boxSlider("boxRim" + i, "lit edges", 0, 1, 0, 240);
      row(22);
      sliderAt("layerImpasto" + i, "impasto", 0, 1, 0.5, 0, 0, 110);
      toggle("layerWet" + i, "WET", false, 178);       // (the Wet tab)
      Button clear = button("clearLayer" + i, "CLEAR", 246, 64).setHeight(18);
      clear.setColorBackground(color(190, 30, 30)).setColorForeground(color(230, 60, 60)).setColorActive(color(255, 90, 90));
      clear.getCaptionLabel().setColor(color(255));
      row(4);
    }

    // the lists open downwards over the controls under them, so draw them last - the higher
    // ones last of all, so an open list is never hidden behind the one below it
    for (int i = lists.size() - 1; i >= 0; i--) lists.get(i).bringToFront();
    for (ControllerInterface c : cp5.getAll()) {
      if (c instanceof RadioButton) {
        for (Toggle t : ((RadioButton) c).getItems()) t.getCaptionLabel().toUpperCase(false).setColor(dark);
      }
      if (c instanceof Controller) {
        Controller k = (Controller) c;
        k.getCaptionLabel().toUpperCase(false);
        k.getValueLabel().toUpperCase(false);
        // captions beside a control sit on the coloured block, so they're dark; buttons and
        // lists have theirs inside, on the control's own dark colour
        if (!(c instanceof Button) && !(c instanceof ScrollableList)) k.getCaptionLabel().setColor(dark);
      }
    }
    // a random light pastel for each section, the hues spread out so neighbours differ
    blockColour = new int[sections];
    block = new float[sections][];
    float hue = random(1);
    colorMode(HSB, 1);
    for (int i = 0; i < sections; i++) {
      blockColour[i] = color((hue + i * 0.382) % 1, random(0.10, 0.22), random(0.78, 0.86));
    }
    colorMode(RGB, 255);
    for (int i = 0; i < layerSection.length; i++) blockColour[layerSection[i]] = LAYER_COLOURS[i];
    for (int i = 0; i < TOOLS.length; i++) blockColour[toolSection[i]] = TOOL_COLOURS[i];
    blockColour[colourSection] = colourBlue;      // COLOUR (and so COLOUR FROM and CARRYING, wzColours)
    for (int s : new int[] { viewSection, samplesSection, layersSection, autoSection, recolourSection, lightSection, mergeSection, zoneSection }) blockColour[s] = viewBase;
    // (WIZARD) the columns as they're shown: the layer boxes in column 2, the steps (and RUN under them) in
    // column 3 and the tool's settings in column 4
    // Now two columns: the first has the setup boxes (till SETUP's done, and while they're shown again) or
    // the layer boxes, with MAPS, RUN and SETUP DONE along its bottom; the second the steps, with AUTOMATION
    // and ZONE, LIGHT, RECOLOUR and MERGE along its bottom (layoutTwo)
    if (WIZARD) {
      colAt.set(layerColumn, 0);
      colAt.set(wzColumn, 1);
      colAt.set(runColumn, 0);
      colAt.set(boxColumn, 1);
      colAt.set(autoColumn, 1);
      // LIGHT, RECOLOUR and MERGE out of VIEW's column into one of their own, and SETUP DONE under RUN
      ArrayList<Row> view = columns.get(viewColumn), boxes = new ArrayList<Row>();
      for (Row vr : view) {
        int s = vr.section;
        if (s == lightSection || s == recolourSection || s == mergeSection) boxes.add(vr);
      }
      view.removeAll(boxes);
      // ... and ZONE to the top of VIEW's, over SAMPLES
      ArrayList<Row> zoneRows = new ArrayList<Row>();
      for (Row vr : view) if (vr.section == zoneSection) zoneRows.add(vr);
      view.removeAll(zoneRows);
      view.addAll(0, zoneRows);
      columns.add(boxes);
      colAt.append(1);
      colBottom.append(1);
      colLevel.append(-1);
      zoneColumn = columns.size() - 1;
      columns.get(0).remove(setupBarRow);
      columns.get(runColumn).add(setupBarRow);
    }
    // (WIZARD) each step is coloured like the box in column 4 it opens: ON LAYER and IN AREA like APPLY,
    // STARTING AT like MOVEMENT, COLOUR FROM and CARRYING like COLOUR (USING TOOL like the tool's box: wzColours)
    if (WIZARD) wzColours();
    layout();
    ready = true;
  }

  public void draw() {
    background(38);
    // (picking ends if VIEW is changed from what it's showing)
    if (picking != PICK_NONE && picking == pickingShown && value("showWhat") != pickMapShown) picking = PICK_NONE;
    if (picking != pickingShown || picking != PICK_NONE && pickMap() != pickMapShown) showPicking(picking);
    if (afterPicking != null && pickingShown == PICK_NONE) {
      command(afterPicking);
      afterPicking = null;
    }
    if (sourcesChanged) {
      sourcesChanged = false;
      ScrollableList l = (ScrollableList) all.get("source");
      String[] items = sourceItems();
      l.setItems(items);
      l.setSize(colW - 30, 20 * min(items.length, 24));
    }
    if (sourceWanted >= 0) {
      all.get("source").setValue(sourceWanted);
      sourceWanted = -1;
    }
    if (picked != null) {
      picked.close();
      picked = null;
      layoutWanted = true;
    }
    // each layer's tick box on its line in VIEW's LAYERS list, top of the stack first
    String order = join(str(layerOrder), " ");
    if (!order.equals(shownOrder)) {
      shownOrder = order;
      for (int i = 0; i < LAYERS; i++) layerRow.dy.set(layerItem[i], LAYER_TOP + 22 * (LAYERS - 1 - layerPosition(i)));
      layoutWanted = true;
    }
    // every setup box just done: they fold away under SETUP DONE
    boolean complete = setupComplete();
    if (complete != wasComplete) {
      if (complete) setupFolded = true;
      wasComplete = complete;
      layoutWanted = true;
    }
    setupBarText.setText(setupFolded ? "SETUP DONE      (click to see the boxes)" : "SETUP DONE      (click to fold the boxes away)");
    if (layoutWanted) layout();
    // the coloured blocks behind the sections (the controls are drawn on top after this)
    noStroke();
    int[] boxSecs = boxSections();
    boolean[] setupDone = boxesDone();
    for (int i = 0; i < sections; i++) {
      if (block[i] == null) continue;
      int k = java.util.Arrays.asList(boxSecsList(boxSecs)).indexOf(i);
      fill(i == setupBarSection ? doneGreen : k >= 0 ? (setupDone[k] ? boxGreen : boxRed) : blockColour[i]);
      rect(block[i][0] - 8, block[i][1], blockW(i), block[i][2] - block[i][1], 8);
    }
    drawBands();
    drawLayerTitles();
    // what's in AUTOMATION, RECOLOUR, LIGHT and MERGE, on one of VIEW's blues
    for (int s : new int[] { autoSection, recolourSection, lightSection, mergeSection, zoneSection }) {
      float[] b = block[s];
      if (b == null || b[2] - b[1] < 40) continue;       // (only its title)
      fill(layersBlue);
      rect(b[0] - 4, b[1] + 28, 320, b[2] - b[1] - 28, 6);
    }
    // MAPS' and LAYERS' blues
    if (block[viewSection] != null && mapsRow.y >= 0) {
      fill(mapsBlue);
      rect(block[viewSection][0] - 4, mapsRow.y, 320, mapsRow.h, 6);
    }
    if (block[layersSection] != null && layerRow.y >= 0) {
      fill(layersBlue);
      rect(block[layersSection][0] - 4, layerRow.y, 320, layerRow.h, 6);
    }
    // each setup box's square, before its title: red, then green once it's done
    for (int k = 0; k < S_COUNT; k++) {
      float[] b = block[boxSecs[k]];
      if (b == null) continue;
      fill(setupDone[k] ? doneGreen : notDoneRed);
      rect(b[0] - 1, b[1] + 9, 15, 15, 3);
    }
    float[] ab = block[applySection];
    if (ab != null) {
      fill(applyDone() ? doneGreen : notDoneRed);
      rect(ab[0] - 1, ab[1] + 9, 15, 15, 3);
    }
    drawSwatches();
    drawPaletteSwatches();
    drawStrip(areaStrip, areaPick);
    drawAccentWheel();
    drawColourPreview();
    drawZonePreview();
    drawSampleThumbs();
    // a frame round the box of the tool that's on
    int ch = toolSection[max(0, java.util.Arrays.asList(TOOLS).indexOf(editing))];
    if (block[ch] != null && value(editing + "_on") > 0.5) {
      noFill();
      stroke(dark);
      strokeWeight(2);
      rect(block[ch][0] - 8, block[ch][1], colW - 12, block[ch][2] - block[ch][1], 8);
      noStroke();
    }
    // while a list is open it covers the controls under it - lock them so a click on the list
    // can't move a slider underneath as well
    boolean open = false;
    for (ScrollableList l : lists) open |= l.isOpen();
    if (open != listOpen) {
      listOpen = open;
      for (ScrollableList l : lists) if (l.isOpen()) l.bringToFront();      // (over whatever's under it now)
      for (ControllerInterface c : cp5.getAll()) {
        if (c instanceof Controller && !(c instanceof ScrollableList)) ((Controller) c).setLock(open);
      }
      if (!open) lockSetup(shownRunning);
    }
    if (isRunning != shownRunning) {
      shownRunning = isRunning;
      if (shownRunning) closeBox(false);       // the setup boxes can't be changed while it runs
      lockSetup(shownRunning);
    }
    // the rest of the panel greyed out and locked until every setup box is done, and while a map
    // is showing (VIEW's PAINTING is red) - but not one the panel itself is showing, to be used
    boolean mapShown = value("showWhat") > 0;
    boolean mapInUse = recolourShown >= 0 && value("showWhat") == recolourShown
      || picking != PICK_NONE && value("showWhat") == pickMapShown;
    boolean g = !setupComplete() || mapShown && !mapInUse;
    // (a map up for picking doesn't stop RUN or CARRY ON: pressing one ends the picking first)
    boolean mapStops = mapShown && !(picking != PICK_NONE && value("showWhat") == pickMapShown);
    if (g != gated) {
      gated = g;
      lockSetup(shownRunning);
      layoutWanted = true;
    }
    // RUN green, STOP red. PAUSE green while painting, CARRY ON orange while paused. While a map
    // is showing nothing paints (the painter pauses), so RUN and CARRY ON are greyed out and locked
    boolean going = isRunning || runWaiting;
    runButton.setCaptionLabel(going ? "STOP" : "RUN");
    buttonColour(runButton, going ? runRed : runGreen, going ? runRedHover : runGreenHover, !going && mapStops);
    pauseButton.setCaptionLabel(isPaused ? "CARRY ON" : "PAUSE");
    if (!isRunning) buttonColour(pauseButton, color(60), color(70, 130, 200), false);
    else if (isPaused) buttonColour(pauseButton, orange, orangeHover, mapStops);
    else buttonColour(pauseButton, runGreen, runGreenHover, false);
    paceSlider.getValueLabel().setText(paceText(paceRate(value("pace"))));
    copyText.setText(copyStatus);
    mergeText.setText(mergeStatus);
    zoneText.setText(zoneStatus);
    // the zone's level ranges: the handles' numbers rounded, as the levels used are (a range only gets as
    // near a whole number as its pixels let it - 11.96 for 12)
    for (String n : new String[] { "zoneALevels", "zoneBLevels" }) {
      Range r = (Range) all.get(n);
      r.setLowValueLabel(str(round(r.getLowValue())));
      r.setHighValueLabel(str(round(r.getHighValue())));
    }
    eraseText.setText(eraseStatus);
    greyCarry();
    for (String n : new String[] { "copy", "scrape" }) {
      int p = round(value(n + "_edgeFade"));
      ((Slider) all.get(n + "_edgeFade")).getCaptionLabel().setText(p == 0 ? "no fade" : abs(p) + (p < 0 ? " pixels inside" : " pixels outside"));
      ((Slider) all.get(n + "_edgeFade")).getValueLabel().setText("");
    }
    if (areaPatches()) {
      patchText.setText(patchLine(areaKind()));
      String[] which = split(partsLine(), '\n');
      partsText1.setText(which[0]);
      partsText2.setText(which.length > 1 ? which[1] : "");
    }
    if (!editing.equals(shownEditing)) {
      shownEditing = editing;
      applyOpen = false;
      if (picking == PICK_AREA) picking = PICK_NONE;     // (it was for the tool before)
      layoutWanted = true;
    }
    for (int i = 0; i < TOOLS.length; i++) {
      ((Toggle) all.get(TOOLS[i] + "_on")).setCaptionLabel(toolTitles[i]
        + (toolFolded && value(TOOLS[i] + "_on") > 0.5 ? "     (no room: AUTOMATION is open)" : ""));
    }
    if (areaUsed() && !areaPicked()) applyOpen = true;     // (it stays open till its title's clicked)
    if (WIZARD) {
      applyOpen = true;          // (never shut: so a click elsewhere doesn't end the picking)
      wizardSync();
    }
    showPickButtons();
    String toolNow = "  -  " + toolTitles[toolIndex()].toLowerCase();
    moveHeader.setText("MOVEMENT" + toolNow + (!WIZARD && shown("makesMarks&moveOpen") ? "     click here when done" : ""));
    moveText.setText(moveLine());
    colourHeader.setText("COLOUR" + toolNow);
    applyHeader.setText("APPLY" + (WIZARD && !toolOn() ? "" : toolNow) + "     " + (!layerPicked() ? "pick a layer" : !areaPicked() ? (areaUsed() ? areaChoose() : "pick an area")
      : WIZARD || applyShut() ? applyLine() : "click here when done"));
    for (int k = 0; k < S_COUNT; k++) boxTitles[k].setText(boxNames[k] + (openSetup == k ? "     click here when done" : ""));
    sourceText.setText(sourceDone ? faceName + "     " + photo.width + " x " + photo.height + " pixels" : "click to choose a picture");
    massText.setText(massesOpen ? massStatus : massesDone ? "done  -  " + massStatus.replace("masses: ", "")
      : "click to make the masses");
    meshText.setText(!meshNote.equals("") ? meshNote : meshOpen ? meshStatus : meshDone ? "done  -  " + meshStatus.replace("mesh: ", "")
      : "click to make the mesh  (triangles)");
    paletteText.setText(paletteOpen || paletteDone ? paletteStatus() : "click to make a palette of " + PALETTE_SIZE + " colours");
    outlineText.setText(outlineStatus());
    fieldText.setText(fieldStatus());

    updateLayerTitles();
    if (WIZARD) wzColours();
    // VIEW's layers: an empty one's box is white (grey while it's hidden) - and the layer boxes' colours
    for (int i = 0; i < LAYERS; i++) {
      blockColour[layerSection[i]] = value("layerOn" + i) < 0.5 ? layerHidden : layerEmpty[i] ? LAYER_COLOURS[i] : LAYER_GREENS[i];
      Toggle t = (Toggle) all.get("layerOn" + i);
      t.setColorActive(layerEmpty[i] ? color(255) : color(110, 170, 240)).setColorBackground(layerEmpty[i] ? color(150) : color(60));
      t.setCaptionLabel(LAYER_NAMES[i] + "   " + (layerEmpty[i] ? "empty" : t.getValue() > 0.5 ? "shown" : "hidden"));
    }
    // MAPS' title-line box: green "PAINTING", or red "VIEWING" while a map is showing
    ((RadioButton) all.get("showWhat")).getItem(VIEW_PAINTING).setCaptionLabel(value("showWhat") > 0 ? "VIEWING" : "PAINTING");
    cp5.draw();
    frameLayer();
    // until every setup box is done, and while a map is showing, everything but them and VIEW is
    // greyed out (and locked)
    if (gated) {
      fill(128, 160);
      noStroke();
      // (WIZARD: all of column 2 but AUTOMATION, which isn't locked)
      float[] autoB = block[autoSection];
      if (WIZARD && autoB != null) {
        rect(16 + colW - 12, 0, width - colW, autoB[1] - 2);
        rect(16 + colW - 12, autoB[2] + 2, width - colW, height - 28 - autoB[2] - 2);
      } else rect(16 + colW - 12, 0, width - colW, height - 28);
      String why = !setupComplete() ? "finish SETUP 1 - 5 first  (every square green)"
        : "a map is showing, so nothing runs  -  click PAINTING, in VIEW";
      textAlign(CENTER, CENTER);
      textSize(16);
      float mid = 16 + colW + (width - colW) / 2, half = textWidth(why) / 2 + 14;
      fill(225);
      rect(mid - half, 5, 2 * half, 30, 6);
      fill(40);
      text(why, mid, 19);
      textSize(12);
      for (String n : alwaysButtons) buttons.get(n).draw(this.g);
    }
    // with every tool off, column 3 still shows the last tool's settings, under a grey cover
    boolean anyOn = false;
    for (String t : TOOLS) anyOn |= value(t + "_on") > 0.5;
    if (!anyOn && !WIZARD) {
      fill(128, 124);
      noStroke();
      rect(16 + 2 * colW - 12, 0, colW, height - 28);
    }

    // the status line along the bottom
    fill(50);
    noStroke();
    rect(0, height - 28, width, 28);
    fill(220);
    textAlign(LEFT, CENTER);
    if (!mapStatus.equals("")) {
      int s = (int) ((System.currentTimeMillis() - mapMakingSince) / 1000);
      text(mapStatus + (mapMaking ? "      " + s / 60 + ":" + nf(s % 60, 2) + "  (about 2 minutes)" : ""), 16, height - 14);
      return;
    }
    String state = isRunning ? (isPaused ? (value("showWhat") > 0 ? "paused  (showing a map)" : passFinished ? "finished - paused" : "paused") : "painting") : runWaiting ? "waiting for the masses" : "stopped";
    if (isRunning && !isPaused && value("copy_on") > 0.5) state += " nothing - COPY, in MOVEMENT, does it";
    else if (value("scrape_on") > 0.5 && isRunning && !isPaused && erasing()) state += " nothing - ERASE, in MOVEMENT, does it";
    else if (anyOn && isRunning && !isPaused && !applyDone()) state += " nothing - " + (!layerPicked() ? "pick a layer" : areaUsed() ? areaChoose() : "pick an area")
      + " in APPLY";
    text(faceName + "   " + photo.width + " x " + photo.height + "      " + state + "      " + markCount + " marks      "
      + round(outputFps) + " fps      " + massStatus, 16, height - 14);
  }

  // controlP5 only counts a click on a radio button's or toggle's little square - make a click on
  // the words beside it count too
  public void mousePressed() {
    pressedIn = -1;
    clickReport();
    // a click off an open setup list closes it
    ScrollableList sl = (ScrollableList) all.get("source");
    if (sl.isOpen() && !sl.isMouseOver()) {
      sl.close();
      layoutWanted = true;
      return;
    }
    if (listOpen) return;
    if (setupComplete() && inBlock(setupBarSection, 0)) {       // SETUP DONE: the boxes shown or folded
      if (openSetup < 0) setupFolded = !setupFolded;
      layoutWanted = true;
      return;
    }
    if (gated && !overSetup() && !inBlock(viewSection, 0) && !inBlock(layersSection, 0)) return;   // the rest is greyed out
    if (layerTitlePressed()) return;
    if (swatchClicked()) return;
    if (wheelPressed()) return;
    if (paletteSwatchClicked()) return;
    if (areaSwatchClicked()) return;
    int[] secs = boxSections();
    for (int k = 0; k < S_COUNT; k++) {
      // an open box only counts its title - its controls take their own clicks
      if (inBlock(secs[k], openSetup == k ? 34 : 0)) {
        pressedIn = k;
        return;
      }
    }
    if (applyDone() && inBlock(applySection, 30)) {
      applyPressed = true;
      return;
    }
    if (shown("hasMove&makesMarks&applyShut") && inBlock(moveSection, 30)) {
      movePressed = true;
      return;
    }
    for (ControllerInterface c : all.values()) {
      if (!c.isVisible()) continue;
      if (c instanceof RadioButton) {
        java.util.List<Toggle> items = ((RadioButton) c).getItems();
        for (int i = 0; i < items.size(); i++) {
          if (onLabel(items.get(i), ((RadioButton) c).getPosition())) {
            if (items.get(i).isLock()) return;      // (a greyed-out choice)
            ((RadioButton) c).activate(i);
            if (c == all.get(editing + "_layer") || c == all.get(editing + "_inArea")) layerClicked = true;
            layoutWanted = true;
            return;
          }
        }
      } else if (c instanceof Toggle && onLabel((Toggle) c, new float[] { 0, 0 })) {
        ((Toggle) c).toggle();
        return;
      }
    }
  }

  // (for finding a fault - take out once the panel's clicks all work) what the click landed on, in the console
  void clickReport() {
    String s = "panel click " + mouseX + "," + mouseY + "  gated=" + gated + " listOpen=" + listOpen + " openSetup=" + openSetup
      + " running=" + isRunning + "  done=" + java.util.Arrays.toString(boxesDone()) + "  under it:";
    for (ControllerInterface c : cp5.getAll()) {
      if (!(c instanceof Controller)) continue;
      Controller k = (Controller) c;
      float[] p = k.getAbsolutePosition();
      if (mouseX >= p[0] && mouseX <= p[0] + k.getWidth() && mouseY >= p[1] && mouseY <= p[1] + k.getHeight())
        s += "  " + k.getName() + (k.isVisible() ? "" : "(hidden)") + (k.isLock() ? "(locked)" : "");
    }
    for (ScrollableList l : lists) if (l.isOpen()) s += "   OPEN LIST: " + l.getName() + (l.isVisible() ? "" : " (hidden)");
    println(s);
  }

  // a click on a setup box: SOURCE opens its list; the others open, or (on the open one's title)
  // close and are done. Done when the button is let go - the list opens under the mouse, and
  // controlP5 picks a list item on letting go
  public void mouseReleased() {
    wheelDrag = 0;
    if (layerDrag >= 0) {
      layerReleased();
      return;
    }
    boolean layerWas = layerClicked;
    layerClicked = false;
    if (layerWas) applyOpen = areaUsed();        // (the colours, blobs ... are chosen with it open)
    else if (applyPressed && inBlock(applySection, 30)) applyOpen = !applyOpen;
    if (applyShut() && picking == PICK_AREA) picking = PICK_NONE;      // its title ends the picking too
    if (movePressed && inBlock(moveSection, 30)) moveFolded[toolIndex()] = !moveFolded[toolIndex()];
    if (layerWas || applyPressed || movePressed) layoutWanted = true;
    movePressed = false;
    applyPressed = false;
    int k = pressedIn;
    pressedIn = -1;
    if (k < 0 || !inBlock(boxSections()[k], 0) || isRunning) return;     // locked while running
    if (k == S_SRC) {
      closeBox(false);
      ScrollableList l = (ScrollableList) all.get("source");
      l.open();
      l.show();
      layoutWanted = true;
    } else if (openSetup == k) closeBox(true);
    else openBox(k);
  }

  // the setup boxes' colour blocks, SETUP 1 first
  int[] boxSections() {
    return new int[] { sourceBox, massBox, outlineBox, meshBox, paletteBox, fieldBox };
  }
  Integer[] boxSecsList(int[] secs) {
    Integer[] l = new Integer[secs.length];
    for (int i = 0; i < secs.length; i++) l[i] = secs[i];
    return l;
  }

  boolean[] boxesDone() {
    return new boolean[] { sourceDone, massesDone, outlineDone, meshDone, paletteDone, fieldDone };
  }

  boolean setupComplete() {
    for (boolean b : boxesDone()) if (!b) return false;
    return true;
  }

  // whether the chosen tool is SCRAPE, at its erase
  boolean erasing() {
    return editing.equals("scrape") && value("scrape_kind") == SCRAPE_ERASE;
  }

  // whether the chosen tool puts paint on (so has COLOUR, and all of ON LAYER)
  boolean hasColour() {
    return !editing.equals("copy") && !editing.equals("scrape")
      && !(editing.equals("fill") && value("fill_kind") == 3 && value("fill_tex") == TEX_PHOTO);   // (a photo's pasted as it is)
  }

  boolean areaPicked() {
    int a = (int) value(editing + "_inArea");
    if (!areaUsed()) return a == AREA_ALL || areaSite(a);
    if (a == AREA_ZONE) return true;
    if (areaPatches()) return patchCount[areaKind()] > 0;
    for (boolean b : areaPick) if (b) return true;
    return false;
  }

  // whether its area is one that needs some choosing - colours, or blobs, triangles ...
  boolean areaUsed() {
    return areaIsPart((int) value(editing + "_inArea"));
  }

  boolean areaColours() {
    return areaByColour((int) value(editing + "_inArea"));
  }

  // IN AREA on Zone Photo / Zone Palette: the zone's shades it goes by (the Zone tab), or -1
  int areaZoneShade() {
    int a = (int) value(editing + "_inArea");
    return a == AREA_ZONE_PHOTO ? ZONE_PHOTO : a == AREA_ZONE_PALETTE ? ZONE_PALETTE : -1;
  }

  boolean areaPatches() {
    return areaKind() >= 0;
  }

  // which of the Picks tab's kinds it is, or -1
  int areaKind() {
    return patchKind((int) value(editing + "_inArea"));
  }

  // ... and what's to be done about it
  String areaChoose() {
    int a = (int) value(editing + "_inArea");
    return patchKind(a) >= 0 ? "click some " + patchWord[patchKind(a)] + "s" : "choose colours";
  }

  // APPLY: whether its two steps - the layer, and the area - are done, and whether the box is closed
  // (MOVEMENT and COLOUR show then)
  boolean applyDone() {
    return layerPicked() && areaPicked();
  }

  // the PICK button's "HERE: DONE": as a click on APPLY's title
  void areaDone() {
    if (picking == PICK_AREA) picking = PICK_NONE;
    if (applyDone()) applyOpen = false;
    layoutWanted = true;
  }

  // what's been chosen, for the closed box's line: the layer and the area
  String applyLine() {
    int a = constrain((int) value(editing + "_inArea"), 0, inAreaNames.length - 1);
    return "layer " + LAYER_NAMES[constrain((int) value(editing + "_layer"), 0, LAYERS - 1)] + ",  "
      + (areaUsed() && value(editing + "_areaSide") == 1 ? "not " : "") + inAreaNames[a];
  }

  // MOVEMENT folded: which way its marks go, and where they start
  String moveLine() {
    ControllerInterface around = all.get(editing + "_around");
    ControllerInterface start = all.get(editing + "_startAt");
    if (start == null) return "";
    String[] ways = { "around the form", "across the form", "along the outline", "along the field", "one angle" };
    int w = around == null ? 0 : constrain((int) around.getValue(), 0, 4);
    String way = around == null ? "" : ways[w] + (w == 4 ? " " + round(value(editing + "_angle")) + "\u00b0" : "") + ",   ";
    int s = max(0, (int) start.getValue());
    String at = ((RadioButton) start).getItem(s).getCaptionLabel().getText();
    if (at.startsWith("weighted")) at = "weighted by " + mapNames[constrain((int) value(editing + "_startMap"), 0, mapNames.length - 1)];
    return way + "start at:  " + at.replace("at ", "").replace("  (SETUP 3)", "").replace(" (2D, hold button)", "").replace("  (ZONE)", "");
  }

  int toolIndex() {
    return max(0, java.util.Arrays.asList(TOOLS).indexOf(editing));
  }

  boolean layerPicked() {
    return value(editing + "_layer") >= 0;
  }

  boolean applyShut() {
    return applyDone() && !applyOpen && !layerClicked;
  }

  // whether the mouse is on one of the setup boxes
  boolean overSetup() {
    for (int b : boxSections()) if (inBlock(b, 0)) return true;
    return false;
  }

  // box k opened (any other closes, not done): it shows what it's about - the masses, the mesh,
  // the masses in the palette's colours (making a palette the first time), the outline
  void openBox(int k) {
    closeBox(false);
    RadioButton show = (RadioButton) all.get("showWhat");
    int want = -1;
    if (k == S_MASS) {
      massesOpen = true;
      want = VIEW_MASSES;
    } else if (k == S_MESH) {
      meshOpen = true;
      want = VIEW_MESH;
    } else if (k == S_PAL) {
      if (paletteBase.length == 0) newPalette();
      paletteOpen = true;
      showPaletteChosen();         // (RECOLOUR may have changed them meanwhile)
      want = VIEW_PAL_MASSES;
    } else if (k == S_OUTL) {
      outlineOpen = true;
    } else if (k == S_FLD) {
      fieldOpen = true;
      want = VIEW_FIELD;
    }
    shownFor = want;
    if (want >= 0) {
      showBefore = show.getValue();
      show.activate(want);
    }
    openSetup = k;
    layoutWanted = true;
  }

  // the open box closed - done, if it was its title that was clicked - and the view put back
  void closeBox(boolean done) {
    int k = openSetup;
    if (k < 0) return;
    openSetup = -1;
    massesOpen = meshOpen = paletteOpen = outlineOpen = fieldOpen = false;
    RadioButton show = (RadioButton) all.get("showWhat");
    if (shownFor >= 0 && show.getValue() == shownFor) show.activate(showBefore == shownFor ? 0 : (int) showBefore);
    shownFor = -1;
    if (done) {
      if (k == S_MASS) massesDone = true;
      else if (k == S_MESH) meshDone = true;
      else if (k == S_PAL) paletteDone = true;
      else if (k == S_OUTL) outlineDone = true;
      else if (k == S_FLD) fieldDone = true;
    }
    if (k == S_PAL && recolourKind > 0) showChosen();      // RECOLOUR shows the same palette
    layoutWanted = true;
  }

  // a button's colour, and its hover colour - or grey and locked (and the lists lock everything
  // while one is open)
  void buttonColour(Button b, int c, int hover, boolean off) {
    b.setColorBackground(off ? color(85) : c).setColorForeground(off ? color(85) : hover);
    b.getCaptionLabel().setColor(off ? color(150) : color(255));
    b.setLock(off || listOpen || gated);
  }

  // how wide section s's colour block is: (WIZARD) the steps the width of column 2, the boxes
  // indented under them a column's width
  float blockW(int s) {
    boolean wide = false;
    if (WIZARD) for (int k = 0; k < WZ.length; k++) wide |= s == wzSection[k];
    return colW - 12 + (WIZARD && wide ? STEP_INDENT : 0);
  }

  // whether the mouse is in section b's colour block - only its top `h` if h > 0
  boolean inBlock(int b, float h) {
    float[] k = block[b];
    if (k == null) return false;
    float bottom = h > 0 ? k[1] + h : k[2];
    return mouseX >= k[0] - 8 && mouseX <= k[0] - 20 + colW && mouseY >= k[1] && mouseY <= bottom;
  }

  // ---------------------------------------------------- RECOLOUR

  // a new palette for layer L from the painter (makeRecolourPalette): nothing changed, nothing chosen
  void newRecolourPalette(int L, int[] base) {
    float[][] adj = new float[base.length][];
    for (int i = 0; i < base.length; i++) adj[i] = new float[] { 0, 1, 1 };
    recolourPickeds[L] = new boolean[base.length];
    recolourAdjs[L] = adj;
    recolourBases[L] = base;
    if (L == recolourL) showLayer(L);
  }

  // the swatches and sliders show layer L's palette
  void showLayer(int L) {
    recolourL = L;
    recolourPicked = recolourPickeds[L];
    recolourAdj = recolourAdjs[L];
    recolourBase = recolourBases[L];
    showChosen();
  }

  // what the swatches show and the sliders change: the chosen layer's, or the palette's (the masses
  // and the mesh). They're replaced whole, never changed in place
  int[] swatchBase() { return recolourKind > 0 ? paletteBase : recolourBase; }
  float[][] swatchAdj() { return recolourKind > 0 ? paletteAdj : recolourAdj; }
  boolean[] swatchPicked() { return recolourKind > 0 ? palettePicked : recolourPicked; }
  int swatchCols() { return recolourKind > 0 ? SWATCH_PAL_COLS : SWATCH_COLS; }
  Row swatchGrid() { return recolourKind > 0 ? recolourPalGrid : recolourGrid; }

  void setSwatchAdj(float[][] adj) {
    if (recolourKind > 0) paletteAdj = adj;
    else recolourAdj = recolourAdjs[recolourL] = adj;
  }

  void setSwatchPicked(boolean[] p) {
    if (recolourKind > 0) palettePicked = p;
    else recolourPicked = recolourPickeds[recolourL] = p;
  }

  // what RECOLOUR is on: a layer (with its palette shown), or the masses or the mesh
  void chooseRecolour(int i) {
    recolourKind = constrain(i - LAYERS + 1, 0, 2);
    if (recolourKind == 0) showLayer(constrain(i, 0, LAYERS - 1));
    else showChosen();
  }

  // the swatches' palette made if there isn't one yet: a layer's colours read, or SETUP 5's palette
  void needSwatches() {
    if (recolourKind > 0) {
      if (paletteBase.length == 0) newPalette();
    }
    else if (recolourBase.length == 0) command("recolourPalette " + recolourL);
  }

  // the map that goes with what RECOLOUR is open on (-1: none)
  int recolourMap() {
    if (recolourKind == 0 || value("recolourOpen") < 0.5) return -1;
    return recolourKind == 1 ? VIEW_PAL_MASSES : VIEW_PAL_MESH;
  }

  // the masses or the mesh in the palette's colours in the output window while RECOLOUR is open on
  // them; then the view as it was, unless it's been changed meanwhile
  void showRecolourMap() {
    int want = recolourMap();
    if (want == recolourShown) return;
    RadioButton show = (RadioButton) all.get("showWhat");
    int was = recolourShown;
    recolourShown = want;
    if (want >= 0) {
      if (was < 0 || show.getValue() != was) recolourShowBefore = show.getValue();
      show.activate(want);
    }
    else if (show.getValue() == was) show.activate(recolourShowBefore == was ? 0 : (int) recolourShowBefore);
  }

  void recolourEvent(String n, float value) {
    if (n.equals("recolourNew")) command("recolourPalette " + recolourL);
    else if (n.equals("recolourRandom")) randomRecolour();
    else if (n.equals("recolourOpen")) {
      if (value > 0.5) needSwatches();
      showRecolourMap();
    }
    else if (n.equals("recolourLayer")) {
      // another layer: its palette shows, read now if it hasn't one yet
      chooseRecolour((int) value);
      if (value("recolourOpen") > 0.5) {
        needSwatches();
        showRecolourMap();
      }
    }
    else if (n.equals("recolourAll") || n.equals("recolourNone")) {
      boolean[] p = new boolean[swatchBase().length];
      java.util.Arrays.fill(p, n.equals("recolourAll"));
      setSwatchPicked(p);
      showChosen();
    }
    else if (n.equals("recolourResetPicked") || n.equals("recolourResetAll")) {
      float[][] adj = copyAdj();
      for (int i = 0; i < adj.length; i++) {
        if (n.equals("recolourResetAll") || swatchPicked()[i]) adj[i] = new float[] { 0, 1, 1 };
      }
      setSwatchAdj(adj);
      showChosen();
    }
    else if (!recolourSyncing && (n.equals("recolourHue") || n.equals("recolourSat") || n.equals("recolourBri"))) {
      // a slider moved: the chosen swatches all take its value
      int q = n.equals("recolourHue") ? 0 : n.equals("recolourSat") ? 1 : 2;
      float[][] adj = copyAdj();
      boolean[] p = swatchPicked();
      for (int i = 0; i < adj.length && i < p.length; i++) if (p[i]) adj[i][q] = value;
      setSwatchAdj(adj);
    }
  }

  // RANDOM NUDGE: each chosen swatch (all of them if none are) has its hue turned a little and
  // its saturation changed a little, from where they are now - brightness is left alone, so
  // pressing it again and again drifts the colours further
  void randomRecolour() {
    float[][] adj = copyAdj();
    boolean any = false;
    boolean[] p = swatchPicked();
    for (boolean b : p) any |= b;
    for (int i = 0; i < adj.length; i++) {
      if (any && !p[i]) continue;
      adj[i][0] = constrain(adj[i][0] + random(-40, 40), -180, 180);
      adj[i][1] = constrain(adj[i][1] * random(0.75, 1.28), 0, 2);
    }
    setSwatchAdj(adj);
    showChosen();
  }

  float[][] copyAdj() {
    float[][] a = swatchAdj(), c = new float[a.length][];
    for (int i = 0; i < a.length; i++) c[i] = a[i].clone();
    return c;
  }

  // the sliders show the first chosen swatch's changes (or none)
  void showChosen() {
    float[] a = { 0, 1, 1 };
    int chosen = 0;
    boolean[] p = swatchPicked();
    float[][] adj = swatchAdj();
    for (int i = 0; i < p.length && i < adj.length; i++) {
      if (!p[i]) continue;
      if (chosen == 0) a = adj[i];
      chosen++;
    }
    recolourSyncing = true;
    all.get("recolourHue").setValue(a[0]);
    all.get("recolourSat").setValue(a[1]);
    all.get("recolourBri").setValue(a[2]);
    recolourSyncing = false;
  }

  // the swatch under the mouse, or -1
  int swatchAt(float mx, float my) {
    Row grid = swatchGrid();
    if (value("recolourOpen") < 0.5 || grid == null || grid.y < 0) return -1;
    float[] b = block[grid.section];
    if (b == null) return -1;
    int cols = swatchCols();
    float w = (colW - 28) / (float) cols;
    int col = floor((mx - b[0]) / w), row = floor((my - grid.y) / SWATCH_H);
    if (col < 0 || col >= cols || row < 0) return -1;
    int i = row * cols + col;
    return i < swatchBase().length ? i : -1;
  }

  boolean swatchClicked() {
    int i = swatchAt(mouseX, mouseY);
    if (i < 0 || i >= swatchPicked().length) return false;
    boolean[] p = swatchPicked().clone();
    p[i] = !p[i];
    setSwatchPicked(p);
    showChosen();
    return true;
  }

  // the swatches: each the colour it was on the left, as it is now on the right, with its number,
  // and a thick frame if it's chosen
  // the accent colours' wheel: hues round it (red at the top, clockwise), saturation from the middle
  // out. The part chosen is framed, in the accents' own brightness, the rest faded; beside it, some accents.
  // Dragged: from inside the part, all of it moves; from one of its edges, that edge; from anywhere else,
  // a new part is swept out (just a click: a small one there)
  float wheelMidX() { return block[accentBar.section][0] + WHEEL / 2.0; }
  float wheelMidY() { return accentBar.y + WHEEL / 2.0; }
  boolean wheelShown() { return accentBar != null && accentBar.y >= 0 && block[accentBar.section] != null; }
  // the hue (degrees) and saturation (%) at (x, y)
  float wheelHue(float x, float y) { return turned(degrees(atan2(y - wheelMidY(), x - wheelMidX())) + 90); }
  float wheelSat(float x, float y) { return dist(x, y, wheelMidX(), wheelMidY()) / (WHEEL / 2.0) * 100; }
  // degrees as 0 .. 360, and as the shorter way round: -180 .. 180
  float turned(float d) { return d - 360 * floor(d / 360); }
  float shortTurn(float d) { return turned(d + 180) - 180; }

  void drawAccentWheel() {
    if (!wheelShown()) return;
    Range br = (Range) all.get("accentBri");
    float dim = br.getLowValue(), bright = br.getHighValue(), cx = wheelMidX(), cy = wheelMidY();
    float from = accentFrom, span = accentSpan, in = accentIn, out = accentOut;
    int back = blockColour[accentBar.section];
    String key = from + " " + span + " " + in + " " + out + " " + bright + " " + back;
    if (!key.equals(wheelFor)) {
      wheelFor = key;
      int n = WHEEL * 2;                 // (twice as fine: screens at 200%)
      wheelImg = createImage(n, n, ARGB);
      wheelImg.loadPixels();
      for (int j = 0; j < n; j++) {
        for (int i = 0; i < n; i++) {
          float dx = i + 0.5 - n / 2.0, dy = j + 0.5 - n / 2.0, d = sqrt(dx * dx + dy * dy);
          float solid = constrain(n / 2.0 - d, 0, 1);
          if (solid <= 0) continue;
          float hue = turned(degrees(atan2(dy, dx)) + 90), sat = min(100, d / (n / 2.0) * 100);
          boolean chosen = sat >= in && sat <= out && turned(hue - from) <= span;
          int c = java.awt.Color.HSBtoRGB(hue / 360, sat / 100, chosen ? bright / 100 : 0.95);
          if (!chosen) c = lerpColor(c, back, 0.55);
          wheelImg.pixels[i + j * n] = c & 0xFFFFFF | round(solid * 255) << 24;
        }
      }
      wheelImg.updatePixels();
    }
    image(wheelImg, cx - WHEEL / 2.0, cy - WHEEL / 2.0, WHEEL, WHEEL);
    // the frame round the part chosen
    noFill();
    stroke(dark);
    strokeWeight(1.5);
    float a = radians(from - 90), b = radians(from + span - 90), r0 = in / 100 * WHEEL / 2, r1 = out / 100 * WHEEL / 2;
    ellipseMode(CENTER);
    arc(cx, cy, 2 * r1, 2 * r1, a, b);
    if (r0 > 0) arc(cx, cy, 2 * r0, 2 * r0, a, b);
    if (span < 360) {
      line(cx + cos(a) * r0, cy + sin(a) * r0, cx + cos(a) * r1, cy + sin(a) * r1);
      line(cx + cos(b) * r0, cy + sin(b) * r0, cx + cos(b) * r1, cy + sin(b) * r1);
    }
    noStroke();
    float x = block[accentBar.section][0] + WHEEL + 14, y = accentBar.y;
    fill(dark);
    textAlign(LEFT, TOP);
    text("accents  (all tools)  -  drag the wheel", x, y + 1);
    text("hue  " + (span >= 360 ? "all" : round(from) % 360 + " - " + round(from + span) % 360)
      + "      saturation  " + round(in) + " - " + round(out), x, y + 52);
    textAlign(LEFT, BASELINE);
    for (int k = 0; k < 8; k++) {
      float hue = (from + span * k / 7.0) / 360;
      float s = lerp(in, out, (k % 3) / 2.0) / 100, l = lerp(dim, bright, ((k + 1) % 3) / 2.0) / 100;
      fill(java.awt.Color.HSBtoRGB(hue - floor(hue), s, l));
      rect(x + k * 24, y + 24, 21, 18, 2);
    }
  }

  // the wheel pressed at the mouse: what's to be dragged. False if it isn't on it
  boolean wheelPressed() {
    if (!wheelShown() || wheelSat(mouseX, mouseY) > 104) return false;
    float hue = wheelHue(mouseX, mouseY), sat = wheelSat(mouseX, mouseY), r = WHEEL / 2.0;
    wheelX0 = mouseX;
    wheelY0 = mouseY;
    wheelHue0 = wheelLast = hue;
    wheelSat0 = min(100, sat);
    wheelTurn = 0;
    wheelWas = new float[] { accentFrom, accentSpan, accentIn, accentOut };
    // how far inside (more than 0) each edge it is, in pixels
    float round = radians(1) * sat / 100 * r, mid = accentFrom + accentSpan / 2;
    float along = accentSpan / 2 - abs(shortTurn(hue - mid));
    boolean first = shortTurn(hue - mid) < 0;
    float side = accentSpan >= 360 ? 999 : along * round, inner = (sat - accentIn) / 100 * r, outer = (accentOut - sat) / 100 * r;
    // (an edge is caught from a little outside it, and inside only as far as leaves room to catch the middle)
    float sideIn = min(4, accentSpan * round / 4), radIn = min(4, (accentOut - accentIn) / 100 * r / 4);
    if (side < -5 || inner < -5 || outer < -5) {
      wheelDrag = 1;
      accentSpan = 16;
      accentFrom = turned(hue - 8);
      accentIn = max(0, wheelSat0 - 8);
      accentOut = min(100, wheelSat0 + 8);
    }
    else if (side < sideIn) wheelDrag = first ? 3 : 4;
    else if (inner < radIn && accentIn > 0) wheelDrag = 5;
    else if (outer < radIn) wheelDrag = 6;
    else wheelDrag = 2;
    return true;
  }

  public void mouseDragged() {
    if (layerDrag >= 0) {
      layerDragged();
      return;
    }
    if (wheelDrag == 0 || !wheelShown()) return;
    float hue = wheelHue(mouseX, mouseY), sat = min(100, wheelSat(mouseX, mouseY));
    wheelTurn += shortTurn(hue - wheelLast);         // (added up, so it can go more than half way round)
    wheelLast = hue;
    float from = wheelWas[0], span = wheelWas[1], in = wheelWas[2], out = wheelWas[3], ds = sat - wheelSat0;
    if (wheelDrag == 1) {
      if (dist(mouseX, mouseY, wheelX0, wheelY0) < 4) return;       // (still just a click)
      span = constrain(abs(wheelTurn), 4, 360);
      from = wheelTurn < 0 ? wheelHue0 - span : wheelHue0;
      in = min(sat, wheelSat0);
      out = max(sat, wheelSat0);
      if (out - in < 10) {               // (swept round: not too thin a ring)
        in = constrain((in + out) / 2 - 5, 0, 90);
        out = in + 10;
      }
    }
    else if (wheelDrag == 2) {
      from += wheelTurn;
      ds = constrain(ds, -in, 100 - out);
      in += ds;
      out += ds;
    }
    else if (wheelDrag == 3) {
      float end = from + span;
      span = constrain(span - wheelTurn, 4, 360);
      from = end - span;
    }
    else if (wheelDrag == 4) span = constrain(span + wheelTurn, 4, 360);
    else if (wheelDrag == 5) in = constrain(in + ds, 0, out - 4);
    else out = constrain(out + ds, in + 4, 100);
    accentFrom = turned(from);
    accentSpan = span;
    accentIn = in;
    accentOut = out;
  }

  // at the top of COLOUR: a strip of what the tool picks its colours up from, and a mark loaded the way
  // it carries them, each with a line saying what it is
  // SAMPLES' four photos, beside SEARCH, numbered (an empty box where there isn't one yet)
  void drawSampleThumbs() {
    if (block[samplesSection] == null || samplesRow.y < 0) return;
    if (thumbsVersion != samplesVersion) {
      thumbsVersion = samplesVersion;
      for (int i = 0; i < 4; i++) {
        PImage s = samples[i];
        if (s == null) { sampleThumbs[i] = null; continue; }
        PImage c = s.get();
        if (c.width > c.height) c.resize(54, 0); else c.resize(0, 54);
        sampleThumbs[i] = c;
      }
    }
    float x0 = block[samplesSection][0] + 86, y0 = samplesRow.y + 6;
    for (int i = 0; i < 4; i++) {
      float x = x0 + i * 58;
      fill(mapsBlue);
      noStroke();
      rect(x, y0, 54, 54, 4);
      PImage c = sampleThumbs[i];
      if (c != null) image(c, x + (54 - c.width) / 2, y0 + (54 - c.height) / 2);
      fill(255, 210);
      rect(x + 1, y0 + 1, 12, 14, 3);
      fill(20);
      textSize(11);
      textAlign(LEFT, TOP);
      text(str(i + 1), x + 4, y0 + 2);
    }
    textAlign(LEFT, BASELINE);
    textSize(12);
  }

  // ZONE's strip of the zone (zonePreview), with what it is under it
  void drawZonePreview() {
    if (zonePreviewRow == null || zonePreviewRow.y < 0 || block[zoneSection] == null) return;
    float x = block[zoneSection][0], y = zonePreviewRow.y + 2;
    PImage z = zonePreview;
    noStroke();
    fill(255);
    rect(x, y, 310, 57);
    if (z != null) image(z, x, y, 310, 57);
    noFill();
    stroke(dark, 120);
    strokeWeight(1);
    rect(x, y, 310, 57);
    noStroke();
    textAlign(LEFT, BASELINE);
    fill(dark);
    text(z == null ? "no zone yet  (it's made from the maps)" : zoneStatus.replace("the zone:  ", ""), x, y + 72);
  }

  void drawColourPreview() {
    if (!WIZARD) return;
    PImage a = pickPreview, b = carryPreview;
    textAlign(LEFT, BASELINE);
    fill(dark);
    if (pickRow != null && pickRow.y >= 0 && block[pickRow.section] != null && a != null) {
      float x = block[pickRow.section][0], y = pickRow.y + 2;
      image(a, x, y, 310, 57);
      noFill();
      stroke(dark, 120);
      strokeWeight(1);
      rect(x, y, 310, 57);
      noStroke();
      fill(dark);
      text(pickPreviewText, x, y + 72);
    }
    if (carryRow != null && carryRow.y >= 0 && block[carryRow.section] != null && b != null && !carryPreviewText.equals("")) {
      float x = block[carryRow.section][0], y = carryRow.y + 2;
      fill(255, 120);
      noStroke();
      rect(x, y, 310, 40, 4);
      image(b, x, y, 310, 40);
      fill(dark);
      text(carryPreviewText, x, y + 56);
    }
  }

  void drawSwatches() {
    Row grid = swatchGrid();
    if (value("recolourOpen") < 0.5 || grid == null || grid.y < 0) return;
    float[] b = block[grid.section];
    if (b == null) return;
    int[] base = swatchBase();
    float[][] adj = swatchAdj();
    boolean[] picked = swatchPicked();
    int[] whole = recolourKind > 0 ? paletteFinal() : null;    // (with SETUP 5's "whole palette" changes)
    int cols = swatchCols();
    float w = (colW - 28) / (float) cols;
    int chosen = 0;
    for (int i = 0; i < base.length && i < adj.length; i++) {
      float x = b[0] + (i % cols) * w, y = grid.y + (i / cols) * SWATCH_H;
      boolean on = i < picked.length && picked[i];
      if (on) chosen++;
      int now = whole != null && i < whole.length ? whole[i] : recoloured(base[i], adj[i]);
      noStroke();
      fill(base[i]);
      rect(x, y, (w - 6) / 2, SWATCH_H - 6);
      fill(now);
      rect(x + (w - 6) / 2, y, (w - 6) / 2, SWATCH_H - 6);
      if (on) {
        noFill();
        stroke(20);
        strokeWeight(3);
        rect(x - 1, y - 1, w - 4, SWATCH_H - 4);
        stroke(255);
        strokeWeight(1);
        rect(x + 1.5, y + 1.5, w - 9, SWATCH_H - 9);
        noStroke();
      }
      fill(brightness(base[i]) > 140 ? 20 : 240);
      textAlign(LEFT, TOP);
      text(i + 1, x + 4, y + 3);
    }
    textAlign(LEFT, BASELINE);
    recolourText.setText(base.length == 0 ? (recolourKind > 0 ? "no palette yet" : "no palette yet  (needs paint)") : chosen + "/" + base.length + " chosen");
  }

  // ---------------------------------------------------- PALETTE GEN

  // a new palette on the scheme chosen (generatePalette, the Palette Gen tab): nothing changed,
  // nothing chosen. The "whole palette" sliders stay as they are
  void newPalette() {
    paletteSchemeMade = constrain((int) value("paletteScheme"), 0, schemeNames.length - 1);
    int[] g = generatePalette(paletteSchemeMade, paletteRnd);
    float[][] adj = new float[PALETTE_SIZE][];
    for (int i = 0; i < PALETTE_SIZE; i++) adj[i] = new float[] { 0, 1, 1 };
    palettePicked = new boolean[PALETTE_SIZE];
    paletteAdj = adj;
    paletteBase = java.util.Arrays.copyOf(g, PALETTE_SIZE);
    paletteHueMade = g[PALETTE_SIZE];
    showPaletteChosen();
  }

  // the palette as it is now: each colour with its own changes, then the whole palette's
  int[] paletteFinal() {
    int[] base = paletteBase;
    float[][] adj = paletteAdj;
    float[] whole = { value("paletteHue"), value("paletteSat"), value("paletteBri") };
    int[] out = new int[min(base.length, adj.length)];
    for (int i = 0; i < out.length; i++) out[i] = recoloured(recoloured(base[i], adj[i]), whole);
    return out;
  }

  // the line under SETUP 3's title: how many parts it traces, and how smooth
  String outlineStatus() {
    int on = 0;
    for (String p : outlineParts) if (value("outline_" + p) > 0.5) on++;
    String s = (value("outline_kind") == 1 ? "objects" : "face, " + on + " of " + outlineParts.length + " parts")
      + ",  smoothness " + nf(value("outline_smooth"), 0, 2);
    if (value("outline_kind") == 1 && !new java.io.File(mapsPath() + "/" + faceName + "/objects.png").exists())
      return "objects: none found for this picture  -  make its maps again with the map maker";
    if (outlineOpen) return s + "   (red on the picture)";
    return outlineDone ? "done  -  " + s : "click to choose what the outline traces";
  }

  String paletteStatus() {
    if (paletteBase.length == 0) return "click to make a palette of " + PALETTE_SIZE + " colours";
    int chosen = 0;
    for (boolean b : palettePicked) if (b) chosen++;
    return schemeNames[paletteSchemeMade] + " on hue " + paletteHueMade + (paletteOpen ? "      " + chosen + "/" + paletteBase.length + " chosen" : "");
  }

  void paletteEvent(String n, float value) {
    if (n.equals("paletteGenerate") || n.equals("paletteScheme")) newPalette();
    else if (n.equals("paletteAll") || n.equals("paletteNone")) {
      boolean[] p = new boolean[paletteBase.length];
      java.util.Arrays.fill(p, n.equals("paletteAll"));
      palettePicked = p;
      showPaletteChosen();
    }
    else if (n.equals("paletteResetPicked") || n.equals("paletteResetAll")) {
      float[][] adj = copyPaletteAdj();
      for (int i = 0; i < adj.length; i++) {
        if (n.equals("paletteResetAll") || palettePicked[i]) adj[i] = new float[] { 0, 1, 1 };
      }
      paletteAdj = adj;
      // RESET ALL puts the whole palette's sliders back too
      if (n.equals("paletteResetAll")) {
        all.get("paletteHue").setValue(0);
        all.get("paletteSat").setValue(1);
        all.get("paletteBri").setValue(1);
      }
      showPaletteChosen();
    }
    else if (!paletteSyncing && (n.equals("paletteHueC") || n.equals("paletteSatC") || n.equals("paletteBriC"))) {
      // a chosen-colour slider moved: the chosen swatches all take its value
      int q = n.equals("paletteHueC") ? 0 : n.equals("paletteSatC") ? 1 : 2;
      float[][] adj = copyPaletteAdj();
      for (int i = 0; i < adj.length && i < palettePicked.length; i++) if (palettePicked[i]) adj[i][q] = value;
      paletteAdj = adj;
    }
  }

  float[][] copyPaletteAdj() {
    float[][] a = paletteAdj, c = new float[a.length][];
    for (int i = 0; i < a.length; i++) c[i] = a[i].clone();
    return c;
  }

  // the chosen-colour sliders show the first chosen swatch's changes (or none)
  void showPaletteChosen() {
    float[] a = { 0, 1, 1 };
    for (int i = 0; i < palettePicked.length && i < paletteAdj.length; i++) {
      if (palettePicked[i]) {
        a = paletteAdj[i];
        break;
      }
    }
    paletteSyncing = true;
    all.get("paletteHueC").setValue(a[0]);
    all.get("paletteSatC").setValue(a[1]);
    all.get("paletteBriC").setValue(a[2]);
    paletteSyncing = false;
  }

  // the palette swatch under the mouse, or -1
  int paletteSwatchAt(float mx, float my) {
    if (!paletteOpen || paletteGrid == null || paletteGrid.y < 0) return -1;
    float[] b = block[paletteGrid.section];
    if (b == null) return -1;
    float w = (colW - 28) / (float) PAL_COLS;
    int col = floor((mx - b[0]) / w), row = floor((my - paletteGrid.y) / PAL_H);
    if (col < 0 || col >= PAL_COLS || row < 0) return -1;
    int i = row * PAL_COLS + col;
    return i < paletteBase.length ? i : -1;
  }

  boolean paletteSwatchClicked() {
    int i = paletteSwatchAt(mouseX, mouseY);
    if (i < 0 || i >= palettePicked.length) return false;
    boolean[] p = palettePicked.clone();
    p[i] = !p[i];
    palettePicked = p;
    showPaletteChosen();
    return true;
  }

  // the palette's swatches: each colour as generated on the left, as it is now on the right, with
  // its number, and a thick frame if it's chosen
  void drawPaletteSwatches() {
    if (!paletteOpen || paletteGrid == null || paletteGrid.y < 0) return;
    float[] b = block[paletteGrid.section];
    if (b == null) return;
    int[] base = paletteBase, now = paletteFinal();
    float w = (colW - 28) / (float) PAL_COLS;
    for (int i = 0; i < now.length; i++) {
      float x = b[0] + (i % PAL_COLS) * w, y = paletteGrid.y + (i / PAL_COLS) * PAL_H;
      noStroke();
      fill(base[i]);
      rect(x, y, (w - 6) / 2, PAL_H - 6);
      fill(now[i]);
      rect(x + (w - 6) / 2, y, (w - 6) / 2, PAL_H - 6);
      if (i < palettePicked.length && palettePicked[i]) {
        noFill();
        stroke(20);
        strokeWeight(3);
        rect(x - 1, y - 1, w - 4, PAL_H - 4);
        stroke(255);
        strokeWeight(1);
        rect(x + 1.5, y + 1.5, w - 9, PAL_H - 9);
        noStroke();
      }
      fill(brightness(base[i]) > 140 ? 20 : 240);
      textAlign(LEFT, TOP);
      text(i + 1, x + 3, y + 2);
    }
    textAlign(LEFT, BASELINE);
  }

  // a strip of the palette's colours (IN AREA's): the one under the mouse, or -1
  int stripSwatchAt(Row strip, float mx, float my) {
    if (strip == null || strip.y < 0) return -1;
    float[] b = block[strip.section];
    if (b == null) return -1;
    float w = (colW - 28) / (float) STRIP_COLS;
    int col = floor((mx - b[0]) / w), row = floor((my - strip.y) / STRIP_H);
    if (col < 0 || col >= STRIP_COLS || row < 0 || row > 1) return -1;
    int i = row * STRIP_COLS + col;
    return i < paletteBase.length ? i : -1;
  }

  // IN AREA's strip: any number chosen, each click turns one on or off
  boolean areaSwatchClicked() {
    int i = stripSwatchAt(areaStrip, mouseX, mouseY);
    if (i < 0 || i >= areaPick.length) return false;
    areaPick[i] = !areaPick[i];
    return true;
  }

  void drawStrip(Row strip, boolean[] chosen) {
    if (strip == null || strip.y < 0) return;
    float[] b = block[strip.section];
    if (b == null) return;
    int[] now = paletteFinal();
    if (now.length == 0) {
      fill(dark);
      textAlign(LEFT, TOP);
      text("no palette yet - make one in SETUP 5", b[0], strip.y + 4);
      textAlign(LEFT, BASELINE);
      return;
    }
    // each colour with how much of the picture it covers in the masses (%), or crossed out if no
    // mass is given it - that one has no area
    // (on the zone: its colours - the masses' paints for Zone Photo - and how much of it each covers)
    float[] use = value(editing + "_inArea") == AREA_MESH_COLOUR ? meshPaletteUse : paletteUse;
    if (areaZoneShade() >= 0) {
      use = zoneUse;
      if (zoneStripColours.length == now.length) now = zoneStripColours;
    }
    float w = (colW - 28) / (float) STRIP_COLS;
    textSize(10);
    for (int i = 0; i < now.length; i++) {
      float x = b[0] + (i % STRIP_COLS) * w, y = strip.y + (i / STRIP_COLS) * STRIP_H;
      noStroke();
      fill(now[i]);
      rect(x, y, w - 3, STRIP_H - 3);
      boolean known = i < use.length;
      int ink = brightness(now[i]) > 140 ? color(20) : color(240);
      if (known && use[i] > 0) {
        fill(ink);
        textAlign(CENTER, CENTER);
        text(use[i] < 0.01 ? "<1" : str(round(use[i] * 100)), x + (w - 3) / 2, y + (STRIP_H - 3) / 2 - 1);
      } else if (known) {
        stroke(ink);
        strokeWeight(1);
        line(x + 3, y + 3, x + w - 6, y + STRIP_H - 6);
        line(x + w - 6, y + 3, x + 3, y + STRIP_H - 6);
        noStroke();
      }
      if (i < chosen.length && chosen[i]) {
        noFill();
        stroke(20);
        strokeWeight(3);
        rect(x - 1, y - 1, w - 1, STRIP_H - 1);
        stroke(255);
        strokeWeight(1);
        rect(x + 1.5, y + 1.5, w - 6, STRIP_H - 6);
        noStroke();
      }
    }
    textSize(12);
    textAlign(LEFT, BASELINE);
  }

  // picking on the masses starts (the output window shows the masses in the palette's colours) or
  // ends (the view as it was, unless it's been changed meanwhile)
  void showPicking(int p) {
    RadioButton show = (RadioButton) all.get("showWhat");
    if (p != PICK_NONE) {
      if (pickingShown == PICK_NONE) viewBeforePick = show.getValue();
      pickMapShown = pickMap();
      show.activate(pickMapShown);
    }
    else if (show.getValue() == pickMapShown && viewBeforePick != pickMapShown) show.activate((int) viewBeforePick);
    pickingShown = p;
  }

  // the PICK buttons say what they're for now
  void showPickButtons() {
    String waiting = "CLICK THE MASSES  (HERE: DONE)", ready = "PICK ON THE MASSES";
    areaPickButton.setCaptionLabel((picking == PICK_AREA ? waiting : ready).replace("MASSES", areaWhat()));
  }

  // the map picking is done on: the masses in the palette's colours - or, for IN AREA, the picture its
  // choice goes by
  int pickMap() {
    int a = (int) value(editing + "_inArea");
    if (a == AREA_ZONE_PHOTO) return VIEW_ZONE_PHOTO;
    if (a == AREA_ZONE_PALETTE) return VIEW_ZONE_PALETTE;
    return patchKind(a) >= 0 ? patchView[patchKind(a)] : a == AREA_MESH_COLOUR ? VIEW_PAL_MESH : VIEW_PAL_MASSES;
  }

  // what IN AREA's choosing is done on: "MASSES", "MESH" or "PHOTO"
  String areaWhat() {
    int a = (int) value(editing + "_inArea");
    if (areaZoneShade() >= 0) return "ZONE";
    return patchKind(a) >= 0 ? patchWhere[patchKind(a)].toUpperCase() : a == AREA_MESH_COLOUR ? "MESH" : "MASSES";
  }

  // whether the mouse is on the caption to the right of this toggle (and it isn't locked). A radio
  // button's toggles are placed relative to the radio button, at `origin`
  boolean onLabel(Toggle t, float[] origin) {
    if (t.isLock()) return false;
    float[] p = t.getPosition();
    float x = origin[0] + p[0], y = origin[1] + p[1];
    float x0 = x + t.getWidth(), x1 = x0 + 10 + textWidth(t.getCaptionLabel().getText());
    return mouseX >= x0 && mouseX <= x1 && mouseY >= y - 3 && mouseY <= y + t.getHeight() + 3;
  }

  public void controlEvent(ControlEvent e) {
    if (!ready) return;
    layoutWanted = true;       // whatever changed might show or hide something
    String n = e.getName();
    if (n.startsWith("wz_")) {
      wizardEvent(n, (int) e.getValue());
      return;
    }
    if (n.equals("runStop") || n.equals("pauseRun") || n.equals("saveNow")) runPressed(n);
    else if (n.equals("samplesSearch")) openSampleSearch();
    else if (n.equals("scrapeEraseNow")) command("eraseArea");
    else if (n.equals("areaPickMasses")) {
      if (picking == PICK_AREA) areaDone();
      else picking = PICK_AREA;
    }
    // another kind of area: any picking for it stops - but Masses, Tris, Objects and Face Parts
    // are picked straight away
    else if (n.endsWith("_inArea")) {
      if (n.equals(editing + "_inArea") && areaPatches()) picking = PICK_AREA;
      else if (picking == PICK_AREA) picking = PICK_NONE;
    }
    else if (n.equals("areaClear")) {
      if (areaPatches()) command("clearPicks " + areaKind());
      else areaPick = new boolean[PALETTE_SIZE];
    }
    else if (n.equals("nudge")) nudgeAll();
    else if (n.startsWith("recolour")) recolourEvent(n, e.getValue());
    else if (n.startsWith("palette")) paletteEvent(n, e.getValue());
    else if (n.equals("source")) {
      // the last item opens a photo of your own; the list goes back to the picture there is now
      if (e.getValue() >= faces.length) {
        command("open");
        sourceWanted = max(0, java.util.Arrays.asList(faces).indexOf(faceName));
      } else {
        command("source");
        sourceDone = true;
        if (!faces[(int) e.getValue()].equals(faceName)) massesDone = meshDone = fieldDone = false;   // a new picture needs its masses and mesh looked at again
      }
    }
    else if (n.equals("smoothing")) command("field");
    else if (n.equals("showWhat")) command("show");
    else if (n.equals("copyMap")) command("copyMap");
    else if (n.equals("fieldClearSwirls")) command("fieldClear swirls");
    else if (n.equals("fieldClearGuides")) command("fieldClear guides");
    else if (n.equals("layMasses")) command("layMasses");
    else if (n.equals("massSeed")) command("massSeed");
    else if (n.startsWith("clearLayer")) command(n);
    else if (n.equals("mergeNow")) command("mergeLayers " + (int) value("mergeFrom") + " " + (int) value("mergeInto"));
    else if (n.startsWith("layerUp")) command("moveLayer " + n.substring(7) + " 1");
    else if (n.startsWith("layerDown")) command("moveLayer " + n.substring(9) + " -1");
    // switching a tool on chooses it, so its settings show, and switches the others off
    else if (n.endsWith("_on") && e.getValue() > 0.5) {
      editing = n.substring(0, n.length() - 3);
      for (String t : TOOLS) {
        if (!t.equals(editing) && value(t + "_on") > 0.5) all.get(t + "_on").setValue(0);
      }
    }
  }


  // ---------------------------------------------------- showing and hiding

  // whether a row marked `when` means anything with the choices as they are now
  // Several conditions can be joined with &, e.g. "edit knife&mix knife": all must be true.
  // Most take a tool's name: "edit knife" is true while the knife is chosen in column 2
  boolean shown(String when) {
    if (when.equals("")) return true;
    if (when.contains("&")) {
      for (String w : when.split("&")) if (!shown(w)) return false;
      return true;
    }
    if (when.startsWith("edit ")) return editing.equals(when.substring(5));
    if (when.startsWith("on ")) return value(when.substring(3) + "_on") > 0.5;
    if (when.startsWith("wet ")) {
      int L = (int) value(when.substring(4) + "_layer");
      return L >= 0 && value("layerWet" + L) > 0.5;
    }
    if (when.startsWith("open ")) return ((ScrollableList) all.get(when.substring(5))).isOpen();
    if (when.startsWith("shut ")) return !((ScrollableList) all.get(when.substring(5))).isOpen();
    if (when.equals("massesOpen")) return massesOpen;
    if (when.equals("meshEdges")) return value("meshOutline") > 0.5;
    if (when.equals("later")) return false;
    if (when.equals("applyShut")) return WIZARD || applyShut();     // (with WIZARD all of it shows at once)
    if (when.equals("applyOpen")) return WIZARD || !applyShut();
    if (when.equals("moveOpen")) return WIZARD || !moveFolded[toolIndex()];
    if (when.equals("moveFolded")) return !WIZARD && moveFolded[toolIndex()];
    if (when.equals("wizardOff")) return !WIZARD;
    if (when.equals("toolOn")) return toolOn();
    if (when.equals("toolThere")) return !WIZARD || toolOn();
    if (when.equals("areaSet")) return value(editing + "_inArea") >= 0;
    if (when.equals("wzStart")) return toolOn() && all.get(editing + "_startAt") != null && !erasing() && !editing.equals("copy") && !editing.equals("fill");
    if (when.equals("wzCarry")) return toolOn() && all.get(editing + "_carry") != null && (toolIndex() > 1 || shown("picksUp " + editing));
    if (when.equals("hasColour")) return hasColour();
    if (when.startsWith("one ")) return value(when.substring(4) + "_one") > 0.5;
    if (when.equals("recolour")) return value("recolourOpen") > 0.5;
    if (when.equals("light")) return value("lightOpen") > 0.5;
    if (when.equals("zone")) return value("zoneOpen") > 0.5;
    if (when.equals("merge")) return value("mergeOpen") > 0.5;
    if (when.equals("autoBox")) return value("autoOpen") > 0.5;
    if (when.startsWith("autoSine ")) return value(when.substring(9) + "_autoKind") != 1;
    if (when.startsWith("autoRandom ")) return value(when.substring(11) + "_autoKind") == 1;
    if (when.startsWith("lightLayer ")) return round(value("lightLayer")) == Integer.parseInt(when.substring(11));
    if (when.equals("recolourLayers")) return recolourKind == 0;
    if (when.equals("recolourPal")) return recolourKind > 0 && value("recolourOpen") > 0.5;
    if (when.equals("autoOn")) return value(editing + "_autoOn") > 0.5 && !erasing();
    if (when.equals("erase")) return erasing();
    if (when.equals("notErase")) return !erasing();
    if (when.equals("makesMarks")) return !erasing() && !editing.equals("copy");
    if (when.equals("areaPickable")) return areaUsed() && (int) value(editing + "_inArea") != AREA_ZONE;
    if (when.equals("copyGrey")) return greyMap((int) value("copyWhat") + VIEW_PHOTO);
    if (when.equals("copyTint")) return value("copyTint") > 0.5;
    if (when.equals("setupDone")) return setupComplete();
    if (when.startsWith("boxShown ")) return (!setupFolded || !setupComplete() || openSetup >= 0)
      && (openSetup < 0 || Integer.parseInt(when.substring(9)) <= openSetup);
    if (when.startsWith("boxOpen ")) return openSetup == Integer.parseInt(when.substring(8));
    if (when.equals("noSetupOpen")) return openSetup < 0;
    if (when.equals("outlineFace")) return value("outline_kind") == 0;
    if (when.equals("outlineObjects")) return value("outline_kind") == 1;
    if (when.equals("fieldSwirls")) return value("field_mouse") == 0;
    if (when.equals("fieldWave")) return value("field_wave") > 0;
    // (MOVEMENT: not for the tools that go where their lines or pieces are, nor - with the steps -
    // when there's nothing in it for the tool as it's set; COPY's and ERASE's buttons are in it)
    if (when.equals("hasMove")) return !editing.equals("outline")
      && (!WIZARD || editing.equals("copy") || erasing() || !shown("noMoves"));
    if (when.equals("flowColour")) return value("flow_src") < 2;     // the photo or the masses
    if (when.equals("formSteers")) return formSteers();
    if (when.equals("noMoves")) {              // nothing for MOVEMENT to show: no form to follow, no grid, map or mouse
      int s = (int) value(editing + "_startAt");
      return !formSteers() && (s < 1 || s > 3);
    }
    if (when.startsWith("line")) {
      int k = (int) value("line_kind");
      boolean grows = k != LK_CREASES, hatch = grows && value("line_hatch") > 0;
      if (when.equals("lineWander")) return k == LK_WANDER;
      if (when.equals("lineCreases")) return k == LK_CREASES;
      if (when.equals("lineGrows")) return grows;               // (all but the creases: the Pencil tab)
      if (when.equals("lineSteers")) return k == LK_TRACE || k == LK_FLOW || k == LK_AREA;
      if (when.equals("lineFlow")) return k == LK_FLOW;
      if (when.equals("lineHatch")) return hatch;
      if (when.equals("lineMap")) return k == LK_TRACE || k == LK_FLOW || k == LK_AREA && !lineAreaSet() || hatch;
      if (when.equals("lineLevel")) return k == LK_TRACE || k == LK_AREA && !lineAreaSet() || hatch;
    }
    if (when.equals("creaseLight")) return value("line_creaseSrc") == 0;
    if (when.equals("outlineLine")) return value("outline_from") != 1;
    if (when.equals("outlineDrawing")) return value("outline_from") == 1;
    if (when.startsWith("pen ")) return value(when.substring(4) + "_drawWith") == NIB_PEN;
    if (when.startsWith("flat ")) return flatPaint(when.substring(5));
    if (when.startsWith("byHand ")) return value(when.substring(7) + "_autoOn") < 0.5;   // AUTOMATION's wave hasn't taken its size over
    if (when.equals("splatDrops")) return round(value("splat_drops")) > 0;
    if (when.equals("splatDrips")) return value("splat_drip") > 0;
    if (when.equals("spongeStamps")) return (int) value("sponge_stamps") > 1;
    if (when.equals("spongeCarries")) return value("sponge_copy") < 0.5 && value("sponge_pickup") != PICK_RANDOM;   // (one colour can't smear)
    if (when.equals("spongeRange")) return spongeRange();
    if (when.equals("spongeNoMap")) return value("sponge_size_by") <= 0;
    if (when.equals("spongeKeeps")) return value("sponge_autoOn") < 0.5
      && !(spongeRange() && (value("sponge_size_by") > 0 || value("sponge_sizeEachDip") > 0.5));
    if (when.equals("splatSites")) return areaSite((int) value("splat_inArea"));
    if (when.equals("splatFree")) return !areaSite((int) value("splat_inArea"));
    if (when.equals("fillBrush")) return value("fill_kind") == 1;
    if (when.equals("fillDrag")) return value("fill_kind") == 1 || value("fill_kind") == 2;
    if (when.equals("fillOneWay")) return value("fill_oneWay") > 0.5;
    if (when.equals("fillKnife")) return value("fill_kind") == 2;
    if (when.equals("fillTex")) return value("fill_kind") == 3;
    if (when.equals("fillPattern")) return value("fill_kind") == 3 && value("fill_tex") != TEX_PHOTO;    // texture, drawn in lines
    if (when.startsWith("tex ")) {             // texture's pattern one of these
      int k = (int) value("fill_tex");
      for (String s : when.substring(4).split(",")) if (Integer.parseInt(s.trim()) == k) return value("fill_kind") == 3;
      return false;
    }
    if (when.equals("fillWash")) return value("fill_kind") == 4 || value("fill_kind") == 5;   // watercolour and perlin noise
    if (when.equals("fillNoise")) return value("fill_kind") == 5 || value("fill_kind") == 6;     // perlin noise and noise lines
    if (when.equals("fillShade")) return value("fill_kind") == 7;
    if (when.equals("fillNoiseLines")) return value("fill_kind") == 6;
    if (when.equals("fillLines")) return shown("fillPattern") || value("fill_kind") == 6;   // texture (not photo) and noise lines
    if (when.startsWith("along ")) return value(when.substring(6) + "_along") > 0.5;
    if (when.startsWith("mix ")) return value(when.substring(4) + "_pickup") == 2 && value(when.substring(4) + "_one") < 0.5;
    if (when.startsWith("picksColour ")) return value(when.substring(12) + "_one") < 0.5;    // (not FLOW's or OUTLINE's "one colour")
    if (when.startsWith("contrasts ")) return contrasts(when.substring(10));
    if (when.startsWith("palette ")) return value(when.substring(8) + "_pickup") == PICK_PALETTE;
    if (when.startsWith("weighted ")) return value(when.substring(9) + "_startAt") == 1;
    if (when.startsWith("mouse ")) return value(when.substring(6) + "_startAt") == 3;
    if (when.startsWith("grid ")) return value(when.substring(5) + "_startAt") == 2;
    if (when.equals("areaUsed")) return areaUsed();
    if (when.equals("areaColours")) return areaColours();
    if (when.equals("areaPatches")) return areaPatches();
    if (when.equals("areaParts")) return areaKind() == PICK_PARTS;
    if (when.equals("areaBands")) return areaKind() == PICK_BANDS;
    if (when.startsWith("map ")) return value(when.substring(4) + "_by") > 0;   // a "by" row with a map chosen
    // (options that do nothing with others as they are)
    if (when.startsWith("follows ")) return value(when.substring(8) + "_follow") > 0;
    if (when.startsWith("oneAngle ")) return value(when.substring(9) + "_around") == 4;
    if (when.startsWith("notOneAngle ")) return value(when.substring(12) + "_around") != 4;
    if (when.startsWith("picksUp ")) return value(when.substring(8) + "_pickup") != PICK_RANDOM;
    if (when.startsWith("startMapped ")) return value(when.substring(12) + "_startMap") > 0;
    if (when.startsWith("jitters ")) return jitters(when.substring(8));
    if (when.equals("accents")) return value(editing + "_one") < 0.5 && accents(editing);
    return true;
  }

  // whether some of tool n's marks are accents
  boolean accents(String n) {
    return value(n + "_pickup") == PICK_RANDOM || value(n + "_accentChance") > 0;
  }

  // whether some of tool n's marks are plain colours: chunk, copy and expChunk put the picture down as it
  // is, but for the accents (always one colour)
  boolean flatPaint(String n) {
    return !carryTextured((int) value(n + "_carry")) || accents(n);
  }

  // whether tool n's jitter does anything. Not to the picture put down as it is (but the knife's ridge is a
  // colour from the paint), nor what the sponge soaks up, nor what FILL's knife drags - nor, for the tools
  // that go by systemColour() or pickedColour() (the Lines tab), to an accent
  boolean jitters(String n) {
    if (n.equals("sponge") || value(n + "_one") > 0.5) return false;
    if (n.equals("brush")) return flatPaint(n);
    if (n.equals("knife")) return flatPaint(n) || value("knife_ridge") > 0;
    int kind = (int) value("fill_kind");
    if (n.equals("fill") && kind != 1) return kind != 2;
    if (value(n + "_pickup") == PICK_RANDOM) return false;
    return !carryTextured((int) value(n + "_carry"));       // (0, one colour, for the tools without a carry)
  }

  // ... and its "contrast with the photo"
  boolean contrasts(String n) {
    if (n.equals("sponge") || value(n + "_one") > 0.5) return false;
    int kind = (int) value("fill_kind");
    if (n.equals("fill") && kind != 1) return kind != 2;
    return flatPaint(n);
  }

  // whether LINES' IN AREA is set to some part of the picture, so "trace the area's edges" has edges
  // to go round (with All it traces the map's edges, as "trace the edges")
  boolean lineAreaSet() {
    int a = (int) value("line_inArea");
    return a > AREA_ALL && a != AREA_TRI_CENTERS && a != AREA_VERTICES;
  }

  // whether MOVEMENT's "follow the form" steers the chosen tool, as it's set
  boolean formSteers() {
    if (editing.equals("line")) return value("line_kind") == LK_WANDER;
    return all.get(editing + "_follow") != null;
  }

  // whether the sponge's size has a range to be picked from (AUTOMATION's wave gives it just one)
  boolean spongeRange() {
    Range r = (Range) all.get("sponge_sizeRange");
    return value("sponge_autoOn") < 0.5 && round(r.getHighValue()) > round(r.getLowValue());
  }

  // carry's expChunk and expTwo are chunk and two colours till the zone is expanded (APPLY, the Zone
  // tab): greyed out and locked till then. Each frame, as the rest of the panel's locks can change them
  void greyCarry() {
    boolean expand = value("zoneExpand") > 0.5;
    for (String n : new String[] { "brush", "knife", "splat", "fill" }) {
      java.util.List<Toggle> items = ((RadioButton) all.get(n + "_carry")).getItems();
      for (int k = EXP_CHUNK; k <= EXP_TWO; k++) {
        Toggle t = items.get(k);
        t.setLock(gated || listOpen || !expand);
        t.getCaptionLabel().setColor(expand ? dark : color(150));
        t.setColorBackground(expand ? color(60) : color(165));
      }
    }
  }

  // (0 for a control a tool doesn't have - COPY has no "copy_opacity")
  float value(String name) {
    ControllerInterface c = all.get(name);
    return c == null ? 0 : c.getValue();
  }

  // the parts of a section (rows with a band) on shades of its colour: band 1 a little lighter,
  // 2 a little darker, 3 darker again. Each run of shown rows in one band is one strip
  void drawBands() {
    noStroke();
    for (ArrayList<Row> col : columns) {
      int band = 0, sec = -1;
      float top = 0, bottom = 0;
      for (int k = 0; k <= col.size(); k++) {
        Row r = k < col.size() ? col.get(k) : null;
        boolean on = r != null && r.y >= 0 && r.band > 0 && r.section >= 0 && block[r.section] != null;
        if (band > 0 && (!on || r.band != band || r.section != sec)) {
          // the run before ends here
          int c = blockColour[sec];
          fill(band == 1 ? lerpColor(c, color(255), 0.3) : lerpColor(c, color(0), band == 2 ? 0.05 : 0.11));
          rect(block[sec][0] - 8, top, colW - 12, bottom - top);
          band = 0;
        }
        if (!on) continue;
        if (band == 0) { band = r.band; sec = r.section; top = r.y; }
        bottom = r.y + r.h;
      }
    }
  }

  // (WIZARD) the steps' colours, from the boxes in column 4 they open - USING TOOL's follows the tool
  void wzColours() {
    int[] from = { applySection, applySection, -1, moveSection, colourSection, colourSection };
    for (int k = 0; k < WZ.length; k++) {
      int t = max(0, java.util.Arrays.asList(TOOLS).indexOf(editing));
      blockColour[wzSection[k]] = from[k] < 0 ? TOOL_COLOURS[t] : blockColour[from[k]];
    }
  }

  // the title bar of each layer box, a very light red
  void drawLayerTitles() {
    fill(layerTitleRed);
    for (int i = 0; i < LAYERS; i++) {
      Row r = layerTitleRow[i];
      if (r == null || r.y < 0 || block[layerSection[i]] == null) continue;
      float[] b = block[layerSection[i]];
      rect(b[0] - 8, b[1], colW - 12, r.y + r.h - b[1], 8, 8, 0, 0);
    }
  }

  // a green frame round the box (in column 2) of the layer the tool paints on (or scrapes, or copies to)
  void frameLayer() {
    int L = (int) value(editing + "_layer");
    if (!WIZARD && value(editing + "_on") < 0.5 || L < 0) return;
    float[] b = block[layerSection[L]];
    if (b == null) return;
    noFill();
    stroke(doneGreen);
    strokeWeight(3);
    rect(b[0] - 9.5, b[1] - 1.5, colW - 9, b[2] - b[1] + 3, 9);
    noStroke();
  }

  // a press on a layer box's title bar: the start of a drag up or down the stack, or a click
  boolean layerTitlePressed() {
    for (int i = 0; i < LAYERS; i++) {
      Row r = layerTitleRow[i];
      if (r == null || r.y < 0 || mouseY < r.y || mouseY > r.y + r.h || !inBlock(layerSection[i], 0)) continue;
      layerDrag = i;
      layerDragY0 = mouseY;
      layerDragMoved = false;
      return true;
    }
    return false;
  }

  // the dragged box over another one: it changes places with the one next to it on that side (one
  // place at a time, each once the painter has made the last). The top of the column is the top of the stack
  void layerDragged() {
    if (abs(mouseY - layerDragY0) > 4) layerDragMoved = true;
    if (!layerDragMoved) return;
    String now = join(str(layerOrder), " ");
    if (now.equals(layerSwapSent)) return;          // (the last move isn't made yet)
    layerSwapSent = "";
    for (int j = 0; j < LAYERS; j++) {
      float[] b = block[layerSection[j]];
      if (j == layerDrag || b == null || mouseY < b[1] || mouseY > b[2]) continue;
      int from = layerPosition(layerDrag);
      command("moveLayer " + from + " " + (layerPosition(j) > from ? 1 : -1));
      layerSwapSent = now;
      return;
    }
  }

  // let go: a click (not moved) shows or hides the layer
  void layerReleased() {
    if (!layerDragMoved) ((Toggle) all.get("layerOn" + layerDrag)).toggle();
    layerDrag = -1;
  }

  // where RUN's box starts
  float runTop() {
    float y = height - 36;
    for (int i = 0; i < columns.size(); i++) {
      if (colBottom.get(i) != 1 || colAt.get(i) != colAt.get(runColumn)) continue;
      for (Row r : columns.get(i)) if (shown(r.when)) y -= r.h;
    }
    return y;
  }

  // the layer boxes show once SETUP's done and its boxes are folded away (they take the same place)
  boolean layersShown() {
    return setupComplete() && setupFolded && openSetup < 0;
  }

  // how high column c's shown rows are, all together (without AUTOMATION's sliders if they're folded)
  float shownHeight(int c, boolean autoFolded) {
    float h = 0;
    for (Row r : columns.get(c)) if (shown(r.when) && !(autoFolded && r.autoSetting)) h += r.h;
    return h;
  }

  // (WIZARD) the two columns (see the end of setup()). If there's no room for everything in column 2,
  // ZONE, LIGHT, RECOLOUR and MERGE go over MAPS in column 1 (if there's room there), then AUTOMATION's
  // sliders fold away; if there's no room even then, what's along the bottom goes on under the steps
  void layoutTwo() {
    layoutWanted = false;
    toolFolded = false;
    float[][] b = new float[sections][];
    float x0 = 16, x1 = 16 + colW, bottom = height - 36;
    // column 1: the setup boxes or the layer boxes; MAPS, RUN and SETUP DONE along the bottom
    float y = 8;
    for (Row r : columns.get(0)) {
      boolean on = shown(r.when);
      placeRow(r, x0, y, on, b);
      if (on) y += r.h;
    }
    boolean layersOn = layersShown();
    for (Row r : stackOrder(layerColumn)) {
      boolean on = layersOn && shown(r.when);
      placeRow(r, x0, y, on, b);
      if (on) y += r.h;
    }
    float stepsEnd = layoutSteps(b);
    float under = shownHeight(zoneColumn, false), col1Bottom = shownHeight(viewColumn, false) + shownHeight(runColumn, false);
    boolean zoneLeft = stepsEnd + shownHeight(autoColumn, false) + under > bottom && y + under <= bottom - col1Bottom;
    y = max(y, bottom - col1Bottom - (zoneLeft ? under : 0));
    for (int c : zoneLeft ? new int[] { zoneColumn, viewColumn, runColumn } : new int[] { viewColumn, runColumn }) {
      for (Row r : columns.get(c)) {
        boolean on = shown(r.when);
        placeRow(r, x0, y, on, b);
        if (on) y += r.h;
      }
    }
    // column 2: the steps; AUTOMATION, then ZONE, LIGHT, RECOLOUR and MERGE along the bottom
    if (zoneLeft) under = 0;
    boolean autoFolded = stepsEnd + shownHeight(autoColumn, false) + under > bottom;
    y = max(stepsEnd, bottom - under - shownHeight(autoColumn, autoFolded));
    for (int c : zoneLeft ? new int[] { autoColumn } : new int[] { autoColumn, zoneColumn }) {
      for (Row r : columns.get(c)) {
        boolean on = shown(r.when) && !(autoFolded && r.autoSetting);
        placeRow(r, x1, y, on, b);
        if (on) y += r.h;
      }
    }
    block = b;
  }

  // put every shown row in place, top to bottom in each column, and hide the rest. The columns
  // along the bottom end just above the status line, or above RUN
  void layout() {
    if (WIZARD) {
      layoutTwo();
      return;
    }
    layoutWanted = false;
    float[][] b = new float[sections][];
    float[] top = new float[columns.size()];
    float runY = runTop();
    // (how much of each top column is used, for the folding in column 2 below)
    float[] used = new float[topColumns];
    for (int i = 0; i < columns.size(); i++) {
      if (colBottom.get(i) != 0) continue;
      for (Row r : columns.get(i)) if (shown(r.when)) used[colAt.get(i)] += r.h;
    }
    // column 1: AUTOMATION's sliders fold away if there's no room for them under the rest
    float autoAll = 0, autoTitles = 0, autoBottom = 0;
    for (Row r : columns.get(autoColumn)) {
      if (!shown(r.when)) continue;
      autoAll += r.h;
      if (!r.autoSetting) autoTitles += r.h;
    }
    float underCol1 = 0;          // (VIEW and the boxes under it)
    for (int i = 0; i < columns.size(); i++) {
      if (colBottom.get(i) != 1 || colAt.get(i) != colAt.get(autoColumn)) continue;
      for (Row r : columns.get(i)) if (shown(r.when)) underCol1 += r.h;
    }
    boolean autoFolded = 8 + used[colAt.get(autoColumn)] + underCol1 + autoAll > height - 36;
    toolFolded = false;
    autoBottom = autoFolded ? autoTitles : autoAll;
    for (int i = 0; i < columns.size(); i++) {
      float x = 16 + colAt.get(i) * colW, y = 8;
      if (colBottom.get(i) > 0) {
        float total = 0;
        for (Row r : columns.get(i)) if (shown(r.when) && !(autoFolded && r.autoSetting)) total += r.h;
        // (along the bottom: RUN under the steps; AUTOMATION at the very bottom of column 1, VIEW over it)
        float base = colBottom.get(i) == 2 ? runY : height - 36;
        if (colBottom.get(i) == 1 && colAt.get(i) == colAt.get(autoColumn)) base -= autoBottom;
        y = base - total;
        if (colLevel.get(i) >= 0) y = min(y, top[colLevel.get(i)]);
      }
      top[i] = y;
      if (WIZARD && (i == wzColumn || i == boxColumn)) continue;       // (layoutSteps)
      for (Row r : stackOrder(i)) {
        boolean rowShown = shown(r.when) && !(toolFolded && r.toolSetting) && !(autoFolded && r.autoSetting);
        placeRow(r, x, y, rowShown, b);
        if (rowShown) y += r.h;
      }
    }
    block = b;
  }

  // row r put at (x, y), or hidden, and its section's block made to take it in
  void placeRow(Row r, float x, float y, boolean rowShown, float[][] b) {
    r.y = rowShown ? y : -1;
    if (rowShown && r.section >= 0) {
      // the block runs from just inside its header row to just above the next header
      if (b[r.section] == null) b[r.section] = new float[] { x, y + 4, 0 };
      b[r.section][2] = y + r.h - 4;
    }
    for (int k = 0; k < r.items.size(); k++) {
      ControllerInterface c = r.items.get(k);
      if (rowShown && shown(r.itemWhen.get(k))) {
        c.setPosition(x + r.dx.get(k), y + r.dy.get(k));
        c.show();
      } else {
        if (c instanceof ScrollableList) ((ScrollableList) c).close();
        c.hide();
      }
    }
  }

  // column i's rows in the order they're shown: the layer boxes' column as the stack is, the top layer
  // first; any other as it was made
  ArrayList<Row> stackOrder(int i) {
    if (i != layerColumn) return columns.get(i);
    ArrayList<Row> rows = new ArrayList<Row>();
    int[] o = layerOrder;
    for (int p = LAYERS - 1; p >= 0; p--) {
      for (Row r : columns.get(i)) if (r.section == layerSection[o[p]]) rows.add(r);
    }
    return rows;
  }

  // WIZARD's steps and the tool's settings, one column (column 3): each step, then what goes with it under it,
  // indented - ON LAYER, IN AREA and APPLY, USING TOOL and the tool's box, STARTING AT and MOVEMENT,
  // COLOUR FROM, CARRYING and COLOUR
  float layoutSteps(float[][] b) {
    float x2 = 16 + colAt.get(wzColumn) * colW, x3 = x2 + STEP_INDENT;
    float y = 8;
    for (int g = 0; g < WZ_GROUPS; g++) {
      for (Row r : columns.get(wzColumn)) {
        if (r.group != g) continue;
        boolean on = shown(r.when);
        placeRow(r, x2, y, on, b);
        if (on) y += r.h;
      }
      for (Row r : columns.get(boxColumn)) {
        if (r.group != g) continue;
        boolean on = shown(r.when);
        placeRow(r, x3, y, on, b);
        if (on) y += r.h;
      }
    }
    return y;
  }


  // ---------------------------------------------------- what the painter asks for

  // every control's value, by name (read once a frame by the painter)
  HashMap<String, Float> snapshot() {
    HashMap<String, Float> s = new HashMap<String, Float>();
    for (String n : all.keySet()) {
      ControllerInterface c = all.get(n);
      if (c instanceof Range) {
        s.put(n + "_lo", ((Range) c).getLowValue());
        s.put(n + "_hi", ((Range) c).getHighValue());
      }
      else s.put(n, c.getValue());
    }
    // (the accents' wheel. Hues past 360 come round again: randomAccent)
    s.put("accentHue_lo", accentFrom);
    s.put("accentHue_hi", accentFrom + accentSpan);
    s.put("accentSat_lo", accentIn);
    s.put("accentSat_hi", accentOut);
    return s;
  }

  int colour(String name) {
    return ((ColorPicker) all.get(name)).getColorValue() | 0xFF000000;
  }

  // move every slider that can change while running a random bit (not the speed, and not
  // "how far" itself) - a quick way to stumble on settings you wouldn't have tried
  void nudgeAll() {
    float amount = all.get("nudgeAmount").getValue();
    for (String n : liveNames) {
      ControllerInterface c = all.get(n);
      if (!(c instanceof Slider) || n.equals("nudgeAmount") || n.equals("pace") || n.endsWith("perFrame") || n.endsWith("_rate")) continue;
      if (n.startsWith("palette") || (recolourKind > 0 && n.startsWith("recolour"))) continue;      // PALETTE GEN isn't part of the painting (yet)
      Slider s = (Slider) c;
      // (a layer that's flat stays flat)
      if ((n.startsWith("layerGap") || n.startsWith("boxRim") || n.startsWith("layerImpasto")) && s.getValue() == 0) continue;
      float range = s.getMax() - s.getMin();
      s.setValue(constrain(s.getValue() + random(-0.5, 0.5) * range * amount, s.getMin(), s.getMax()));
    }
  }

  // every setup box's controls locked while running (`on`), all the others (but VIEW's) while the
  // rest of the panel is greyed out. (RUN and PAUSE are seen to in draw())
  void lockSetup(boolean on) {
    for (String n : all.keySet()) {
      ControllerInterface c = all.get(n);
      boolean lock = (on && setupGroup.contains(n)) || (gated && !setupGroup.contains(n) && !viewGroup.contains(n));
      if (c instanceof RadioButton) {
        for (Toggle t : ((RadioButton) c).getItems()) t.setLock(lock);
      } else if (c instanceof Controller) {
        ((Controller) c).setLock(lock);
      } else if (c instanceof ColorPicker) {
        for (String k : new String[] { "-red", "-green", "-blue" }) cp5.getController(n + k).setLock(lock);
      }
    }
    for (String n : buttons.keySet()) {
      if (n.equals("runStop") || n.equals("pauseRun")) continue;
      buttons.get(n).setLock(gated && !setupGroup.contains(n) && !java.util.Arrays.asList(alwaysButtons).contains(n));
    }
  }


  // ---------------------------------------------------- building the panel
  // Each control is made at (0, 0) and put() in a row; layout() moves it to its place.

  void column() {
    columns.add(new ArrayList<Row>());
    colAt.append(topColumns++);
    colBottom.append(0);
    colLevel.append(-1);
  }

  // a column along the bottom of the window, under top column `at`. Its top is level with column
  // `level`'s (if that's not -1, and it fits). Returns its number, for `level`
  int bottomColumn(int at, int level) {
    inTools = false;
    columns.add(new ArrayList<Row>());
    colAt.append(at);
    colBottom.append(1);
    colLevel.append(level);
    return columns.size() - 1;
  }

  // start a new row, h high, in the newest column
  void row(float h) {
    cur = new Row();
    cur.h = h;
    cur.band = curBand;
    cur.section = sections - 1;
    cur.toolSetting = inTools;
    columns.get(columns.size() - 1).add(cur);
  }

  // only show the row just made when `when` is true (see shown())
  void onlyWhen(String when) {
    cur.when = when;
  }

  void put(ControllerInterface c, float dx, float dy) {
    put(c, dx, dy, "");
  }

  void put(ControllerInterface c, float dx, float dy, String when) {
    cur.items.add(c);
    cur.itemWhen.add(when);
    cur.dx.append(dx);
    cur.dy.append(dy);
  }

  void register(String name, ControllerInterface c) {
    all.put(name, c);
    (live ? liveNames : setupNames).add(name);
    if (inSetup) setupGroup.add(name);
    if (inView) viewGroup.add(name);
  }

  // a tool's box in column 2: its name with an on / off box - red off, green on. The rows made
  // after it with toolSlider() etc. are its shape settings, shown while it's on
  void toolBox(int i, boolean on) {
    inTools = false;                     // (its title isn't one of its settings)
    curTool = TOOLS[i];
    sections++;
    toolSection[i] = sections - 1;
    row(31);                             // (kept tight so the column ends above RUN)
    Toggle t = cp5.addToggle(curTool + "_on").setSize(20, 20).setValue(on);
    t.setColorBackground(toolOff).setColorForeground(toolOffHover).setColorActive(toolOn);
    t.setCaptionLabel(toolTitles[i]);
    t.getCaptionLabel().align(ControlP5.RIGHT_OUTSIDE, ControlP5.CENTER).setPaddingX(8);
    register(curTool + "_on", t);
    put(t, 0, 6);
    if (WIZARD) onlyWhen("edit " + curTool);    // (chosen in column 2's USING TOOL)
    inTools = true;
  }

  // a slider on a row of its own in the current tool's box, named "tool_name"
  // BRUSH's and KNIFE's wet paint (the Wet tab): shown while the layer it paints on is wet
  void wetSliders() {
    toolSlider("wetPick", "wet: picks up", 0, 1, 0.5);
    onlyWhen("on " + curTool + "&wet " + curTool);
    toolSlider("wetLasts", "wet: own paint lasts", 0, 1, 0.5);
    onlyWhen("on " + curTool + "&wet " + curTool);
  }

  // LINES' and OUTLINE's "draw with": a pen, a brush or a knife (the Nib tab) - and how wide, the pen's
  // paper grain (LINES), and its colour changing along the line, as FLOW's does. (byHand: AUTOMATION
  // moves the width)
  void drawWithRows(float width, boolean byHand, boolean grain) {
    String n = curTool;
    row(24);
    label("draw with", 0);
    radioAt(n + "_drawWith", NIB_NAMES, 0, 70, 62);
    onlyWhen("on " + n);
    toolSlider("width", "width", 0.3, 40, width);
    if (byHand) onlyWhen("on " + n + "&byHand " + n);
    if (grain) {
      toolSlider("grain", "paper grain", 0, 1, 0.5);
      onlyWhen("on " + n + "&pen " + n);
    }
    row(24);
    toggle(n + "_along", "colour changes along the line", false, 0);
    onlyWhen("on " + n + "&pen " + n + "&picksColour " + n);
    toolSlider("every", "pixels till a new colour", 2, 500, 24).setDecimalPrecision(0);
    onlyWhen("on " + n + "&pen " + n + "&along " + n + "&picksColour " + n);
    toolSlider("blendOver", "blend  (0: at once)", 0, 1, 1);
    onlyWhen("on " + n + "&pen " + n + "&along " + n + "&picksColour " + n);
  }

  Slider toolSlider(String name, String caption, float lo, float hi, float value) {
    Slider s = slider(curTool + "_" + name, caption, lo, hi, value);
    onlyWhen("on " + curTool);
    return s;
  }

  void toolModRow(String name, int by, float amount, boolean invert) {
    modRow(curTool + "_" + name, by, amount, invert);
    onlyWhen("on " + curTool);
  }

  // a setup box: a section whose title is clicked (see mouseReleased). Returns its section
  int setupBox(String title) {
    boxTitle = header(title);
    for (int k = 0; k < S_COUNT; k++) if (boxNames[k] == null) { boxNames[k] = title; break; }
    cur.dx.set(0, 20);                   // room for the square before it (drawn in draw())
    return sections - 1;
  }

  // where setup box k's rows start in column 1 (k = S_COUNT: where the last one ends), and where
  // the rows only shown while it's open start
  void setupStart(int k) {
    boxRowFrom[k] = columns.get(columns.size() - 1).size();
  }
  void setupContent(int k) {
    boxContentFrom[k] = columns.get(columns.size() - 1).size();
  }

  // SETUP 1's list: the pictures with maps, then opening a photo of your own
  String[] sourceItems() {
    String[] items = java.util.Arrays.copyOf(faces, faces.length + 1);
    items[faces.length] = OPEN_PICTURE;
    return items;
  }

  // (from the painter) the pictures have changed - a new one has its maps. i: the one to choose
  void newSources(int i) {
    sourceWanted = i;
    sourcesChanged = true;
    layoutWanted = true;
  }

  // Tab: this window to the front, or (Tab in this window) the painting's
  void toFront() {
    final java.awt.Frame f = ((processing.awt.PSurfaceAWT.SmoothCanvas) getSurface().getNative()).getFrame();
    java.awt.EventQueue.invokeLater(new Runnable() {
      public void run() {
        f.setState(java.awt.Frame.NORMAL);
        f.setAlwaysOnTop(true);
        f.toFront();
        f.requestFocus();
        f.setAlwaysOnTop(false);
      }
    });
  }

  // (the painting's window has to bring itself forward, on its own thread). The space bar pauses
  // and carries on, as PAUSE does - here as in the painting's window
  public void keyPressed() {
    if (key == TAB) command("front");
    else if (key == ' ') command("pause");
  }

  // the line under a setup box's title, set in draw(). It's hidden while the box's list is open -
  // the list covers it, and it would take the list's clicks
  Textlabel boxText(String list) {
    row(24);
    Textlabel t = cp5.addTextlabel("text " + sections).setText("").setColorValue(dark);
    put(t, -4, 0, list.equals("") ? "" : "shut " + list);
    return t;
  }

  // a setup box's list: no bar of its own - clicking the box opens it, over the box's other rows
  void setupList(String name, String[] items) {
    ScrollableList l = cp5.addScrollableList(name).setSize(colW - 30, 20 * items.length)
      .setBarHeight(0).setItemHeight(20).addItems(java.util.Arrays.asList(items)).setType(ScrollableList.DROPDOWN);
    l.setBarVisible(false);
    // picking an item marks the box done - even the one already chosen, which sends no event
    l.addCallback(new CallbackListener() {
      public void controlEvent(CallbackEvent e) {
        if (e.getAction() != ControlP5.ACTION_RELEASE) return;
        sourceDone = true;
        picked = (ScrollableList) e.getController();   // closed in draw(), after controlP5 has used the click
      }
    });
    l.setValue(0);
    l.close();
    register(name, l);
    lists.add(l);
    // only there while it's open: closed, controlP5 still counts clicks on the space it would cover
    put(l, -4, -2, "open " + name);
  }

  // a slider in the masses box, shown while it's open
  Slider massSlider(String name, String caption, float lo, float hi, float value) {
    Slider s = slider(name, caption, lo, hi, value);
    onlyWhen("massesOpen");
    return s;
  }

  // a section's title - it starts a new section, with its own colour block
  Textlabel header(String text) {
    sections++;
    row(34);
    Textlabel t = cp5.addTextlabel("header " + text).setText(text).setColorValue(color(20));
    put(t, -4, 12);
    return t;
  }

  int labels = 0;
  void label(String text, float dx) {
    Textlabel t = cp5.addTextlabel("label " + labels++).setText(text).setColorValue(dark);
    put(t, dx - 4, 2);
  }

  // a slider on a row of its own
  Slider slider(String name, String caption, float lo, float hi, float value) {
    row(22);
    return sliderAt(name, caption, lo, hi, value, 0, 0, 170);
  }

  // a slider in the current row
  Slider sliderAt(String name, String caption, float lo, float hi, float value, float dx, float dy, int w) {
    Slider s = cp5.addSlider(name).setSize(w, 16).setRange(lo, hi).setValue(value);
    s.setCaptionLabel(caption);
    register(name, s);
    put(s, dx, dy);
    return s;
  }

  // the "by" row under a slider: which map turns it up and down, how much, and which way.
  // "amount" and "invert" only show once a map is chosen
  void modRow(String name, int by, float amount, boolean invert) {
    row(28);
    label("by", 12);
    list(name + "_by", mapNames, by, 34, 110);
    Slider a = cp5.addSlider(name + "_amt").setSize(50, 16).setRange(0, 1).setValue(amount);
    a.setCaptionLabel("amount");
    register(name + "_amt", a);
    put(a, 150, 0, "map " + name);
    toggle(name + "_inv", "invert", invert, 254);
    cur.itemWhen.set(cur.itemWhen.size() - 1, "map " + name);
  }

  void list(String name, String[] items, int chosen, float dx, float w) {
    ScrollableList l = new ClickList(cp5, name).setSize((int) w, 20 * (items.length + 1))
      .setBarHeight(18).setItemHeight(18).addItems(java.util.Arrays.asList(items)).setType(ScrollableList.DROPDOWN);
    l.setValue(chosen);
    l.close();
    register(name, l);
    lists.add(l);
    put(l, dx, 0);
  }

  void toggle(String name, String caption, boolean on, float dx) {
    Toggle t = cp5.addToggle(name).setSize(16, 16).setValue(on);
    t.setCaptionLabel(caption);
    t.getCaptionLabel().align(ControlP5.RIGHT_OUTSIDE, ControlP5.CENTER).setPaddingX(6);
    register(name, t);
    put(t, dx, 0);
  }

  // radio buttons on a row of their own, perRow to a line
  void radio(String name, String[] items, int perRow, int chosen) {
    row(ceil(items.length / (float) perRow) * 22 + 6);
    RadioButton r = cp5.addRadioButton(name).setSize(16, 16).setItemsPerRow(perRow)
      .setSpacingColumn(colW / perRow - 30).setSpacingRow(6);
    for (int i = 0; i < items.length; i++) {
      r.addItem(name + " " + i, i);
      r.getItem(i).setCaptionLabel(items[i]);
    }
    if (chosen >= 0) r.activate(chosen);
    else r.deactivateAll();           // none
    r.setNoneSelectedAllowed(false);
    register(name, r);
    put(r, 0, 0);
  }

  // one of APPLY's choices: a click on it may close the box (see mouseReleased)
  void closesApply(String name) {
    for (Toggle t : ((RadioButton) all.get(name)).getItems()) {
      // (a callback: the one it already has sends no event)
      t.addCallback(new CallbackListener() {
        public void controlEvent(CallbackEvent e) {
          if (e.getAction() == ControlP5.ACTION_PRESS && !((Toggle) e.getController()).isLock()) layerClicked = true;
        }
      });
    }
  }

  // radio buttons in the current row, at dx, spaced `step` apart (for short items like "1" "2" "3").
  // chosen -1: none is, until one's clicked
  void radioAt(String name, String[] items, int chosen, float dx, int step) {
    RadioButton r = cp5.addRadioButton(name).setSize(16, 16).setItemsPerRow(items.length)
      .setSpacingColumn(step - 16);
    for (int i = 0; i < items.length; i++) {
      r.addItem(name + " " + i, i);
      r.getItem(i).setCaptionLabel(items[i]);
    }
    if (chosen >= 0) r.activate(chosen);
    else r.deactivateAll();           // none
    r.setNoneSelectedAllowed(false);
    register(name, r);
    put(r, dx, 2);
  }

  // a layer box's title: a shorter header row than header()'s, with the tool last used on it (and
  // which kind: "FILL  watercolour") on the left and its name on the right. Returns its section
  int layerHeader(String text, int i) {
    sections++;
    row(26);
    layerTitleRow[i] = cur;
    layerToolText[i] = cp5.addTextlabel("last tool " + i).setText("").setColorValue(color(20));
    put(layerToolText[i], -4, 8);
    Textlabel t = cp5.addTextlabel("header " + text).setText(text).setColorValue(color(20));
    put(t, LAYER_RIGHT - textWidth(text), 8);
    return sections - 1;
  }

  // the right edge of a layer box, from where its rows start
  final float LAYER_RIGHT = 310;

  // each layer box's title line: the tool last used on it, and its kind
  void updateLayerTitles() {
    for (int i = 0; i < LAYERS; i++) {
      int k = layerTool[i];
      String kind = layerToolKind[i];
      String tool = k >= 0 && k < toolTitles.length ? toolTitles[k] + (kind == null || kind.equals("") ? "" : "  " + kind) : "";
      if (tool.equals(layerTitleShown[i])) continue;
      layerTitleShown[i] = tool;
      layerToolText[i].setText(tool);
    }
  }

  // one of a layer box's small sliders, its caption above it
  Slider boxSlider(String name, String caption, float lo, float hi, float value, float dx) {
    Slider s = sliderAt(name, caption, lo, hi, value, dx, 14, 70);
    s.getCaptionLabel().align(ControlP5.LEFT, ControlP5.TOP_OUTSIDE).setPaddingX(0);
    return s;
  }

  // a colour: its name, then red, green and blue sliders over a strip of the colour
  // a range slider: two handles, a low and a high limit (the painter reads name_lo and name_hi)
  void range(String name, String caption, float lo, float hi, float low, float high) {
    row(22);
    rangeAt(name, caption, lo, hi, low, high, 0, 0, 170);
  }

  // ... in the current row
  void rangeAt(String name, String caption, float lo, float hi, float low, float high, float dx, float dy, int w) {
    Range r = cp5.addRange(name).setSize(w, 16).setRange(lo, hi);
    r.setDecimalPrecision(0);       // first, so the handles' numbers are whole too
    r.setRangeValues(low, high);
    r.setCaptionLabel(caption);
    register(name, r);
    put(r, dx, dy);
  }

  void colourPicker(String name, String caption, int c) {
    row(84);
    label(caption, 0);
    ColorPicker p = cp5.addColorPicker(name).setColorValue(c | 0xFF000000);
    cp5.getController(name + "-alpha").hide();     // always solid
    register(name, p);
    put(p, 0, 20);
  }

  // a pull-down list that takes a click even if the mouse moves a little while the button's down -
  // controlP5's own counts that as a drag, and does nothing (and drags the items up and down: the
  // wheel still scrolls them)
  final int DOUBLE_CLICK_MS = 400;
  class ClickList extends ScrollableList {
    ClickList(ControlP5 c, String name) {
      super(c, name);
    }
    int toggledAt = -1000;
    @Override protected void onRelease() {
      isDragged = false;
      // (the second click of a double-click on its bar would shut it straight away again)
      boolean onBar = getPointer().y() >= 0 && getPointer().y() <= barHeight;
      if (onBar && millis() - toggledAt < DOUBLE_CLICK_MS) return;
      if (onBar) toggledAt = millis();
      super.onRelease();
    }
    @Override protected void onDrag() {
    }
  }

  // ---------------------------------------------------- WIZARD: column 2's steps

  // step k's box: its name, then a pull-down list. Kept out of `all` (not nudged or locked with the rest)
  void wzList(int k, String caption, String[] items, String when) {
    sections++;
    wzSection[k] = sections - 1;
    row(34);
    cur.group = min(k, WZ_GROUPS - 1);     // (COLOUR FROM and CARRYING are both COLOUR's)
    label(caption, 0);
    cur.dy.set(0, 10);
    ScrollableList l = new ClickList(cp5, WZ[k]).setSize(210 + STEP_INDENT, 22 + 20 * items.length)
      .setBarHeight(22).setItemHeight(20).addItems(java.util.Arrays.asList(items)).setType(ScrollableList.DROPDOWN);
    l.setCaptionLabel(wzNone[k]);
    l.close();
    lists.add(l);
    put(l, 106, 6);
    onlyWhen(when);
    wzLists[k] = l;
    wzItems[k] = items;
  }

  // RUN, PAUSE or SAVE pressed - here or in RUN's own window (the RunWindow tab)
  void runPressed(String n) {
    if (n.equals("saveNow")) {
      command("save");
      return;
    }
    String c = n.equals("pauseRun") ? "pause" : isRunning || runWaiting ? "stop" : "run";
    if (c.equals("stop") && !stopConfirmed()) return;
    // while picking on a map: the picking ends, and it's done once the painting's back (see draw())
    if (picking != PICK_NONE && value("showWhat") == pickMapShown) {
      picking = PICK_NONE;
      afterPicking = c;
    }
    else command(c);
  }

  // STOP: "are you sure?" - yes or no, over the RUN window (on Swing's thread, and waited for)
  boolean stopConfirmed() {
    final boolean[] yes = { false };
    Runnable ask = new Runnable() {
      public void run() {
        java.awt.Component over = runWindow != null ? runWindow.win : null;
        yes[0] = javax.swing.JOptionPane.showConfirmDialog(over, "Stop the painting?", "Are you sure?",
          javax.swing.JOptionPane.YES_NO_OPTION, javax.swing.JOptionPane.QUESTION_MESSAGE) == javax.swing.JOptionPane.YES_OPTION;
      }
    };
    if (javax.swing.SwingUtilities.isEventDispatchThread()) ask.run();
    else {
      try {
        javax.swing.SwingUtilities.invokeAndWait(ask);
      } catch (Exception e) {
        return false;
      }
    }
    return yes[0];
  }

  // whether a tool is switched on
  boolean toolOn() {
    for (String t : TOOLS) if (value(t + "_on") > 0.5) return true;
    return false;
  }

  // radio buttons `name` set to item i (if the tool has them)
  void setChoice(String name, int i) {
    ControllerInterface c = all.get(name);
    if (c instanceof RadioButton && i >= 0) ((RadioButton) c).activate(i);
  }

  // a step's list picked from: the chosen tool's setting it stands for set. A new tool takes the layer
  // and area already chosen (they come first)
  void wizardEvent(String n, int i) {
    if (wzSyncing || i < 0) return;
    if (n.equals("wz_tool")) {
      String t = TOOLS[i];
      int layer = (int) value(editing + "_layer"), area = (int) value(editing + "_inArea");
      setChoice(t + "_layer", layer);
      if (area >= 0 && (!areaSite(area) || t.equals("splat"))) {
        // (and which side of it, and whether it's clipped: APPLY shows them before there's a tool)
        setChoice(t + "_areaSide", (int) value(editing + "_areaSide"));
        all.get(t + "_areaClip").setValue(value(editing + "_areaClip"));
        setChoice(t + "_inArea", area);
      }
      editing = t;
      for (String o : TOOLS) if (!o.equals(t) && value(o + "_on") > 0.5) all.get(o + "_on").setValue(0);
      if (value(t + "_on") < 0.5) all.get(t + "_on").setValue(1);
      if (areaPatches()) picking = PICK_AREA;
      else if (picking == PICK_AREA) picking = PICK_NONE;
    }
    else if (n.equals("wz_layer")) setChoice(editing + "_layer", i);
    else if (n.equals("wz_area")) {
      int a = AREA_ORDER[i];
      if (areaSite(a) && !editing.equals("splat")) {
        wzShown[1] = -2;                 // (not this tool's: the list goes back to its own)
        return;
      }
      setChoice(editing + "_inArea", a);
      // (as a click on IN AREA's buttons: Masses, Tris ... are picked straight away)
      if (areaPatches()) picking = PICK_AREA;
      else if (picking == PICK_AREA) picking = PICK_NONE;
    }
    else if (n.equals("wz_start")) setChoice(editing + "_startAt", i);
    else if (n.equals("wz_pickup")) setChoice(editing + "_pickup", i);
    else if (n.equals("wz_carry")) setChoice(editing + "_carry", i);
    wzShown[java.util.Arrays.asList(WZ).indexOf(n)] = i;
  }

  // each frame: the lists show the chosen tool's settings (they can change by loading, too); greyed out
  // with the rest. An open one is drawn over the others, which can't be clicked through it
  void wizardSync() {
    int area = (int) value(editing + "_inArea");
    int[] now = {
      (int) value(editing + "_layer"),
      area < 0 ? -1 : indexIn(AREA_ORDER, area),
      toolOn() ? toolIndex() : -1,
      all.get(editing + "_startAt") == null ? -1 : (int) value(editing + "_startAt"),
      all.get(editing + "_pickup") == null ? -1 : (int) value(editing + "_pickup"),
      all.get(editing + "_carry") == null ? -1 : (int) value(editing + "_carry") };
    wzSyncing = true;
    int open = -1;
    for (int k = 0; k < WZ.length; k++) {
      ScrollableList l = wzLists[k];
      if (l.isOpen()) open = k;
      if (now[k] == wzShown[k]) continue;
      wzShown[k] = now[k];
      if (now[k] >= 0 && now[k] < wzItems[k].length) {
        l.setValue(now[k]);
        l.setCaptionLabel(wzItems[k][now[k]]);
      } else l.setCaptionLabel(wzNone[k]);
    }
    wzSyncing = false;
    if ((open >= 0) != wzWasOpen && open >= 0) wzLists[open].bringToFront();
    wzWasOpen = open >= 0;
    for (int k = 0; k < WZ.length; k++) wzLists[k].setLock(gated || open >= 0 && open != k);
  }

  int indexIn(int[] a, int x) {
    for (int i = 0; i < a.length; i++) if (a[i] == x) return i;
    return -1;
  }

  // a small up or down button in VIEW's LAYERS list
  void moveButton(String name, String caption, float dx, float dy) {
    Button b = cp5.addButton(name).setSize(22, 16);
    b.setCaptionLabel(caption);
    put(b, dx, dy);
  }

  Button button(String name, String caption, float dx, int w) {
    Button b = cp5.addButton(name).setSize(w, 26);
    b.setCaptionLabel(caption);
    buttons.put(name, b);
    if (inSetup) setupGroup.add(name);
    put(b, dx, 0);
    return b;
  }
}
