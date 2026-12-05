# Overview of search planning

OpenSARP follows the classic drift-and-datum method of the National SAR Manual and IAMSAR, as CANSARP 5 did, and adds a probabilistic (Monte Carlo) route beside it. This page walks through the steps and the formulas the app uses, and points to the pages that cover each one in detail.

The planning cycle is the same either way:

1. Describe what is missing and where it was last known: the search objects, each with an LKP, a time and an initial position error X.
2. Give the app the wind and current over the drift period.
3. Drift the objects to a datum time, which gives a datum and a total probable error E for each object.
4. Draw the search area around the datums (or around the probability map).
5. Assign SRUs, work out sweep width, track spacing and coverage, and lay out search patterns.
6. Read the POD (and, with Monte Carlo, the POS) and adjust the plan.
7. After an unsuccessful search, record it, move the clock and plan the next one.

## Search objects, LKP and initial position error

A search object is one thing that may be adrift: a person in the water, a raft, a vessel. The app calls them targets (**Targets** manager). Each has a type, a drift start time and position (the LKP, or estimated incident position), and an initial position error:

X = fix error + DR error

The fix error comes from the navigation system that gave the position. The DR error is a percentage of the distance run since the last fix, for a dead-reckoned position. Both have lookup tables in the app. See [Search objects](06-search-objects.md).

When the incident position is only known to lie on a planned route, deploy several search objects along a track line instead. See [Track lines](07-track-lines.md).

## Drift: total water current and leeway

An object drifts with the total water current plus its own leeway.

**Total water current.** The app takes currents in CANSARP's order of precedence:

1. A measured current (from an on-scene drift measurement) is used ahead of everything else.
2. A model current is used next. This is open data in the app: Mercator SMOC or ECCC CIOPS-East. It already includes the wind-driven current.
3. A subjective (hand-entered) current replaces the wind-driven current, unless **Add wind current to subjective** is on.
4. Where no other current applies, the wind-driven current is used: 3 % of the wind speed, 20° to the right of downwind (both adjustable in **Scenario**).

See [Currents](09-currents.md) and [Winds](10-winds.md).

**Leeway.** The wind pushes the object through the water at

L = U % × W + C

where W is the 10 m wind speed and C (the **Plus (W > 5 kn)** term) applies only above 5 kn. Leeway runs downwind but can diverge to either side by up to the divergence angle. The default coefficients come from CANSARP 5's tables, which follow the National SAR Manual.

The engine adds current and leeway at every time step (15 min by default). It uses a two-pass (Heun) integration and rhumb-line displacement, as CANSARP 5 does.

## Datum and the leeway "sausage"

With leeway on, each object is drifted as 12 particles:

- **The datum particle** moves with the mean of the left- and right-divergence leeway. As it goes, it builds up a leeway divergence error Le, which is half the separation between the left and right leeway paths.
- **Eleven more particles** fan out evenly between full left and full right divergence. Together they form a line of possible datums (the minimax "sausage"), each with its own error circle.

Without leeway (PIW by default), there is a single particle.

The datum is the datum particle's position at the datum time. The datum time is the scenario clock plus the **Project forward** hours.

## Total probable error

For each particle, the radius of the error circle is

E = fs · √((De·k + Le)² + X² + Y²)

| Term | Meaning | Default |
|---|---|---|
| De | Drift distance accumulated since the LKP | from the drift |
| k | **Drift error factor** | 0.3 (National SAR Manual: 1/8 when the drift is well known, 1/3 when little is known) |
| Le | Leeway divergence error (datum particle only) | from the drift |
| X | Initial position error of the object | 0.1 NM for a new object |
| Y | SRU navigation error: the largest **Navigation error Y** among all the scenario's SRUs, hidden ones included, as in CANSARP (datum particle only) | 0 with no SRUs |
| fs | **Safety factor fs** | 1.1 (IAMSAR raises it for successive searches: 1.6, 2.0, 2.3, 2.5) |

Set k and fs in **Scenario** → **Datum error** (see [Scenario settings](05-scenario-settings.md)). The datum and E are listed under **Datum (CANSARP)** in the object's properties, and on the datum pin. See [Drift and search area](11-drift-and-search-area.md).

## Search area

The search area is the **Search Polygon**. You can draw it by hand, make it the box around every datum's error circles, or take it from the Monte Carlo convex hull. The polygon is the area that **Total POD** is measured over. See [Drift and search area](11-drift-and-search-area.md#the-search-area-polygon).

## Effort allocation

Each SRU searches for one search object type at one speed. The corrected sweep width is

W = W₀ · Fw · Fv · Ff

- W₀ comes from CANSARP's sweep width tables, by visibility, SRU type (and altitude) and search object type.
- Fv is the speed correction (aircraft only; vessel tables are flat).
- Fw is the weather correction from the sea state, as in the table below.
- Ff is the fatigue factor: 1.0, or 0.8 for a fatigued crew.

| Sea state | Fw, objects up to power boat 26–40 ft | Fw, larger objects |
|---|---|---|
| under 2 ft | 1.0 | 1.0 |
| 2–4 ft | 0.5 | 0.9 |
| over 4 ft | 0.25 | 0.9 |

The track spacing and the track the SRU can fly follow from the coverage and the endurance:

- S = W / C, where C is the chosen coverage.
- Z = V · ACF · (T − transit), where V is the search speed, ACF the **Correction factor** (0.85 aircraft, 1.0 vessels) and T the endurance.

With **Size pattern from endurance** on, the app sizes the pattern so that it uses Z. A parallel track gets n = round(√(Z / S)) legs of length (Z + S) / n − S. Patterns: parallel track, expanding square, sector and a custom track line. See [SRUs](12-srus.md) and [Search patterns](13-search-patterns.md).

## Probability of detection

For coverage C searched n times (the **Search number**):

POD = 1 − (1.05 · e^(−1.56·C))ⁿ

This gives 78 % at C = 1 for a single search. **Total POD** is the area-weighted POD over the search polygon. Parts of the polygon that no pattern covers count as zero. Where patterns overlap, the app combines them by their total number of searches and their mean coverage. Without a polygon, the area is the union of the pattern areas. See [Probability and search effort](14-probability-and-search-effort.md).

## The probabilistic route: Monte Carlo, probability map and POS

Set the drift model to **Monte Carlo** or **Both** to add an ensemble drift (after Breivik & Allen 2008):

1. Each object is seeded as many particles (2,500 by default for a new scenario) around the LKP, along a release line or inside an area.
2. Every particle gets its own leeway coefficients from the Allen (2005) leeway taxonomy.
3. The wind is perturbed at every step.
4. Each particle carries a probability. An unsuccessful search lowers the probability of the particles it would probably have detected, then the probabilities are normalised again (Bayes' rule, as in SAROPS).
5. The search objects are alternative answers to what is out there, each with a **Relative likelihood**. A search also shifts likelihood away from the objects it would have detected.

The weighted particles are gridded into a probability map, with the 50 % and 90 % areas outlined. The app reports the POS of the planned searches and the cumulative POS of the searches done. See [Drift and search area](11-drift-and-search-area.md#monte-carlo-model) and [Probability and search effort](14-probability-and-search-effort.md).

Both routes depend on the wind and current you feed them. Tested against drifting buoys, drifts based on model currents have come out 2–3 times too short (Hillier 2008). Check the forcing against on-scene reports, and allow for it with the drift error factor or the Monte Carlo current σ.

For a full run-through, see the [worked example](17-worked-example.md). Terms are defined in the [glossary](18-glossary.md).

## Differences from CANSARP 5

- The probabilistic route (Monte Carlo, probability map, POS, search object likelihoods) is new in OpenSARP.
- Model currents come from open data (Mercator SMOC, ECCC CIOPS-East) instead of the CMC, IML, Grand Banks, tidal and sea grids.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), chapter 4.*
