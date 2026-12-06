# OpenSARP

**OpenSARP** (Open Search And Rescue Planning) is a native iPadOS (SwiftUI + MapKit) search and
rescue planning app. It is inspired by [CANSARP](https://sourceforge.net/projects/cansarp/), the
Canadian Search and Rescue Planning program of the Canadian Coast Guard (CANSARP 5, GPL v3),
originally a GTK/C application for Solaris, and its planning core is ported from CANSARP 5's
source. OpenSARP is an independent project, not affiliated with or endorsed by the Canadian Coast
Guard. It adds a Monte Carlo drift model, open wind/current data, and NOAA vector (ENC) charts.

> Planning aid only. Not for navigation. Verify open data against on-scene observations.

Project page: [www.colddiver.com/projects/opensarp](https://www.colddiver.com/projects/opensarp/).
User guide: [Docs/](Docs/README.md), adapted from the CANSARP 5.0 User Manual, also on the web at
[www.colddiver.com/projects/opensarp/user-guide](https://www.colddiver.com/projects/opensarp/user-guide/).

## What was ported from CANSARP 5

| CANSARP 5 (C) | Swift |
|---|---|
| `calcs.c` drift engine: two-pass (Heun) integration, rhumb-line displacement, 12-particle leeway "sausage", reverse drift, current precedence (measured, model, subjective) and exclusivity, 3 %/20° wind current | `Engine/DriftEngine.swift` |
| `calc_ekman.c` Ekman drift (Madsen 1977), the optional wind-current method | `Engine/Ekman.swift` |
| Coast crawl (`custtrack_ed_ui.c`): a custom track W/2 off the shoreline, traced on the GSHHG coastline | `Engine/CoastCrawl.swift` |
| SLDMB tracks (`new_sldmb.c`): one measured current per pair of successive fixes | `Engine/SLDMB.swift` |
| Datum error `E = fs·√((De·k + Le)² + X² + Y²)` (`new_repaint.c`, `sightings.c`) | `DriftResult.errorRadius` |
| `interpolate_data2`, `calcselect`, `find_time`: inverse-distance² interpolation from the nearest station per octant within its range of influence (wind 100 NM, current 10 NM, ±3 h) | `ObservationField`, `CurrentSources` |
| Leeway tables (`leedata.c`), search targets, SRU types, nav/fix/DR error tables | `Model/Catalog.swift` |
| Sweep width & Fv tables (`sweep_width.c`, `fv_correction.c`) — generated verbatim | `Model/SweepTables.swift` |
| Fw / Fv / Ff corrections, `set_sru_parameters`, transit time | `Engine/Patterns.swift` |
| Patterns (`pattern.c`): parallel track, expanding square, sector, custom track line; `init_pattern` sizing | `PatternEngine` |
| POD (`pod.c`): `1 − (1.05·e^(−1.56C))ⁿ`, area-weighted total POD over search polygon | `PODCalculator` |
| Target, SRU, Wind, Current, Markers, Search Polygon, Waypoint (target deployment by speed or time, fix/DR error, redeploy), View managers; rulers; Go To; scenario clock; screenshot; Print Case; wizard; notes | `Views/` |
| Case / scenario files | JSON in `Documents/Cases/<case>/<scenario>.opensarp` (visible in Files) |

## Additions

- **Monte Carlo model** (`Engine/MonteCarlo.swift`) after Breivik & Allen (2008), *J. Marine
  Systems* 69, 99–113 ([arXiv:1111.1102](https://arxiv.org/abs/1111.1102)): per-particle leeway
  perturbation `a + ε/20`, `b + ε/2`; left/right of downwind; Markov-0 wind perturbation
  (σ = 2.6 m/s); circular-normal seeding (σ = X/2) with optional continuous release along a
  line/time window; RK2. Leeway coefficients (85 classes, Allen 2005) and jibing (4 %/h) follow
  MET Norway's [OpenDrift](https://opendrift.github.io) Leeway model (`Model/LeewayTaxonomy.swift`,
  generated from OpenDrift's `OBJECTPROP.DAT`). Departures from OpenDrift's Leeway defaults: the
  wind is perturbed every step (σ 2.6 m/s, Breivik & Allen; OpenDrift's `wind_uncertainty` is 0),
  the seeding σ is X/2 (OpenDrift: σ = radius), Heun (RK2) instead of Euler integration, members
  seeded ashore are redrawn rather than moved to the nearest water. `tools/opendrift-compare/`
  runs a scenario through both models side by side; with the same forcing they agree within
  sampling noise except for the side the crosswind goes to (OpenDrift puts its "right" elements
  left of downwind) and the jibing of the random crosswind term (see that folder's README).
  Seeding: around the LKP, along a release line (a voyage, with the position error growing to
  the end of the line, as OpenDrift's `seed_cone`) or uniformly inside an area (SAROPS's area
  scenario). Optional capsizing in strong wind as in OpenDrift (50 %/h at 30 m/s, leeway × 0.4).
  `MonteCarlo.swift` only moves the particles;
  what they mean is computed in `Engine/Probability/` (below).
- **Probability map and search effort** (`Engine/Probability/`), after SAROPS (Kratzke, Stone &
  Frost 2010, *Search and Rescue Optimal Planning System*): each particle carries a probability, and
  every recorded unsuccessful search multiplies it by the chance the search missed that particle
  (closest approach of the SRU to the drifting particle on each leg, through a lateral range curve;
  legs, SRUs and searches multiplied, then normalised by Bayes' rule). Each search object is
  detected with its own sweep width, so a search lowers a raft's probabilities far more than a
  person in the water's. The search objects are alternative answers to what is out there (vessel
  afloat, raft, people in the water), each with a relative likelihood (SAROPS's object-type
  distribution); an unsuccessful search shifts likelihood away from the objects it would have
  detected, πₖ′ ∝ πₖ(1 − POSₖ). The weighted particles are gridded into a probability map (heat
  scale, 50 %/90 % areas outlined; each object's cloud weighted by its current likelihood), and the
  POS of the planned searches
  (each SRU flying its pattern from its search start) and the cumulative POS of the searches done
  are reported per search object. Record a search from the SRU panel or the Searches manager.
  The lateral range curve is Koopman's inverse cube scaled to the CANSARP corrected sweep width (the
  USCG curves SAROPS uses are not public); its POD at coverage 1 is 79 % vs CANSARP's 78 %. Use
  2,500 particles or more: after a good search the remaining probability sits in few particles.
- **Open wind & current data** (`Engine/EnvironmentData.swift`) from
  [Open-Meteo](https://open-meteo.com): ECCC GEM or NOAA GFS/HRRR 10 m winds, and Mercator SMOC
  surface currents (tides included), sampled on a grid around the targets for the drift period.
  Open-Meteo is free for non-commercial use (CC BY 4.0); operational use needs a subscription.
  Open-Meteo's currents include tides and wave (Stokes) drift; "wave drift removed" subtracts a
  monochromatic estimate π³Hs²/(gT³) from Open-Meteo's wave height, period and direction (OpenDrift's
  Leeway model leaves Stokes drift out as implicit in the leeway coefficients; Sutherland 2024,
  cited there, argues for adding it).
- **ECCC CIOPS-East currents** (`Engine/ECCCOcean.swift`): hourly 0.5 m currents with tides from
  Environment and Climate Change Canada's 2 km Coastal Ice Ocean Prediction System (Gulf of
  St. Lawrence to the Gulf of Maine), as GeoTIFF subsets from MSC GeoMet's WCS, each hour from the
  most recent run. GeoMet keeps about one day of past runs plus the 48 h forecast; other hours
  fall back to Open-Meteo (wave drift removed). No API key. Data: Environment and Climate Change
  Canada (Data Server End-use Licence); not an official ECCC product.
- **Drift timeline**: drifts are integrated once from the LKP to the end of a timeline (to the
  present for a live case, extendable from the slider's menu) through the time- and space-varying
  wind and current fields, sampled at every step and particle position (open-data grids: four
  nearest points; hand-entered stations: nearest per octant within the station's range of influence,
  as CANSARP; inverse distance squared). The time slider under the map moves the scenario clock, showing the
  datum, error circles, Monte Carlo cloud and wind/current arrows at that time without
  recalculating; bands under the slider show when wind and current data exist. Open data is
  fetched for the whole timeline over an area that grows, pass by pass, to follow the drift.
- **Interactive map**: tap any object (target, datum, drift track or error circle, Monte Carlo
  cloud, SRU pattern or CSP, marker, polygon, waypoint, observation) to open its properties; drag
  pins to move them; long-press (or right-click) the map to add a search object, SRU, marker,
  observation, polygon point or waypoint at that spot, or an object for Properties/Delete. Every
  position field, and every "New" in the managers and the wizard, can be set by tapping the map.
- **Search patterns on the map**: the selected SRU's pattern shows handles to move it, rotate it
  about its centre and resize it, with a live preview and readout. Parallel track: drag the side
  to add or remove legs at the same track spacing, the end to change leg length. Expanding
  square: drag the corner to add or remove rings of legs. Sector: drag to change the radius.
  Editing a pattern turns off "Size pattern from endurance".
- **Wind and current on the map**: station arrows are proportional to speed (wind 6 pt/kn, thin
  with an open head; current 60 pt/kn, thick and solid), and animated streaks show the fields at
  the clock, Windy-style: faint thin dark streaks for wind (white on imagery or the dark-mode
  map, dark again over the online NOAA chart; all streaks have a faint contrasting outline),
  thicker blue for current, kept off land. Pins draw over the streaks, which also keep clear of
  drift tracks and Monte Carlo particles. Map Options → "Animate wind" / "Animate currents".
- **Stranding on the shoreline**: drift particles (CANSARP and Monte Carlo) stop where their
  path first meets the coast, using the GSHHG 2.3.7 full-resolution shoreline
  (`Engine/Coastline.bin`, built by `tools/build-coastline.py`; islands of a few hundred metres
  and up, no Antarctica). Monte Carlo members seeded ashore are redrawn at sea. The datum shows
  when it goes aground; the setting is in Scenario settings → "Stop drifts at the shoreline".
- **NOAA ENC vector charts**: an S-57 / ISO 8211 decoder (`Charts/`) that applies update files
  (`.001…`), imports `.000`/`.zip` or downloads a cell by name from charts.noaa.gov, and renders
  land, depth areas, contours, soundings, buoys, beacons, lights and hazards; plus the online NOAA
  ENC Chart Display Service (S-52 symbology) as a tile overlay.

## References

Drift, search planning and probability:

1. Canadian Coast Guard. *CANSARP 5, Canadian Search and Rescue Planning program*, 1994–2009
   (C/GTK source, GPL v3). Drift engine, datum error, leeway tables, sweep width and Fv/Fw tables,
   patterns and POD. Source: <https://sourceforge.net/projects/cansarp/>.
   - Dawson, J. W. (2008). *CANSARP V 5.0 User Manual*, partial draft, 31 March 2008. Canadian
     Coast Guard. User interface, wizard, case and scenario management, managers and planning
     workflow of the original program.
   - Hillier, L. E. (2008). *Validating and Improving the Canadian Coast Guard Search and Rescue
     Planning Program (CANSARP)*. M.Sc. thesis, Memorial University of Newfoundland, St. John's.
     Tests CANSARP's MiniMax drift and a Monte Carlo variant ("CANSARP Scientific", after
     Breivik & Allen) against 12 SLDMBs on the Newfoundland Shelf (August 2007). With
     climatological, CNOOFS or Mercator currents, predicted 48 h drifts were 2–3× shorter than
     observed, and the errors lay mainly along the current. Background for the Monte Carlo
     model's current σ and for the drift error factor.
2. Breivik, Ø. and Allen, A. A. (2008). An operational search and rescue model for the Norwegian
   Sea and the North Sea. *Journal of Marine Systems* 69(1–2), 99–113.
   [doi:10.1016/j.jmarsys.2007.02.010](https://doi.org/10.1016/j.jmarsys.2007.02.010),
   [arXiv:1111.1102](https://arxiv.org/abs/1111.1102). Monte Carlo seeding and perturbations.
3. Allen, A. A. (2005). *Leeway Divergence*. U.S. Coast Guard Research and Development Center,
   report CG-D-05-05. Leeway taxonomy (downwind/crosswind coefficients).
4. Dagestad, K.-F., Röhrs, J., Breivik, Ø. and Ådlandsvik, B. (2018). OpenDrift v1.0: a generic
   framework for trajectory modelling. *Geoscientific Model Development* 11, 1405–1420.
   [doi:10.5194/gmd-11-1405-2018](https://doi.org/10.5194/gmd-11-1405-2018); source
   <https://github.com/OpenDrift/opendrift> (GPL v2+). `OBJECTPROP.DAT` (leeway taxonomy) and the
   Leeway model's seeding, jibing and stranding (`opendrift/models/leeway.py`).
5. Kratzke, T. M., Stone, L. D. and Frost, J. R. (2010). Search and Rescue Optimal Planning System.
   *Proceedings of the 13th International Conference on Information Fusion*, Edinburgh. Weighted
   particles, Bayesian update for unsuccessful search, per-object detection and object-type
   likelihoods, POS (Eqs. 1–3).
6. Stone, L. D. (1975; 2nd ed. 1989). *Theory of Optimal Search*. Bayesian search theory behind
   the posterior probabilities and POS.
7. Koopman, B. O. (1980). *Search and Screening: General Principles with Historical
   Applications*. Pergamon. Inverse-cube lateral range curve.

Data:

8. Wessel, P. and Smith, W. H. F. (1996). A global, self-consistent, hierarchical,
   high-resolution shoreline database. *Journal of Geophysical Research* 101(B4), 8741–8743.
   GSHHG 2.3.7, <https://www.soest.hawaii.edu/pwessel/gshhg/> (LGPL v3).
9. Open-Meteo, <https://open-meteo.com> (CC BY 4.0): ECCC GEM, NOAA GFS and HRRR winds; Mercator
   Ocean SMOC surface currents (Copernicus Marine Service).
10. Environment and Climate Change Canada, Coastal Ice Ocean Prediction System, East (CIOPS-East),
    via MSC GeoMet, <https://eccc-msc.github.io/open-data/msc-data/nwp_ciops/readme_ciops_en/>
    (ECCC Data Server End-use Licence).
11. Breivik, Ø., Janssen, P. A. E. M. and Bidlot, J.-R. (2014). Approximate Stokes drift profiles
    in deep water. *Journal of Physical Oceanography* 44, 2433–2445.
12. Sutherland (2024), *Ocean Dynamics*, <https://link.springer.com/article/10.1007/s10236-024-01600-3>
    (cited in OpenDrift's `leeway.py` as indicating that Stokes drift should be added explicitly).
13. NOAA Office of Coast Survey Electronic Navigational Charts, <https://charts.noaa.gov/ENCs/>,
    and the NOAA ENC Chart Display Service. IHO S-57 Ed. 3.1 (2000), *Transfer Standard for
    Digital Hydrographic Data*; IHO S-52, *Specifications for Chart Content and Display Aspects
    of ECDIS*.

## Not ported

VMS vessel tracking and the DAM UI (needed live feeds), BSB raster charts (replaced by ENC),
the gridded current/tide/IML model files (not in the source archive; replaced by open data),
the MySQL SRU database and French UI strings.

## Building

Open `OpenSARP.xcodeproj` in Xcode 27, select an iPad and run (iPadOS 26+).
Bundle id: `com.colddiver.OpenSARP`. Scenario files are `.opensarp`; `.cansarp` files from
before the rename still open.

## Releases

Releases are built by the maintainer.

## License

GPL v3 (see `LICENSE`), as required for a derivative of CANSARP 5 (© 1994–2009 Canadian Coast Guard,
GPL v3, <https://sourceforge.net/projects/cansarp/>).
The leeway taxonomy table is derived from OpenDrift (GPL v2+, MET Norway).
The shoreline is derived from GSHHG (Wessel & Smith, LGPL v3,
<https://www.soest.hawaii.edu/pwessel/gshhg/>).
