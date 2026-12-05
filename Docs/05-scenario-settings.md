# Scenario settings

A new search plan starts with a scenario (see [Cases and scenarios](03-cases-and-scenarios.md)
or the [wizard](02-wizard.md)). Before adding search objects, set the map view, the scenario
clock, the on-scene conditions and the drift forces. This chapter covers the **Scenario**
manager, the clock, the drift forces in the sidebar and saved map views.

## The Scenario manager

Open it with **Scenario** under **Managers** in the sidebar. Changes apply at once and the
drifts are recalculated.

### Scenario

| Field | Notes |
|---|---|
| **Case** / **Scenario** | The names, for reference. They cannot be changed here. |
| **SAR mission coordinator** | Printed on the case report as SMC. |
| **Training exercise** | Marks the scenario as training (mortarboard icon; "(TRAINING)" on the report). |
| **Scenario clock (GMT)** | See [Setting the scenario clock](#setting-the-scenario-clock). |

### Drift model

| Field | Default | Notes |
|---|---|---|
| **Model** | Both | **CANSARP (deterministic)**, **Monte Carlo** or **Both**. See [Drift and search area](11-drift-and-search-area.md). |
| **Time step** | 15 min | Integration step for both models. The time slider snaps to it. |
| **Project forward** | 0 h | See [Project forward](#project-forward). |
| **Hold last observation beyond record** | On | See below. |

**Time step.** Each drift is integrated in steps of this length, with the wind and current
sampled at both ends of each step (a two-pass, Heun scheme, as in CANSARP). A shorter step
follows changing winds, tidal currents and coastlines more closely but takes longer,
especially for the Monte Carlo model. 15 minutes suits most cases.

#### Project forward

The datum is calculated for the **datum time**:

```
datum time = scenario clock + project forward
```

With **Project forward** at 0 the datum is at the clock time. Set it, for example, to the
time the SRUs will reach the scene, to get the datum and search area for when the search
starts while the clock stays at the present. With a projection, the CANSARP error circles
are drawn both at the clock time and at the datum time, and the time slider stops that many
hours short of the end of the timeline so that the datum time stays inside it.

#### Hold last observation beyond record

Each wind or current station applies for its time range (3 h by default) before its first
observation, after its last and across gaps in its record (see
[Stations and time series](08-stations-and-time-series.md)). With this switch on:

- after the end of a station's record (beyond its time range), its last value is kept;
- a station with a single observation applies from its time on;
- open-data grids keep their last hourly value after the end of the data.

With the switch off, a drift that runs past the data has no wind or current there, and the
force lights in the sidebar turn yellow or red. Before the first observation of a record
(beyond its time range) there is no data either way. Turn the switch off when you want to
see where the data run out rather than have the drift continue on old values.

### Stop drifts at the shoreline

| Field | Default |
|---|---|
| **Stop drifts at the shoreline** | On |

Drift particles (CANSARP and Monte Carlo) stop where their path first meets the coast. The
shoreline is the GSHHG full-resolution shoreline; islands smaller than a few hundred metres
and Antarctica are not included. A datum that has gone aground is drawn with a warning
triangle and the Targets manager shows when it went aground. This is an app setting: it
applies to every scenario.

### Datum error

| Field | Default |
|---|---|
| **Drift error factor** (k) | 0.3 |
| **Safety factor fs** | 1.1 |

The **Safety factor for successive searches** menu sets fs to IAMSAR's value for search 1 to
5: 1.1, 1.6, 2.0, 2.3 or 2.5. A larger fs grows the area to take in what earlier searches may
have missed. CANSARP keeps fs at 1.1 for every search, and the default stays 1.1.

The radius of the error circle about each datum is the total probable error:

```
E = fs · √((De · k + Le)² + X² + Y²)
```

| Term | Meaning |
|---|---|
| De | Accumulated drift distance since the LKP |
| k | Drift error factor |
| Le | Leeway divergence error, accumulated over the drift |
| X | Initial position error of the search object (fix error + DR error; see [Search objects](06-search-objects.md)) |
| Y | Navigation error of the SRU (the largest among all the scenario's SRUs, hidden ones included, as in CANSARP; see [SRUs](12-srus.md)) |
| fs | Safety factor |

The drift error factor scales the uncertainty of the drift itself. CANSARP uses 0.3; the
National SAR Manual gives 1/8 when the drift is well known and 1/3 when little is known about
it. Raise it when the currents are doubtful: model currents tested against drifting buoys
have given drifts two to three times too short (Hillier, 2008). See
[Drift and search area](11-drift-and-search-area.md).

### Wind current

| Field | Default |
|---|---|
| **Method** | Factor and deflection |
| **Factor of wind speed** | 0.03 |
| **Deflection** | 20° |

The wind-driven current is the surface current the local wind sets up. **Method** chooses
how it is worked out:

- **Factor and deflection**: CANSARP's rule of thumb, 3 % of the wind speed, 20° to the right
  of downwind (some texts give 3.3 %). South of the equator the deflection is to the left
  (CANSARP served only the Northern Hemisphere and always turns right).
- **Ekman drift**: CANSARP's alternative (calc_ekman.c, after Madsen 1977). The current is
  built from the last 19 hours of wind at the object, so it lags changes in the wind; a
  steady wind gives about 2.7 % of the wind speed, about 15° to the right (left south of the
  equator). It needs wind for the hours before the drift starts, and the drift takes longer
  to calculate. The factor and deflection fields are hidden.

The wind current is used where there is wind data and **Wind-driven current** is on in the sidebar. Model
currents from open data already include it, and a measured current replaces it; see
[Currents](09-currents.md) for the order of precedence.

### On-scene conditions

| Field | Default | Used for |
|---|---|---|
| **Visibility** | 10 NM | Uncorrected sweep width W₀, from the CANSARP tables by SRU type and search object. |
| **Sea state (wave height)** | 3 ft | Weather correction Fw. |
| **Cloud ceiling** | 0 (not reported) | Not used in any calculation. With a ceiling entered, the SRU manager warns when an aircraft's search altitude is at or above it. |
| **Default search number** | 1 | Search number n given to new SRUs (1 to 20); used in the cumulative POD. |

The weather correction follows CANSARP:

| Wave height | Fw |
|---|---|
| Less than 2 ft | 1.0 |
| 2 ft or more, power boat 41 ft and larger, sailboat or ship | 0.9 |
| 2 to 4 ft, other search objects | 0.5 |
| More than 4 ft, other search objects | 0.25 |

Each SRU can override Fw and Fv (see [SRUs](12-srus.md)). Recorded searches keep the
visibility and sea state they were flown in (see
[Probability and search effort](14-probability-and-search-effort.md)).

## Setting the scenario clock

The clock (GMT) sets the time the map shows and the datum time. Set it in any of these ways:

- the clock in the status bar: arrows step it by the **Arrow increment**; tap the time for
  **Scenario clock (GMT)** and **Set to now** (see [The interface](01-interface.md#scenario-clock));
- **Scenario clock (GMT)** in the Scenario manager;
- the time slider and its menu (**Go to LKP**, **Go to now**, **Go to end**; see
  [The interface](01-interface.md#time-slider)).

A new scenario's clock starts at the time it was created. New search objects, wind and
current observations and marker times take the clock time, so set the clock to the LKP
time before adding the first search object, then move it to the time of the search.

Moving the clock within the calculated timeline only changes what is displayed. Setting it
outside the timeline (for example before the earliest LKP) extends the timeline and the
drifts are recalculated.

## Initial drift forces

The **Current Forces** and **Wind Forces** sections of the sidebar turn the drift forces on
or off for the whole scenario. They are saved with the scenario.

| Switch | Default | Effect |
|---|---|---|
| **Water current** | On | Use the current observations and open-data currents (measured, model and subjective). |
| **Add wind current to subjective** | Off | Add the wind-driven current to subjective currents instead of letting them replace it. Leave off when the subjective value is the total water current; turn on for values from charts or tables. |
| **Wind-driven current** | On | Add the wind current (see [Wind current](#wind-current)) where no current replaces it. |
| **Leeway** | On | Apply leeway to search objects whose **Use leeway** is on (see [Search objects](06-search-objects.md)). |

The light beside each switch shows whether the last drift had data for that force: grey not
used, red no data, yellow data for part of the drift, green data throughout. Wind is needed
for both leeway and wind current. See [Currents](09-currents.md) and [Winds](10-winds.md)
for how the data combine.

## Saved views (the View manager)

The **Views** manager stores named map views (centre and zoom). It works with or without a
scenario open.

- **Save current view**: type a **View name** (or leave it blank for "View 1", "View 2"…)
  and tap **Save**.
- **Views**: each view shows its centre and its height in NM. Tap **Load** to go to it.
- Swipe left on a view for **Delete**, or **Default** to make it the view the map opens on
  at launch (marked "(default)").
- **Full map of Canada** shows the whole country.

Saved views belong to the app, not to a scenario, so they are available in every case.
**Center on Targets** in the toolbar fits the map to the open scenario instead.

## Differences from CANSARP 5

- The CANSARP 5 manual has headings for this chapter but no text; the settings are
  described from the app and the CANSARP 5 code it follows.
- The Scenario Manager's file functions (scenario list, New, Load, Delete, Duplicate) are in
  the **Load Scenario** and **New Case** sheets (see
  [Cases and scenarios](03-cases-and-scenarios.md)).
- There is no CANSARP user. **SAR mission coordinator** is a free-text field.
- The View Editor is replaced by the **Views** manager and the map's own pan, zoom and
  rotation; views are app-wide and there are no administrator default views.
- Time step, project forward, holding the last observation, shoreline stranding and the
  choice of drift model are app settings with no CANSARP 5 equivalent in the manual.
- Map options are app settings rather than part of the scenario's parameters.
- The CMC, IML, Grand Banks, tidal and sea current forces are not available; open-data
  winds and currents replace the model data. SLDMB tracks are imported as measured currents
  (see [Currents](09-currents.md#sldmb-tracks)).
- The wind current turns left of downwind south of the equator, with either method.
- The **Safety factor for successive searches** menu (IAMSAR's fs for searches 1 to 5) is
  new; CANSARP keeps fs at 1.1.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 5.*
