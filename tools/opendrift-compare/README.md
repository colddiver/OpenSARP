# OpenSARP vs OpenDrift Leeway

`compare.py` runs one search object of a `.opensarp` scenario through OpenSARP's Monte Carlo
engine and through MET Norway's [OpenDrift](https://opendrift.github.io) Leeway model with the same
seeding (point, release line with growing error, or area), the same Leeway object type, the same
wind and current fields and the same time step, then compares the clouds hour by hour: centroid
gap, spread (rms distance from the centroid), particles aground, and overlap of the two
distributions (Σ min(p, q) on a common grid; two independent samples of one distribution score
about 0.85, not 1).

OpenSARP runs in OpenDrift-compatible settings for the comparison: no wind perturbation, no
current perturbation, no CANSARP wind current. The wind and current fields are exported from the
app's engine (its interpolation of the scenario's observations or open data) on a 40 × 40 grid,
hourly, and read by OpenDrift as CF NetCDF.

## Setup (removable)

OpenDrift is installed in one folder, `~/opendrift-sandbox` (standalone micromamba + a Python 3.12
environment); `~/opendrift-sandbox/REMOVE.txt` says how to delete it. Nothing goes into the shell
profile or the system Python:

```
mkdir -p ~/opendrift-sandbox/bin && cd ~/opendrift-sandbox
curl -Ls https://micro.mamba.pm/api/micromamba/osx-arm64/latest | tar -xj bin/micromamba
MAMBA_ROOT_PREFIX=~/opendrift-sandbox/root bin/micromamba create -y -p ~/opendrift-sandbox/env -c conda-forge python=3.12 opendrift
```

## Use

```
~/opendrift-sandbox/env/bin/python tools/opendrift-compare/compare.py SCENARIO.opensarp \
    --target 0 --hours 48 --particles 3000 --step 10 --plot /tmp/compare.png
```

The first run compiles the exporter (`main.swift` + the app's engine sources) into `.build/`.
Scenarios are in the app's Documents folder (Files app → On My iPad → OpenSARP → Cases).

## Known differences (OpenDrift 1.14.11)

- **Crosswind side.** OpenDrift applies positive crosswind (its "RIGHT" elements, using the CWR
  coefficients) to the *left* of downwind; OpenSARP applies it to the right, as the
  coefficient names say. For objects with symmetric coefficients (e.g. PIW-1) this only swaps
  which particles are on which side; for asymmetric ones the clouds are mirror images across the
  downwind line. Example: PIW-4 (survival suit), 20 kn wind towards 070°, no jibing, 48 h:
  OpenSARP 17.8 NM towards 080°, OpenDrift 17.6 NM towards 060°. The point has been
  raised with OpenDrift (PR #1862, closed unmerged; issue #609).
- **Jibing.** OpenDrift flips the sign of the crosswind slope but not of the element's random
  term ε/20; OpenSARP flips both (see also OpenDrift issue #1877). Around 10 m/s of wind the
  ε/20·W and ε/2 terms are about equal, so after a jibe they cancel in OpenSARP and add in
  OpenDrift: OpenSARP's clouds come out about 10 % narrower with jibing on, identical with it
  off.
- **Integration.** Heun (RK2) vs Euler: identical in uniform fields, different where the fields vary.
- **Shoreline.** GSHHG full resolution vs OpenDrift's global landmask; OpenDrift stops grounded
  elements and the script keeps them where they stopped, as OpenSARP does.

Results on test cases (2026-11-23), 3000 particles, 48 h, 20 kn wind towards 070°, 0.5 kn current
towards 160°, open water: PIW-1 centroids 0.5 NM apart (4 % of the spread), spread ratio 0.89,
overlap 0.74; LIFE-RAFT-DB-12 with jibing 4 %/h centroids 2.6 NM apart (43 % of the spread, from
the crosswind side above), spread ratio 0.94, overlap 0.73.
With jibing off, PIW-1 (same forcing): centroids 0.46 NM apart (3 % of the spread), spread ratio
1.00, overlap 0.83, i.e. the same distribution within sampling noise.
