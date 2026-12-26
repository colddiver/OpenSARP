# The interface

OpenSARP runs full screen on the iPad. The map fills the middle of the screen. The
sidebar is on the left, the manager panel (the inspector) opens on the right, the toolbar
runs along the top and the time slider and status bar along the bottom.

## Starting and closing the app

- On launch the app reopens the scenario you last had open, centred on its search objects.
- If no scenario was open but saved cases exist, the **Load Scenario** sheet opens so you
  can pick one (see [Cases and scenarios](03-cases-and-scenarios.md)). With no saved cases
  you start on an empty map; use **Wizard** or **New Case / Scenario** in the sidebar.
- The map opens on your default saved view (see [Views](05-scenario-settings.md#saved-views-the-view-manager)),
  or on Atlantic Canada if you have none.
- There is no quit or close command. The app saves the open scenario a few seconds after
  each change and again whenever it goes to the background, so you can switch apps or close
  it from the app switcher without losing work.

The title at the top of the map shows the open scenario as `case / scenario`.

## Sidebar

The sidebar has six sections. Hide or show it with the sidebar button in the top-left
corner.

| Section | Contents |
|---|---|
| **Case** | **Wizard**, **New Case / Scenario**, **Load Scenario**, **Save Scenario**, **Close Scenario**. A save error, if any, shows in red below. |
| **Managers** | One row per manager, with the number of objects it holds. Tap a row to open that manager on the right; tap it again to close it. Only **Charts** and **Views** work with no scenario open. |
| **Results** | **Model** in use, **Total POD (CANSARP)**, **POS planned (Monte Carlo)**, **POS of searches done**, and any warnings from the drift calculation. |
| **Map Options** | What the map shows, and the **Base map**. See [Charts and map display](16-charts-and-map-display.md). |
| **Current Forces** | **Water current** and **Add wind current to subjective**. |
| **Wind Forces** | **Wind-driven current** and **Leeway**. |

The force switches turn each drift force on or off for every search object in the
scenario (see [Scenario settings](05-scenario-settings.md#initial-drift-forces)). The light
beside each one shows whether the drift found data for it:

| Light | Meaning |
|---|---|
| Grey | Not used (switched off) |
| Red | No data available |
| Yellow | Data available for part of the drift |
| Green | Data available |

## Managers and the inspector

Each manager is a panel that opens on the right of the map. The panel's name is at
its top; the close button (circled X) closes it.

| Manager | Chapter |
|---|---|
| **Targets** | [Search objects](06-search-objects.md) |
| **SRUs** | [SRUs](12-srus.md), [Search patterns](13-search-patterns.md) |
| **Wind** | [Winds](10-winds.md), [Stations and time series](08-stations-and-time-series.md) |
| **Currents** | [Currents](09-currents.md), [Stations and time series](08-stations-and-time-series.md) |
| **Markers** | [Markers](#markers), below |
| **Search Polygon** | [Drift and search area](11-drift-and-search-area.md) |
| **Waypoints** | [Track lines](07-track-lines.md) |
| **Scenario** | [Scenario settings](05-scenario-settings.md) |
| **Monte Carlo** | [Drift and search area](11-drift-and-search-area.md) |
| **Searches** | [Probability and search effort](14-probability-and-search-effort.md) |
| **Charts** | [Charts and map display](16-charts-and-map-display.md) |
| **Views** | [Scenario settings](05-scenario-settings.md#saved-views-the-view-manager) |
| **Notes** | [Reports and notes](15-reports-and-notes.md) |

Tapping an object on the map also opens its manager with that object selected.

Most managers start with a list. Tap an entry to select it; its details appear below the
list. Swipe left on an entry to delete it. Changes apply as you type, and the drifts are
recalculated straight away; there is no Apply button.

## Toolbar

| Button | Action |
|---|---|
| **Zoom In** / **Zoom Out** | Halve or double the map span. |
| **Center on Targets** | Fit the map to the search objects, drifts, Monte Carlo clouds, search patterns, search polygon and markers. |
| **Go To** | Centre the map on a position (see [Go To](#go-to)). |
| **Rulers** | **Linear Range Ruler** or **Variable Range Ruler** (see [Rulers](#rulers)). |
| **Screen Shot** | Picture of the map, to save or share (see [Reports and notes](15-reports-and-notes.md#screen-shot)). |
| **Print Case** | PDF case report (see [Reports and notes](15-reports-and-notes.md#print-case)). |

With a hardware keyboard, the **Case** menu (hold the Command key) offers **New Case…**
(⌘N), **Load Scenario…** (⌘O), **Save Scenario** (⌘S), **Reload Scenario**, **Close Scenario** and
**Print Case…** (⌘P).

## Status bar

The bar along the bottom shows:

- The open scenario (`case / scenario`). A dot (•) after the name means there are changes
  not yet saved. A mortarboard icon marks a training exercise.
- A position: under the pointer when you use a trackpad or mouse, otherwise the centre of
  the map.
- The [scenario clock](#scenario-clock).

## Scenario clock

The scenario clock is the time the map shows. As in CANSARP, the app works in GMT: every time in the
app is entered and shown in GMT (Z).

- Tap the left or right arrow to step the clock back or forward.
- Tap the time to open the clock settings:
  - **Scenario clock (GMT)**: set the date and time directly.
  - **Arrow increment**: how far each arrow tap moves the clock: **15 min**, **30 min**,
    **1 hour** (default), **3 hours**, **6 hours**, **12 hours** or **1 day**.
  - **Set to now**: the current time, to the minute.

The datum is calculated for the clock time, plus the projection if **Project forward** is
set (see [Scenario settings](05-scenario-settings.md#project-forward)). New search objects,
observations and marker times take the clock time, so set the clock before adding them.

## Time slider

Once the scenario has a search object, a time slider appears above the status bar. The
drifts are calculated once over a whole timeline; moving the slider sets the scenario clock
and shows the datum, error circles, Monte Carlo cloud, SRU positions and wind and current
arrows at that time without recalculating.

- **Play** runs the clock forward one time step at a time; tap again to pause. If the
  clock is at the end, play starts from the beginning.
- Dragging the slider snaps the clock to the drift time step (15 min by default).
- Below the slider, the start and end of the timeline are shown as `dd HHmmZ`. The middle
  shows the datum time and the time since the selected (or first active) search object's
  LKP, for example `· LKP +6 h 30`.
- A thin strip under the slider shows when data exist: indigo for wind, cyan for current,
  and a tick in each search object's colour at its LKP time. Where a drift runs past the
  bands, it is using held values (see
  [Hold last observation](05-scenario-settings.md#hold-last-observation-beyond-record))
  or no data.
- The menu at the right offers **Go to LKP**, **Go to now**, **Go to end**,
  **Extend timeline 6 h** (also 12, 24 and 48 h) and **Reset timeline length**.

The timeline runs from the earliest active LKP (or the clock, if earlier) to the latest of:
the datum time, the end of each recorded search and of each visible SRU's planned search,
and, for a case less than ten days old, the present hour. Extensions from the menu are not
saved with the scenario. Moving the clock outside the timeline (with the clock arrows or the
clock settings) extends it and recalculates.

A thin bar across the top of the map fills while the Monte Carlo ensemble runs and slides
while the probability of success is being recalculated. The CANSARP drift needs no bar.

## The map

The map is the planning canvas. Drag to pan, pinch to zoom, and twist with two fingers to
rotate; tap the compass to point north up again. A scale shows while zooming.

### Tapping objects

Tap any object to open its properties in its manager: a search object's LKP, its datum,
drift track or error circle, a Monte Carlo cloud or centroid, an SRU's pattern, CSP or
track, a marker, the search polygon or one of its points, a waypoint, a wind or current
arrow, or a recorded search. Where objects overlap (two patterns over the same datum, for
example), each tap on the same spot moves to the next object underneath.

### Dragging pins

Pins you can move follow your finger as soon as you drag them; the map stays still. On
release the object moves and the drifts are recalculated. You can drag:

- a search object's LKP,
- markers,
- search polygon points and waypoints,
- an SRU's CSP (a custom track line moves with it), custom track points, start point and
  recovery point,
- the handles of the selected SRU's search pattern (move, rotate, resize; a readout at the
  top of the map shows the result while you drag; see
  [Search patterns](13-search-patterns.md)),
- ruler points.

The datum and Monte Carlo centroid are results and cannot be dragged. Hand-entered wind
and current stations can be dragged by their arrow (open-data grid points can't); moving one
observation moves the whole station.

### Picking a position on the map

Every position field has a pick button (a hand icon) beside its title. Tap it, then tap
the map: the field takes that position. While picking, a banner at the top of the map tells
you what to tap, and a tap lands on the map even over another object. **Cancel** leaves
pick mode.

Some picks keep going until you tap **Done** in the banner: adding search polygon points,
waypoints and custom track points. The **New** buttons in the managers and the wizard's
LKP can also be placed this way.

### Long-press menu

Long-press the map (or right-click with a mouse or trackpad) for a menu. It needs an open
scenario.

On empty water the menu's title is the position, and it offers:

- **Add**: **Search object (LKP) here**, **SRU with CSP here**, **Marker here**,
  **Wind observation here**, **Current observation here**, **Search polygon point**,
  **Waypoint**.
- **Selected** (when a search object or SRU is selected): **Move *name* LKP here**,
  **Move *SRU* CSP here**.
- **Centre map here** and **Copy position** (copies the position as text).

On an object the menu offers **Properties** and, where the object can be deleted,
**Delete** (**Delete SRU** for a pattern or CSP, **Delete point** for a polygon point,
**Delete track point** for a custom track point). Where several objects overlap, the menu
is titled with their number (for example "3 objects here") and has a submenu for each.

### Positions

Positions are shown in degrees and decimal minutes, for example `44°38.25'N  063°34.20'W`.
Position fields accept the same form, or `44 38.25 N`, decimal degrees (`-63.57`), or
degrees, minutes and seconds (`63 34 12 W`), or CANSARP's colon form (`50:48.5N`,
`50:48:30N`). S and W, or a minus sign, give south and west.
Distances and bearings in the app are along the rhumb line, in NM and degrees true.

## Markers

Markers label places on the map: a route's turning points, a reported sighting, a
datum you want to keep. They are saved with the scenario.

Add a marker in any of these ways:

- In the **Markers** manager, tap **New at map centre**, or **Place on map** and tap the map.
- Long-press the map and choose **Marker here**.
- In the **Targets** manager, tap **Add datum marker** to drop a marker labelled DATUM at
  the current datum, stamped with the datum time.

New markers are labelled M1, M2 and so on. Select a marker in the list to edit it:

| Field | Use |
|---|---|
| **ID (1–8 characters)** | The label shown on the map. |
| **Symbol** | Flag, pin, star, life ring, vessel, aircraft, helicopter and others. |
| **Colour** | Symbol colour. |
| **Position** | With a pick button. Or drag the marker on the map. |
| **Time** | Turn on to give the marker a time (**Marker time**); it starts at the scenario clock. |
| **Show label** / **Show symbol** | Hide the label, or replace the symbol with a small dot. |

**Delete** removes the selected marker. The **Markers** switch in Map Options hides all
markers. Markers are listed at the end of the case report.

## Rulers

Choose a ruler from **Rulers** in the toolbar. A banner at the top of the map shows the
readout, **Clear** and **Done**. **Done** leaves the ruler and removes its marks.

**Linear Range Ruler**: tap points on the map to lay out a line. The banner shows the
total range and the bearing of the last leg (°T); each point is labelled with the bearing
of its leg and the range so far. Drag a point to move it. Use it to measure a DR distance,
a transit, or the length of a track line.

**Variable Range Ruler**: tap the centre, then a point on the edge. The banner shows the
radius (NM) and the circle's area (NM²), and the edge is labelled with both. Drag the centre
to move the circle. Tapping again starts a new circle.

## Go To

**Go To** in the toolbar opens a **Position** field filled with the map centre. Type a
position, or tap **Use last tapped map position**, then tap **Go To**. The map centres on
that position at its current zoom (at least 5 NM across). **Centre map here** in the
long-press menu does the same for the pressed point.

## Differences from CANSARP 5

- The GTK window, menus, button bar, info bar and function-key hot keys are replaced by the
  sidebar, toolbar, status bar and the iPad **Case** menu.
- The Canvas Menu is the long-press menu; there is no separate re-centring tool (use
  **Centre map here** or **Go To**).
- The scenario clock steps by a chosen **Arrow increment** instead of increment hot keys,
  and the time slider (with play, coverage bands and timeline extension) is new.
- Drifts are not redone when the clock moves inside the timeline; they cover the whole
  timeline at once.
- Pop-up manager windows are replaced by one manager panel at a time on the right, and
  changes apply at once instead of through an Apply button.
- There is no CANSARP user name and no title-bar user display.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 1.*
