#!/usr/bin/env python3
"""Compare OpenSARP's Monte Carlo drift with OpenDrift's Leeway model on one search object.

Both models get the same seeding, the same wind and current fields (exported from the app's
engine on a regular grid) and the same time step; OpenSARP runs in OpenDrift-compatible
settings (no wind perturbation, no CANSARP wind current). Differences that remain come from the
integration (Heun vs Euler), the shoreline (GSHHG full vs OpenDrift's landmask) and sampling.

Needs OpenDrift (see README.md in this folder). Usage:

    ~/opendrift-sandbox/env/bin/python tools/opendrift-compare/compare.py SCENARIO.opensarp \
        [--target 0] [--hours 24] [--particles 2000] [--step 10] [--plot out.png]
"""
import argparse, json, os, subprocess, sys, tempfile
from datetime import datetime, timedelta

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
APP = os.path.join(REPO, "OpenSARP")
os.environ.setdefault("MPLCONFIGDIR", os.path.join(os.path.expanduser("~"), "opendrift-sandbox", "mplconfig"))

import numpy as np


def build_exporter():
    out = os.path.join(HERE, ".build", "export")
    sources = [os.path.join(HERE, "main.swift")]
    sources += [os.path.join(APP, "Model", f) for f in sorted(os.listdir(os.path.join(APP, "Model"))) if f.endswith(".swift")]
    sources += [os.path.join(APP, "Engine", f) for f in ("DriftEngine.swift", "MonteCarlo.swift", "Patterns.swift", "Coastline.swift")]
    prob = os.path.join(APP, "Engine", "Probability")
    sources += [os.path.join(prob, f) for f in sorted(os.listdir(prob)) if f.endswith(".swift")]
    if os.path.exists(out) and all(os.path.getmtime(out) >= os.path.getmtime(s) for s in sources):
        return out
    os.makedirs(os.path.dirname(out), exist_ok=True)
    print("building exporter…", flush=True)
    # The system Swift toolchain, not the sandbox's compilers.
    subprocess.run(["/usr/bin/xcrun", "swiftc", "-O", "-o", out] + sources, check=True)
    return out


def parse_time(s):
    return datetime.strptime(s.replace("Z", ""), "%Y-%m-%dT%H:%M:%S")


def forcing_netcdf(grid, path):
    import xarray as xr
    times = [parse_time(t) for t in grid["time"]]
    ds = xr.Dataset(
        {
            "x_wind": (("time", "lat", "lon"), np.array(grid["wind_u"]), {"standard_name": "x_wind", "units": "m s-1"}),
            "y_wind": (("time", "lat", "lon"), np.array(grid["wind_v"]), {"standard_name": "y_wind", "units": "m s-1"}),
            "x_sea_water_velocity": (("time", "lat", "lon"), np.array(grid["current_u"]),
                                     {"standard_name": "x_sea_water_velocity", "units": "m s-1"}),
            "y_sea_water_velocity": (("time", "lat", "lon"), np.array(grid["current_v"]),
                                     {"standard_name": "y_sea_water_velocity", "units": "m s-1"}),
        },
        coords={
            "time": ("time", times),
            "lat": ("lat", np.array(grid["lat"]), {"standard_name": "latitude", "units": "degrees_north"}),
            "lon": ("lon", np.array(grid["lon"]), {"standard_name": "longitude", "units": "degrees_east"}),
        },
    )
    ds.to_netcdf(path)


def run_opendrift(exp, nc, step):
    from opendrift.models.leeway import Leeway
    from opendrift.readers import reader_netCDF_CF_generic
    s = exp["seed"]
    o = Leeway(loglevel=50)
    o.add_reader(reader_netCDF_CF_generic.Reader(nc))
    o.set_config("seed:jibe_probability", s["jibe_per_hour"])
    t0 = parse_time(s["time"])
    common = dict(number=s["number"], object_type=s["object_type"])
    if "area_lat" in s:
        o.seed_within_polygon(lon=np.array(s["area_lon"]), lat=np.array(s["area_lat"]), time=t0, **common)
    elif "end_lat" in s:
        t1 = t0 + timedelta(hours=s["release_hours"])
        o.seed_cone(lon=[s["lon"], s["end_lon"]], lat=[s["lat"], s["end_lat"]], radius=[s["sigma_m"], s["end_sigma_m"]],
                    time=[t0, t1] if s["release_hours"] > 0 else t0, **common)
    else:
        t1 = t0 + timedelta(hours=s["release_hours"])
        o.seed_elements(lon=s["lon"], lat=s["lat"], radius=s["sigma_m"], radius_type="gaussian",
                        time=[t0, t1] if s["release_hours"] > 0 else t0, **common)
    o.run(duration=timedelta(hours=exp["hours"]), time_step=timedelta(minutes=step), time_step_output=timedelta(hours=1))
    res = getattr(o, "result", None)
    out = []
    if res is not None:
        lon, lat, status = res.lon.values.copy(), res.lat.values.copy(), res.status.values   # (trajectory, time)
        stranded_code = o.status_categories.index("stranded") if "stranded" in o.status_categories else -1
        # Deactivated (stranded) elements are NaN after they stop: keep them where they stopped,
        # as OpenSARP does, and count them aground from then on.
        aground = np.zeros(lon.shape, dtype=bool)
        for i in range(lon.shape[0]):
            fin = np.where(np.isfinite(lon[i]))[0]
            if len(fin) == 0:
                continue
            last = fin[-1]
            if last + 1 < lon.shape[1]:
                lon[i, last + 1:] = lon[i, last]; lat[i, last + 1:] = lat[i, last]
                if status[i, last] == stranded_code or last + 1 < lon.shape[1]:
                    aground[i, last:] = status[i, last] == stranded_code
        for k, t in enumerate(res.time.values):
            ok = np.isfinite(lon[:, k])
            out.append((t, lat[ok, k], lon[ok, k], int(aground[ok, k].sum())))
    else:  # older OpenDrift: masked history
        h = o.history
        for k in range(h["lon"].shape[1]):
            ok = ~h["lon"][:, k].mask
            out.append((None, h["lat"][:, k][ok].data, h["lon"][:, k][ok].data, 0))
    return out


def stats(lat, lon, ref_lat):
    kx = np.cos(np.radians(ref_lat)) * 60.0
    cy, cx = np.mean(lat), np.mean(lon)
    spread = np.sqrt(np.mean(((lat - cy) * 60.0) ** 2 + ((lon - cx) * kx) ** 2))
    return cy, cx, spread


def overlap(a, b, ref_lat, cell_nm):
    """Σ min(p, q) of the two clouds gridded on cells of `cell_nm` (1 = identical, 0 = disjoint)."""
    kx = np.cos(np.radians(ref_lat)) * 60.0
    ya, xa, yb, xb = a[0] * 60.0, a[1] * kx, b[0] * 60.0, b[1] * kx
    y0, y1 = min(ya.min(), yb.min()), max(ya.max(), yb.max()) + 1e-9
    x0, x1 = min(xa.min(), xb.min()), max(xa.max(), xb.max()) + 1e-9
    ny, nx = max(1, int(np.ceil((y1 - y0) / cell_nm))), max(1, int(np.ceil((x1 - x0) / cell_nm)))
    pa, _, _ = np.histogram2d(ya, xa, bins=[ny, nx], range=[[y0, y0 + ny * cell_nm], [x0, x0 + nx * cell_nm]])
    pb, _, _ = np.histogram2d(yb, xb, bins=[ny, nx], range=[[y0, y0 + ny * cell_nm], [x0, x0 + nx * cell_nm]])
    return float(np.minimum(pa / pa.sum(), pb / pb.sum()).sum())


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("scenario")
    ap.add_argument("--target", type=int, default=0)
    ap.add_argument("--hours", type=float, default=24)
    ap.add_argument("--particles", type=int, default=2000)
    ap.add_argument("--step", type=float, default=10, help="time step, minutes (OpenDrift Leeway default 10)")
    ap.add_argument("--plot", help="PNG with both clouds at the end")
    a = ap.parse_args()

    exe = build_exporter()
    with tempfile.TemporaryDirectory() as tmp:
        js, nc = os.path.join(tmp, "export.json"), os.path.join(tmp, "forcing.nc")
        subprocess.run([exe, a.scenario, str(a.target), str(a.hours), str(a.particles), str(a.step), js,
                        os.path.join(APP, "Engine", "Coastline.bin")], check=True)
        exp = json.load(open(js))
        forcing_netcdf(exp["grid"], nc)
        od = run_opendrift(exp, nc, a.step)

    ours = exp["ours"]
    ref = exp["seed"]["lat"]
    print(f"\n{exp['target']} · OpenDrift object {exp['seed']['object_type']} ({exp['seed']['object_name']}) · "
          f"{exp['seed']['number']} particles · step {a.step:g} min\n")
    print(" hour | centroid gap NM | spread NM ours / OD | aground ours / OD | overlap")
    rows = []
    for k, ob in enumerate(ours):
        if k >= len(od):
            break
        _, olat, olon, ostr = od[k]
        if len(olat) == 0 or len(ob["lat"]) == 0:
            continue
        la, lo = np.array(ob["lat"]), np.array(ob["lon"])
        cy1, cx1, s1 = stats(la, lo, ref)
        cy2, cx2, s2 = stats(olat, olon, ref)
        gap = np.hypot((cy1 - cy2) * 60.0, (cx1 - cx2) * 60.0 * np.cos(np.radians(ref)))
        ov = overlap((la, lo), (olat, olon), ref, max(0.05, (s1 + s2) / 2 / 5))
        rows.append((k, gap, s1, s2, ov))
        if k % max(1, len(ours) // 12) == 0 or k == len(ours) - 1:
            print(f" {k:4d} | {gap:15.2f} | {s1:8.2f} / {s2:<8.2f} | {ob['stranded']:6d} / {ostr:<6d} | {ov:6.2f}")
    if rows:
        k, gap, s1, s2, ov = rows[-1]
        kx = np.cos(np.radians(ref)) * 60.0
        for name, la, lo in (("OpenSARP", np.array(ours[k]["lat"]), np.array(ours[k]["lon"])), ("OpenDrift", od[k][1], od[k][2])):
            dy, dx = (np.mean(la) - exp["seed"]["lat"]) * 60.0, (np.mean(lo) - exp["seed"]["lon"]) * kx
            print(f"{name:>15}: mean drift {np.hypot(dx, dy):6.2f} NM towards {np.degrees(np.arctan2(dx, dy)) % 360:5.1f}°")
        print(f"\nAt {k} h: centroids {gap:.2f} NM apart ({gap / max(s1, 1e-9):.0%} of our spread), "
              f"spread ratio {s1 / max(s2, 1e-9):.2f}, overlap {ov:.0%}.")

    if a.plot and rows:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        k = rows[-1][0]
        fig, ax = plt.subplots(figsize=(7, 7))
        ax.scatter(od[k][2], od[k][1], s=2, c="tab:orange", alpha=0.5, label="OpenDrift Leeway")
        ax.scatter(ours[k]["lon"], ours[k]["lat"], s=2, c="tab:blue", alpha=0.5, label="OpenSARP")
        ax.plot(exp["seed"]["lon"], exp["seed"]["lat"], "k+", ms=12, label="LKP")
        ax.set_aspect(1 / np.cos(np.radians(ref)))
        ax.set_title(f"{exp['target']} ({exp['seed']['object_name']}) after {k} h")
        ax.legend(markerscale=5)
        fig.savefig(a.plot, dpi=120, bbox_inches="tight")
        print(f"plot: {a.plot}")


if __name__ == "__main__":
    main()
