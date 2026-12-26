# The wizard

The wizard sets up a working search plan in four steps: a new case, one search object, open
wind and current data, and a first SRU with a search pattern. Use it to get a first datum and
pattern on the map quickly, then refine the plan in the managers.

Open it with **Wizard** in the **Case** section of the sidebar. The sheet is titled
**Wizard**. Move between steps with **Next** and **Back**; **Cancel** closes the
wizard and forgets the answers.

## Step 1: case

| Field | Notes |
|---|---|
| **Case name** | Required before **Next** is available. The current year is put in front of it (for example `0123` becomes `2026-0123`) unless the name already starts with the year. If that case already has a "Scenario 1", a message says so and **Next** stays unavailable until you change the name. |

If a scenario is open, **Next** saves and closes it, so that the map is clear when you pick
the LKP. Cancelling the wizard after that does not reopen it; use **Load Scenario**.

The wizard always creates a new case containing one scenario, named "Scenario 1". To add a
scenario to an existing case, use **New Case / Scenario** instead (see
[Cases and scenarios](03-cases-and-scenarios.md)).

## Step 2: search object

| Field | Default | Notes |
|---|---|---|
| **Target type** | Person in water (PIW) | The CANSARP search object types (PIW, rafts, power boats, sailboats, ships). Sets the default leeway. |
| **With drogue** | Off | For rafts: switches to the drogued leeway values. |
| **Last known time (GMT)** | 3 h before the wizard opened | Start of the drift. |
| **Last known position** | Centre of the map | Degrees and decimal minutes. |
| **Pick the LKP on the map** | | Closes the wizard; tap the LKP on the map and the wizard reopens with that position. Your other answers are kept. |
| **Position error** | 0.1 NM | The fix error of the LKP (part of the initial position error X). 0.1 NM is the GPS value. |

The wizard has no DR error field. If the LKP is a dead-reckoned position, add the DR error
afterwards in the **Targets** manager (see [Search objects](06-search-objects.md)).

## Step 3: environment

| Field | Default |
|---|---|
| **Fetch open-data winds and currents now** | On |

With the switch on, **Finish** downloads hourly winds and currents around the LKP for the
whole drift timeline:

- winds: ECCC GEM 10 m winds through Open-Meteo;
- currents: ECCC CIOPS-East (2 km, tides included) where it covers the area and the period,
  otherwise Open-Meteo currents with the wave drift removed.

The area starts around the LKP and grows to follow the drift (see
[Winds](10-winds.md) and [Currents](09-currents.md)). This needs a network connection. If the
download fails or returns nothing, the wizard still finishes; fetch the data later from the
**Wind** or **Currents** manager, or enter observations by hand.

## Step 4: first SRU

| Field | Default | Notes |
|---|---|---|
| **SRU type** | Vessel (more than 65 ft) | Fixed wing or helicopter at a search altitude, vessel or small boat. Sets the sweep width table and the correction factor (0.85 aircraft, 1.0 vessels). |
| **Search speed** | 12 kn | |
| **Endurance** | 4 h | Time available for the search. |
| **Pattern** | Parallel track | **Parallel track**, **Expanding square** or **Sector search**. A custom track line can be set later in the SRU manager. |

## Finish

**Finish** shows "Setting up…" while it works, then:

1. Creates the case and "Scenario 1" and makes it the open scenario.
2. Sets the scenario clock to now.
3. Adds the search object at the LKP with the default leeway for its type (and drogue) and
   the position error you entered.
4. Fetches winds and currents, if you asked for them, and drifts the search object to the
   clock time.
5. Adds an SRU named SRU-1, searching for the same object type, with its commence search
   point (CSP) at the datum. The pattern is sized from the SRU's endurance, sweep width and
   coverage.
6. Centres the map on the search object, datum and pattern, and saves the scenario.

## After the wizard

Check and refine the plan:

- **Targets**: DR error, leeway, more search objects (see
  [Search objects](06-search-objects.md)).
- **Wind** and **Currents**: compare the open data with on-scene observations and add
  measured or subjective values (see [Winds](10-winds.md), [Currents](09-currents.md)).
- **Scenario**: visibility and sea state, which set the sweep width corrections (see
  [Scenario settings](05-scenario-settings.md)).
- **SRUs**: search start time, track spacing, orientation, transit (see [SRUs](12-srus.md)
  and [Search patterns](13-search-patterns.md)).

[Worked example](17-worked-example.md) follows a whole case from the start.

## Differences from CANSARP 5

- The CANSARP 5 manual has a heading for this chapter but no text; this page describes the
  app's own wizard.
- The wizard always starts a new case; it cannot add a scenario to an existing case.
- It sets up one search object and one SRU, takes the fix error only (no DR error), and
  uses open data rather than hand-entered or CMC model winds.
- SRUs come from the CANSARP SRU types, not from the MySQL SRU database.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 2.*
