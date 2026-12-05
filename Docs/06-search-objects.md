# Search objects

A search object is one thing that may be adrift: a person in the water, a raft, a vessel. OpenSARP works out where each one drifts from its type, its drift start point and the wind and current. In the app, search objects are called targets and are managed in the **Targets** manager.

Use a single search object when the incident position is fairly well defined. When you know only the route the craft was following, deploy several objects along a track line (see [Track lines](07-track-lines.md)). Objects deployed that way land in the **Targets** manager and behave exactly like the others.

## Search object parameters

Four things affect an object's drift.

- **Type.** Pick one of 26 types, from PIW to ships over 300 ft. Each type also exists with or without a drogue. The type sets the default leeway and, for SRUs searching for that type, the sweep width. Apart from setting the default leeway, the type has no effect on the drift: two objects with the same leeway parameters drift identically, whatever their type.
- **Drift start point (LKP).** This is the time and position where the object started to drift: where the vessel lost power, the person went over the side, the raft was launched. The National SAR Manual calls it the last known position (LKP); IAMSAR calls it the estimated incident position (EIP). The app uses LKP.
- **Initial position error X.** X = fix error + DR error. Every object has a fix error. Add a DR error when the position was dead-reckoned.
- **Leeway.** The movement through the water caused by the wind on the object's exposed surfaces. It is set by a rate (% of wind speed), a left and a right divergence angle, and a constant (the "plus" term) that applies only above 5 kn of wind.

With the Monte Carlo model on, each object also has a leeway class, a seeding method and a relative likelihood. These are covered below.

## The Targets manager

Open **Targets** from the sidebar's **Managers** list. The **Target list** at the top shows each object's colour, label and type, LKP time (GMT) and whether it is drogued or reverse-drifting. Deactivated objects are greyed. Tap an object to select it; its properties open below the list.

You can also tap an object's LKP pin, its datum or its drift track on the map to open its properties.

Changes take effect as you make them; there is no Apply button. The drift is recalculated straight away, and the scenario saves itself a few seconds after the last edit.

### Adding a search object

Choose one of these:

- Tap **New**, then **Tap LKP on map** and tap the position.
- Tap **New**, then **At map centre**.
- Long-press (or right-click) the map and choose **Search object (LKP) here**.

A new object is a PIW (no leeway) with its LKP time set to the scenario clock, a fix error of 0.1 NM and no DR error. It gets the next colour in the palette. Set its type and its initial position error next.

### Editing a search object

The properties are grouped as follows.

**Target details**
- **Label**: a free name shown before the type.
- **Target type**: changing it resets the leeway parameters and the Monte Carlo leeway class to the defaults for that type.
- **Colour**.

**Target drift start (LKP)**
- **Time (GMT)**: the time the drift starts. This isn't necessarily where the drawn track starts (see [Drift and search area](11-drift-and-search-area.md)).
- **Position**: type the latitude and longitude, or tap the hand button (**Pick on map**) and tap the map. You can also drag the LKP pin.

**Initial position error X**. The section header shows the current X.
- **Fix error** (NM). A warning appears below 0.1 NM, the GPS value.
- **Fix error from navigation system…** fills in the fix error from the tables below.
- **DR error** (NM).
- **DR error calculator**: enter the **DR distance**, pick the **Craft**, then tap **Apply DR error**. Use the linear ruler to measure the DR distance first.

**Drift**
- **With drogue**: changing it resets the leeway parameters to the defaults for the type. Re-enter any leeway values you changed by hand.
- **Reverse drift**: drift backwards in time from the LKP (see below).
- **Deactivate**: see below.

**CANSARP leeway parameters**
- **Use leeway**: off, the object drifts with the current only.
- **Leeway** (% W).
- **Divergence left**, **Divergence right** (°).
- **Plus (W > 5 kn)** (kn).
- **Reset to defaults for type**.

The sidebar's **Leeway** switch under **Wind Forces** turns leeway off for every object without changing their own settings.

> Caution: The leeway tables assume the wind at 10 m, between 5 and 40 kn. Winds measured higher up can be much stronger than the 10 m wind. Above 40 kn, use the tables with care: high seas can reduce the wind's effect on the object. The plus term is applied only above 5 kn.

There is no type for a capsized or swamped raft. Pick the raft of the right size and enter the leeway by hand. The CANSARP 5 manual suggests 1.3 % with 35° left and right; its correction value is printed as −0.6, which should be checked against the National SAR Manual before use.

### Fix and DR error tables

These are the values the **Fix error from navigation system…** menu and the **DR error calculator** offer. They come from CANSARP 5.

Navigation system known:

| System | Fix error |
|---|---|
| GPS | 0.1 NM |
| INS | 0.5 NM |
| Radar | 1 NM |
| Loran C | 1 NM |
| Visual fix | 1 NM |
| Celestial fix | 2 NM |
| Marine radio beacon | 4 NM |
| VOR | 0.5 NM |

Navigation system unknown:

| Craft | Fix error |
|---|---|
| Ship / vessel | 5 NM |
| Submarine | 5 NM |
| Aircraft, more than 2 engines | 5 NM |
| Aircraft, twin engine | 10 NM |
| Aircraft, single engine | 15 NM |
| Submersible | 15 NM |
| Boat < 65 ft | 15 NM |

DR error, as a percentage of the DR distance:

| Craft | DR error |
|---|---|
| Ship | 5 % |
| Submarine | 5 % |
| Aircraft, more than 2 engines | 5 % |
| Aircraft, twin engine | 10 % |
| Aircraft, single engine | 15 % |
| Submersible | 15 % |
| Boat < 65 ft | 15 % |

### Monte Carlo leeway, seeding and likelihood

This section, **Monte Carlo leeway (Allen 2005)**, appears when the drift model is **Monte Carlo** or **Both** (see [Drift and search area](11-drift-and-search-area.md#monte-carlo-model)).

- **Leeway class**: a class from the USCG leeway taxonomy (Allen 2005), as distributed with OpenDrift. The app suggests one for each CANSARP type, for example a deep-ballast raft for the 4–10 person rafts. Choose a closer match if you know more about the object.
- **Downwind**, **Crosswind +**, **Crosswind −**: the class's coefficients, given as % of wind plus an offset in cm/s, with the regression standard error Syx. Each particle draws its own coefficients around these values. Half the particles drift to the right of downwind and half to the left, and they jibe from one side to the other at the rate set in **Monte Carlo** settings.

Seeding: how the particles start.

- **Around the LKP** (default). Particles start in a circular normal distribution with σ = X/2.
- **Along a release line.** Tap **Add release line end…** and tap the end of the line on the map; this represents a voyage. Set the **Position error at the end** to let the spread grow from X at the LKP to that value at the end. Particles are released along the line over the **Release window** set in **Monte Carlo** settings. **Remove release line** goes back to the LKP.
- **In an area.** Draw the area with the **Search Polygon** manager first, then tap **Seed in the search polygon (area)**. The particles start uniformly inside a copy of the polygon, and the row **Seeded in an area** shows its size. **Seed around the LKP instead** removes it.

**Relative likelihood** (0 to 10, default 1) is how likely this object is to be what is out there, compared with the scenario's other objects. The percentage shows its share. For a fishing vessel that may have sunk, you might give the vessel afloat 1, a raft 2 and people in the water 1. Unsuccessful searches shift the shares between objects (see [Probability and search effort](14-probability-and-search-effort.md)).

### Results in the properties

**Datum (CANSARP)** shows, for the datum time:
- **Time** and **Position** of the datum.
- **Total probable error E**.
- **Aground**, if the datum has reached the shore.
- **Drift**: bearing and distance from the LKP.
- **Add datum marker**: drops a "DATUM" marker at that spot.

**Monte Carlo result** shows the **Particles** (and how many are aground), the probability-weighted **Centroid** and the **Hull area**. **Use hull as search polygon** copies the convex hull into the search polygon.

### Duplicating a search object

Select an object and tap **Duplicate**. The copy has every setting of the original except its colour: it gets the first palette colour no other object uses (the least used one when all are taken), so its track stands out. "copy" is added to its label if it has one. A copy of an object deployed along a track line counts as added by hand, so redeploying the track line keeps it. The copy is selected so you can edit it.

Duplicating saves work when several objects share an LKP. Say a fishing vessel capsizes and some of the crew get into a raft while others end up in the water. Set up the vessel first, duplicate it twice, and change each copy's type; the leeway follows the type. You can also bracket an uncertain incident position: duplicate the object and move the copy's LKP to the other end of the possible area.

### Deleting a search object

Select it and tap **Delete**, or swipe left on it in the **Target list**. You can also long-press (or right-click) its pin on the map and choose **Delete**.

### Deactivating and reactivating

Turn on **Deactivate** to keep an object in the scenario without drifting it. Its pin turns grey, it has no drift track, datum or Monte Carlo cloud, and it doesn't count in the probability map. Turn **Deactivate** off to bring it back. This is useful to declutter the map, or to set aside a hypothesis you have ruled out.

### Allocating SRUs

The app has no button to allocate an SRU from the **Targets** manager. Add the SRU in the **SRUs** manager, or long-press the map and choose **SRU with CSP here**. A new SRU's **Search target** is set to the type of the first search object in the list, and its CSP is placed on that object's datum. That type is only copied, not linked to the object: if you change the object's type later, change the SRU's **Search target** as well. See [SRUs](12-srus.md).

### Reverse drift

Turn on **Reverse drift** to drift the object backwards in time from its LKP. Use it, for example, to find where debris found at a known time and place came from. A reverse drift needs the scenario clock to be earlier than the object's LKP time. See [Drift and search area](11-drift-and-search-area.md#reverse-drifts).

## Search objects and the map menu

Long-press (or right-click) the map for these actions:

- On empty water: **Search object (LKP) here** adds an object at that spot.
- With an object selected: **Move <object> LKP here** moves its LKP to that spot.
- On an object's LKP pin, datum, track or Monte Carlo cloud: **Properties** opens the object in the **Targets** manager, and **Delete** removes it.

When several objects overlap at the spot, for example ones sharing an LKP, the menu lists each of them in its own submenu. Pick the right one. You can also drag an LKP pin to move it.

## Differences from CANSARP 5

- A new object is a PIW with a fix error of 0.1 NM; CANSARP 5 used the type shown in the editor and an error of 0. CANSARP 5's manual asks for at least 0.25 NM for GPS, but the app's tables (from CANSARP 5's code) give 0.1 NM.
- The map menu adds a PIW, with no submenu of types with or without drogue. Set the type afterwards.
- Edits apply immediately; there is no Apply button and no prompt to apply.
- **Deactivate** is a switch in the object's properties rather than Activate and Deactivate buttons under the list. The list shows deactivated objects greyed, with no "Active"/"Inactive" column.
- There is no **Allocate SRU** button; the SRU's search target defaults to the first object's type.
- Long-pressing objects that are stacked on top of each other lists them all, so any one of them can be edited or deleted from the map.
- The Monte Carlo leeway class, release line, area seeding and relative likelihood are new.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 6.*
