# SRUs and the SRU manager

Once the search objects have been drifted and you know roughly where to search, you assign search and rescue units (SRUs) to the search. Everything about an SRU lives in the **SRUs** manager: what it is, what it is looking for, how wide it sweeps, how long it can stay on scene, how it gets there, and the search pattern it will fly or steam.

This chapter covers the SRU itself. The pattern geometry, the pattern handles on the map and POD are in [Search patterns](13-search-patterns.md). Recording a search that has been carried out is in [Probability and search effort](14-probability-and-search-effort.md).

## Opening the SRU manager

Tap **SRUs** under **Managers** in the sidebar. You can also tap an SRU's pattern, track or CSP flag on the map: the manager opens with that SRU selected.

The manager has these parts, from top to bottom:

- **SRU list**: one row per SRU, with its icon (ship, helicopter or aeroplane, in the SRU's colour), name, pattern type, SRU type and its POD. A checkmark marks the selected SRU. Under the list are **New**, **Duplicate** and **Delete**, then **Total POD** for all SRUs together and, when the Monte Carlo model runs, **POS over Monte Carlo particles**.
- **SRU details**: what the unit is.
- **SRU calculation**: sweep width, coverage and endurance.
- **Transit**: getting to and from the search area.
- **Search pattern**: see [chapter 13](13-search-patterns.md).
- **Search**: when the search starts, and recording it once done.
- **Resource details**: free-text tasking information.

There is no **Apply** button. Every change takes effect right away, and the pattern, POD and POS are recalculated as you type.

## SRU details

### SRU ID

The name in the **SRU ID** field identifies the SRU in the list, on the map (CSP flag, start and recovery pins, the dot on its track) and in printed reports. New SRUs are named **SRU-1**, **SRU-2** and so on. Give each one a short, distinct name, such as its call sign. Names may contain spaces and have no length limit, but short names are easier to read on the map.

### Colour

**Colour** sets the colour of the SRU's pattern, track, CSP flag and list icon. New SRUs take the next colour in the palette. Change it if two patterns look too alike, or if a colour is hard to see on the chart or base map you are using.

### Search target

**Search target** is the type of search object the SRU is looking for. It sets the uncorrected sweep width and the Fw and Fv corrections, and through them the track spacing. Drogues do not change sweep width, so there is nothing to set for them here.

The SRU isn't linked to any particular search object in the scenario, only to a type. A new SRU starts with the type of the first search object in the **Targets** manager (person in water if there is none). If you later change or delete that search object, the SRU stays as it is.

If one SRU is searching for several kinds of object, set **Search target** to the one with the narrowest sweep width. For example, if a ship and its crew in the water may both be out there, plan for the persons in the water. The pattern will then be packed tightly enough for the harder object. The Monte Carlo search update doesn't need this compromise: it works out every search object's detection with that object's own sweep width (see [chapter 14](14-probability-and-search-effort.md)).

### SRU type

**SRU type** is the kind of unit and, for aircraft, its search altitude:

- **Fixed wing, 300 ft** to **Fixed wing, 3000 ft**
- **Helicopter, 300 ft** to **Helicopter, 3000 ft**
- **Vessel (more than 65 ft)**
- **Small boat (less than 65 ft)**

The type selects the sweep width table and the speed correction Fv. When you switch between an aircraft type and a vessel type, the app resets **Correction factor** to that type's default (0.85 for aircraft, 1.0 for vessels). When you switch between fixed wing, helicopter and surface unit, it also sets **Search speed** to 140, 50 or 5 kn, as CANSARP 5 did. Check the speed after you change the type. Switching between aircraft and vessel also resets a sector pattern's **CSP at sector centre** to that type's default (see [chapter 13](13-search-patterns.md#sector-search)).

If the sweep width table gives no sweep width for the SRU type, search target and visibility (low aircraft altitudes in poor visibility, for example), an orange **Insufficient visibility** warning appears under the sweep width, as in CANSARP 5. If a **Cloud ceiling** is entered in the **Scenario** settings, an orange warning appears when an aircraft's search altitude is at or above it.

### Search speed

**Search speed** (V, kn) is the speed while searching, not the transit speed. It sets Fv for aircraft, and with the on-scene endurance it sets how much track the SRU can cover. As a guide, CANSARP 5 used 140 kn for fixed wing, 50 kn for helicopters and 5 kn for vessels. New SRUs in the app start at 10 kn, so set the real speed every time.

### Navigation and navigation error Y

**Navigation** is the SRU's navigation system. Choosing one fills in **Navigation error Y** with the standard error for that system. You can then type a different value.

| Navigation | Y (NM) |
|---|---|
| GPS | 0.1 |
| Radar | 1.0 |
| Loran C | 1.0 |
| Inertial (INS) | 0.5 |
| Visual fix (3 lines) | 1.0 |
| Celestial fix (3 lines) | 2.0 |
| Marine radio beacon (3 beacons) | 4.0 |

The GPS value is 0.1 NM, as in IAMSAR and the later CANSARP 5 sources. The 2008 manual gave 0.25 NM.

Y is part of the total probable error of every datum: E = fs · √((De·k + Le)² + X² + Y²) (see [Drift and search area](11-drift-and-search-area.md)). With several SRUs in the scenario, the largest Y of any SRU is used for all search objects. That includes SRUs whose **Visible** toggle is off, as in CANSARP 5. When you delete the SRU with the largest Y, the datum circles shrink right away.

### Search number

**Search number** (1 to 20) counts how many times the area has been searched, this search included. It enters the POD formula (see [chapter 13](13-search-patterns.md)). A new SRU takes **Default search number** from [Scenario settings](05-scenario-settings.md) under **On-scene conditions**. After that, each SRU keeps its own value.

### Visible

Turning **Visible** off hides the SRU's pattern from the map. A hidden SRU is also left out of **Total POD**, the Monte Carlo POS and the planned searches. It does the same job as minimising a pattern in CANSARP 5. To hide every pattern at once, turn off **Search patterns** under **Map Options** in the sidebar. That only changes the display.

## SRU calculation

### Uncorrected sweep width W₀

**Uncorrected sweep W₀** is read from the National SAR Manual sweep width tables (Annex 7D) as CANSARP 5 holds them. The tables give one value per SRU type and search target, at visibilities of 1, 3, 5, 10, 15, 20 and 30 NM. Between those visibilities the app interpolates linearly. Outside the range it uses the nearest end value. Visibility is set in [Scenario settings](05-scenario-settings.md) → **On-scene conditions** → **Visibility**.

### Weather factor Fw

With **Automatic Fw / Fv** on, **Fw (weather)** comes from the sea state in **Sea state (wave height)** (Scenario settings) and the search target:

| Sea state | Search targets up to **Power boat 26-40 ft** | **Power boat 41-65 ft** and later in the list (larger power boats, all sailboats, ships) |
|---|---|---|
| under 2 ft | 1.0 | 1.0 |
| 2 to 4 ft | 0.5 | 0.9 |
| over 4 ft | 0.25 | 0.9 |

This is CANSARP 5's version of the National SAR Manual weather correction factor. The split follows the order of the search target list.

### Speed factor Fv

**Fv (speed)** comes from the National SAR Manual aircraft speed correction tables, by SRU type and search target. The tables have columns for 60, 90, 120, 140, 150, 180 and 210 kn. Speeds in between are interpolated, and speeds outside that range use the nearest end value. For vessels the tables are flat, so Fv is 1.0.

### Overriding Fw and Fv

Turn **Automatic Fw / Fv** off to type your own **Fw (weather)** and **Fv (speed)**. Do this when local guidance or on-scene reports call for other values. While the toggle is off, the values you typed are also used for every search object type in the Monte Carlo search update.

### Fatigue factor Ff

**Ff (fatigue)** is 1.0 for a rested crew. Set it to 0.8 when the crew is probably fatigued. The National SAR Manual describes the signs as missed communications, memory problems, irritability, and taking longer to complete tasks or make decisions.

### Corrected sweep width W

**Corrected sweep W** = W₀ · Fw · Fv · Ff. It can't be edited directly. Together with **Coverage C** it gives the track spacing of a pattern that is sized from endurance.

### Coverage C (requested coverage)

**Coverage C** is the coverage factor you ask for: C = W / S, where S is the track spacing. When the pattern is sized from endurance, the app sets S = W / C. The default of 1.0 spaces the tracks one sweep width apart. Lower it when time or resources are short. Raise it when the area is small and there is effort to spare. Only the parallel track and expanding square use it. The coverage a pattern actually achieves after you edit it appears as **Coverage achieved** under **Search pattern**.

### Endurance

**Endurance** (h) is the total time the SRU can be tasked for. If you use the transit fields (below), enter the full endurance, transit included. If you already know the transit time, or how long the SRU will have on scene, it is often simpler to leave **Use transit time** off and type the time on scene here.

### Correction factor (aircraft)

**Correction factor** scales the on-scene endurance. An aircraft spends part of its time on scene turning outside the area at the end of each leg, navigating and going back to check sightings. CANSARP 5 allowed for this with 0.85 for fixed wing and helicopters, and the app does the same. For vessels the factor is 1.0. You can type any other value.

### On-scene endurance and available track

The on-scene endurance is:

  on-scene endurance = (endurance − transit time) × correction factor

The track the SRU can cover is:

  total track = V × (endurance − transit time) × correction factor

With **Use transit time** off, transit time is zero. **On-scene endurance** is displayed only in the **Transit** section, once transit is turned on. A pattern sized from endurance uses exactly this total track (see [chapter 13](13-search-patterns.md)).

Under **Search pattern**, **Time to fly the pattern** is **Track to fly** ÷ search speed. If it is longer than the on-scene endurance, an orange warning appears: **More than available: on-scene endurance is *x* h.** This happens once you have edited the pattern by hand, or with long transits. Shorten the pattern, or accept that the SRU won't finish it.

### POD

**POD** is this SRU's probability of detection, from the coverage its pattern achieves and its search number. The formula is in [chapter 13](13-search-patterns.md).

## Default values

A new SRU from **New** or from the map starts with these values. The wizard's first SRU uses the type, speed, endurance and pattern you chose in the wizard instead.

| Parameter | Default |
|---|---|
| SRU ID | SRU-n (next number) |
| Colour | next in the palette |
| SRU type | Vessel (more than 65 ft) |
| Search target | type of the first search object; Person in water (PIW) if none |
| Search speed | 10 kn |
| Navigation | GPS |
| Navigation error Y | 0.1 NM |
| Search number | Default search number from Scenario settings (1) |
| Automatic Fw / Fv | on |
| Ff (fatigue) | 1.0 |
| Coverage C | 1.0 |
| Endurance | 4 h |
| Correction factor | 1.0 (0.85 after switching to an aircraft type) |
| Use transit time | off (transit speed 15 kn) |
| Pattern type | Parallel track, sized from endurance, track 000°T, first turn to the right |
| CSP | datum of the first search object at the datum time; centre of the map if there is no search object |
| Search starts | the datum time |

CANSARP 5's generic SRU was a fixed wing at 300 ft, 140 kn, 1 h endurance, correction factor 0.85 (manual Table 12.1). The app starts with a vessel because most first units on scene are vessels. Whatever the unit, check every value before you rely on the pattern.

## Adding an SRU

From the SRU manager:

1. Tap **New**.
2. Choose **CSP at datum** to put the commence search point (CSP) at the first search object's datum, or **Tap CSP on map** and then tap the map where the search should start.

From the map:

1. Long-press (or right-click) the map where the CSP should go.
2. Choose **SRU with CSP here**.

Either way, the SRU manager opens with the new SRU selected. Its pattern is a parallel track sized from the default values. Set its details next.

## Duplicating an SRU

Select an SRU and tap **Duplicate**. The copy has every setting of the original, including the transit points, pattern, search start and resource details. Its name gets **-2** at the end, and it gets the first palette colour no other SRU uses (the least used one when all are taken), so the two are easy to tell apart on the map and in reports. Rename it, then move its pattern.

## Deleting an SRU

Do one of the following:

- Select the SRU and tap **Delete**.
- Swipe its row in the SRU list.
- Long-press (or right-click) its pattern or CSP flag on the map and choose **Delete SRU**.

Where patterns overlap, check that the menu title names the SRU you mean before you delete. Recorded searches made by a deleted SRU are kept in the **Searches** manager.

## Changing an SRU

Select the SRU in the list, or tap its pattern on the map, and edit the fields. If **Size pattern from endurance** is on, any change to sweep width, coverage, speed, endurance, correction factor or transit redraws the pattern to fit. Once you have edited the pattern by hand (with the handles or the size fields), **Size pattern from endurance** is off and the pattern stays as you left it. See [chapter 13](13-search-patterns.md).

## Transit

The **Transit** section works out the time an SRU spends getting to the CSP and back home, and takes that time off its endurance. Use it when you know where the SRU starts and where it goes afterwards, but not how long the trips take.

1. Move the pattern to where it will be searched first. The transit time depends on where the CSP and the end of the search are.
2. Turn on **Use transit time**.
3. Enter the **Transit speed** (kn): the speed to and from the scene. It defaults to 15 kn and is usually higher than the search speed.
4. Set **Start point / home base**: type the position, or tap the hand button (**Pick on map**) and then tap the map.
5. Set **Recovery point**, the place the SRU goes after the search, the same way.

Until you set them, both position fields show the CSP and add no transit time. Once set, the start point (house symbol) and recovery point appear on the map. Dashed lines join them to the CSP and to the end of the search. You can drag both points.

The section then shows:

- **Transit time**: (distance from the start point to the CSP + distance from the end search point to the recovery point) ÷ transit speed.
- **On-scene endurance**: (endurance − transit time) × correction factor.

Everything is recalculated as you go, so there is no button to press. If the on-scene endurance comes out negative, the SRU can't reach the area and get back with its endurance. Reduce the transit distance or use another unit.

The app doesn't work out arrival times at the CSP. Set the time the SRU starts searching in **Search starts** (Search section), for example the departure time plus the transit time to the CSP. The Search section is described in [chapter 14](14-probability-and-search-effort.md).

### The transit time paradox

Transit time depends on where the pattern starts and ends. The pattern's size depends on the on-scene endurance, which depends on transit time. In CANSARP 5 this meant that recalculating transit time reset a pattern you had edited, and editing a pattern made the transit time stale.

In the app:

- While **Size pattern from endurance** is on, moving the CSP changes the transit time, and the pattern resizes itself to the new on-scene endurance. The app goes round this loop once per change, so with long transits the result is close but not exact.
- Once you edit the pattern by hand, it keeps its size. **Transit time** and **On-scene endurance** still update when you move the pattern, but the pattern no longer adjusts to them. If the pattern now takes longer than the on-scene endurance, the **More than available** warning appears under **Time to fly the pattern** (Search pattern section): shorten the pattern, or accept a smaller area.

The order that works best: place the CSP, set the transit, let the pattern size itself, and then fine-tune it by hand. After a large move, check **Transit time** and **On-scene endurance** again.

## Resource details

**Registration**, **Owner / agency**, **POB** and **Notes (equipment, frequencies, tasking)** are free text. They don't affect any calculation. They are printed with the SRU when **SRU tasking details** is on in **Print Case** (see [Reports and notes](15-reports-and-notes.md)).

## Differences from CANSARP 5

- There is no SRU database or admin mode: every SRU is entered by hand. Use **Duplicate**, or a scenario copied with **Copy targets, SRUs and data from the current scenario**, to reuse a unit.
- Changes apply immediately. There is no **Apply** button and no prompt when you close the manager.
- The **Insufficient visibility** warning (no sweep width in the table) is kept. The cloud-ceiling warning is new: CANSARP 5 had no ceiling setting.
- The **More than available** warning compares the time to fly the pattern with the on-scene endurance ((endurance − transit time) × correction factor). CANSARP 5's "> AVAILABLE" compared it with the whole endurance.
- Fw and Fv can be overridden by turning off **Automatic Fw / Fv**. In CANSARP 5 they were read-only.
- Each SRU has its own search number, which starts from the scenario's default. In CANSARP 5 the search number belonged to the scenario.
- New SRU defaults differ (vessel, 10 kn, 4 h, GPS 0.1 NM instead of fixed wing 300 ft, 140 kn, 1 h, GPS 0.25 NM).
- A duplicated SRU has "-2" added to its name. Names aren't limited to 20 characters and spaces are kept.
- There is no CSP time field and no **Center On** button. The search start is set under **Search** → **Search starts**, and **Center on Targets** in the toolbar also fits the patterns into view.
- The Transit Editor is merged into the SRU manager. Start and recovery times, arrival time at the CSP and the **Recalculate Transit Time** button are gone, because transit time is recalculated continuously.
- Minimising a pattern to an icon is replaced by the **Visible** toggle.
- **Print Tasking** is replaced by **SRU tasking details** in **Print Case**.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 12.*
