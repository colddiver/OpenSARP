# Probability and search effort

CANSARP 5 measures search effort with coverage and POD over a search area (see [Search patterns](13-search-patterns.md)). OpenSARP adds a second measure, built on the Monte Carlo drift, after the US Coast Guard's SAROPS (Kratzke, Stone & Frost 2010):

- Each Monte Carlo particle is a possible position of the search object and carries a probability.
- A probability map shows where the object most probably is now.
- Each search that found nothing lowers the probability wherever it passed (Bayes' rule). The map then shifts towards the water not yet searched.
- The app reports the probability of success (POS) of the searches you plan, and the cumulative POS of the searches already done.

All of this needs the Monte Carlo model. In [Scenario settings](05-scenario-settings.md) or **Monte Carlo** settings, set **Model** (or **Drift model**) to **Monte Carlo** or **Both**. The **Searches** manager (sidebar, under **Managers**) gathers everything on this page. With **CANSARP (deterministic)**, it tells you to switch, and only the CANSARP POD is available.

## Search objects as alternatives

When there are several search objects, the app treats them as alternative answers to "what is out there?". For example: the vessel still afloat, the crew in a life raft, or the crew in the water. Only one of them is true. Each object has a **Relative likelihood** (0 to 10, default 1). The app normalises the likelihoods into shares that add up to 100 %.

- Set the likelihood in the **Targets** manager (section **Monte Carlo leeway (Allen 2005)**, where the share is shown in brackets) or in the **Searches** manager under each object.
- Equal likelihoods mean equal shares. Setting the raft to 2 and the others to 1 makes the raft twice as likely as each of the others.
- A likelihood of 0 removes the object from the probability map and the overall POS. Its drift is still shown.
- Objects with **Deactivate** or **Reverse drift** on are left out.

An unsuccessful search shifts likelihood between the objects as well as within each object's cloud. A search with a good chance of seeing a raft, but a poor chance of seeing a person in the water, leaves the person in the water relatively more likely. After the searches finished by the current time, the share of object k becomes:

  π′ₖ = πₖ · (1 − POSₖ) / Σⱼ πⱼ · (1 − POSⱼ)

πₖ is the share you set and POSₖ is the cumulative POS of those searches against object k. The **Searches** manager shows each object's **Likelihood** as "prior → now" once a search has been applied.

Deployed targets along a trackline (see [Track lines](07-track-lines.md)) are also alternatives: the vessel is near one waypoint or another. Give the waypoints likelihoods that reflect where along the route it most probably got into trouble.

## The probability map

Turn on **Probability map (50 % / 90 %)** under **Display** in the **Monte Carlo** settings. The map shows:

- **Cells** coloured on a heat scale (blue, cyan, green, yellow, red) by their share of the total probability. The top of the scale is the 98th-percentile cell, so a few cells where particles pile up (aground on a point, for instance) don't wash out the rest.
- **The 50 % area** (solid outline): the smallest set of cells holding half the probability.
- **The 90 % area** (dashed outline): the smallest set holding 90 %.

Each object's cloud counts according to its current share of the likelihood, so the map shows where whatever is out there most probably is, in whatever form. The particles themselves fade where they have been searched, because their opacity follows their probability.

**Probability grid: n cells** (10 to 120, default 40) sets how fine the map is. The cell size is the smallest that gives about n cells across any one object's cloud while still holding about 8 particles per cell on average. Cells are never smaller than 0.1 NM. With few particles, the cells stay coarse whatever n is.

The legend (in the **Monte Carlo** and **Searches** managers) shows the colour scale, the probability per cell at the top of the scale, the area of the 50 % and 90 % regions in NM², and the cell size.

The map is drawn at the datum time: the scenario clock plus **Project forward**. Move the time slider to see it at another time.

## Planning a search and its POS

Every visible SRU with a pattern is a planned search. The SRU is assumed to fly its pattern track at its search speed, starting at the CSP at its search start time.

1. Plan the SRU and its pattern as usual ([chapters 12](12-srus.md) and [13](13-search-patterns.md)).
2. In the SRU's **Search** section, set **Search starts** (GMT) to the time it will be at the CSP. Until you set it, the search starts at the datum time and follows the clock. To go back to that behaviour, tap **Start at the datum time**.
3. Read the POS:
   - **POS over Monte Carlo particles** in the SRU list, **POS planned (Monte Carlo)** in the sidebar's **Results**, and **POS of planned searches** in the **Monte Carlo** settings: all planned searches against all objects, weighted by their current likelihood.
   - In the **Searches** manager, under **Planned (visible SRUs)**: each SRU's POS against each object, its hours on the pattern and its end time.
   - Under **Search objects**: **Planned searches, if it is this**, the POS of all planned SRUs together if the object is that one, and **Planned searches, all objects**.

The planned POS is computed from the probabilities as they stand when the first planned search starts. That means after any recorded searches finished by then. It answers the question: if we fly these searches now, what is the chance we find it?

With a search start set, the time slider shows the SRU as a dot on its track, with the part flown drawn heavier. With **Show their effect on the map as they fly** on (in the **Searches** manager), the probability map changes as the SRU searches, as if it found nothing. Drag the slider through the search to see the probability move out of the swept water. Turn the toggle off to see the map with recorded searches only.

To compare plans, move the patterns or change the search start and watch the POS. Moving a pattern onto the 50 % area, or timing a search for when the cloud is small, usually raises it.

## Recording a search that found nothing

Once a search has been carried out without finding the object, record it.

1. Make sure the SRU's pattern and **Search starts** match what was actually flown.
2. In the SRU's **Search** section, or under the SRU in the **Searches** manager, tap **Record as searched, not found**.

The app saves a frozen copy of the search: the SRU as tasked (type, speed, corrections, search number), its track as drawn, the start time, and the visibility and sea state at that moment. Re-planning the SRU later doesn't change the record. Then:

- The SRU's section shows **Recorded as searched** with the times.
- The flown track stays on the map, dotted, in the SRU's colour. When the slider is inside the search time, a ringed dot with a check mark replays where the SRU was.
- The SRU's **Search starts** moves to the end of the recorded search, ready for its next sortie. Move its pattern for that next search.

If a planned search would start before the SRU's last recorded search ends, the app offers **Start after the recorded search (time)**.

### Managing recorded searches

The **Searches** manager lists the records under **Carried out, not found**. Each row shows the SRU, the start and end times, the track length, the pattern type, and the POD of that search against each object, with the sweep width used (for example "POD 64 % (W 1.2 NM)"). Tap a row to open it:

- **Include in probabilities**: turn off to keep the record but ignore it. Use this when you doubt a search was effective.
- **Started**: correct the start time.
- **Visibility** and **Sea state**: the conditions during the search. They set its sweep widths, so correct them if the on-scene report differs from what you planned for.
- **Notes**: free text.
- **Delete search record**.

Recorded searches stay with the scenario. They are kept when an SRU is deleted, and they extend the timeline so that the particles are followed through every search.

To see the water each search swept, turn on **Searched swath** under **Map Options** (see [Charts and map display](16-charts-and-map-display.md#map-options)). Each included recorded search is shaded along its track, as wide as its narrowest sweep width over the active search objects in the conditions it was flown in; planned patterns are shaded with the SRU's corrected sweep width W.

## How the update works

### Detection of one particle

For each particle and each search, the app finds how close the SRU came to it on each leg of the track. Both are moving: the SRU along its leg at search speed, the particle along its Monte Carlo drift. The closest approach dₖ on leg k is computed in pieces of up to 10 minutes. Over each piece the motion of both is taken as straight.

The chance that leg k detected the particle comes from the lateral range curve:

  p(d) = 1 − exp(−W² / (4π · d²))

W is the corrected sweep width of the SRU for that object type, in the conditions recorded with the search. This is Koopman's inverse-cube curve scaled so that the area under it equals W. Parallel sweeps at coverage C = W/S then give POD = erf(√π · C / 2): 79 % at C = 1, close to CANSARP's 78 %. SAROPS uses USCG lateral range curves, which aren't public.

The chance that the whole search missed the particle is the product over the legs:

  miss = Π (1 − p(dₖ))

Particles not yet released during the search (continuous release) aren't exposed to it. Reverse drifts are never updated.

### Each object with its own sweep width

The sweep width depends on what is being looked for. For each search object, the app recomputes W with that object's type in place of the SRU's **Search target**, using the same tables and Fw, Fv and Ff corrections ([chapter 12](12-srus.md)). One search therefore lowers a raft's probabilities much more than a person in the water's. If you turned off **Automatic Fw / Fv** for the SRU, the values you typed apply to every object.

### Bayes' rule

Each particle starts with an equal share of its object's probability. After the searches finished by a given time (and the part of any search under way, as far as the SRU has flown), each particle's probability is multiplied by its miss probability for every search. The probabilities are then normalised again:

  wᵢ′ = wᵢ · missᵢ / Σⱼ wⱼ · missⱼ

Particles in well-searched water lose probability, and the rest gain. The cumulative POS of those searches against the object is the probability that they would have found it:

  POS = 1 − Σᵢ wᵢ · missᵢ   (wᵢ the starting shares)

Over all objects:

  POS = 1 − Σₖ πₖ · (1 − POSₖ)

This is shown as **POS of searches done** in the sidebar and **Searches done, all objects** in the **Searches** manager. Per object, **Searches done (by time)** gives the number of searches applied and their cumulative POS.

The POD shown for each recorded search is that search alone against the unsearched particles: 1 − the mean miss probability.

## How many particles

**Particles per target** (in **Monte Carlo** settings) sets the size of each object's ensemble. New scenarios start at **2,500**, the smallest of the counts the USCG uses (2,500, 5,000 or 10,000; Hillier 2008); scenarios made earlier keep their own value. For probability work, use 2,500 or more. After a good search, most of the remaining probability sits in the few particles the SRU missed. With too few particles, the map and the POS then rest on a handful of points and jump from one run to the next. More particles take longer to calculate. A progress bar runs along the top of the map while the ensemble and POS are computed.

Keep the same **Random seed** when comparing plans, so that differences come from the plans and not from a new draw of particles.

## Cautions

- The probability map is only as good as the drift. Wind and current errors that the ensemble doesn't represent are missing from it: by default the current σ is 0 (see [Drift and search area](11-drift-and-search-area.md)). Check the drift against observations, and consider a current σ when using model currents.
- A recorded search assumes the SRU flew its track as drawn, at its search speed, from the recorded start time. If it was cut short or flown differently, edit the record's start time, or plan the actual track as a custom track and record that instead.
- POS doesn't replace judgement on whether a search was effective (crew fatigue, sea state, lookout coverage). Use **Include in probabilities** and the record's conditions to reflect doubts.
- POS and the CANSARP POD answer different questions. POD is the detection probability over an area if the object is in it. POS also accounts for how likely the object is to be there.

*Adapted from the CANSARP 5.0 User Manual (Canadian Coast Guard, 2008 draft), not in the manual.*
