# Worked example: fishing vessel Zebellos (trackline overdue)

This walkthrough plans the search in the Zebellos exercise, which the Maritime Search Planning course uses to teach manual planning for a vessel overdue on a trackline. It follows the case study at the end of the CANSARP 5 manual, step for step where the app works the same way. Where it doesn't, the step says what to do instead.

Along the way you will use markers, saved views, the range rulers, the trackline and target deployment, subjective currents and winds, the online charts, an SRU with a custom track, and the ways OpenSARP evaluates coverage. At the end, you turn off leeway divergence to reproduce the manual method's single drift track.

## The case

### Scenario

On 9 June at 2000Z, JRCC Victoria learns that the trawler ZEBELLOS (20 m) is overdue at Egg Island (51°15'N, 127°50'W). The vessel was last reported leaving its anchorage at Nissen Bight, 50°48.5'N, 128°18.8'W, at 09/1500Z. The skipper intended to steer for the Nahwitti Bar fairway buoy and then direct to 0.5 NM east of Egg Island. Average speed made good on these courses is estimated at 9 kn.

The manual's scenario text gives the departure as "09/2500 (UTC)". Its steps use 1500Z, and so does this walkthrough.

### On-scene conditions

- Visibility: 20 NM
- Sea state: 1 m swell (3.3 ft)

### Environmental data

Average total water current (TWC):

| Location | Set | Drift |
|---|---|---|
| Nissen Bight | 333°T | 1.0 kn |
| Nahwitti Bar fairway buoy | 280°T | 1.5 kn |
| Egg Island | 240°T | 2.0 kn |

The manual's steps enter the Nissen Bight current as 330°T. Either value will do.

Average surface wind: NW (315°T) at 15 kn.

### Effort allocation

CCGC Cape Sutil, now off Cape Scott, can be tasked for a visual search starting at 2000Z.

- Type: 47 ft lifeboat
- Maximum speed: 25 kn
- Search speed: 15 kn
- Crew: 4, rested

### Assumptions

As in the manual exercise:

- The Sutil's position at 2000Z is the commence search point (CSP).
- Nissen Bight is within 6 NM of that position, so the datum need not be extended before the search starts.
- The Zebellos navigates by GPS.
- Winds and currents stay constant throughout.

### Chart

The manual exercise plots on chart 3605, *Quatsino Sound to Queen Charlotte Strait*. In OpenSARP, turn on **CHS ENC (online)** under **Map Options** in the sidebar to see the Canadian Hydrographic Service vector charts for the area (network needed). See [Charts and map display](16-charts-and-map-display.md).

## 1. Create the case and set the clock

1. In the sidebar, tap **New Case / Scenario**.
2. Enter **Case name** `Zebellos` (the year is put in front) and **Scenario name** `Plan1`. Turn on **Training exercise**. Tap **Create**.
3. Optionally, open **Scenario** under **Managers** and enter your name in **SAR mission coordinator**. This replaces CANSARP 5's SMC login.
4. Tap the clock at the bottom right of the screen. Set **Scenario clock (GMT)** to 2007-06-09 15:00, the LKP time. Set **Arrow increment** to **1 hour**.

See [Cases and scenarios](03-cases-and-scenarios.md).

## 2. Set up the view

1. Tap **Go To** in the toolbar. Enter 51 00N, 128 05W in **Position** and tap **Go To**.
2. Pinch to zoom until the north end of Vancouver Island fills the map, from Cape Scott to Egg Island.
3. To keep this view, open **Views** under **Managers**. Enter **View name** `Zebellos area` under **Save current view** and tap **Save**. Later, tap **Load** next to it to return here.

## 3. Set the on-scene conditions

1. Open **Scenario** under **Managers**.
2. Under **On-scene conditions**, enter **Visibility** 20 NM and **Sea state (wave height)** 3.3 ft. The app takes sea state in feet: 1 m = 3.3 ft.
3. Leave **Model** at **Both**, so you get the CANSARP datums of the manual and the Monte Carlo cloud for the probability steps.
4. Open **Monte Carlo** and set **Particles per target** to 2,500 or more.

The manual's drift ignores land. **Stop drifts at the shoreline** (in **Scenario**) stops particles where they reach the coast. Leave it on for a real case. For an exact comparison with the manual plot, turn it off.

## 4. Mark the key positions

Markers make the trackline and the custom track easier to place. Marker IDs are limited to 8 characters, so the names are shorter than in the manual.

1. Open **Markers** under **Managers**.
2. Add Nissen Bight:
   1. Tap **New at map centre**. A marker M1 is added and selected.
   2. Under **Marker details**, set **ID (1–8 characters)** to `NISSEN`.
   3. In **Position**, enter Lat `50 48.5N` and Lon `128 18.8W`, then press Return.
   4. Leave **Time** off.
3. Add Egg Island the same way: ID `EGG`, 51 15.0N, 127 50.0W.
4. Add the destination, 0.5 NM east of Egg Island: ID `DEST`, 51 15.0N, 127 49.2W. To check the position, choose **Variable Range Ruler** from **Rulers** in the toolbar. Tap the EGG marker, then tap due east until the readout shows **Radius** 0.50 NM. DEST should sit on the circle. Tap **Done**.
5. Hide the Egg Island marker so it isn't mistaken for the destination: select EGG and turn off **Show label** and **Show symbol** under **Display options**.
6. Add the Nahwitti Bar fairway buoy:
   1. Turn on **CHS ENC (online)** under **Map Options**.
   2. Zoom in west of Hope Island and find the fairway buoy on the chart.
   3. Long-press (or right-click) on the buoy and choose **Marker here**.
   4. Set the ID to `NAHWITTI`.
7. Add the Sutil's starting point:
   1. Find Cape Scott, the point west of Nissen Bight.
   2. Long-press (or right-click) in Scott Channel off the cape and choose **Marker here**.
   3. Set the ID to `SUTIL`. Pick a ship symbol in **Symbol** so it stands out.
8. Turn **CHS ENC (online)** off again if the chart clutters the map.

## 5. Add the trackline

The trackline is the Zebellos's intended route. It is entered in the **Waypoints** manager. See [Track lines](07-track-lines.md).

1. Check that the scenario clock still reads 2007-06-09 15:00Z.
2. Open **Waypoints** under **Managers**.
3. Tap **Add waypoints on map**. Tap the NISSEN marker, then NAHWITTI, then DEST. Tap **Stop adding waypoints**.
4. Check each waypoint's position in the list and type the exact position where it is off its marker.
5. Under **Target speed and timing**, leave **Timing** at **By speed**, and set **Target speed** to 9 kn and **Time at WP1** to 2007-06-09 15:00. The list now shows the time the Zebellos would reach each waypoint, and **Length** the length of the route.

## 6. Deploy the search objects

Deploy one search object at each waypoint. The Zebellos is 20 m, or 65.6 ft, so it is a **Power boat 66-90 ft**.

1. In **Waypoints**, under **Initial position error**, set **Fix error** to 0.25 NM, the value the manual uses for GPS (the app's GPS value is 0.1 NM). As in the manual's steps, leave **DR error** at 0 and **DR error growth** at **Fixed**, because the vessel is on GPS.
2. Under **Deploying targets**, set **Deploy** to **At waypoints**.
3. Open **Undrogued types**. Turn off **1 person raft**, which is selected by default, and turn on **Power boat 66-90 ft**. Check that nothing is selected under **Drogued types**.
4. Tap **Deploy Targets**. Three targets, labelled WP1, WP2 and WP3, are created with the waypoint times and the 0.25 NM fix error, and the **Targets** manager opens. If you change the deployment settings and tap **Redeploy Targets**, the three are replaced.
5. Check the leeway under **CANSARP leeway parameters**. For this type the defaults are **Leeway** 4 % W, **Divergence left** and **Divergence right** 45°, and **Plus (W > 5 kn)** 0 kn, with **Use leeway** on.

See [Search objects](06-search-objects.md).

## 7. Add the currents and the wind

The currents are estimates, so they go in as subjective currents. No time is given for them and they are assumed constant, so give each a time range of 12 h instead of the default 3 h. The default ranges of influence (10 NM for currents, 100 NM for wind) cover the drift area. See [Stations and time series](08-stations-and-time-series.md), [Currents](09-currents.md) and [Winds](10-winds.md).

1. Add the Nissen Bight current:
   1. Open **Currents** under **Managers**.
   2. Tap **Add observation** → **Tap position on map**, and tap near the NISSEN marker. (Or long-press near it and choose **Current observation here**.)
   3. Under **Observation**, set **Station** to `Nissen`. Leave **Time (GMT)** at 15:00Z. Enter **Speed** 1.0 kn and **Direction towards** 333°T.
   4. Under **Station Nissen**, leave **Type** at **Subjective** and **Range of influence** at 10 NM. Set **Time range** to 12 h.
2. Add the Nahwitti current the same way near the NAHWITTI marker: station `Nahwitti`, 1.5 kn towards 280°T, time range 12 h.
3. Add the Egg Island current near the DEST marker: station `Egg`, 2.0 kn towards 240°T, time range 12 h.
4. Add the wind:
   1. Open **Wind**. Tap **Add observation** → **Tap position on map**, and tap in the middle of the area, a little northwest of NAHWITTI.
   2. Set **Station** to `Average`, **Speed** to 15 kn and **Direction from** to 315°T.
   3. Leave **Range of influence** at 100 NM and set **Time range** to 12 h.

**Hold last observation beyond record** (in **Scenario**, on by default) also keeps each value in force after its time range ends.

## 8. Choose the drift forces

The currents given are total water current, so they already include tidal, sea and wind-driven currents. They shouldn't be added to any of those. Leeway, the wind's push on the hull, still applies.

In the sidebar:

1. Under **Current Forces**, turn on **Water current**. Leave **Add wind current to subjective** off, because the values are TWC. With it off, a subjective current replaces the wind current wherever it applies. This is CANSARP 5's "preemptive" setting.
2. Under **Wind Forces**, turn off **Wind-driven current** and turn on **Leeway**.

No open data is loaded in this scenario, so no model current takes precedence over the subjective currents. The status light beside each force shows whether it has data.

## 9. Drift the search objects and mark the datums

The Sutil starts at 2000Z. Find the first object's datum at that time, estimate how long the Sutil needs to reach the second object's area, find that datum at the arrival time, and do the same for the third. Mark each datum for use when you lay out the Sutil's track.

The app calculates the drift over the whole timeline at once. Moving the clock only shows another moment, so there is no screen to refresh.

1. Set the clock to 20:00Z: tap the forward arrow next to the clock five times, or drag the time slider under the map.
2. Mark the first datum:
   1. Open **Targets** and select WP1.
   2. The **Datum (CANSARP)** section shows its **Time**, **Position**, **Total probable error E** and **Drift**. Tap **Add datum marker**. A marker named DATUM is added at the datum, with the datum time.
   3. Open **Markers**, select the new DATUM marker and set its ID to `TD1` (total drift 1).
3. Estimate the run to the second area:
   1. Choose **Linear Range Ruler** from **Rulers** in the toolbar.
   2. Tap SUTIL, then TD1, then the centre of the WP2 drift area. The readout shows the total **Range**, about 15 NM. At 15 kn that is about 1 hour.
   3. Tap **Done**.
4. Set the clock to 21:00Z. Select WP2 in **Targets**, tap **Add datum marker**, and rename the marker `TD2`.
5. Measure from TD2 to the centre of the WP3 drift area with the linear ruler: about 20 NM, which is 80 minutes at 15 kn.
6. Set the clock to 22:20Z. Select WP3, tap **Add datum marker**, and rename the marker `TD3`.

To change the clock to a time the arrows don't reach, tap the clock and set **Scenario clock (GMT)** directly.

## 10. Task the Cape Sutil

With a power boat as the search object and 20 NM visibility, the sweep width is wide enough to cover each area in a single pass. Use a custom track from the Sutil's starting point through the three datums rather than a pattern with several legs. See [SRUs](12-srus.md) and [Search patterns](13-search-patterns.md).

1. Turn off **Drift tracks** under **Map Options** so the markers are easy to see. Tap **Center on Targets** in the toolbar and pan until SUTIL and the three TD markers are all in view.
2. Long-press (or right-click) the map at the SUTIL marker and choose **SRU with CSP here**. The **SRUs** manager opens with the new SRU. There is no SRU database in the app, so the unit is entered by hand.
3. Under **SRU details**:
   1. Set **SRU ID** to `CAPE SUTIL`.
   2. Check that **Search target** is **Power boat 66-90 ft**. It is copied from the first search object.
   3. Set **SRU type** to **Small boat (less than 65 ft)** and **Search speed** to 15 kn.
   4. Leave **Navigation** at **GPS**. To match the manual exactly, type 0.25 in **Navigation error Y**.
4. Under **SRU calculation**, leave **Automatic Fw / Fv** on and **Ff (fatigue)** at 1.0, because the crew is rested. You should see:
   - **Uncorrected sweep W₀** 14.0 NM
   - **Fw (weather)** 0.90 (sea state over 2 ft, large object)
   - **Fv (speed)** 1.00
   - **Corrected sweep W** 12.6 NM
5. Set **Endurance** to 2 h. As in the manual, this only keeps the starting custom line short enough to handle.
6. Under **Search pattern**, set **Pattern type** to **Track line (custom)**. A two-leg line appears from the CSP.
7. Draw the Sutil's track:
   1. Tap **Add track-line points on map**.
   2. Tap SUTIL, then TD1, TD2 and TD3, zooming in as needed. The first tap replaces the default line and sets the CSP.
   3. Tap **Stop adding points**.
   4. To adjust the track, drag the points labelled TL1 to TL3, or type their positions in the **Point 2** to **Point 4** fields under **Search pattern**. To remove one, long-press (or right-click) it and choose **Delete track point**. To start again, tap **Clear track line**.
8. Under **Search**, set **Search starts** to 2007-06-09 20:00.
9. Raise **Endurance** to 3 h. Once you have drawn the track, endurance no longer changes it, but it sets how far the timeline runs, so the slider reaches the end of the search. **Track to fly** gives the track length and **Time to fly the pattern** the hours the Sutil needs to fly it; an orange **More than available** warning means the endurance is too short.

The manual drags the default line's ends and inserts a node mid-segment with the middle mouse button. In the app you tap the turning points in order instead; to add one mid-segment, touch and hold a point's field and choose **Insert point before**.

## 11. Evaluate the coverage

CANSARP 5 judged coverage with its **Sweep Width** and **Body of Water Searched** display options. For the first, turn on **Searched swath** under **Map Options**: the Sutil's track is shaded 12.6 NM (W) wide. The app has no Body of Water Searched display. Use these checks as well.

### Datum circles against the sweep width

The Sutil detects the Zebellos out to about half a sweep width either side of its track: W/2 = 6.3 NM. A datum is covered when its whole circle of radius E lies within 6.3 NM of the track at the time the Sutil passes.

1. Turn **Drift tracks** back on.
2. Set the clock to 22:20Z. Choose **Variable Range Ruler**. Tap a point on the track abreast of TD3, then tap again 6.3 NM away, square to the track. The far edge of the WP3 datum circle should be no farther from the track than the ruler's edge. Repeat for TD2.
3. Set the clock back to 20:00Z and check WP1 the same way. At 22:20 its circle has grown slightly beyond the sweep width, but at 20:00, when the Sutil was there, it was smaller and inside.

### Total POD

1. Open **Search Polygon** and tap **Box around datum circles**.
2. **Total POD** (in the polygon manager and the SRU list) is the share of the box within the Sutil's 12.6 NM corridor, times the POD for coverage 1 (78 %). See [Search patterns](13-search-patterns.md).

### Probability of success over the drifting particles

This check has no equivalent in CANSARP 5. It replaces Body of Water Searched, and it doesn't depend on the clock being near the time of the search. See [Probability and search effort](14-probability-and-search-effort.md).

1. Open **Searches** under **Managers**.
2. Under **Search objects**, **Planned searches, if it is this** gives the Sutil's POS against each waypoint object. **Planned searches, all objects** weights them by their likelihood: equal by default. If the vessel is more likely near one waypoint, raise that object's **Relative likelihood**.
3. Turn on **Show their effect on the map as they fly** and **Probability map (50 % / 90 %)** (in **Monte Carlo**). Play or drag the time slider from 20:00Z to the end of the search. The Sutil's dot moves along its track, and the particles fade where it passes.

If the Sutil searches and finds nothing, tap **Record as searched, not found**. The probability map then moves to the water it didn't cover, ready for the next search.

## 12. Leeway divergence and the manual method

CANSARP computes leeway from four parameters: the leeway rate, a constant, and divergence angles to the left and right of downwind. The divergence spreads the drift into the "SAR sausage". The manual method uses no divergence and gives a single drift track. To reproduce it, set both divergence angles to zero but keep the leeway rate and constant. Don't turn leeway off.

Do this in a copy of the scenario, so Plan1 stays as it is (the manual calls the copy Plan1-NoLD).

1. Tap **New Case / Scenario**. Choose **New scenario in** your case and enter **Scenario name** `Plan1-NoLD`. Turn on **Copy targets, SRUs and data from the current scenario** and tap **Create**.
2. In **Scenario**, set **Model** to **CANSARP (deterministic)**. The divergence angles only affect the CANSARP drift. The Monte Carlo model has its own crosswind leeway.
3. In **Targets**, select each of WP1, WP2 and WP3 and set **Divergence left** and **Divergence right** to 0.
4. Mark the datums without divergence:
   1. Set the clock to 22:20Z. Select WP3, tap **Add datum marker**, and in **Markers** rename it `TD3-NLD`. Set **Colour** to **Red**.
   2. Repeat at 21:00Z for WP2 (`TD2-NLD`) and at 20:00Z for WP1 (`TD1-NLD`).
5. Compare the red markers with the total drift plotted on chart 3605 in the manual exercise. Turn on **CHS ENC (online)** to see the chart behind them.

Without divergence, the datum error loses its leeway divergence term Le, so the circles are also smaller than in Plan1. Plan the real search on Plan1.

## Differences from CANSARP 5

- There is no login. The SMC's name goes in **SAR mission coordinator** in **Scenario**.
- Views are made by pinching and panning, and saved in the **Views** manager. There are no zoom-box, re-centre or scale tools.
- Marker IDs are limited to 8 characters. Positions can be typed with spaces (50 48.5N) or with CANSARP's colons (50:48.5N).
- Marine chart 360501 (BSB raster) is replaced by the CHS or NOAA online ENC services and imported S-57 cells. There is no chart lock.
- Trackline waypoints are placed by tapping, then dragged or typed. There is no **Lock Track Line**.
- The drift is integrated over the whole timeline. The clock and slider show any time without **Refresh Screen**.
- **Add datum marker** puts a marker on the computed datum, instead of a marker placed by eye at the centre of the arc.
- There is no SRU database. The Cape Sutil is entered as a new SRU.
- The custom track is drawn by tapping turning points in order. Nodes are inserted with **Insert point before** rather than with the middle mouse button, and there is no **Reset** button (use **Clear track line**).
- **Searched swath** under **Map Options** replaces the **Sweep Width** display option. There is no **Body of Water Searched** display: use the ruler check against W/2, **Total POD** over a polygon, and the Monte Carlo POS.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), tutorial "Fishing Vessel Zebellos (Trackline Overdue)".*
