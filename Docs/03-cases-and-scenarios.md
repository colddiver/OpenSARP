# Cases and scenarios

This chapter covers creating, opening, saving, duplicating, deleting and moving cases and
scenarios, and where the app keeps them.

## Before you begin

### Cases and scenarios

A **scenario** is one search plan: its search objects, SRUs and patterns, wind and current
data, markers, search polygon, track line, recorded searches, notes and settings. A
**case** is a group of scenarios for one SAR incident. Make a new scenario in the same case
when you want an alternative plan: a different set of drift assumptions, another
arrangement of SRUs, the next search, or a record of a change in reasoning.

A case is a folder and its scenarios are the files inside it.

### Case and scenario names

- No two cases may have the same name, and no case may hold two scenarios with the same
  name. Two cases can each have a scenario called "Scenario 1".
- When you create a case, the app puts the current year and a dash in front of its name
  (`0123` becomes `2026-0123`), unless the name already starts with the year. Follow your
  RCC's numbering convention for the rest.
- Names may contain spaces and punctuation. In the file and folder names, the characters
  `/ \ : ? % * | " < >` are replaced by a dash.

### The open scenario

The app has one scenario open at a time. Its name appears as `case / scenario` in the
title above the map and in the status bar. A dot (•) after the name in the status bar means
changes not yet saved; a mortarboard icon marks a training exercise.

### Where the files are

Scenarios are stored as JSON files:

```
Documents/Cases/<case>/<scenario>.opensarp
```

In the Files app they are under **On My iPad › OpenSARP › Cases**. Each `.opensarp` file holds
the whole scenario; there are no separate component files. Scenario files from before the app
was renamed (`.cansarp`) are still read, and renamed `.opensarp` when the app lists its
cases. The app also keeps, outside the cases:

| File or folder | Contents |
|---|---|
| `Documents/views.json` | Saved map views (see [Scenario settings](05-scenario-settings.md#saved-views-the-view-manager)) |
| `Documents/ENC/<cell>/` | Imported ENC chart cells (see [Charts and map display](16-charts-and-map-display.md)) |

Map options, the **Stop drifts at the shoreline** setting and the list of charts turned off
are app settings: they apply to every scenario and are not saved in the scenario file.

## Creating a case or scenario

Open the **New Case** sheet with **New Case / Scenario** in the sidebar, **New Case…** in
the **Load Scenario** sheet or on the empty manager panel, or ⌘N on a keyboard. (The
[wizard](02-wizard.md) also creates a case.)

1. If a scenario is open, choose at the top whether to create a **New case** or a
   **New scenario in *case***. With no scenario open, the sheet always makes a new case.
2. For a new case, enter the **Case name**.
3. Enter the **Scenario name** (default "Scenario 1").
4. Set the switches:
   - **Copy targets, SRUs and data from the current scenario** (only when a scenario is
     open): the new scenario starts as a copy of the open one.
   - **Training exercise**: marks the scenario as training. Training cases have a
     mortarboard icon, can be hidden in the **Load Scenario** list, and the case report is
     headed "(TRAINING)".
5. Tap **Create**. The open scenario, if any, is saved and closed; the new one is saved and
   opened.

**Create** stays unavailable while a name is missing or while the case already holds a
scenario with that name (a message says so).

A new scenario's clock is set to the time it was created (to the minute). Set it to the
LKP time before adding search objects (see
[Scenario settings](05-scenario-settings.md#setting-the-scenario-clock)).

## Opening a scenario

Open the **Load Scenario** sheet with **Load Scenario** in the sidebar or ⌘O.

- Cases are listed with the newest case name first. Tap a case to expand it; its scenarios
  are listed alphabetically with the time each was last saved (GMT).
- Tap a scenario to open it. The map centres on its search objects.
- The **Training** switch in the toolbar shows or hides training cases.

Opening another scenario does not ask to save the one that was open; it has already been
saved automatically (see below).

## Closing a scenario

Tap **Close Scenario** in the sidebar (or in the **Case** keyboard menu). The scenario is
saved, then closed: the map is empty until you create or load another. The app then starts
with no scenario open. You don't need to close a scenario before loading or creating
another: the new one takes its place.

## Saving

You don't normally need to save:

- The app saves the open scenario about three seconds after your last change.
- It also saves whenever the app goes to the background.
- **Save Scenario** in the sidebar (or ⌘S) saves at once.

If a save fails, the error appears in red under the **Case** section of the sidebar.

**Reload Scenario** (in the **Case** keyboard menu) reopens the scenario from its file.
Because of the autosave, the file is at most a few seconds old, so this is not an undo.
The app has no undo; to keep a version you may want to return to, duplicate the scenario
first.

## Duplicating a scenario

1. Open the scenario you want to copy.
2. Open **New Case / Scenario** and choose **New scenario in *case*** (or **New case** to
   copy it into another case).
3. Enter the new **Scenario name**.
4. Turn on **Copy targets, SRUs and data from the current scenario**.
5. Tap **Create**.

The copy is made from the scenario as it is on screen, including changes made in the last
few seconds. The copy becomes the open scenario; the original stays as it was.

## Deleting a scenario

In the **Load Scenario** sheet, expand the case, swipe left on the scenario and tap
**Delete**, then confirm with **Delete Scenario**. Deleting the last scenario in a case also
removes the case folder. There is no undo.

If you delete the scenario that is open, the app closes it first (the confirmation says so),
so it is not written back by the autosave.

## Importing a scenario

To bring in a `.opensarp` file from another iPad, email, AirDrop or a cloud folder (or a
`.cansarp` file saved before the app was renamed OpenSARP), either:

- In the **Load Scenario** sheet, tap **Import…** and choose the file (it must be somewhere
  the Files app can reach). The scenario is added to the list but not opened.
- Open the file from the Files app, Mail or AirDrop and choose OpenSARP. The scenario is
  imported and opened. (A file already in the app's `Cases` folder simply opens.)

The app reads the case and scenario names stored inside the file and saves it under
`Cases/<case>/<scenario>.opensarp`. If you already have a scenario with the same case and
scenario names, the app asks what to do:

- **Keep Both** saves the imported scenario under a new name, `<name> (2)` (or `(3)` and so
  on).
- **Replace** overwrites the saved scenario. If that scenario is open, it is reopened from
  the imported file.
- **Cancel** imports nothing.

## Sharing, backing up and archiving

Use the Files app (**On My iPad › OpenSARP › Cases**) to copy, share or back up case
folders and scenario files, for example to iCloud Drive or a USB drive, or to send a
scenario by AirDrop or Mail. To send a readable summary instead, use **Print Case**
(see [Reports and notes](15-reports-and-notes.md)).

The **Load Scenario** list shows only folders directly inside `Cases`. To archive a closed
case, move its folder out of `Cases` (into a folder of your own under **OpenSARP**, say); to
bring it back, move it into `Cases` again.

### Renaming and moving

The app has no rename command. The case and scenario names are stored inside each file, so
renaming a file or folder in the Files app does not rename the scenario: the list still
shows the old names, and the next save writes a new file under the old names next to the
renamed one. Likewise, a scenario file moved or copied into another case folder keeps its
original case name.

To rename a scenario or move it to another case, duplicate it under the new names (see
[Duplicating a scenario](#duplicating-a-scenario)) and delete the original.

Don't edit `.opensarp` files by hand. A file the app cannot read is left out of the list.

## Differences from CANSARP 5

- Scenarios are single JSON files in the app's Documents folder, not directories of `.dat`
  component files under `/export/home/cansarp/incidents/`.
- Saving, loading, reloading, recovering or discarding individual scenario components is
  not available; the scenario is always handled whole.
- The two-minute autosave with a separate autosave file, **Recover Autosave** and the
  autosave interval are replaced by saving the scenario itself a few seconds after each
  change.
- There is no View Case (read-only) mode, no Reload From…, no Discard, no Close Case and no
  Export Drifts.
- The Scenario Manager's file list is replaced by the **Load Scenario** and **New Case**
  sheets; scenarios can be deleted from any case (deleting the open one closes it).
- A duplicate copies the scenario as it is on screen, not its last saved state.
- Backup Case and Restore Case are replaced by the Files app, and locking a scenario or case
  through file permissions is not available.
- Nautilus is replaced by the Files app, and renaming a file there does not rename the
  scenario.
- Names may contain spaces and punctuation, and the year is added to new case names
  automatically.
- Map options are app settings rather than part of the scenario.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 3.*
