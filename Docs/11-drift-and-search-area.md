# Drift and search area

This page covers how OpenSARP drifts the search objects: which forces it uses, how the drift timeline and the datum time work, what the map shows, and the Monte Carlo model. It ends with how the search area polygon is drawn and how its POD is worked out. The method is outlined in [Overview of search planning](04-search-planning.md).

## Selecting drift forces

The drift forces are switched on and off in the sidebar. Each switch has a status light.

| Light | Meaning |
|---|---|
| Grey | Not used (switched off) |
| Red | No data available |
| Yellow | Data available for part of the drift |
| Green | Data available |

The light reflects the datum particle of every active search object at every time step. Yellow therefore means that some object, at some time, drifted without that force: look at the coverage bands under the time slider (see [Drift timeline](#drift-timeline)). The lights are updated in every drift model.

**Current Forces**
- **Water current**: uses the currents in the scenario: measured, model (open data) and subjective.
- **Add wind current to subjective**: see below.

**Wind Forces**
- **Wind-driven current**: the current the wind drives at the surface.
- **Leeway**: the wind's push on the search objects.

### Current: preemptive or additive

At any place and time, only one current source applies. They take precedence in this order, as in CANSARP 5:

1. **Measured current** (from an on-scene drift measurement) preempts everything else.
2. **Model current** (open data: Mercator SMOC through Open-Meteo, or ECCC CIOPS-East) preempts subjective and wind-driven current. Model currents already include the wind-driven current, so the app never adds it to them.
3. **Subjective current** (entered by hand) preempts the wind-driven current, unless **Add wind current to subjective** is on. With that switch on, the two are added. Turn it on when your subjective current is a tidal or residual current that doesn't include the wind's effect.
4. **Wind-driven current** applies on its own where no other current does.

Each source applies only where it has data. A hand-entered station counts within its range of influence (10 NM and ±3 h by default for current) and an open-data grid within its period. Turned-off stations are ignored. See [Currents](09-currents.md) and [Stations and time series](08-stations-and-time-series.md).

### Leeway

Leeway is the wind's push on the exposed part of an object, added to the current. Every type except the PIW has leeway by default, with parameters set from its type (see [Search objects](06-search-objects.md)). Turn it off for one object with its **Use leeway** switch, or for all objects with the sidebar's **Leeway** switch. The sidebar switch doesn't change the objects' own settings.

Leeway uses every wind observation and open-data wind grid in the scenario that hasn't been turned off. See [Winds](10-winds.md).

### Wind-driven current

Where it applies, the wind-driven current is a fixed fraction of the wind speed, deflected to the right of downwind. The defaults are CANSARP's rule of thumb: 3 % of the wind speed at 20° (some texts give 3.3 %). Change them in **Scenario** → **Wind current**: **Factor of wind speed** and **Deflection**. The deflection is to the right in the northern hemisphere and to the left south of the equator.

With **Method** set to **Ekman drift** (CANSARP's alternative, after Madsen 1977), the current at each particle is built instead from the last 19 hours of wind there, so it lags changes in the wind; a steady wind gives about 2.7 % of its speed, about 15° to the right (left south of the equator). The drift needs wind for the 19 hours before it starts to get the full effect, and takes longer to calculate. Monte Carlo particles use the unperturbed wind history for it.

### Interpolation

At each step, the app samples the wind and current at each particle's position and time:

- Hand-entered stations: the nearest station in each of eight octants within its range of influence, weighted by inverse distance squared.
- Open-data grids: the four nearest grid points.

With **Hold last observation beyond record** on (**Scenario** → **Drift model**, on by default), the last value of a series carries on past its end. See [Stations and time series](08-stations-and-time-series.md).

## Performing a drift

There is no "drift" button. The app recalculates the drifts whenever anything that affects them changes: a search object, an observation, a setting or a force switch. The CANSARP drift is immediate. The Monte Carlo drift runs in the background, with a progress bar while it calculates.

### Drift timeline

Each object is drifted once over the whole timeline. The timeline runs from the earliest LKP (or the scenario clock, if earlier) to the latest of these:

- the datum time;
- the latest LKP;
- the end of the searches recorded and planned;
- for a live case, the present hour (within 10 days of the LKP).

The time slider under the map moves the scenario clock within the timeline. As it moves, the map shows the datums, error circles, Monte Carlo clouds and the wind and current at that time without recalculating.

- **Play drift** (the play button) steps the clock through the timeline.
- The slider snaps to the **Time step**.
- The middle label shows the datum time and the time since the LKP of the selected object.
- Bands under the slider show when wind data (indigo) and current data (cyan) exist, with a tick at each object's LKP. A drift that runs past the bands is using held values, or no data.

The menu (…) beside the slider offers:

- **Go to LKP**: the start of the timeline.
- **Go to now**.
- **Go to end**.
- **Extend timeline 6 h**, **12 h**, **24 h**, **48 h**.
- **Reset timeline length**.

The integration step is the **Time step** in **Scenario** → **Drift model** (15 min by default). Between steps, positions are interpolated linearly.

A drift longer than 10 days gives a warning. One longer than 180 days is not calculated.

### Datum time

The datum time is the scenario clock plus **Project forward**. Set the clock with the time slider, or as **Scenario clock (GMT)** in **Scenario**.

### Project forward

**Project forward** (h, in **Scenario** → **Drift model**) puts the datum time that many hours after the clock. Use it to plan for when the SRUs will be on scene. With a projection set:

- The slider stops that many hours before the end of the timeline.
- The map also draws the error circles at the clock time, besides the datum's.

### Reverse drifts

An object with **Reverse drift** on drifts backwards in time, from its LKP to the start of the timeline. The forces are the same; only the direction of time changes. To see the reverse drift, the clock must be before the object's LKP time. The timeline starts at the clock when the clock is earlier than every LKP, so set an earlier time in **Scenario** → **Scenario clock (GMT)**. Then use the slider between that time and the LKP.

On the map, a reverse drift track is dashed. In the Monte Carlo model, reverse drifts are left out of the probability map and the search updates, and capsizing doesn't apply to them.

### Changing the scenario clock

Moving the clock within the timeline only changes what is displayed. The drifts aren't run again. Setting the clock outside the timeline, or changing anything else, recalculates them.

### Deactivated search objects don't drift

A deactivated object keeps its LKP pin, greyed, but has no track, datum, error circles or Monte Carlo cloud. It doesn't count in the timeline, the probability map or the POS.

## Displaying drifts

Turn the layers on and off under **Map Options** in the sidebar: **Targets**, **Drift tracks**, **Error circle each step**. Each object is drawn in its own colour.

### Drift tracks

- **Track up to the datum time**: solid, with the datum particle's track heavier than the other eleven leeway particles'.
- **Rest of the timeline**: faint and dotted.
- **Start of the track**: the track starts at the object's LKP time, whatever the clock. While the datum time is before the LKP (after it, for a reverse drift), only the faint track is drawn, with no datum or error circles.
- **Datum**: a pin at the datum particle's position, with the datum time and E. It becomes a warning triangle if the datum has gone aground.

Tap a track, a circle or the datum to open the object's properties. **Datum (CANSARP)** there gives the datum position, E, and the drift's bearing and distance from the LKP.

### Error circles

At the datum time, each particle has a circle of radius E (see [Total probable error](04-search-planning.md#total-probable-error)). The datum particle's circle is drawn heavier and lightly shaded. With leeway, the other eleven particles' circles cover the leeway "sausage".

**Error circle each step** adds circles along the track so far, about 24 of them evenly spaced, to show how the error grows.

### Stranding on the shoreline

With **Stop drifts at the shoreline** on (**Scenario**, on by default), a particle stops where its path first meets the coast. This applies to CANSARP particles and Monte Carlo particles alike. The shoreline is GSHHG's full-resolution coast, which leaves out islands smaller than a few hundred metres, and Antarctica. The setting applies to every scenario.

- **Monte Carlo seeding**: particles seeded on land are redrawn at sea.
- **Warnings**: with the CANSARP drift on, the sidebar's **Results** shows a warning when an LKP is on land ("the LKP is on land, so it does not drift") and when a datum reaches the shore, with the time.
- **Properties**: **Datum (CANSARP)** shows **Aground**, and **Monte Carlo result** counts the particles aground.

## Monte Carlo model

Choose the model in **Scenario** → **Drift model** → **Model**, or in the **Monte Carlo** manager under **Drift model**:

- **CANSARP (deterministic)**: the datum and error circles only.
- **Monte Carlo**: the ensemble only.
- **Both** (default): draws both.

The ensemble follows Breivik & Allen (2008) and MET Norway's OpenDrift Leeway model:

- **Seeding**: each active object is seeded as particles around its LKP (circular normal, σ = X/2), along a release line or inside an area (see [Search objects](06-search-objects.md#monte-carlo-leeway-seeding-and-likelihood)).
- **Leeway**: each particle gets its own leeway coefficients from the object's leeway class.
- **Crosswind side**: half the particles go right of downwind and half go left, and they can jibe from one side to the other.
- **Wind**: perturbed independently at every step.
- **Integration and forces**: the same two-pass integration, current precedence and force switches as the CANSARP drift.

Settings in the **Monte Carlo** manager:

| Setting | Default | Notes |
|---|---|---|
| **Particles per target** | 2,500 | 100 to 10,000. The USCG uses 2,500, 5,000 or 10,000 (Hillier 2008). Fewer run faster but give a noisier map; after a good search the remaining probability sits in few particles. Scenarios made before this default keep their own value. |
| **Release window** | 0 h | Particles are released evenly over this time from the LKP time (along the release line, if there is one). 0 releases them all at once. |
| **Random seed** | 1 | The same seed gives the same ensemble. Change it to check that a result isn't a sampling accident. |
| **Wind σ** | 2.6 m/s | Per component, drawn each step (Breivik & Allen 2008). |
| **Current σ** | 0 m/s | Per component, drawn each step. Off in the operational model; see the caution below. |
| **Jibing probability** | 4 %/h | Chance per hour that a particle changes side of downwind (OpenDrift default). |
| **Capsizing in strong wind** | off | Chance per hour 0.5 + 0.5·tanh((W − threshold)/5 m/s), 50 % an hour at the **Wind threshold** (30 m/s). A capsized object keeps 40 % of its leeway. Forward drifts only. |

The **Display** switches are **Particles**, **Probability map (50 % / 90 %)** and **Convex hull**. **Probability grid: N cells** sets roughly how many cells span an object's cloud (default 40). Under **Results at** the datum time, the manager lists each object's particles, the particles aground and the hull area, and the **POS of planned searches**. **Searches…** opens the **Searches** manager.

On the map, each object's cloud appears in its colour, with:

- its convex hull, dashed;
- an **MC centroid** pin at the probability-weighted centre;
- its release line or seeding area, dotted.

The probability map is a heat scale over all objects together. Each object counts by its current likelihood, and the 50 % and 90 % areas are outlined. For how searches change the probabilities, see [Probability and search effort](14-probability-and-search-effort.md).

> Caution: The drift is only as good as the wind and current behind it. Hillier (2008) tested CANSARP's drift, and a Monte Carlo variant, against 12 drifting buoys on the Newfoundland Shelf. Drifts based on climatological or model currents (CNOOFS, Mercator) came out 2–3 times too short over 48 h, and the error lay mainly along the current. When you rely on model currents, consider a larger **Drift error factor** for the CANSARP datum, or a **Current σ** of 0.05–0.1 m/s for the Monte Carlo cloud. Check the currents against any on-scene drift measurement and enter that as a measured current: it then takes precedence over the model.

## The search area polygon

The search area is the **Search Polygon**, drawn in purple. Open **Search Polygon** from the sidebar's **Managers** list.

To draw it by hand:

1. Tap **Add points on map**, then tap the corners in order.
2. Tap **Stop adding points**.

You can also long-press (or right-click) the map and choose **Search polygon point**. To move a point, drag it on the map. To delete one, swipe left on its row, or long-press it on the map and choose **Delete point**. **Clear polygon** removes them all.

To build it from the drift results, use the buttons under **From drift results**:

- **Box around datum circles**: a rectangle around every particle's error circle at the datum time, for all objects. This is the usual IAMSAR area built from the datum circles.
- **Monte Carlo convex hull**: the hull of every object's particles at the datum time.

**Use hull as search polygon** in an object's **Monte Carlo result** takes the hull of that object alone.

With three points or more, the **Area** section shows the polygon's **Area** (NM²) and, once there are SRUs, its **Total POD**.

### Probability of detection over the area

**Total POD** is the area-weighted POD over the polygon, worked out the same way as in CANSARP 5:

1. The app divides the polygon into small cells.
2. A cell covered by one SRU's pattern gets that SRU's POD, from its coverage and search number.
3. Where patterns overlap, the coverages and search numbers are combined.
4. Cells that no pattern covers count as zero.

So the Total POD falls when the area is larger than the patterns cover. Without a polygon, the area is the union of the pattern areas. The figure is also shown as **Total POD (CANSARP)** in the sidebar's **Results**. See [Probability and search effort](14-probability-and-search-effort.md) and [Search patterns](13-search-patterns.md).

## Differences from CANSARP 5

- The wind-driven current turns left of downwind south of the equator, with either method; CANSARP always turned it right.
- Model currents come from open data (Mercator SMOC, ECCC CIOPS-East), not the CMC, IML, Grand Banks, tidal or sea grids. There is no per-source switch to disable CMC or subjective winds as a group; turn stations off one by one instead.
- Adding wind data doesn't switch leeway on; the sidebar switches are on by default.
- Drifts are integrated once over a timeline and shown at the clock with the time slider, instead of being re-run on each clock change. There is no option to keep or clear old drift tracks.
- **Error circle each step** draws about 24 circles along the track rather than one every 15 minutes.
- Stranding on the shoreline, the Monte Carlo model, capsizing and the probability map are new.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 11.*
