# Charts and map display

The map is Apple Maps with the search plan drawn on top. You choose the base map, add
electronic navigational charts (ENC), online or imported, and choose which plan elements
and environmental data are drawn.

> Not for navigation. The charts are for planning only.

## Map Options

The **Map Options** section of the sidebar controls what is drawn. These are app settings:
they apply to every scenario and are remembered between sessions.

| Switch | Default | Shows |
|---|---|---|
| **Targets** | On | Search object LKPs, with their drift tracks, datums and Monte Carlo clouds. |
| **Drift tracks** | On | Drift tracks, error circles, datums and Monte Carlo clouds. |
| **Error circle each step** | Off | Error circles along the drift track (up to about two dozen), not only at the datum. |
| **Search patterns** | On | SRU patterns, tracks, CSPs, transit legs and recorded searches. |
| **Searched swath** | Off | A band the corrected sweep width W wide along each visible SRU's track and each included recorded search, shaded in the SRU's colour. Available while **Search patterns** is on. |
| **Markers** | On | Markers. |
| **Search polygon** | On | The search polygon and its points. |
| **Waypoints** | On | The track line's waypoints. |
| **Wind observations** | On | Wind station arrows. |
| **Current observations** | On | Current station arrows. |
| **Animate wind** | On | Moving wind streaks. |
| **Animate currents** | On | Moving current streaks. |
| **Imported ENC charts** | On | Chart cells imported in the Charts manager. |
| **Soundings** | On | Depth soundings on imported charts. |
| **NOAA ENC (online)** | Off | NOAA's online chart display (US waters). |
| **CHS ENC (online)** | Off | The Canadian Hydrographic Service's online chart display (Canadian waters). |
| **Base map** | Standard | **Standard**, **Muted**, **Satellite** or **Hybrid**. |

**Muted** is a pale street map that lets the plan stand out. **Satellite** and **Hybrid**
(satellite with labels) help with coastlines and harbours. The map follows the iPad's light
or dark appearance.

The Monte Carlo display (particles, probability map, convex hull) is set in the
**Monte Carlo** manager (see [Drift and search area](11-drift-and-search-area.md)).

## What the plan looks like

| Element | Drawing |
|---|---|
| Search object LKP | Filled circle with a plus, in the object's colour (grey when deactivated). |
| CANSARP drift track | Solid up to the datum time (heavier for the datum track), faint and dashed for the rest of the timeline. A reverse drift is dashed. The thin tracks are the divergence particles. |
| Datum | Dot in a circle, with its error circle (radius E) lightly filled. A warning triangle when the datum has gone aground. |
| Monte Carlo cloud | Particles in the object's colour, fading as searches lower their probability; dashed convex hull; a ringed centroid. |
| Probability map | Heat-coloured cells (blue to red) for all search objects; the 50 % area outlined solid and the 90 % area dashed. |
| Search pattern | Dashed outline lightly filled in the SRU's colour, the track solid, a chequered flag at the CSP; house and arrow symbols at the start and recovery points with dashed transit legs. With a search start, a dot shows the SRU on its track at the clock time. |
| Recorded search | Dotted track in the SRU's colour; a ringed tick on the track at the clock time. |
| Searched swath | With **Searched swath** on, a translucent band W wide along each track in the SRU's colour; overlapping passes don't darken it. |
| Search polygon | Purple dashed outline with numbered points P1, P2… |
| Waypoints | Teal squares labelled WP1, WP2… |
| Rulers | Black dashed lines and circles. |

## Wind and current on the map

### Station arrows

Each wind or current station shows one arrow with its value at the scenario clock,
interpolated between the station's observations.

| | Wind | Current |
|---|---|---|
| Colour | Indigo | Cyan |
| Shape | Thin shaft, open head, ring at the station | Thick solid arrow with a white outline |
| Points | Downwind (the way the wind blows) | The way the current sets |
| Length | 6 points per knot | 60 points per knot |
| Label | Speed, kn | Speed, kn |

Arrows are between 14 and 150 points long. An arrow is grey when the station is turned off
or the clock is beyond its time range from its record (open data: an hour). Drag a
hand-entered station's arrow to move the whole station. The current streaks follow the
drift's order of precedence (measured, then model, then subjective currents). Arrows keep their true direction when you rotate the map.
Tap an arrow to open the station in the Wind or Currents manager.

### Animated streaks

**Animate wind** and **Animate currents** draw moving streaks of the wind and current
fields the drift models use at the clock time, in the style of weather apps:

- Wind streaks are thin and dark on the standard map, white on satellite imagery or in dark
  mode, and dark again over an online chart. Each has a faint contrasting outline.
- Current streaks are thicker and blue, and are kept off land.
- Streaks move at a speed proportional to the flow; currents move about seven times faster
  per knot than wind so that ordinary currents still visibly move.
- They are drawn only near the data, under the pins, and clear of drift tracks and Monte
  Carlo particles. They hide while the map moves and freeze when Reduce Motion is on.

Turn the streaks off when you need a clean picture of the plan.

## Online charts

**NOAA ENC (online)** and **CHS ENC (online)** draw official vector charts with S-52 ECDIS
symbology, rendered by the chart services and delivered as map tiles. They need a network
connection.

| Service | Coverage | Notes |
|---|---|---|
| NOAA ENC Chart Display Service | US waters | |
| CHS ENC Maritime Chart Service | Canadian waters | Contains information licensed under the Open Government Licence – Canada. The service sleeps when unused: the first tiles can take up to a minute to appear. |

The same switches are at the top of the **Charts** manager. Imported cells draw over the
online charts.

Tiles you have viewed are kept on the iPad for two weeks, so areas already seen show again
without downloading (and still show, from the store, if a later download fails). The
**Charts** manager shows the space they use under **Cached online chart tiles**; **Clear
Cached Tiles** deletes them. Tiles already on screen stay until they are next loaded. iOS
may also clear them itself when storage runs low.

## Imported ENC charts (offline)

NOAA ENC cells (IHO S-57) can be stored on the iPad and drawn without a network connection.
Free cells are listed at charts.noaa.gov/ENCs. They are managed in the **Offline ENC (S-57)**
and **Installed cells** sections of the **Charts** manager, which works with or without a
scenario open.

### Getting cells

- **Download by name**: type the 8-character cell name (for example `US5BOSCD`) in the
  **Cell name** field and tap **Download**. The app fetches the cell and its updates from
  NOAA.
- **Import from a file**: tap **Import .000 cell or ENC .zip…** and choose one or more files.
  For a `.000` base cell, the update files (`.001`, `.002`…) in the same folder are imported
  with it. A NOAA ENC `.zip` may hold several cells.

The cells are decoded on the iPad, with their updates applied. A message shows what was
imported, or an error in red. Importing a cell again replaces it, for example with a newer
edition.

### Installed cells

Each cell in the list shows its name and, once decoded, its scale, edition, update number
and number of features ("Decoding…" while it is being read).

- The switch beside a cell shows or hides it.
- Swipe left, or long-press, for **Delete**.
- Long-press for **Zoom to chart**, which fits the map to the cell.

The **Imported ENC charts** switch in Map Options hides all cells at once. The cells are
stored in **On My iPad › OpenSARP › ENC**.

### What is drawn

Imported cells are drawn with a simplified day palette, not full S-52 symbology:

- land and built-up areas;
- depth areas shaded by depth (drying, under 5 m, 5–10 m, 10–20 m, deeper), and dredged
  areas;
- coastline, shoreline, depth contours and navigation lines;
- lights, buoys and beacons (in their charted colours), wrecks, obstructions, rocks and
  landmarks;
- soundings, when **Soundings** is on and the map is zoomed in far enough to read them.

## Differences from CANSARP 5

- BSB raster charts are not supported; NOAA S-57 vector cells, imported or downloaded, and
  the NOAA and CHS online chart services replace them.
- The Chart Editor is replaced by the **Charts** manager.
- The base maps, animated streaks and tile cache are new.
- Display options for model data grids (tidal, sea current, Grand Banks, IML, CMC winds)
  are not available. An imported SLDMB track shows as current station arrows, with no
  track display of its own.
- Map options are app settings, not saved with the scenario.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 15.2;
mostly not in the manual.*
