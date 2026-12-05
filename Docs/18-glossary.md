# Glossary

Terms used in this guide and in the app, with the page that explains each one.

**ACF (aircraft correction factor)**: a factor below 1 on an aircraft's on-scene
endurance, for time lost to turns, navigation and checking sightings. In the app it is the
SRU's **Correction factor**: 0.85 for aircraft, 1.0 for vessels. See [SRUs](12-srus.md).

**Case**: a group of scenarios for one SAR incident; a folder in `Documents/Cases`. See
[Cases and scenarios](03-cases-and-scenarios.md).

**Centroid**: the probability-weighted centre of a Monte Carlo cloud, drawn as a ringed
dot. See [Drift and search area](11-drift-and-search-area.md).

**CIOPS-East**: Environment and Climate Change Canada's 2 km coastal ocean model (Gulf of
St. Lawrence to the Gulf of Maine), one of the open-data current sources. See
[Currents](09-currents.md).

**Convex hull**: the smallest convex outline around a Monte Carlo cloud; can be copied to
the search polygon. See [Drift and search area](11-drift-and-search-area.md).

**Coverage (C)**: how thoroughly a pattern covers its area, C = W / S. With C = 1 the track
spacing equals the sweep width. See [Search patterns](13-search-patterns.md).

**CSP (commence search point)**: where an SRU starts its search pattern. See
[Search patterns](13-search-patterns.md).

**Datum**: the most probable position of the search object at the datum time, after drift.
In CANSARP it is the end of the central drift track. See
[Drift and search area](11-drift-and-search-area.md).

**Datum time**: the time the datum is calculated for: the scenario clock plus
**Project forward**. See [Scenario settings](05-scenario-settings.md#project-forward).

**Divergence**: the angle either side of downwind across which a search object's leeway
may act; it spreads the drift into a band of tracks. See [Search objects](06-search-objects.md).

**DR error**: the error of a dead-reckoned position, a percentage of the distance run since
the last fix; part of X. See [Search objects](06-search-objects.md).

**Drift error (De)**: the accumulated drift distance from the LKP to the datum. Multiplied
by the drift error factor k, it gives the drift's contribution to E. See
[Scenario settings](05-scenario-settings.md#datum-error).

**Drift error factor (k)**: the fraction of the drift distance taken as drift uncertainty;
0.3 by default. See [Scenario settings](05-scenario-settings.md#datum-error).

**Drogue**: a sea anchor on a life raft; a drogued raft has less leeway. See
[Search objects](06-search-objects.md).

**Ekman drift**: the wind current worked out from the last 19 hours of wind, after Madsen
(1977), as CANSARP's alternative to the fixed factor and deflection. See
[Scenario settings](05-scenario-settings.md#wind-current).

**EIP (estimated incident position)**: IAMSAR's term for the best estimate of where the
object went into distress; used interchangeably with LKP. See [Search objects](06-search-objects.md).

**ENC (electronic navigational chart)**: an official vector chart in IHO S-57 format,
imported or shown through an online service. See
[Charts and map display](16-charts-and-map-display.md).

**Endurance**: the time an SRU can spend on the task. On-scene endurance = (endurance −
transit time) × correction factor. See [SRUs](12-srus.md).

**Error circle**: the circle of radius E about a datum. See
[Drift and search area](11-drift-and-search-area.md).

**Ff (fatigue correction)**: sweep width correction for crew fatigue: 1.0, or 0.8 when the
crew is fatigued. See [SRUs](12-srus.md).

**Fix error**: the error of a reported position, from the navigation system that fixed it
(0.1 NM for GPS); part of X. See [Search objects](06-search-objects.md).

**fs (safety factor)**: the factor applied to the total probable error; 1.1 by default
(IAMSAR raises it for successive searches: 1.6, 2.0, 2.3, 2.5). See
[Scenario settings](05-scenario-settings.md#datum-error).

**Fv (speed correction)**: sweep width correction for the SRU's search speed, from the
CANSARP tables (flat for surface SRUs). See [SRUs](12-srus.md).

**Fw (weather correction)**: sweep width correction for sea state. See
[Scenario settings](05-scenario-settings.md#on-scene-conditions) and [SRUs](12-srus.md).

**GMT (Z)**: Greenwich Mean Time (UTC). Every time in the app is in GMT. See
[The interface](01-interface.md#scenario-clock).

**Jibing**: in the Monte Carlo model, a particle switching between the left and right
sides of downwind (4 % per hour by default). See [Drift and search area](11-drift-and-search-area.md).

**Leeway**: the movement of a search object through the water caused by the wind on its
exposed surfaces, as a percentage of the wind speed plus a constant above 5 kn. See
[Search objects](06-search-objects.md).

**Leeway class**: one of the 85 object classes of the Allen (2005) leeway taxonomy, used by
the Monte Carlo model. See [Search objects](06-search-objects.md).

**Le (leeway divergence error)**: the error from the leeway's divergence, accumulated over
the drift; a term of E. See [Scenario settings](05-scenario-settings.md#datum-error).

**LKP (last known position)**: where and when the search object started to drift; the
start of its drift. See [Search objects](06-search-objects.md).

**Measured current**: a current worked out on scene from the drift of a datum marker buoy
or debris. It takes precedence over model and subjective currents. See [Currents](09-currents.md).

**Model current**: a current from an ocean model (open data: CIOPS-East or
Open-Meteo/Mercator). It includes tides and the wind-driven current. See
[Currents](09-currents.md).

**Monte Carlo model**: a drift model that follows many particles, each with randomly
perturbed starting position, wind and leeway, to show the spread of possible positions.
See [Drift and search area](11-drift-and-search-area.md).

**Navigation error (Y)**: the position error of the searching SRU's navigation system; a
term of E. The largest among all the scenario's SRUs (hidden ones included) is used. See [SRUs](12-srus.md).

**Open data**: winds and currents downloaded from Open-Meteo or ECCC for the drift period
and area. See [Winds](10-winds.md) and [Currents](09-currents.md).

**Particle**: one simulated search object. CANSARP drifts a datum particle and a few
divergence particles; the Monte Carlo model drifts hundreds or thousands. See
[Drift and search area](11-drift-and-search-area.md).

**POC (probability of containment)**: the probability that the search object is in a given
area. The app has no POC field; the probability map shows it by cell, with the 50 % and
90 % areas outlined. See [Probability and search effort](14-probability-and-search-effort.md).

**POD (probability of detection)**: the probability that a search would detect the object
if it is in the area searched. CANSARP: POD = 1 − (1.05 · e^(−1.56 C))ⁿ, for coverage C and
n searches. See [Search patterns](13-search-patterns.md).

**POS (probability of success)**: the probability that a search finds the object: POC ×
POD, summed over the area. The app computes it from the Monte Carlo particles. See
[Probability and search effort](14-probability-and-search-effort.md).

**Probability map**: the Monte Carlo particles, weighted by searches done, gridded into
cells coloured by probability. See [Probability and search effort](14-probability-and-search-effort.md).

**Project forward**: hours added to the scenario clock to get the datum time. See
[Scenario settings](05-scenario-settings.md#project-forward).

**Range of influence**: the distance (radius) and time either side of its record over which
a wind or current station applies. Defaults: wind 100 NM, current 10 NM, ±3 h. See
[Stations and time series](08-stations-and-time-series.md).

**Recorded search**: a planned search marked as carried out without finding the object;
it lowers the probabilities where it searched. See
[Probability and search effort](14-probability-and-search-effort.md).

**Relative likelihood**: how likely each search object is compared with the others (raft
versus person in the water, say). See [Search objects](06-search-objects.md).

**Release line**: a line along which Monte Carlo particles are released, for a voyage with
an unknown incident point. See [Search objects](06-search-objects.md).

**Reverse drift**: a drift run backwards in time from a sighting, to estimate where the
object came from. See [Search objects](06-search-objects.md).

**Scenario**: one search plan within a case; a `.opensarp` file. See
[Cases and scenarios](03-cases-and-scenarios.md).

**Scenario clock**: the time (GMT) the map shows. See
[The interface](01-interface.md#scenario-clock).

**Search number (n)**: how many times the area has been searched; used in the cumulative
POD. See [Search patterns](13-search-patterns.md).

**Search object (target)**: what is being searched for: a person in the water, a raft, a
vessel. See [Search objects](06-search-objects.md).

**Searched swath**: the band W wide along an SRU's track, shaded on the map with the
**Searched swath** map option. See
[Charts and map display](16-charts-and-map-display.md#map-options).

**Search polygon**: the outline of the search area, used for the total POD. See
[Drift and search area](11-drift-and-search-area.md).

**SLDMB (self-locating datum marker buoy)**: a drifting buoy dropped to measure the
surface current. Its track is imported as measured currents with **Import SLDMB track…**.
See [Currents](09-currents.md#sldmb-tracks).

**SRU (search and rescue unit)**: an aircraft or vessel tasked to search. See [SRUs](12-srus.md).

**Station**: a named position with a time series of wind or current observations. See
[Stations and time series](08-stations-and-time-series.md).

**Stranding**: a drift stopping where it meets the shoreline. See
[Scenario settings](05-scenario-settings.md#stop-drifts-at-the-shoreline).

**Subjective current**: a current estimated, or taken from charts or tables. Used where no
measured or model current applies. See [Currents](09-currents.md).

**Sweep width (W)**: a measure of an SRU's ability to detect the object: as many objects
are detected outside a swath of width W as are missed inside it. W = W₀ · Fw · Fv · Ff, where W₀ comes from the CANSARP
tables by visibility, SRU type and search object. See [SRUs](12-srus.md).

**Time step**: the integration step of the drift models; 15 minutes by default. See
[Scenario settings](05-scenario-settings.md#drift-model).

**Total probable error (E)**: the radius of the error circle about the datum,
E = fs · √((De · k + Le)² + X² + Y²). See [Scenario settings](05-scenario-settings.md#datum-error).

**Track line**: the route of a vessel whose incident point is unknown, along which search
objects are deployed. In the app it is the **Waypoints** manager's trackline. See
[Track lines](07-track-lines.md).

**Track spacing (S)**: the distance between adjacent legs of a search pattern; S = W / C.
See [Search patterns](13-search-patterns.md).

**Transit**: an SRU's travel from its start point to the CSP and from the end of the search
to its recovery point. See [SRUs](12-srus.md).

**TWC (total water current)**: the whole surface current acting on the object: tidal,
sea and wind-driven current together. A subjective current entered as TWC should replace
the wind current (leave **Add wind current to subjective** off). See [Currents](09-currents.md).

**Wind current (wind-driven current, WDC)**: the surface current set up by the local
wind; CANSARP takes 3 % of the wind speed, 20° right of downwind (the app turns it left
south of the equator), or uses Ekman drift. See
[Scenario settings](05-scenario-settings.md#wind-current).

**X (initial position error)**: the error of the LKP: fix error plus DR error. See
[Search objects](06-search-objects.md).

**Y**: see navigation error.

*Not in the manual (the CANSARP 5.0 User Manual's glossary page is blank).*
