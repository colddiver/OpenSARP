# Currents

The app uses four kinds of water movement in a drift:

- Model currents fetched as open data.
- Measured currents you work out on scene.
- Subjective currents you estimate or take from charts and tables.
- The wind-driven current, which the app computes from the wind.

This chapter explains how they combine, where the open data comes from, and which kind to use when. Entering, editing and turning off current stations is covered in [Stations and time series](08-stations-and-time-series.md).

## Priority and combination

Every current type has a priority. At each drift position and time step, the app uses the highest-priority type that has data there. A type is **preemptive** if it excludes everything below it, including the wind-driven current. It is **additive** if it's added to the wind-driven current.

| Priority | Current type | Rule | CANSARP 5 equivalent |
|---|---|---|---|
| 1 | Measured current | Preemptive | Measured currents, SLDMB |
| 2 | Model current (open data) | Preemptive | IML Gulf, Grand Banks (dynamic models) |
| 3 | Subjective current | Preemptive by default; additive with **Add wind current to subjective** | Subjective currents |
| 4 | Wind-driven current | Additive; used where no preemptive current applies | Wind-driven currents |
| — | Tidal and sea grids | Not available: open-data currents include tides | Tidal, sea (static models) |

How the rules play out:

- Measured and model currents already include the effect of the wind on the water. Wherever they apply, the wind-driven current is left out so the wind isn't counted twice.
- "Has data" means the position is within a station's range of influence and time range ([Stations and time series](08-stations-and-time-series.md#range-of-influence)). Outside a measured station's 10 NM, the model current takes over at once, with no blending between types.
- Open-data grids have no range limit. Wherever and whenever a model current has been fetched, it overrides every subjective current. To use subjective currents instead, remove the model data with **Clear** → **Open-data values** in the **Currents** manager.
- A station that's turned off, or a force that's turned off in the sidebar, isn't used and doesn't preempt anything below it.

### Current forces in the sidebar

| Control | Effect |
|---|---|
| **Water current** (Current Forces) | Uses measured, model and subjective currents. When off, none of them is used and the wind-driven current applies everywhere. |
| **Add wind current to subjective** | Makes subjective currents additive. It applies to all subjective currents in the scenario and is off by default. |
| **Wind-driven current** (Wind Forces) | Computes the wind-driven current where no preemptive current applies. |

The light next to each force shows whether the last drift had data for it: green for all of the drift, yellow for part of it, red for none, grey when the force isn't used.

## Open-data currents

The **Open data** section of the **Currents** manager fetches hourly surface currents for the whole timeline, from the LKP to the end of the time slider. Pick the source under **Currents**:

| Source | Resolution | What it includes | Coverage and period |
|---|---|---|---|
| **ECCC CIOPS-East (2 km)** | 2 km, 0.5 m depth | Tides; no wave drift | Gulf of St. Lawrence to the Gulf of Maine. Each hour comes from the most recent run. MSC GeoMet keeps about one day of past runs plus the 48 h forecast. Other hours, and areas outside the domain, use Open-Meteo with wave drift removed. Needs **Follow the drift**. |
| **Open-Meteo / Mercator (8 km)** | 8 km | Tides and wave (Stokes) drift | Global (Mercator SMOC) |
| **Open-Meteo, wave drift removed** | 8 km | Tides; an estimate of Stokes drift subtracted | Global |

Choosing between wave drift and none: leeway coefficients are classically measured relative to the water without wave drift, and OpenDrift's Leeway model treats Stokes drift as already implicit in them. With a leeway object, the variants without wave drift (CIOPS-East, or **Open-Meteo, wave drift removed**) avoid counting the waves twice. Some recent work (Sutherland 2024) argues for adding Stokes drift explicitly. The removed estimate is the monochromatic π³Hs²/(gT³), computed from Open-Meteo's wave height, period and direction.

### Fetching

1. Add at least one search object first. The fetch buttons are disabled until a search object exists.
2. Choose the source under **Currents**.
3. With **Follow the drift** on (the default), tap **Fetch currents**, or **Fetch winds and currents** to get both at once. The area starts around the search objects (and the search polygon and any release line) and grows over up to four passes until it covers where the drift and its probable error go. Grid points are about 6 NM apart. Fetch winds and currents together, so each pass drifts with the new winds and the new currents.
4. With **Follow the drift** off, the app samples a fixed square around the search objects. Set **Grid: n × n points** (1 to 9) and **Half-width** (NM). **Replace earlier open-data values** clears the previous grid first. CIOPS-East isn't available in this mode.

A message under the buttons reports what was loaded, which hours came from CIOPS-East, and why Open-Meteo was used instead (outside the domain, or no run covering the period). Fetching again replaces the previous open-data currents.

Inside the drift, open-data currents are interpolated from the four nearest grid points at each step ([Stations and time series](08-stations-and-time-series.md#interpolation-in-space)).

### Cautions

- Treat model currents as a first estimate and check them against anything observed on scene. In Hillier's 2008 trials on the Newfoundland Shelf, drifts predicted with climatological or model currents came out 2 to 3 times shorter than the drifts SLDMBs actually made, with the errors mostly along the current.
- Open-Meteo is free for non-commercial use (CC BY 4.0); operational use needs a subscription. CIOPS-East data is from Environment and Climate Change Canada and isn't an official ECCC product.
- Fetching needs a network connection. Fetched values are saved with the scenario.

## Measured and subjective currents

A hand-entered current station is either **Measured** or **Subjective**. Set **Type** in the station's settings.

**Measured currents** are on-scene values you have high confidence in. Examples are a current worked out from the drift of a datum marker buoy (DMB or SLDMB) or of debris, or a reading from an instrument on a vessel. A measured current overrides model and subjective currents within its range of influence. Use it only when you trust it more than the model.

**Subjective currents** are lower-confidence values. You can use them in two ways, and the choice decides whether they should be preemptive or additive.

### Subjective currents as estimated total water current

If you have estimated on-scene conditions, or know the area well enough to judge the current, enter the estimate as a subjective current. Measured and model data still override it where they exist, and it fills in where nothing better is available.

If the estimate is the **total water current** (it already includes the wind's effect), leave **Add wind current to subjective** off so the wind isn't added twice.

### Subjective currents from charts and tables

You can also use subjective currents for data that leaves out the wind: tidal stream tables, current atlases, pilot charts, or sea currents in an area with no model data. Turn **Add wind current to subjective** on so the wind-driven current is added to them.

The setting applies to all subjective currents in the scenario, so you can't mix the two uses in one scenario. Make a second scenario if you need to compare them ([Cases and scenarios](03-cases-and-scenarios.md)).

## Wind-driven current

When **Wind-driven current** is on, the app adds a surface current driven by the local wind, using CANSARP's rule of thumb:

- Speed = **Factor of wind speed** × wind speed (default 0.03, that is 3 %).
- Direction = downwind, turned **Deflection** degrees to the right (default 20°), or to the left south of the equator.

Both values are in **Scenario** settings, under **Wind current** ([Scenario settings](05-scenario-settings.md#wind-current)). Some texts give 3.3 %. **Method** → **Ekman drift** replaces the rule of thumb with CANSARP's Ekman method, which builds the current from the last 19 hours of wind.

The wind-driven current needs wind data at the drift position ([Winds](10-winds.md)). It's left out wherever a measured or model current applies, and wherever a preemptive subjective current applies.

## SLDMB tracks

A self-locating datum marker buoy (SLDMB) track can be imported as measured currents, as CANSARP 5's SLDMB manager did.

1. **Use only buoys deployed in PIW mode.** In PIW mode, a drogue cancels the leeway of the buoy's float, so the buoy moves with the water. A buoy deployed in life raft mode has no drogue and moves with leeway. Using its track would add a raft's leeway to every search object: a raft would get its leeway twice, and a person in the water would get leeway it shouldn't have.
2. **Check the track.** Look for reports that don't make sense: a buoy ashore, caught in ice, reporting at odd intervals, or picked up by a vessel. Remove those fixes from the file first, or delete the stations they give after importing. With Argos positions, prefer class 3 (within 150 m) and 2 (150 to 350 m); classes 1 and 0 (worse than 350 m) are best left out.
3. In the **Currents** manager, open **Add observation** and choose **Import SLDMB track…**, then pick the file. It can be:
   - a CANSARP GPS file (`epoch id class YYYY-MM-DD HH:MM:SS lat lon`, newest first, longitudes east 0–360), or
   - a CSV or text export with a UTC date-time (`YYYY-MM-DD HH:MM`, seconds optional, or ISO) and the latitude and longitude in decimal degrees. With a header row, the columns named `lat…` and `lon…` are used, and an `id` or `imei` column names the buoy; without one, the last two numbers on each line are taken as latitude and longitude.

Each pair of successive fixes becomes one measured current observation:

- at the later fix and its time;
- **Speed** = distance ÷ elapsed time, **Direction towards** = bearing from the earlier fix to the later one;
- **Time range** ±0.5 h and **Range of influence** 10 NM.

The observations are all named **SLDMB *id*** (the buoy ID from the file, or the file name). Each is at a different position, so each is its own station, as in CANSARP 5, The **Currents** list groups them by buoy: open **SLDMB *id*** to see each segment, turn a single segment off with its switch (a bad fix, say), turn the whole buoy off with **Use this buoy**, or remove it with **Delete this buoy's currents**. **Print Case** lists every SLDMB current by buoy when **Environment** is included. Segments less than a minute apart or faster than 10 kn are skipped as bad fixes; the message under the list says how many fixes were read, how many currents were made and how many segments were skipped. Importing the same buoy again replaces its earlier observations.

To work out a current by hand instead (from a few position reports, say), take the set as the bearing from one fix to the next and the drift as distance ÷ time, and add it as a **Measured** current station ([Stations and time series](08-stations-and-time-series.md#adding-a-station)).

**Consider turning off Hold last observation beyond record** in **Scenario** settings. With it on, every segment's value keeps applying after its time, around its own position, long after the buoy has moved on. The setting affects all stations, including open data.

An SLDMB follows a person in the water. Objects with leeway drift away from it and soon leave its 10 NM range of influence, where the model or subjective current takes over again. Follow an SLDMB deployment plan so that fresh data covers the search area throughout the search.

## Differences from CANSARP 5

- Measured, model and subjective currents are enabled together by **Water current**. CANSARP 5 had a separate sidebar entry for each current type.
- There is no SLDMB tab: buoys are imported with **Import SLDMB track…** and listed by buoy in the **Currents** list. There is no GPS/Argos selection (Argos classes in the file are ignored), and buoy data isn't downloaded from a server.
- The IML Gulf and Grand Banks dynamic models, the tidal grids (BC coast, Strait of Georgia/Juan de Fuca with Fraser River flow, Bay of Fundy/Gulf of Maine, St. Lawrence), the sea current grids (east and west coast, IIP, Great Lakes) and tidal grid overrides aren't available. Open-data currents (CIOPS-East, Mercator SMOC) replace them and include tides.
- Model data is fetched over the network for each scenario. There's no daily download to a workstation and no Watchdog.
- The wind-driven current turns left of downwind south of the equator (CANSARP always turns right).
- Current arrows are coloured by station kind on the map. Their colour and scale can't be set in a Map Properties dialog.
- In CANSARP 5, subjective currents set to additive in one scenario stayed additive in a new scenario until the program was restarted. In the app, **Add wind current to subjective** is saved with each scenario. It's off in a blank new scenario and carried over when a new scenario copies the current one.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 9.*
