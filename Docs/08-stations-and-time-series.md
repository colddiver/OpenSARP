# Stations and time series

Most of the wind and current data that drives a drift is a set of observations at fixed places, each valid for a while around its time. Knowing how the app spreads those observations over space and time matters most when you enter data by hand. This chapter covers how observations are organized, how they are interpolated, and how to add, edit, turn off and delete them in the **Wind** and **Currents** managers.

[Currents](09-currents.md) and [Winds](10-winds.md) explain which data to use and when.

## Observations, stations and time series

- An **observation** is one speed and direction with a time (GMT). Winds are entered as the direction the wind blows **from**. Currents are entered as the set, the direction the water flows **towards**.
- A **station** is a name at a position. All the observations with the same name and the same position form the station's **time series**: how the wind or current changed over time at that spot. A series can hold one observation or many.
- The station name and position together identify a series. Two stations with the same name at different positions are separate series.

Hand-entered stations are named **Obs 1**, **Obs 2** and so on, so each new observation starts its own station. Open-data grid points (see [Currents](09-currents.md#open-data-currents) and [Winds](10-winds.md#open-data-winds)) are also stored as stations. Their names start with "Open-Meteo" or "ECCC", and the app handles them differently, as described below.

## Range of influence

Observations don't exist at every place and every hour, so each station covers an area and a span of time around its record. The two settings together are its **range of influence**:

| Data | Range of influence (radius) | Time range (either side) |
|---|---|---|
| Wind station | 100 NM | 3 h |
| Current station | 10 NM | 3 h |
| Open-data grid point | No limit | Not used |

These defaults are CANSARP 5's. The 100 NM wind radius matches the roughly 120 NM spacing of the original CMC wind grid: neighbouring stations overlap, so an object drifting between them is never left without wind. If you shrink the radius so that stations no longer overlap, an object can drift into a gap where there is no wind. Leeway and wind-driven current then stop for that part of the drift.

### Interpolation in time (at each station)

For a hand-entered station at a given time:

1. Between two observations that are both within the time range, the value is interpolated linearly (as east and north components).
2. Within the time range of only one observation, that observation's value is used.
3. In a gap longer than twice the time range, the middle of the gap, beyond the time range of either observation, has no value. The station drops out there; the app doesn't bridge long gaps.
4. Before the first observation, the first value applies for one time range. After the last observation, the last value applies for one time range.
5. With **Hold last observation beyond record** on (in **Scenario** settings, on by default), the last value keeps applying after the end of the record (for a station with a single observation, from its time on). Before the first observation only the time range applies, and the setting doesn't fill gaps inside a record. See [Scenario settings](05-scenario-settings.md).

Open-data grid points are interpolated linearly between their hourly values, with no time-range limit. They give no value before their first hour. After their last hour they hold the last value only when **Hold last observation beyond record** is on.

### Interpolation in space

At each drift position and time step, the app combines the stations that have a value at that moment:

- **Hand-entered stations**: the space around the position is split into eight octants. The nearest station in each octant counts, but only if the position is within that station's range of influence, so up to eight stations contribute.
- **Open-data grids**: the four nearest grid points with data at that time, with no range limit. This lets a drifting object move through the changing model field rather than an average over a wide area.
- The stations found this way are weighted by inverse distance squared (1/d²). Direction comes from the weighted vector sum, and speed from the weighted mean speed. A position right on a station takes that station's value.

If no station applies, there is no wind or current at that point. The status lights next to the drift forces in the sidebar turn yellow (data missing for part of the drift) or red (no data). See [Drift and search area](11-drift-and-search-area.md).

## Stations on the map

Turn on **Wind observations** and **Current observations** in **Map Options** in the sidebar.

- Each station shows one arrow with its value at the scenario clock, interpolated between observations. The label gives the speed.
- Wind arrows point downwind and current arrows point the way the water flows. Arrow length is proportional to speed.
- An arrow is grey when the station is turned off, or when the scenario clock is beyond the station's time range from its record (open data: an hour) and the value isn't held.
- Drag a hand-entered station's arrow to move the station.
- Tap an arrow to open the **Wind** or **Currents** manager with that station's observation nearest the clock selected.

**Animate wind** and **Animate currents** in **Map Options** draw moving streaks of the interpolated field at the clock. See [Charts and map display](16-charts-and-map-display.md).

## The Wind and Currents managers

Open **Wind** or **Currents** from the sidebar. Each manager has three parts:

- **Open data**: fetches model grids. See [Currents](09-currents.md#open-data-currents) and [Winds](10-winds.md#open-data-winds).
- The observations list: **Wind observations (direction FROM)** or **Current observations (set, direction TOWARDS)**. One row per station shows its name and number of observations. **measured** marks a measured current and **off** marks a station that is turned off. Expand a row to see its observations (time, direction, speed). Tap an observation to select it.
- For the selected observation, the **Observation** section and the station's settings section (**Station** followed by its name).

## Adding a station

1. In the manager, tap **Add observation** and choose either:
   - **Tap position on map**, then tap where the wind or current was observed. Or:
   - **At first target**, which places the station at the first search object's LKP.

   You can also long-press (or right-click) the map and choose **Wind observation here** or **Current observation here**.
2. The new observation gets the next free name (**Obs n**), the scenario clock time and placeholder values: wind 15 kn from 270°, current 0.5 kn towards 090°. Edit them in the **Observation** section:
   - **Station**: the name.
   - **Time (GMT)**.
   - **Position**: type it, or tap **Pick on map**.
   - **Speed** (kn).
   - **Direction from** (wind) or **Direction towards** (current), in °T.
3. Check the station's **Range of influence** and **Time range**. For currents, also set **Type** (see [Currents](09-currents.md#measured-and-subjective-currents)).

Wind direction is where the wind comes from: 315° is a northwesterly blowing towards the southeast. Current direction is where the water goes: 315° is a current setting northwest. Getting this backwards reverses the drift.

## Adding later observations to a station

Select any observation of the station and tap **Add a later time at this station**. This adds an observation with the same name, position, speed and direction one hour after the station's last observation, or at the scenario clock if that is later. Then change its time, speed and direction.

To change an observation's time, edit its **Time (GMT)** directly. The observation stays in the same station. Changing the **Station** name renames the whole station: every observation of the series takes the new name.

## Moving a station

Drag the station's arrow on the map, or select one of its observations and change **Position** (type it, or tap **Pick on map**). Every observation of the station moves with it. Open-data grid points can't be moved.

## Station settings

The section headed **Station** and the station name applies to every observation of the station:

| Setting | Meaning | Default |
|---|---|---|
| **Use this station** | Off: the station is kept but not used in any drift | On |
| **Type** (currents only) | **Subjective** or **Measured** | Subjective |
| **Range of influence** | Radius within which the station applies | Wind 100 NM, current 10 NM |
| **Time range** | Hours before, after and across gaps in the record during which it applies | 3 h |

Open-data grid points don't have these settings.

## Turning stations off

A station that's off doesn't affect the drift. It isn't interpolated, and it doesn't block lower-priority current data. Turn a station off with **Use this station** in the list, or use the **Stations** menu: **Turn all on** or **Turn all off**. The menu acts on all hand-entered stations in the manager. It doesn't touch open-data grids.

To keep only some stations, tap **Turn all off** and then turn the ones you want back on. This replaces CANSARP 5's bounding box, which you'd use, for example, to drop the offshore winds for an object in a fjord ([Winds](10-winds.md#case-study-local-winds-in-coastal-fjords)).

On the map, a station that is off has a grey arrow; in the list it is labelled **off**.

## Deleting

- **Delete** in the manager removes the selected observation.
- On the map, long-press (or right-click) a station's arrow and choose **Delete**. This deletes the whole station (every observation of its series).
- **Clear** → **Open-data values** removes all fetched grid data. **Clear** → **All** removes every observation of this kind.

Unless an observation was entered by mistake, turn its station off instead of deleting it. You keep the data and can bring it back later.

## Differences from CANSARP 5

- There is no separate Time Series Editor window. Series parameters and observations are edited in the **Wind** and **Currents** managers.
- There is no vector compass. Speed and direction are typed in.
- Changing an observation's time edits that observation. In CANSARP 5, changing the time and applying added a new vector.
- Hand-entered observations get names **Obs n**, not the CANSARP IDs WIND, MEASURE or SUBJ.
- An imported SLDMB track gives one station per segment between fixes, as in CANSARP 5 (see [Currents](09-currents.md#sldmb-tracks)), listed together under the buoy in the **Currents** list, where each segment has its own switch and **Use this buoy** turns them all on or off.
- There is no rectangle or ellipse selection for turning groups of stations on or off. Use **Turn all off** and then turn stations back on one by one.
- Station colours on the map are fixed by type (wind, current) and can't be changed in a Map Properties dialog.
- CMC and Grand Banks time series don't exist. Open-data model grids take their place and aren't edited as series. An SLDMB track is imported as a measured current station (**SLDMB *id***) and edited like any other series.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 8.*
