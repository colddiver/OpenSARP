# Search patterns

Each SRU flies or steams one search pattern. OpenSARP has the four pattern types of CANSARP 5:

- **Parallel track** (PS, parallel sweep)
- **Expanding square** (SS)
- **Sector search** (VS)
- **Track line (custom)**: any series of turning points. Use it for trackline return or non-return searches, a coast crawl, or a route through several datums.

This chapter covers choosing and sizing a pattern, editing it on the map, and the coverage and POD figures. The SRU's own settings (sweep width, endurance, transit) are in [SRUs](12-srus.md).

## Where patterns are edited

There is no separate pattern editor. Everything is in the **Search pattern** section of the **SRUs** manager, and on the map:

- Tap a pattern, track or CSP flag on the map to open the SRU manager with that SRU selected.
- The selected SRU's pattern shows editing handles on the map (see [Editing a pattern on the map](#editing-a-pattern-on-the-map)).
- To hide a pattern, turn off **Visible** in its SRU details. To hide all patterns, turn off **Search patterns** under **Map Options** in the sidebar.

## Choosing the pattern type

New SRUs use **Parallel track**. To change it, pick another type in **Pattern type**. A new type is always sized from endurance to begin with: **Size pattern from endurance** turns back on. A new **Track line (custom)** starts from the default two-leg line, and any points you added before are cleared.

## Search pattern fields

These fields apply to every pattern type:

- **Commence search point (CSP)**: where the SRU starts searching. Type it (for example 50 48.5N, 128 18.8W), tap the hand button (**Pick on map**) and then the map, or drag the CSP flag on the map.
- **Track / orientation** (°T): the heading of the first search leg. Typing a new value turns the pattern about its CSP.
- **First turn to the right**: the direction of creep. On, the SRU turns right (relative to its heading) at the end of the first leg. Off, it turns left. For a sector search, this is the direction of the turns.
- **Permit overlap** (parallel track and expanding square): on by default. Turn it off for patterns that mustn't overlap others: when two patterns with it off overlap, both show an orange **Overlaps *SRU*, which doesn't permit overlap either** warning, as CANSARP 5's collision check did.
- **Size pattern from endurance**: on, the app sizes the pattern from the SRU's available track and requested coverage (below). It turns off as soon as you edit the size or drag a handle.

Below the fields, the section shows:

- **Track to fly**: the length of the SRU track, from the CSP to the end search point.
- **Time to fly the pattern**: **Track to fly** ÷ **Search speed**, with an orange **More than available** warning when it is longer than the on-scene endurance.
- **Area**: the area of the pattern outline, in NM². Not shown for a custom track.
- **Coverage achieved**: the coverage factor of the pattern as it stands.
- **End search point**: where the track ends.

### How a pattern is sized from endurance

With **Size pattern from endurance** on, the app sizes the pattern the way CANSARP 5 did:

- Track spacing: S = W / C, where W is the corrected sweep width and C is **Coverage C**.
- Total track: TT = V × (endurance − transit time) × correction factor.

Each pattern type then turns TT into legs:

| Pattern | Sizing from TT and S |
|---|---|
| Parallel track | number of tracks n = round(√(TT / S)); leg length L = (TT + S) / n − S |
| Expanding square | legs of 1, 1, 2, 2, 3, 3 … × S until their sum reaches TT |
| Sector search | 6 legs at 60°, radius = TT / 12 |
| Track line (custom) | two legs of TT / 2 each, the first at 045° from the CSP and the second at 135° |

The pattern then uses exactly the time the SRU has on scene. If you change anything that affects sweep width or on-scene endurance while the toggle is on, the pattern is redrawn.

## Coverage and POD

### Coverage achieved

Coverage factor C is sweep width divided by track spacing: C = W / S. **Coverage C** in the SRU calculation is the coverage you ask for. **Coverage achieved** is what the pattern gives after any edits. The two are equal while the pattern is sized from endurance.

- For a sector search, the spacing used is the spacing at mid-leg, half the spacing at the perimeter.
- For a custom track no spacing exists, and coverage is taken as 1.0.

### POD of one SRU

The **POD** of each SRU (in the SRU calculation section and the SRU list) follows the National SAR Manual coverage vs POD curve, as CANSARP 5 computes it:

  POD = 1 − (1.05 · e^(−1.56 · C))ⁿ

C is the achieved coverage and n is the SRU's **Search number**. The result is limited to 0 to 100 %. At C = 1 and n = 1, POD is 78 %. A custom track always shows the POD for C = 1. Use the Monte Carlo POS ([chapter 14](14-probability-and-search-effort.md)) or the total POD over a search polygon to judge a custom track.

This POD ignores the search polygon and the other SRUs.

### Total POD over the search polygon

**Total POD** (in the SRU list, the sidebar's **Results** as **Total POD (CANSARP)**, and the **Search Polygon** manager) combines all visible SRUs over the search area:

1. The area is divided into a fine grid of cells. The area is the search polygon if one is defined (see [Drift and search area](11-drift-and-search-area.md)). If not, it is the area the patterns cover together.
2. In each cell the app looks at which patterns cover it. A custom track covers a corridor one sweep width wide, centred on the track.
3. A cell covered by one SRU gets that SRU's POD. A cell covered by several SRUs gets the POD for their combined effort: N = sum of their search numbers, C̄ = Σ(nᵢ · Cᵢ) / N, and POD = 1 − (1.05 · e^(−1.56 · C̄))ᴺ.
4. Uncovered cells inside the polygon count as POD 0. Total POD is the area-weighted mean over all cells.

The caption under **Total POD** tells you whether the polygon was used (**Over the search polygon.**) or not (**Over the combined pattern areas (no search polygon defined).**). Without a polygon, the figure only describes how well the patterns cover themselves. Always define a polygon before you quote a total POD.

Total POD isn't the cumulative POD of the manual method, and it doesn't account for earlier searches. To account for searches already flown, record them and use the Monte Carlo POS ([chapter 14](14-probability-and-search-effort.md)).

### On-scene endurance and the pattern

When the pattern is sized from endurance, flying it takes exactly the on-scene endurance. After you edit it by hand, it may take longer. The section shows:

  **Time to fly the pattern** = **Track to fly** ÷ **Search speed**

When that is more than the on-scene endurance, (endurance − transit) × correction factor, an orange warning reads **More than available: on-scene endurance is *x* h.** Shorten the pattern, or accept that the SRU won't finish it. The **Searches** manager also shows each planned SRU's hours on the pattern and the time it ends.

## Editing a pattern on the map

When an SRU is selected, its pattern shows handles on white discs:

| Handle | Where | What dragging it does |
|---|---|---|
| **Move pattern** (four arrows) | centre of the pattern | moves the whole pattern |
| **Rotate pattern** (curved arrow) | beyond the leading edge, joined to the centre by a dotted line | turns the pattern about its centre |
| **Leg length** | parallel track: far end of the legs | lengthens or shortens the legs; spacing and number of legs stay the same |
| **Add / remove legs** | parallel track: far side | adds or removes legs at the same track spacing |
| **Add / remove legs** | expanding square: corner | adds or removes whole rings of legs at the same spacing; the centre stays put |
| **Sector radius** | sector search: side | changes the radius; the centre stays put |

While you drag, the pattern is redrawn live. A readout at the top of the map shows the result, for example "SRU-1: 8 legs × 12.0 NM · S 1.00 NM · 104 NM of track · 090°T". Dragging the CSP flag also moves the pattern, with the same live preview.

Any drag that changes the size or orientation turns off **Size pattern from endurance**. Moving the pattern doesn't change its size.

The rotate handle turns the pattern about its centre, but a typed **Track / orientation** turns it about the CSP. Using both can shift the pattern across the map, as in CANSARP 5. Check the CSP afterwards.

To change the track spacing, type it in the size fields below. No handle changes the spacing.

## Parallel track

The SRU leaves the CSP on the **Track / orientation** heading and flies a leg of length L. It then crosses one track spacing in the direction of creep and flies back. The outline extends half a spacing beyond the legs on every side, so the area is (L + S) × n × S.

Size fields:

- **Track spacing S** (NM)
- **Track length** (NM): leg length L
- **Tracks: n**: the number of legs, from 1 to 500

Editing one field keeps the others. Total track is recalculated as TT = n · (L + S) − S. On the map, use **Leg length** and **Add / remove legs** (see above).

The CANSARP 5 adjustment modes (adjust S, L, n, L and S, L and n, keeping total track constant) aren't available. To keep the total track while changing the shape, watch the track length in the readout or in **Track to fly** while you drag.

## Expanding square

The first leg runs one track spacing from the CSP on the **Track / orientation** heading. Each later leg turns 90° in the direction of creep. Leg lengths go 1, 1, 2, 2, 3, 3 … × S, so the square grows one spacing on each side every two legs. The last leg is cut short where the total track runs out.

Size fields:

- **Track spacing S** (NM)
- **Total track** (NM)
- **Legs**: read-only, recalculated whenever S or the total track changes

On the map, drag the corner handle to add or remove whole rings. The spacing stays the same.

## Sector search

The SRU flies six legs through the centre of a circle. Each turn is 120°, which gives sectors of 60°. Spacing at the perimeter equals the radius. The outline drawn is the circle plus half a sweep width beyond it.

Size field:

- **Radius** (NM): the leg length from the centre to the perimeter

Option:

- **CSP at sector centre**: on, the SRU starts at the centre, which is usual for vessels on a datum marker. Off, it starts on the perimeter and flies the first leg towards the centre, which is usual for aircraft.

When you choose **Sector search**, and when you switch the SRU between an aircraft type and a vessel type, **CSP at sector centre** is set to that type's default: at the centre for vessels, on the perimeter for aircraft. You can change it at any time; your choice is kept while **Size pattern from endurance** is on.

## Track line (custom)

A custom track is a list of turning points starting at the CSP. Use it for trackline searches, routes through several datums, and coast crawls.

When you first choose **Track line (custom)**, the app draws a two-leg line from the CSP whose length matches the available track (see the sizing table). To draw your own:

1. Tap **Add track-line points on map**.
2. Tap the map at each turning point, in order. The first tap sets the CSP. Each tap adds a point at the end of the line.
3. Tap **Stop adding points** when done.

To change the line:

- **Move a turning point:** drag it. The points are labelled with the SRU name and TL1, TL2 and so on.
- **Type a turning point:** each point has a position field (**Point 1**, **Point 2**, …) in the **Search pattern** section. Positions can be typed in any of the formats the app accepts (see [The interface](01-interface.md#positions)). **Point 1** is the CSP: typing it, inserting a point before it or deleting it moves the CSP to the new first point.
- **Insert a turning point:** touch and hold a point's field and choose **Insert point before**. The new point goes halfway between its neighbours (1 NM before the first point when inserted before **Point 1**).
- **Add a point at the end:** tap **Add point at the end** (1 NM on along the last leg), or tap **Add track-line points on map** again and tap the map.
- **Delete a turning point:** touch and hold its field and choose **Delete point**, or long-press (or right-click) it on the map and choose **Delete track point**.
- **Move the whole line:** drag the CSP flag. Dragging the CSP moves every point with it; to move only the first point, type **Point 1**.
- **Start over:** tap **Clear track line**.

Typing, inserting or deleting a point turns off **Size pattern from endurance**, so the line stays as you set it. To tap the turning points on the map accurately, put markers at them first and tap on them. This is easiest zoomed in, with **Map Options** showing the markers (see [Charts and map display](16-charts-and-map-display.md)).

**Track to fly** gives the total track. The endurance of the SRU sets only the length of the default line. After that, watch **Time to fly the pattern** and the **More than available** warning.

### Coast crawl

A coast crawl follows the shoreline W/2 off it, so the swath reaches the water's edge.

1. Choose **Track line (custom)** and put the CSP near the coast where the crawl should start: within 2 NM, or twice the sweep width if that's more. Drag the CSP flag or type the CSP.
2. Under **Coast on the**, choose **Right** or **Left**: the side the land is on as the SRU flies the crawl. This picks the direction along the coast.
3. Tap **Coast crawl from the CSP**.

The app replaces the track with turning points W/2 off the shore for the SRU's available track (on-scene endurance × search speed). It uses the built-in world shoreline (GSHHG), the same one that strands drifts. If the CSP is closer to the shore than W/2, the crawl first moves out to W/2. Inlets narrower than W are crossed rather than entered. Going round an island, the crawl stops when it is back at its start. A message under the button gives the number of turning points and the length, and says when the crawl stopped short of the available track.

The built-in shoreline is accurate to a few hundred metres and leaves out small islands and rocks. Check the crawl against a chart (**CHS ENC (online)**, **NOAA ENC (online)** or an imported ENC), and drag or type any turning point that is too close in or too far off. Turn on **Searched swath** under **Map Options** to see the strip the crawl covers.

## Differences from CANSARP 5

- There is no separate Search Pattern Editor window: the pattern fields are in the SRU manager and the handles are on the map.
- Mouse editing with the middle button is replaced by touch handles. Rotation is about the pattern centre, not the opposite corner.
- The parallel track and expanding square adjustment modes (Adjust S, L, n, L & S, L & n, TT) aren't available. Spacing is changed by typing, and legs and leg length by dragging.
- **Permit overlap** (CANSARP 5's **Permit Overlap?**) only warns: when it is off for two parallel track or expanding square patterns that overlap, each shows an orange **Overlaps …** warning. Nothing stops the patterns being moved over each other.
- The **More than available** warning (CANSARP 5's "> AVAILABLE") compares the time to fly the pattern with the on-scene endurance, (endurance − transit) × correction factor, rather than with the whole endurance.
- **Polygon POD** is calculated continuously as **Total POD**, with no button. Without a polygon it covers the pattern areas.
- Dragging the CSP flag of a custom track moves the whole line; the first point can't be dragged on its own.
- The coast crawl traces the built-in GSHHG shoreline rather than the chart on screen, and has no loop factor: inlets narrower than W are always crossed. Like CANSARP 5, it goes round an island once.
- Minimising patterns to icons is replaced by the SRU **Visible** toggle and the **Search patterns** map option.
- The sector search's sector angle, turn angle and turn count (60°, 120°, 6) are fixed and not displayed.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 13.*
