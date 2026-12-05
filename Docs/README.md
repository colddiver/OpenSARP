# OpenSARP user guide

OpenSARP is an iPad port of CANSARP 5, the Canadian Coast Guard's search and rescue
planning program. This guide adapts the *CANSARP 5.0 User Manual* (Janet W. Dawson,
Canadian Coast Guard, partial draft, 31 March 2008) to the iPad app. It also covers what
the app adds: open wind and current data, the Monte Carlo drift model, the probability
map, and electronic charts.

> Planning aid only. Not for navigation. Check open data against on-scene observations.

## Getting started

1. [The interface](01-interface.md): map, sidebar, managers, scenario clock and time
   slider, pins and the long-press menu.
2. [The wizard](02-wizard.md): set up a case in a few steps.
3. [Cases and scenarios](03-cases-and-scenarios.md): how cases are stored, created,
   duplicated and shared.

## Planning a search

4. [Overview of search planning](04-search-planning.md): from the last known position
   to a search plan.
5. [Scenario settings](05-scenario-settings.md): datum error, wind current, on-scene
   conditions and drift options.
6. [Search objects](06-search-objects.md): last known position, position error and
   leeway.
7. [Track lines](07-track-lines.md): deploying search objects along a voyage.
8. [Stations and time series](08-stations-and-time-series.md): how wind and current
   observations are entered and interpolated, and their range of influence.
9. [Currents](09-currents.md): open-data, measured and subjective currents, and the
   order they take precedence in.
10. [Winds](10-winds.md): open-data and hand-entered winds.
11. [Drift and search area](11-drift-and-search-area.md): drift forces, the CANSARP
    and Monte Carlo models, error circles and the search polygon.

## Allocating effort

12. [SRUs](12-srus.md): search and rescue units, sweep width, corrections, endurance
    and transit.
13. [Search patterns](13-search-patterns.md): parallel track, expanding square, sector
    and custom track, coverage and POD.
14. [Probability and search effort](14-probability-and-search-effort.md): the
    probability map, recorded searches and probability of success.

## Output and display

15. [Reports and notes](15-reports-and-notes.md)
16. [Charts and map display](16-charts-and-map-display.md)

## Reference

17. [Worked example](17-worked-example.md): a complete case, step by step.
18. [Glossary](18-glossary.md)

## Sources

- Dawson, J. W. (2008). *CANSARP V 5.0 User Manual*, partial draft. Canadian Coast Guard.
- Canadian Coast Guard. *CANSARP 5* source code (GPL v3),
  <https://sourceforge.net/projects/cansarp/>.
- Hillier, L. E. (2008). *Validating and Improving the Canadian Coast Guard Search and
  Rescue Planning Program (CANSARP)*. M.Sc. thesis, Memorial University of Newfoundland.
- The full list of references, including the drift, probability and data sources, is
  in the project [README](../README.md#references).
