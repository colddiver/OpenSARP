# Reports and notes

OpenSARP produces a PDF case report, keeps free-text notes with each scenario, and
takes pictures of the map. All three go out through the iPad share sheet: print with
AirPrint, save to Files, or send by Mail, Messages or AirDrop.

## Print Case

**Print Case** (the printer button in the toolbar, or ⌘P) opens a sheet of the same name.
It needs an open scenario.

1. Set the map first: the report's picture is the map as it is on screen, at the current
   zoom, clock and map options. Use **Center on Targets** if needed.
2. Under **Contents**, choose what to include.
3. Tap **Generate PDF**.
4. Tap **Share / Print *file name*** and choose **Print**, **Save to Files**, Mail or another
   destination.
5. Tap **Done** to close the sheet.

| Switch | Default | Adds |
|---|---|---|
| **Map** | On | A picture of the map. |
| **Wind and current data** | On | The **Environment** section. |
| **SRU tasking details** | On | Each SRU's registration, owner, persons on board and details, and the waypoints of its track (up to 40). |
| **Notes** | On | The scenario notes, if any. |

The file is named after the case and scenario and laid out on US Letter pages. Generate it
again after changing the plan; an earlier PDF is not updated.

### What the report contains

- **Header**: "OpenSARP Case Report", the case and scenario (with "(TRAINING)" for a
  training exercise), the scenario clock, when it was printed and the SAR mission
  coordinator; then the drift model, time step, visibility and sea state.
- **Map** picture.
- **Targets**: for each search object, its type and label, LKP and time, initial position
  error X with its fix and DR parts, drogue or reverse drift, leeway (rate, plus term,
  divergence) and Monte Carlo leeway class; the CANSARP datum and its total probable error
  E at the datum time; the Monte Carlo particle count, centroid and hull area.
- **Search area**: the search polygon's area and its points, if it has at least three.
- **Search and rescue units**: for each SRU, its type and pattern; CSP, track direction,
  speed, endurance, corrected sweep width W, track spacing S, coverage C, POD and track
  length; with **SRU tasking details**, the resource details and waypoints. Then the total
  POD (over the search polygon or over the pattern areas), the probability of success of
  the planned searches (Monte Carlo), and each recorded search with no find.
- **Environment**: for wind (from) and current (towards), the number of values and
  stations, and up to 30 hand-entered values each (time, position, direction, speed,
  station). Open-data values are counted, not listed, and credited to Open-Meteo.
- **Notes**.
- **Markers**: each marker's label, position and time. Markers are always included.

All results are those of the datum time (clock plus projection; see
[Scenario settings](05-scenario-settings.md#project-forward)). For the POD and POS figures
see [Search patterns](13-search-patterns.md) and
[Probability and search effort](14-probability-and-search-effort.md).

The report is the app's SRU tasking record: the CSP, track, spacing and waypoints are the
figures to pass to each unit.

## Notes

The **Notes** manager (under **Managers** in the sidebar) is a free-text page for the open
scenario: reasoning behind the plan, information received, decisions and their times. It is
saved with the scenario like any other change and printed in the case report when **Notes**
is on.

The notes are not time-stamped automatically. Type the time (Z) at the start of each entry
if you want a log. Each scenario has its own notes; a duplicated scenario starts with a copy
of them.

## Screen shot

**Screen Shot** (the camera button in the toolbar) takes a picture of the map as shown,
with its overlays, pins and wind and current streaks, but without the sidebar, panels or
toolbars. The share sheet opens: choose **Save Image** to keep it in Photos, or send it
straight to Mail, Messages, AirDrop or a printer. The first time you choose **Save Image**,
iPadOS asks whether OpenSARP may add photos to your library; the app can only add images,
not see the ones already there.

## Copying a position

To pass a single position on, long-press the map and choose **Copy position** (see
[The interface](01-interface.md#long-press-menu)). It is copied as text in degrees and
decimal minutes, ready to paste into a message or form.

## Differences from CANSARP 5

- Print Scenario's choice of separate reports is replaced by one PDF with optional
  sections, shared or printed through the iPad share sheet.
- The Current View report is the **Map** picture in the report, or **Screen Shot**.
- There is no Subjective Winds Only report; hand-entered winds and currents are listed in
  the **Environment** section.
- There is no separate Reports Editor and no SRU tasking form; each SRU's tasking figures
  and waypoints are in the case report.
- The Notes Editor is the **Notes** manager, with no automatic time stamps.
- The Log Manager (scenario, case and system logs) is not available.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 14.*
