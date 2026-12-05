# Winds

Wind moves a search object in two ways: directly, as leeway on the object's exposed parts, and indirectly, through the wind-driven current it raises at the surface. The app takes wind from two sources, open-data model winds and winds you enter by hand. This chapter covers both, and how to keep winds that don't represent the drift area out of the calculation.

Adding, editing and turning off wind stations works the same way as for currents. See [Stations and time series](08-stations-and-time-series.md).

## How winds are combined

Winds have no priority order, and no wind source preempts another. At each drift position and time step, the app combines, by inverse distance squared:

- The four nearest open-data grid points.
- The nearest hand-entered wind station in each of eight octants, if the position is within that station's range of influence.

Details are in [Stations and time series](08-stations-and-time-series.md#interpolation-in-space).

A hand-entered wind dominates close to its station, but open-data points nearby still pull the value towards the model. To make a drift use only your own wind, clear the model winds with **Clear** → **Open-data values** in the **Wind** manager.

Wind is used for:

- **Leeway** (Wind Forces in the sidebar), on each search object that has **Use leeway** on ([Search objects](06-search-objects.md)).
- **Wind-driven current** (Wind Forces), 3 % of the wind speed, 20° right of downwind (left south of the equator), or worked out from the last 19 hours of wind with **Ekman drift**. It's left out wherever a measured or model current applies ([Currents](09-currents.md#wind-driven-current)).

Where no wind applies, neither force acts. The status lights next to **Leeway** and **Wind-driven current** turn yellow or red ([Drift and search area](11-drift-and-search-area.md)).

### Wind height and speed range

Leeway coefficients assume the wind at 10 m, between 5 and 40 kn. Use them with care above 40 kn. The leeway "plus" term applies only above 5 kn. Open-data winds are 10 m winds. A hand-entered wind from a high anemometer, on a ship's mast or a coastal tower, will usually read higher than the 10 m wind, so allow for it.

## Open-data winds

The **Open data** section of the **Wind** manager fetches hourly 10 m winds from Open-Meteo for the whole timeline (LKP to the end of the time slider). Choose the source under **Model**:

| **Model** | Source |
|---|---|
| **ECCC GEM (Canada)** | Environment and Climate Change Canada's Global Environmental Multiscale model (the default; CANSARP 5's CMC winds came from GEM too) |
| **NOAA GFS / HRRR (US)** | NOAA's Global Forecast System, with the High-Resolution Rapid Refresh over the United States |
| **Best available** | Open-Meteo's choice of model for the location |

To fetch:

1. Add at least one search object.
2. Choose the **Model**.
3. With **Follow the drift** on, tap **Fetch winds**, or better, **Fetch winds and currents**. The area grows, pass by pass, until it covers the drift and its probable error, with grid points about 6 NM apart.
4. With **Follow the drift** off, set **Grid: n × n points** and **Half-width**. **Replace earlier open-data values** clears the previous grid first.

[Currents](09-currents.md#fetching) describes the fetch in more detail.

Model winds are a first estimate. Compare them with any on-scene reports (vessels, aircraft, coastal stations, buoys). Where they disagree, enter what was observed. Open-Meteo is free for non-commercial use (CC BY 4.0); operational use needs a subscription.

## Hand-entered winds

Hand-entered winds stand for on-scene observations you trust, and also for estimates, forecasts read from a chart, or local knowledge. CANSARP 5 called them subjective winds.

1. Open **Wind**, then tap **Add observation** → **Tap position on map** or **At first target**. You can also long-press (or right-click) the map and choose **Wind observation here**.
2. Set **Time (GMT)**, **Speed** (kn) and **Direction from** (°T). Wind direction is the direction the wind blows **from**: 315° is a northwesterly.
3. For a series at the same place, use **Add a later time at this station**.
4. Check **Range of influence** (default 100 NM) and **Time range** (default 3 h).

### Range of influence

The defaults, 100 NM and ±3 h, are CANSARP 5's. They were chosen to match CMC analysis winds, which came every 6 hours on a grid about 120 NM apart: neighbouring stations overlap without slowing the calculation. For a single local observation you can reduce the radius. Keep in mind that if the drift leaves every station's range, leeway and wind-driven current stop. The manager warns: "A small range can leave the drift without wind between stations."

## Winds on the map

- **Wind observations** in **Map Options** shows an arrow at each station, pointing downwind. Its length is proportional to speed (6 pt per knot), and it's labelled with the speed at the scenario clock. The arrow is grey when the station is off or the clock is beyond its time range from its record. Drag a hand-entered station's arrow to move it.
- **Animate wind** in **Map Options** draws moving streaks of the interpolated wind field at the clock, from both open-data and hand-entered winds. The streaks are dark on the standard map and white on imagery or the dark-mode map. Use them to check the field the drift actually sees, for example to spot a hand-entered station that's bending the model wind.
- Tap a wind arrow to open the **Wind** manager with that observation selected.

## Turning winds off

- **Use this station** in the list turns one hand-entered station off or back on.
- **Stations** → **Turn all off** or **Turn all on** acts on every hand-entered wind station.
- Open-data grid points can't be turned off one by one. Remove them all with **Clear** → **Open-data values**.
- **Leeway** and **Wind-driven current** in the sidebar turn off the use of wind altogether.

## Case study: local winds in coastal fjords

On the west coast of British Columbia, winds in the fjords and inlets often have little to do with the winds on the open coast a few miles away. The terrain channels them along the inlet, while offshore they follow the weather systems. When stations from both areas are active, interpolation blends them. The resulting field is wrong in the fjord and can also be wrong just offshore.

The lesson from CANSARP 5 holds in the app: **use only the winds that represent where the object is drifting.**

- **Object in a fjord.** Turn off the offshore wind stations, so that only stations in or near the inlet affect the drift: **Turn all off**, then switch the inlet stations back on with **Use this station**. Within range, the nearest station in each octant counts by inverse distance squared, so a single offshore station left on can still swing the wind in the inlet.
- **Object offshore.** Do the reverse: turn off the stations in the inlets. If the object is near the mouth of an inlet, think about whether the outflow wind reaches it before you turn those stations off.
- **Objects in both places.** One set of winds can't serve both. Make a separate scenario for each object, with different stations on ([Cases and scenarios](03-cases-and-scenarios.md)).
- **Open-data winds.** Model grid points can't be turned off individually, and a model may not resolve a narrow inlet. If the model wind in an inlet doesn't match what was observed there, clear the open-data winds and enter the observed winds by hand. Then watch **Animate wind** to check the resulting field.

## Differences from CANSARP 5

- CMC winds (analysed, forecast and observed, loaded from the workstation by days before and after) are replaced by open-data GEM, GFS/HRRR or best-match winds fetched over the network. There's no Watchdog and no historical CMC archive. Open-Meteo's own archive and forecast range limit which periods are available.
- Individual ship and weather station observations aren't loaded automatically. Enter them by hand.
- There's no Wind Options tab: no default range for new winds, no "New Winds" or "All Winds" apply, and no Wind Region. Each station's range is set in its own settings.
- There's no rectangle or ellipse selection to turn groups of winds on or off. Use **Turn all off**, then **Use this station** for each station.
- There's no "Disable CMC Wind" or "Disable Subjective Wind" group switch. Use **Clear** → **Open-data values** for model winds and **Stations** → **Turn all off** for hand-entered ones.
- Editing a model wind doesn't turn it into a subjective wind. Open-data values aren't edited as series.
- Wind arrows are plain arrows, not feathers with barbs, and their colour and scale can't be changed in a Map Properties dialog.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 10.*
