// Studio: painter2DA worked from outside - by The Seven's painters (../../The Seven). They put a
// request in studio/requests (a JSON file, written under another name and then renamed, so it's never
// read half written); it's done here, one at a time, between frames, and the answer goes in
// studio/results under the request's id: <id>.json, and for the ones that paint <id>.png, the canvas.
// While painter2DA runs it writes studio/alive.json every couple of seconds, so they can tell it's there.
// With no studio folder none of this happens.
//
// The requests ("action"):
//   describe   every control on the panel: its name, caption, kind, range or items, and value - what a
//              painter can set (the Gui tab makes them)
//   picture    "photo": a photo's path. Its maps are made first if it hasn't any (a couple of minutes);
//              answered once it's loaded and its masses are made, with SETUP marked done
//   pass       "tool" (one of TOOLS), "settings" {control name: value}, "frames" (how many to paint for,
//              at most - it stops sooner if the tool finishes its pass). The tool's the only one on.
//              Answered with the canvas, and any settings it couldn't set
//   clear      every layer back to empty (or "layers": [the ones to clear])
//   snapshot   the canvas as it is
//   command    "command": one of the panel's own commands (the handle() list: "layMasses", "copyMap" ...)
// A value is a number (a slider, a radio's or list's item, a toggle's 0 or 1), true / false, [lo, hi]
// for a range, or "#rrggbb" for a colour.
// Two more settings, for COLOUR's accent wheel (dragged on the panel, not a control): "accentHue" [from,
// to] in degrees, clockwise from red (to may be less than from: the range goes round past red), and
// "accentSat" [low, high] in %. With "accentBri" (a control) they make the accent colours - so a narrow
// range and pickup "random (accent ranges)" paints in a colour of the painter's own choosing.

String studioFolder = "../../The Seven/studio";
java.io.File studioDir;               // (null: no studio)
JSONObject studioJob;                 // the request being done
String studioStage = "";              // ... where it's got to
int studioFrom, studioFrames;         // (a pass) the frame it started on, and how many it may have
int studioLastLook = -1000, studioLastAlive = -1000;
JSONArray studioUnset;                // (a pass) the settings it couldn't make

// once a frame, at the end of draw()
void studio() {
  if (studioDir == null) {
    if (frameCount % 120 != 1) return;
    java.io.File d = new java.io.File(sketchPath(studioFolder));
    if (!d.isDirectory()) return;
    try {
      studioDir = d.getCanonicalFile();
    } catch (Exception e) {
      return;
    }
    new java.io.File(studioDir, "requests").mkdirs();
    new java.io.File(studioDir, "results").mkdirs();
    println("studio: taking requests from " + studioDir);
  }
  if (millis() - studioLastAlive > 2000) {
    studioLastAlive = millis();
    JSONObject a = new JSONObject();
    a.setLong("time", System.currentTimeMillis());
    a.setString("picture", faceName == null ? "" : faceName);
    a.setString("doing", studioJob == null ? "" : studioJob.getString("id", ""));
    a.setBoolean("mapMaking", mapMaking);
    studioWrite("alive.json", a);
  }
  if (studioJob == null) {
    if (millis() - studioLastLook < 500) return;
    studioLastLook = millis();
    studioJob = studioNext();
    if (studioJob == null) return;
    studioStage = "start";
    println("studio: " + studioJob.getString("action", "?") + "  " + studioJob.getString("id", ""));
  }
  try {
    studioWork();
  } catch (Exception e) {
    e.printStackTrace();
    studioAnswer(false, "painter2DA failed on it: " + e);
  }
}

// the oldest request waiting, taken out of the folder (null: none)
JSONObject studioNext() {
  java.io.File[] fs = new java.io.File(studioDir, "requests").listFiles();
  if (fs == null) return null;
  java.io.File first = null;
  for (java.io.File f : fs)
    if (f.getName().endsWith(".json") && (first == null || f.getName().compareTo(first.getName()) < 0)) first = f;
  if (first == null) return null;
  JSONObject j = null;
  try {
    j = loadJSONObject(first.getPath());
  } catch (Exception e) {
    println("studio: couldn't read " + first.getName() + ": " + e);
  }
  first.delete();
  if (j == null) return null;
  if (!j.hasKey("id")) j.setString("id", first.getName().replace(".json", ""));
  return j;
}

void studioWork() {
  JSONObject j = studioJob;
  String action = j.getString("action", "");
  if (action.equals("describe")) {
    JSONObject r = new JSONObject();
    r.setJSONArray("controls", studioControls());
    JSONArray ts = new JSONArray();
    for (String t : TOOLS) ts.append(t);
    r.setJSONArray("tools", ts);
    studioAnswer(true, "", r);
  } else if (action.equals("picture")) studioPicture(j);
  else if (action.equals("pass")) studioPass(j);
  else if (action.equals("clear")) {
    if (canvas == null) {
      studioAnswer(false, "no picture loaded");
      return;
    }
    JSONArray ls = j.hasKey("layers") ? j.getJSONArray("layers") : null;
    for (int i = 0; i < LAYERS; i++) {
      boolean it = ls == null;
      if (ls != null) for (int k = 0; k < ls.size(); k++) it |= ls.getInt(k) == i;
      if (it) clearLayer(i);
    }
    composite();
    studioAnswer(true, "", null, true);
  } else if (action.equals("snapshot")) studioAnswer(canvas != null, canvas == null ? "no picture loaded" : "", null, true);
  else if (action.equals("command")) {
    command(j.getString("command", ""));
    studioAnswer(true, "");
  } else studioAnswer(false, "no such action: " + action);
}

// load a photo (its maps made first if need be), and wait till it's ready to paint on
void studioPicture(JSONObject j) {
  java.io.File f = new java.io.File(j.getString("photo", ""));
  String name = f.getName();
  if (name.lastIndexOf('.') > 0) name = name.substring(0, name.lastIndexOf('.'));
  if (studioStage.equals("start")) {
    if (isRunning) command("stop");
    if (!hasMaps(name) && !f.isFile()) {
      studioAnswer(false, "no such photo: " + f);
      return;
    }
    if (name.equals(faceName)) studioStage = "loaded";
    else {
      pictureChosen(f);
      studioStage = "loading";
    }
    studioFrom = frameCount;
    return;
  }
  if (studioStage.equals("loading")) {
    if (!mapMaking && !name.equals(faceName) && mapStatus.startsWith("the map maker failed")) {
      studioAnswer(false, mapStatus);
      return;
    }
    if (name.equals(faceName)) studioStage = "loaded";
    return;
  }
  // its masses (and mesh) made; then SETUP's done, so nothing's greyed out or waiting on it - and
  // then the canvas is made (layersReady, in draw())
  if (studioStage.equals("loaded")) {
    if (massesPending()) return;
    panel.sourceDone = panel.massesDone = panel.meshDone = panel.outlineDone = panel.paletteDone = panel.fieldDone = true;
    studioStage = "canvas";
    return;
  }
  if (canvas == null) return;
  JSONObject r = new JSONObject();
  r.setString("picture", faceName);
  r.setInt("width", photo.width);
  r.setInt("height", photo.height);
  studioAnswer(true, "", r, true);
}

// one tool, set as asked, painting till it's done or the frames are up
void studioPass(JSONObject j) {
  if (studioStage.equals("start")) {
    if (canvas == null) {
      studioAnswer(false, "no picture loaded");
      return;
    }
    String tool = j.getString("tool", "");
    if (!java.util.Arrays.asList(TOOLS).contains(tool)) {
      studioAnswer(false, "no such tool: " + tool);
      return;
    }
    if (isRunning) command("stop");
    for (String t : TOOLS) if (!t.equals(tool) && panel.value(t + "_on") > 0.5) panel.all.get(t + "_on").setValue(0);
    studioUnset = new JSONArray();
    studioSet("showWhat", 0);          // (the painting showing, not a map: nothing runs while one is)
    JSONObject s = j.hasKey("settings") ? j.getJSONObject("settings") : new JSONObject();
    for (Object k : s.keys()) {
      String n = (String) k;
      String why = studioSet(n, s.get(n));
      if (why != null) studioUnset.append(n + ": " + why);
    }
    panel.all.get(tool + "_on").setValue(1);
    panel.editing = tool;
    panel.layoutWanted = true;
    studioFrames = max(1, j.getInt("frames", 300));
    studioStage = "settle";
    studioFrom = frameCount;
    return;
  }
  // (a few frames for the panel to take the settings - and for "stop" to be done - before RUN)
  if (studioStage.equals("settle")) {
    if (frameCount - studioFrom < 3) return;
    studioRun();
    studioStage = "painting";
    studioFrom = frameCount;
    return;
  }
  boolean done = frameCount - studioFrom >= studioFrames || (isRunning && isPaused && passFinished);
  if (!done || frameCount - studioFrom < 2) return;
  command("stop");
  JSONObject r = new JSONObject();
  r.setInt("frames", frameCount - studioFrom);
  r.setBoolean("finished", passFinished);
  r.setInt("marks", markCount);
  r.setJSONArray("notSet", studioUnset);
  studioAnswer(true, "", r, true);
}

// RUN, but keeping what's on the layers (RUN clears them once anything's been painted): the tools
// start again, the painting goes on
void studioRun() {
  runSeed = (int) random(1000000);
  randomSeed(runSeed);
  noiseSeed(runSeed);
  layersReady();
  resetTools();
  isPaused = false;
  passFinished = false;
  isRunning = true;
}

// set panel control n to v; null if it was, else why not
String studioSet(String n, Object v) {
  if (n.equals("accentHue") || n.equals("accentSat")) {
    try {
      JSONArray a = (JSONArray) v;
      float lo = a.getFloat(0), hi = a.getFloat(1);
      if (n.equals("accentHue")) {
        lo = ((lo % 360) + 360) % 360;
        hi = ((hi % 360) + 360) % 360;
        if (hi < lo) hi += 360;
        panel.accentFrom = lo;
        panel.accentSpan = hi - lo;
      } else {
        panel.accentIn = constrain(min(lo, hi), 0, 100);
        panel.accentOut = constrain(max(lo, hi), 0, 100);
      }
    } catch (Exception e) {
      return "couldn't take " + v + " (" + e.getClass().getSimpleName() + ")";
    }
    return null;
  }
  controlP5.ControllerInterface c = panel.all.get(n);
  if (c == null) return "no such control";
  try {
    if (c instanceof controlP5.Range) {
      JSONArray a = (JSONArray) v;
      ((controlP5.Range) c).setRangeValues(a.getFloat(0), a.getFloat(1));
    } else if (c instanceof controlP5.ColorPicker) {
      ((controlP5.ColorPicker) c).setColorValue(unhex("FF" + ((String) v).replace("#", "")));
    } else {
      float x = v instanceof Boolean ? ((Boolean) v ? 1 : 0) : ((Number) v).floatValue();
      if (c instanceof controlP5.RadioButton) ((controlP5.RadioButton) c).activate((int) x);
      else c.setValue(x);
    }
  } catch (Exception e) {
    return "couldn't take " + v + " (" + e.getClass().getSimpleName() + ")";
  }
  return null;
}

// every control a painter can set: what it is, what it's called on the panel, and what it can be
JSONArray studioControls() {
  JSONArray all = new JSONArray();
  java.util.ArrayList<String> names = new java.util.ArrayList<String>(panel.all.keySet());
  java.util.Collections.sort(names);
  for (String n : names) {
    controlP5.ControllerInterface c = panel.all.get(n);
    JSONObject o = new JSONObject();
    o.setString("name", n);
    if (c instanceof controlP5.Slider) {
      controlP5.Slider s = (controlP5.Slider) c;
      o.setString("kind", "slider");
      o.setString("caption", s.getCaptionLabel().getText());
      o.setFloat("min", s.getMin());
      o.setFloat("max", s.getMax());
      o.setFloat("value", s.getValue());
    } else if (c instanceof controlP5.Range) {
      controlP5.Range s = (controlP5.Range) c;
      o.setString("kind", "range");
      o.setString("caption", s.getCaptionLabel().getText());
      o.setFloat("min", s.getMin());
      o.setFloat("max", s.getMax());
      o.setFloat("low", s.getLowValue());
      o.setFloat("high", s.getHighValue());
    } else if (c instanceof controlP5.Toggle) {
      o.setString("kind", "toggle");
      o.setString("caption", ((controlP5.Toggle) c).getCaptionLabel().getText());
      o.setFloat("value", c.getValue());
    } else if (c instanceof controlP5.RadioButton) {
      o.setString("kind", "choice");
      JSONArray items = new JSONArray();
      for (controlP5.Toggle t : ((controlP5.RadioButton) c).getItems()) items.append(t.getCaptionLabel().getText());
      o.setJSONArray("items", items);
      o.setFloat("value", c.getValue());
    } else if (c instanceof controlP5.ScrollableList) {
      o.setString("kind", "choice");
      JSONArray items = new JSONArray();
      for (Object it : ((controlP5.ScrollableList) c).getItems()) items.append(String.valueOf(((java.util.Map) it).get("name")));
      o.setJSONArray("items", items);
      o.setFloat("value", c.getValue());
    } else if (c instanceof controlP5.ColorPicker) {
      o.setString("kind", "colour");
      o.setString("value", "#" + hex(((controlP5.ColorPicker) c).getColorValue(), 6));
    } else continue;           // (buttons and labels: nothing to set)
    all.append(o);
  }
  // the accent wheel's hue and saturation ranges (not controls: studioSet)
  String[][] wheel = { { "accentHue", "accent hues  (degrees from red, clockwise)", "0", "360" },
                       { "accentSat", "accent saturations  (%)", "0", "100" } };
  float[][] now = { { panel.accentFrom, panel.accentFrom + panel.accentSpan }, { panel.accentIn, panel.accentOut } };
  for (int k = 0; k < 2; k++) {
    JSONObject o = new JSONObject();
    o.setString("name", wheel[k][0]);
    o.setString("kind", "range");
    o.setString("caption", wheel[k][1]);
    o.setFloat("min", float(wheel[k][2]));
    o.setFloat("max", float(wheel[k][3]));
    o.setFloat("low", now[k][0]);
    o.setFloat("high", now[k][1]);
    all.append(o);
  }
  return all;
}

void studioAnswer(boolean ok, String error) {
  studioAnswer(ok, error, null, false);
}

void studioAnswer(boolean ok, String error, JSONObject r) {
  studioAnswer(ok, error, r, false);
}

// the answer to the request being done: <id>.json, and the canvas as <id>.png if `picture` (written
// first, so it's there once the answer is)
void studioAnswer(boolean ok, String error, JSONObject r, boolean picture) {
  String id = studioJob.getString("id", "x");
  if (r == null) r = new JSONObject();
  r.setString("id", id);
  r.setString("action", studioJob.getString("action", ""));
  r.setBoolean("ok", ok);
  if (!ok) r.setString("error", error);
  if (picture && canvas != null) {
    composite();
    String png = new java.io.File(studioDir, "results/" + id + ".png").getPath();
    canvas.save(png);
    r.setString("image", png.replace('\\', '/'));
  }
  studioWrite("results/" + id + ".json", r);
  if (!ok) println("studio: " + id + " - " + error);
  studioJob = null;
  studioStage = "";
}

// (written under another name, then renamed: never read half written)
void studioWrite(String name, JSONObject j) {
  java.io.File to = new java.io.File(studioDir, name), tmp = new java.io.File(studioDir, name + ".tmp");
  saveJSONObject(j, tmp.getPath());
  to.delete();
  tmp.renameTo(to);
}
