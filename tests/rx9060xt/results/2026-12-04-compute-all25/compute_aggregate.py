#!/usr/bin/env python3
"""Compute mechanical all-runs aggregate for RX 9060 XT compute fitted class costs.

Auditable script. No cherry-picking. Uses ALL valid complete pass dirs.
Outliers flagged using Tukey IQR fence (1.5*IQR) per class across runs, but NOT
silently dropped. Aggregate computed both (a) all valid runs and (b) excluding
flagged outlier VALUES for affected classes (sensitivity check).

Outputs (in same dir as this script by default):
  aggregate-all.json
  costs-median-all.json
  costs-median-no-outliers.json
  model.ucas
  report.md

Usage:
  python3 compute_aggregate.py
"""
from __future__ import annotations

import json
import math
import os
import re
from pathlib import Path
from statistics import mean, median, pstdev, stdev

REPO: Path = Path(__file__).resolve().parents[4]  # .../mighty-sailor
RESULTS: Path = REPO / "tests/rx9060xt/results"
OUTDIR: Path = Path(__file__).resolve().parent

# The 27 model classes in model.ucas (ordered as in existing model.ucas)
MODEL_CLASSES: list = [
    "iadd", "logic", "shift", "imul", "idiv",
    "idivk", "cmp", "select", "minmax", "bitcnt",
    "conv", "bitcast", "fadd", "fmul", "fdiv", "fsqrt",
    "ftrans", "fpow", "f64", "load", "branch",
    "diverge", "barrier", "atomic_shared", "atomic_global",
    "store",
]
# Note: existing model.ucas lists 26 entries (store is last, 26th?) Let's count.
# Actually existing has 26 names listed; count from file: iadd,logic,shift,imul,idiv,idivk,cmp,select,minmax,bitcnt,conv,bitcast,fadd,fmul,fdiv,fsqrt,ftrans,fpow,f64,load,branch,diverge,barrier,atomic_shared,atomic_global,store = 26.

REQUIRED_FILES: set = {"results.json", "costs.json", "model.ucas", "report.md"}


def natural_key(name: str) -> tuple:
    # pass1, pass2, ..., pass10_clean
    m: re.Match | None = re.match(r"pass(\d+)(.*)", name)
    if not m:
        return (9999, name)
    return (int(m.group(1)), m.group(2), name)


def discover_passes() -> list:
    passes: list = []
    for name in os.listdir(RESULTS):
        p: Path = RESULTS / name
        if not p.is_dir():
            continue
        if not name.startswith("pass"):
            continue
        files: set = set(os.listdir(p))
        missing: set = REQUIRED_FILES - files
        if missing:
            print(f"SKIP incomplete {name}: missing {sorted(missing)}")
            continue
        passes.append(name)
    passes.sort(key=natural_key)
    return passes


def load_costs(pass_name: str) -> dict:
    with open(RESULTS / pass_name / "costs.json") as f:
        return json.load(f)


def is_numeric_cost_key(k: str, v: object) -> bool:
    return (not k.startswith("_")) and isinstance(v, (int, float)) and not isinstance(v, bool)


def tukey_hinges(sorted_vals: list) -> tuple | None:
    """Tukey hinges (median-inclusive). Returns (Q1, Q3, IQR, lower_fence, upper_fence).
    For n==0: None. For n==1: Q1=Q3=val.
    Method: median of lower half including median, median of upper half including median.
    """
    n: int = len(sorted_vals)
    if n == 0:
        return None
    if n == 1:
        v: float = sorted_vals[0]
        return (v, v, 0.0, v, v)
    # median index
    mid: int = n // 2
    if n % 2 == 1:
        # include median in both halves
        lower: list = sorted_vals[: mid + 1]
        upper: list = sorted_vals[mid:]
    else:
        # even: split in half
        lower = sorted_vals[:mid]
        upper = sorted_vals[mid:]
    q1: float = median(lower)
    q3: float = median(upper)
    iqr: float = q3 - q1
    lo: float = q1 - 1.5 * iqr
    hi: float = q3 + 1.5 * iqr
    return (q1, q3, iqr, lo, hi)


def fmt(v: float) -> float:
    # preserve as float; for JSON we keep raw float but also provide rounded display
    return v


def class_stats(values_by_pass: dict, pass_order: list) -> dict:
    """values_by_pass: dict pass_name->value. pass_order: list."""
    vals: list = [values_by_pass[p] for p in pass_order]
    n: int = len(vals)
    s: list = sorted(vals)
    med: float = median(vals)
    mn: float = min(vals)
    mx: float = max(vals)
    spread_pct: float | None = ((mx - mn) / med * 100.0) if med != 0 else None
    mu: float = mean(vals)
    sd: float = stdev(vals) if n > 1 else 0.0
    q1, q3, iqr, lo, hi = tukey_hinges(s)
    outliers: list = []
    for p in pass_order:
        v: float = values_by_pass[p]
        if v < lo or v > hi:
            outliers.append({"pass": p, "value": v, "lower_fence": lo, "upper_fence": hi})
    return {
        "n": n,
        "median": med,
        "min": mn,
        "max": mx,
        "spread_pct": spread_pct,
        "mean": mu,
        "stdev_sample": sd,
        "q1": q1,
        "q3": q3,
        "iqr": iqr,
        "tukey_lower_fence": lo,
        "tukey_upper_fence": hi,
        "outliers": outliers,
        "values": {p: values_by_pass[p] for p in pass_order},
        "values_in_order": vals,
    }


def main() -> None:
    passes: list = discover_passes()
    print(f"Found {len(passes)} complete pass dirs:")
    for p in passes:
        print(f"  - {p}")
    if not passes:
        raise SystemExit("no passes found")

    # load all costs
    costs_by_pass: dict = {p: load_costs(p) for p in passes}

    # determine numeric keys: union across all passes (should be identical)
    key_sets: list = []
    for p in passes:
        ks: set = {k for k, v in costs_by_pass[p].items() if is_numeric_cost_key(k, v)}
        key_sets.append(ks)
    all_keys: list = sorted(set.union(*key_sets))
    common_keys: list = sorted(set.intersection(*key_sets))
    if set(all_keys) != set(common_keys):
        print("WARNING: key mismatch across passes")
        for p, ks in zip(passes, key_sets):
            extra: set = ks - set(common_keys)
            missing: set = set(common_keys) - ks
            if extra or missing:
                print(f"  {p}: extra={sorted(extra)} missing={sorted(missing)}")
    # use common keys (all 64 expected)
    keys: list = common_keys
    print(f"Numeric class keys: {len(keys)}")

    # per-class stats
    per_class: dict = {}
    outlier_rows: list = []
    for k in keys:
        values_by_pass: dict = {p: float(costs_by_pass[p][k]) for p in passes}
        st: dict = class_stats(values_by_pass, passes)
        per_class[k] = st
        for o in st["outliers"]:
            outlier_rows.append({
                "class": k,
                "pass": o["pass"],
                "value": o["value"],
                "median_all": st["median"],
                "q1": st["q1"],
                "q3": st["q3"],
                "iqr": st["iqr"],
                "lower_fence": o["lower_fence"],
                "upper_fence": o["upper_fence"],
            })

    # sensitivity: median excluding outlier VALUES per affected class
    median_all: dict = {k: per_class[k]["median"] for k in keys}
    median_no_outliers: dict = {}
    excluded: dict = {}
    for k in keys:
        ovals: set = {o["value"] for o in per_class[k]["outliers"]}
        opasses: list = [o["pass"] for o in per_class[k]["outliers"]]
        if opasses:
            kept: list = [v for p, v in per_class[k]["values"].items() if p not in set(opasses)]
            median_no_outliers[k] = median(kept) if kept else per_class[k]["median"]
            excluded[k] = {
                "excluded_passes": opasses,
                "excluded_values": [per_class[k]["values"][p] for p in opasses],
                "kept_n": len(kept),
                "median_all": per_class[k]["median"],
                "median_no_outliers": median_no_outliers[k],
            }
        else:
            median_no_outliers[k] = per_class[k]["median"]

    # aggregate-all.json
    aggregate: dict = {
        "meta": {
            "description": "All-runs aggregate of fitted class costs for RX 9060 XT compute passes",
            "method": "Per-class stats over fitted class costs from costs.json. Outliers flagged by Tukey IQR fence (1.5*IQR) using Tukey hinges (median-inclusive halves). Outliers NOT dropped; sensitivity median also computed excluding flagged outlier values for affected classes.",
            "passes_included": passes,
            "n_passes": len(passes),
            "n_classes": len(keys),
            "classes": keys,
            "outlier_method": "Tukey fence: [Q1 - 1.5*IQR, Q3 + 1.5*IQR], Q1/Q3 are Tukey hinges (median-inclusive halves)",
            "spread_pct_definition": "(max-min)/median*100; null when median==0",
            "stdev_definition": "sample standard deviation (ddof=1); 0 when n==1",
            "notes": [
                "All valid complete pass dirs (results.json,costs.json,model.ucas,report.md present) included.",
                "No cherry-picking. Outliers flagged but not silently dropped.",
                "Passes 9-25 ran 2026-12-04 17:29:02-06:00 to 19:10:42-06:00 (per pass-run-summary.txt). User warned device may sleep; no wild deviation observed in pass-run-summary spot-check. See outlier table for formal IQR check.",
                "Negative/near-zero x_* values (e.g. x_dp4a, x_ballot, x_vote, x_load_bcast, x_load_ubo, x_store_shared) are known decomposition artifacts, not physical negative costs.",
            ],
        },
        "outliers": outlier_rows,
        "outlier_affected_classes": {k: v for k, v in excluded.items()},
        "per_class": per_class,
    }
    with open(OUTDIR / "aggregate-all.json", "w") as f:
        json.dump(aggregate, f, indent=2)
        f.write("\n")

    # costs-median-all.json (same shape as costs.json: numeric keys + _from from a reference pass + _meta)
    # Use _from from pass1 (should be identical across passes)
    ref_from: dict = costs_by_pass[passes[0]].get("_from", {})
    costs_median_all: dict = {}
    for k in keys:
        costs_median_all[k] = median_all[k]
    costs_median_all["_from"] = ref_from
    costs_median_all["_meta"] = {
        "description": "Median fitted class cost per class across ALL valid runs",
        "passes_included": passes,
        "n_passes": len(passes),
        "outliers_flagged_not_dropped": True,
        "outlier_count": len(outlier_rows),
    }
    with open(OUTDIR / "costs-median-all.json", "w") as f:
        json.dump(costs_median_all, f, indent=2)
        f.write("\n")

    # costs-median-no-outliers.json
    costs_median_no: dict = {}
    for k in keys:
        costs_median_no[k] = median_no_outliers[k]
    costs_median_no["_from"] = ref_from
    costs_median_no["_meta"] = {
        "description": "Median fitted class cost per class; for classes with Tukey-fence outliers, median computed excluding flagged outlier VALUES only for those affected classes (sensitivity check). Classes with no outliers are identical to all-runs median.",
        "passes_included": passes,
        "n_passes": len(passes),
        "outlier_method": "Tukey fence: [Q1 - 1.5*IQR, Q3 + 1.5*IQR], Tukey hinges (median-inclusive halves)",
        "outlier_count": len(outlier_rows),
        "affected_classes": {k: {"excluded_passes": v["excluded_passes"], "excluded_values": v["excluded_values"], "kept_n": v["kept_n"], "median_all": v["median_all"], "median_no_outliers": v["median_no_outliers"]} for k, v in excluded.items()},
        "note": "This is a sensitivity check only. The canonical aggregate is costs-median-all.json (all valid runs, outliers not dropped).",
    }
    with open(OUTDIR / "costs-median-no-outliers.json", "w") as f:
        json.dump(costs_median_no, f, indent=2)
        f.write("\n")

    # model.ucas for all-runs median (main classes only, same format as existing)
    # format values like existing: 2 decimal places, but keep bitcast as 0.00
    def fmt_model(v: float) -> str:
        s: str = f"{v:.2f}"
        if s == "-0.00":
            s = "0.00"
        return s

    # build model lines in same layout as existing
    # Existing layout:
    #   iadd: 1.97, logic: 0.06, shift: 2.01, imul: 7.79, idiv: 55.73,
    #   idivk: 13.06, cmp: 3.23, select: 0.96, minmax: 2.21, bitcnt: 0.07,
    #   conv: 2.42, bitcast: 0.00, fadd: 1.00, fmul: 1.00, fdiv: 7.11, fsqrt: 7.76,
    #   ftrans: 7.67, fpow: 8.02, f64: 61.78, load: 7.70, branch: 2.17,
    #   diverge: 4.04, barrier: 12.45, atomic_shared: 18.17, atomic_global: 29.37,
    #   store: 25.33
    # We need to respect the same class set/order.
    model_order: list = [
        "iadd", "logic", "shift", "imul", "idiv",
        "idivk", "cmp", "select", "minmax", "bitcnt",
        "conv", "bitcast", "fadd", "fmul", "fdiv", "fsqrt",
        "ftrans", "fpow", "f64", "load", "branch",
        "diverge", "barrier", "atomic_shared", "atomic_global",
        "store",
    ]
    # verify all present
    for k in model_order:
        if k not in median_all:
            raise SystemExit(f"missing model class {k}")

    lines: list = []
    # 5 per line like existing
    per_line: int = 5
    for i in range(0, len(model_order), per_line):
        chunk: list = model_order[i:i+per_line]
        parts: list = [f"{k}: {fmt_model(median_all[k])}" for k in chunk]
        suffix: str = "," if i + per_line < len(model_order) else ""
        lines.append("  " + ", ".join(parts) + suffix)

    model_text: str = """# measured on AMD Radeon RX 9060 XT (RADV GFX1200, RDNA4/Navi 44) by tests/rx9060xt/run.py
# NOTE: median of ALL {n} valid passes (pass1-pass3, pass4_clean-pass25_clean). logic/bitcnt are unresolved form-specific fit artifacts (not general zero-cost); bitcast is ~0/no-op. x_* negative residuals (x_dp4a,x_ballot,x_vote,x_load_bcast,x_load_ubo,x_store_shared) are decomposition artifacts, not physical negative costs. branch/diverge/f64 are high-variance. See report.md.
# median of {n} repeated compute-corpus passes on the same machine/GPU: {pass_list}; outliers flagged by Tukey 1.5*IQR but NOT dropped (see aggregate-all.json).
model rx9060xt_measured {{
{body}
}}
""".format(n=len(passes), pass_list=", ".join(passes), body="\n".join(lines))
    with open(OUTDIR / "model.ucas", "w") as f:
        f.write(model_text)

    # report.md
    # key medians table for main classes
    def fmt_num(v: float | None) -> str:
        if v is None:
            return "null"
        if abs(v) >= 100:
            return f"{v:.2f}"
        if abs(v) >= 10:
            return f"{v:.3f}"
        return f"{v:.4f}"

    # identify outliers
    outlier_lines: list = []
    if outlier_rows:
        for o in sorted(outlier_rows, key=lambda x: (x['class'], natural_key(x['pass']))):
            outlier_lines.append(f"| {o['class']} | {o['pass']} | {o['value']:.6g} | {o['median_all']:.6g} | [{o['lower_fence']:.6g}, {o['upper_fence']:.6g}] | Q1={o['q1']:.6g} Q3={o['q3']:.6g} IQR={o['iqr']:.6g} |")
    else:
        outlier_lines.append("| (none) | - | - | - | - | - |")

    # key medians (main model classes + a few x_* of interest)
    key_classes: list = model_order + ["x_f64div", "x_f64sqrt", "x_i64mul", "x_load_dram", "x_store_dram", "x_atomic_global_dram"]
    key_rows: list = []
    for k in key_classes:
        st = per_class[k]
        flag: str = " **OUTLIER(S)**" if st["outliers"] else ""
        no: float = median_no_outliers[k]
        no_str: str = f"{no:.6g}" if st["outliers"] else "(same)"
        key_rows.append(f"| {k} | {st['median']:.6g} | {st['min']:.6g} | {st['max']:.6g} | {st['spread_pct']:.3f}% | {st['mean']:.6g} | {st['stdev_sample']:.6g} | {no_str} |{flag}")

    # sleep risk note
    sleep_note: str = (
        "Passes 9-25 ran 2026-12-04 17:29:02-06:00 to 19:10:42-06:00 (from pass-run-summary.txt). "
        "User warned device may enter idle/sleep during runs. Pass-run-summary spot-check vs pass6-8 reported no wild deviation. "
        "Formal Tukey IQR (1.5*IQR) outlier check across all 25 passes is reported below; any flagged values are kept and also shown as sensitivity exclusion."
    )

    report: str = f"""# RX 9060 XT compute all-runs aggregate (25 passes)

## Scope
- Output dir: `tests/rx9060xt/results/2026-12-04-compute-all25/`
- Canonical 5-pass dir NOT overwritten: `tests/rx9060xt/results/2026-12-04-compute/`
- Generated mechanically by `compute_aggregate.py` in this directory.

## Passes included ({len(passes)})
All complete pass dirs under `tests/rx9060xt/results/` with `results.json`, `costs.json`, `model.ucas`, `report.md` present:

{', '.join(passes)}

## Method
- Extracted fitted class costs (all numeric keys from `costs.json`, excluding `_from`/metadata) for each pass. {len(keys)} class keys.
- Per-class stats: n, median, min, max, spread% = (max-min)/median*100 (null if median==0), mean, sample stdev (ddof=1).
- Outlier flagging: Tukey IQR fence (1.5*IQR) per class across runs. Q1/Q3 computed as Tukey hinges (median-inclusive halves). Fences: [Q1 - 1.5*IQR, Q3 + 1.5*IQR]. Values outside fences flagged.
- **No outliers silently dropped.** Raw data kept in `aggregate-all.json`.
- Sensitivity check: `costs-median-no-outliers.json` recomputes median excluding flagged outlier VALUES only for affected classes. Classes with no outliers identical to all-runs median.
- All-runs median model: `model.ucas` / `costs-median-all.json`.

## Sleep/power-state risk note
{sleep_note}

## Outliers (Tukey 1.5*IQR)
Total flagged outlier values: {len(outlier_rows)} across {len(excluded)} classes.

| class | pass | value | all-runs median | fence [lo, hi] | quartiles |
|---|---|---:|---:|---:|---|
{chr(10).join(outlier_lines)}

## Key fitted medians (all runs, n={len(passes)})
Main model classes plus selected x_* diagnostics. "no-outlier median" shown only for classes with flagged outliers.

| class | median (all) | min | max | spread% | mean | stdev (sample) | median (no outliers) |
|---|---:|---:|---:|---:|---:|---:|---:|
{chr(10).join(key_rows)}

## Files
- `aggregate-all.json` — per-class stats, per-pass values, outlier flags, fences.
- `costs-median-all.json` — median of all runs (all numeric class keys + `_from`).
- `costs-median-no-outliers.json` — sensitivity median excluding flagged outlier values for affected classes.
- `model.ucas` — all-runs median model (main 26 classes), same format as existing.
- `compute_aggregate.py` — this script.

## Notes / concerns
- `logic` and `bitcnt` remain near-zero / fit artifacts (known; not physical zero-cost). `bitcast` is ~0.
- Negative x_* residuals (e.g. x_dp4a, x_ballot, x_vote, x_load_bcast, x_load_ubo, x_store_shared) are decomposition artifacts, not physical negative costs.
- High-variance classes (notably `diverge`, `branch`, `f64`, some x_* DRAM/atomic latency probes) should be read with their spread% and outlier table.
- See `aggregate-all.json` for full per-class data including all 64 fitted keys.
"""
    with open(OUTDIR / "report.md", "w") as f:
        f.write(report)

    # also print summary
    print(f"\nWrote outputs to {OUTDIR}")
    print(f"Passes: {len(passes)}")
    print(f"Classes: {len(keys)}")
    print(f"Outliers: {len(outlier_rows)} values across {len(excluded)} classes")
    if outlier_rows:
        for o in outlier_rows:
            print(f"  OUTLIER {o['class']} {o['pass']} = {o['value']:.6g} (fence [{o['lower_fence']:.6g}, {o['upper_fence']:.6g}], median={o['median_all']:.6g})")
    print("\nKey medians (all runs):")
    for k in model_order:
        st = per_class[k]
        print(f"  {k}: median={st['median']:.6g} min={st['min']:.6g} max={st['max']:.6g} spread={st['spread_pct']:.3f}%")


if __name__ == "__main__":
    main()
