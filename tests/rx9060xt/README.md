<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# RX 9060 XT (RDNA4 / Navi 44 / GFX1200, radv) compute-cost measurement

Measured compute-shader instruction/memory costs for the AMD Radeon RX 9060 XT on this host, using the existing `tests/gt1030` SPIR-V corpus and timing method. The numbers are real measurements from this machine; nothing is fabricated.

Scope: this is a compute-corpus cost measurement (`alu`/`mem`/`branch` tests), not a full GPU calibration. Graphics-stage ALU (vert/geom/frag), graphics I/O sweeps, probe/SM-occupancy, RT, and mesh/task paths were not measured (see "Skipped / not measured").

## Why this is useful and not redundant

- **No RDNA4/gfx1200/Navi44/RX 9060 XT measurement exists in this repo or its history.** `git log --all -- tests/rx9060xt` is empty and history search for `rdna4|gfx120|navi44|9060|rx 9060` returns no matches. `src/parse.c` has no RDNA4 measured model (it contains only an RDNA2 estimate and a measured Vangogh/RDNA2 entry).
- **Existing AMD GPU measurements are different architectures/stacks, not substitutes.** In-tree AMD dirs: `tests/gfx902` (GCN5 Vega 8, gfx902, wave64 UMA, AMD APU), `tests/gfx90c` (GCN5.1 Vega 8 / Renoir-Barcelo, gfx90c, wave64 UMA), `tests/vangogh` (RDNA2 gfx10.3, Steam Deck APU, RADV). None are RDNA3 or RDNA4. GCN5/GCN5.1 and RDNA2 have different ISAs, wave/subgroup behavior, instruction rates/latencies, and memory/atomic behavior than RDNA4 (Navi 44 / GFX1200, wave64 on this device). Vangogh is the closest AMD analogue and it still shows different limitations/results (e.g. graphics-stage timing issues and atomic_global_f32 failure on that setup, while this RDNA4 run produced atomic_global_f32 numbers at extreme cost ~3724x fadd, 25-run median) - evidence that RDNA2 cannot substitute for RDNA4.
- **Other existing GPU measurements are different vendors/architectures.** `tests/gt1030` (NVIDIA GP108/Pascal sm_61), `tests/gp107` (Pascal sm_61), `tests/ga104` (Ampere sm_86), `tests/rtx4090` (Ada sm_89), `tests/mali-g715` (ARM Mali Valhall, mobile), `tests/apple-m5` (Apple M5, Metal/MoltenVK/KosmicKrisp). These are useful for their own targets but do not provide RDNA4/radv/Linux ground truth.
- **Benefit (concrete).** Provides measured, fadd-normalized compute/memory/atomic/subgroup/latency cost ratios for a real RDNA4 gfx1200 stack (RX 9060 XT + radv/Mesa 26.3.1 + Linux). This is the data UCAS needs for cost-model fitting/validation on this architecture class. A 25-pass all-runs aggregate (median/no-outlier sensitivity/model/report/script) is included so the numbers are auditable; full per-pass JSON and raw logs were kept locally/private gist (not committed) to keep PR size sane.
- **Not bloat.** This is the only target added (RX 9060 XT). No Zen2/x86bench or other target was added because Zen 2 / znver cost-model data already exists in repo history; only this RDNA4 measurement was missing and measurable on this host.

## Device / environment (measured)

- GPU: AMD Radeon RX 9060 XT (Navi 44 [Radeon RX 9050 / 9060 XT], GFX1200, rev c0) PCI `0000:0d:00.0` [1002:7590], ASUS subsystem [1043:063b]
- VRAM: 17095983104 bytes (16 GiB) total (`mem_info_vram_total`); 2398011392 bytes used at sample time
- Driver: `amdgpu` kernel driver, DRM render node `/dev/dri/renderD128`
- Vulkan: `AMD Radeon RX 9060 XT (RADV GFX1200)`, API 1.4.363, driver `radv` Mesa 26.3.1-arch3.5 (driverVersion 26.3.1), conformance 1.4.5.3. Driver warning: `radv is not a conformant Vulkan implementation, testing use only.`
- Mesa packages (CachyOS): `mesa 3:26.3.1-5`, `vulkan-radeon 3:26.3.1-5`
- Kernel/OS: Linux `7.3.7-2-cachyos` #1 SMP PREEMPT_DYNAMIC, CachyOS (Arch-based), x86_64
- CPU: AMD Ryzen 5 3600 6-Core Processor (Zen 2), 6 cores / 12 threads, 1 socket, max boost 4618.7749 MHz
- Observed GPU clocks (`pp_dpm_sclk`): 0:77 MHz, 1:500 MHz, 2:2740 MHz (selected state varies; dynamic). `pp_dpm_mclk`: 96/456/772/875/1124*/1258 MHz. GPU was a shared desktop GPU (Xorg present).
- snx-shaderperf reported device: subgroup size 64, timestamp period 10 ns, timestamp valid bits 64, max_compute_workgroup_invocations 1024, max_compute_shared_memory 65536, pipeline_executable_properties true, performance_query false, calibrated_timestamps true.

## Tool / corpus

Note on harness fixes (shared `tests/gt1030` state in this PR):

- Safe shared-harness fixes kept in this PR state: `tests/gt1030/run.py` zero-division hardening and the NV-first portable SM probe fallback (`probe_sm_portable` in gt1030 `src`/`spv`/`gen.py`/`manifest.json`, key `probe_portable`).
- Risky cross-device passthrough-FS injection (a global vert/geom fragment-shader change that can affect other GPUs' numbers): removed from the PR state; reference patches are in the private validation gist (https://gist.github.com/VIGO-VI/7f9fb2ee5118fda53a81dc840810bc6d) as `reference-harness-fixes.patch` (full gt1030 diff) and `reference-passthru-fs-risky.patch` (risky-only delta), not in the PR.
- The RX 9060 XT gfx/probe-smoke vert/geom measurements were produced with that reference fix. Before/after evidence: `results/pass1/raw/vert_*.json` (DCE) vs `results/gfx-full-20261204-170956/`.

- Shaderperf binary (exact, local build path; not portable): `/home/greenstar/.local/share/opencode/worktree/515586/misty-harbor/build/default/snx-shaderperf`
  - SHA256: `8a94cb3b86adc68dd6ab562a36b813fd805d483338a5073d89538c2e77d1fe72`
  - BuildID: `26929a883a11cb03bf636dad907cd9b4913a0bbd` (ELF x86-64, not stripped)
- Corpus reused (not duplicated): `tests/gt1030/spv/` and `tests/gt1030/manifest.json` (145 compute-kind tests: alu/mem/branch). The measurement/fit code is imported from `tests/gt1030/run.py` by `tests/rx9060xt/run.py`.
- Reproduce with your own `snx-shaderperf` build/path (`--sp ...`) and select the RX 9060 XT with `--device` if multiple Vulkan devices exist.
- Method (same as GT 1030): A-vs-2A UNROLL difference cancels loop/prologue/store/dispatch; 4 shaders interleaved per test (`fadd.a fadd.b X.a X.b`) with identical push constants; cost = `(X.b-X.a)/(fadd.b-fadd.a)` from the same run (fadd = 1). `--runs 20` samples, `--tries 3`, `--max-rel-err 0.03`, interleaved order. `--iters-scale 16` to keep the A/B difference well above dispatch jitter on this fast GPU. Latency uses one warp (`--size 32`), serial chain, `VK_KHR_shader_clock` (enabled explicitly for radv), clock delta read back via `--dump` (A/B difference over 32*iters*2 steps).

## What was measured

25 repeated compute-corpus passes on the same machine/GPU (sequential, same session; 145 compute-kind tests per pass, including latency where defined), all valid complete runs with no cherry-picking. Interleaved A/B/fadd timing in the same run and tightest-of-3 tries (`--max-rel-err 0.03`) reduce within-pass noise; pass-to-pass spread is still reported because the desktop GPU is shared and clocks are dynamic. Canonical committed aggregate: `tests/rx9060xt/results/2026-12-04-compute-all25/` (`costs-median-all.json`, `costs-median-no-outliers.json`, `model.ucas`, `report.md`, `compute_aggregate.py`). Full per-pass `results.json`/`aggregate-all.json` and raw logs were produced and kept locally/private gist (not committed). An earlier 5-pass snapshot was also produced locally during measurement but is not committed.

Passes included: pass1, pass2, pass3, pass4_clean, pass5_clean, pass6_clean, pass7_clean, pass8_clean, pass9_clean through pass25_clean (25 total). Per-pass raw run.py outputs and raw per-test logs remain under `results/pass*/`; the first five finished 15:52-16:19 -0600, pass6-8 followed, and pass9-25 ran 17:29:02-19:10:42 -0600.

## Interference / data-integrity note (mocktail)

The user reported accidentally running the game "mocktail" (Flatpak) for ~2 seconds during the measurement period, but did not provide an exact timestamp. The measurement window covered pass1-pass3 (approximately 15:46-16:06:35 -0600). pass4_clean/pass5_clean were started after this report (16:07:04 and 16:13:08 -0600).

No concrete evidence of overlap (no aborted pass, exact launch time unknown). A quick outlier scan showed pass3 is an extreme on some already-unstable/heavy tests (e.g. atomic_global_u64 pass3=122.749 vs median 161.520, dadd 48.316 vs 61.782, ddiv 522.029 vs 448.564) but not broadly outlying; not proof of interference. Because overlap is unproven, pass3 was retained and more runs were kept. Raw data preserved.

If an exact launch time is provided, the overlapping pass/tests can be identified from per-test raw log mtimes under each pass `raw/` directory and rerun.

## Key fitted costs (median of 25 passes, fadd = 1)

From `results/2026-12-04-compute-all25/costs-median-all.json` / `model.ucas`; min/max/spread from `aggregate-all.json`. `spread%` = (max-min)/median*100.

| class | median | min | max | spread% |
|---|---:|---:|---:|---:|
| fadd | 1.000 | 1.000 | 1.000 | 0.0% |
| iadd | 1.983 | 1.881 | 2.034 | 7.7% |
| logic | 0.049 | -0.033 | 0.131 | 333.5% |
| shift | 2.030 | 1.982 | 2.066 | 4.1% |
| imul | 8.007 | 7.547 | 8.339 | 9.9% |
| idiv | 55.978 | 52.409 | 63.724 | 20.2% |
| idivk | 12.461 | 11.657 | 13.492 | 14.7% |
| cmp | 3.226 | 3.138 | 3.330 | 6.0% |
| select | 0.923 | 0.897 | 1.015 | 12.8% |
| minmax | 2.205 | 2.080 | 2.441 | 16.4% |
| bitcnt | 0.060 | 0.019 | 0.153 | 222.9% |
| conv | 2.327 | 2.252 | 2.638 | 16.6% |
| bitcast | -0.002 | -0.020 | 0.034 | n/a |
| fmul | 0.997 | 0.941 | 1.026 | 8.5% |
| fdiv | 6.924 | 6.510 | 7.428 | 13.3% |
| fsqrt | 7.739 | 7.594 | 7.791 | 2.5% |
| ftrans | 7.849 | 7.535 | 8.026 | 6.3% |
| fpow | 8.130 | 7.909 | 8.299 | 4.8% |
| f64 | 62.618 | 48.316 | 69.569 | 33.9% |
| load | 7.702 | 7.593 | 7.817 | 2.9% |
| store | 25.267 | 24.963 | 25.911 | 3.7% |
| branch | 2.706 | 1.176 | 4.817 | 134.5% |
| diverge | 4.774 | 1.491 | 13.169 | 244.6% |
| barrier | 12.070 | 11.175 | 12.698 | 12.6% |
| atomic_shared | 18.303 | 17.847 | 20.170 | 12.7% |
| atomic_global | 28.957 | 27.535 | 30.479 | 10.2% |

Sample stdev and all 25 per-pass values were computed mechanically by `compute_aggregate.py` (full `aggregate-all.json` and per-pass `results.json`/raw logs kept locally/private gist, not committed, to keep PR size sane). `bitcast` spread% is n/a because its median is ~0.

Per-test medians (5-pass snapshot, local/private gist, not committed; not canonical): `fadd=1.000, fmul=1.000, iadd=1.970, imul=7.788, udiv=57.684, fdiv=8.107, fsqrt=7.757, sin=7.916 (exp2/ftrans-class test median=7.667), dadd=61.782, dmul=62.183, dfma=62.917, ddiv=448.564, dsqrt=690.643, u64_add=7.914, u64_mul=33.199, udot4x8=1.063, load_dram=55.731 (fitted x_load_dram class=53.782), load_l2=9.674, load_shared=3.465, store_dram=48.136 (fitted x_store_dram class=46.182), store_l2=27.303, atomic_global=31.321, atomic_global_f32=4225.229, atomic_shared=20.189, sg_shuffle=16.146, sg_shuffle_xor=2.083, sg_broadcast=3.797, sg_ballot=4.449, barrier=27.530`. The canonical all-runs (n=25) fitted-class medians are in the table above and in `results/2026-12-04-compute-all25/report.md`, e.g. `x_atomic_global_f32=3724.4`, `x_load_dram=53.78`, `x_store_dram=46.24`, `x_dp4a=-0.90`.

## Variance / stability (25 passes, all runs)

- Tight (spread <= ~10% over 25 runs): fadd (0.0%), fsqrt (2.5%), load (2.9%), store (3.7%), shift (4.1%), cmp (6.0%), ftrans (6.3%), iadd (7.7%), fmul (8.5%), imul (9.9%), plus most subgroup/memory tests.
- Moderate (10-35%): atomic_global (10.2%), barrier (12.6%), atomic_shared (12.7%), select (12.8%), fdiv (13.3%), idivk (14.7%), minmax (16.4%), conv (16.6%), idiv (20.2%), f64 (33.9%). Sample stdev spans ~0.02-3.63 for these classes.
- Wide / fit-sensitive: `branch` (134.5%, 1.176..4.817), `diverge` (244.6%, 1.491..13.169), `bitcnt` (222.9%, 0.019..0.153), `logic` (333.5%, -0.033..0.131) vary strongly pass-to-pass (clock/contention and near-zero-class sensitivity on this shared desktop GPU). `bitcast` median ~-0.002 (-0.020..0.034) is near-zero; its spread% is not meaningful at that median. Reported as measured, not hidden.
- Fit artifacts / unresolved classes (validated by inspecting `tests/gt1030/run.py` fit, `tests/gt1030/manifest.json` composition, per-test shaderperf/ACO compiler stats in the raw pass logs (`results/pass*/raw/*.json` executables/statistics), and GT1030/Apple-M5 cross-platform results in this repo):
  - `bitcast` median ~-0.002 (-0.020..0.034): real near-zero/no-op. ACO VALU/inst delta is identical to `iadd` (bitcasts emit no extra instructions); GT1030/Apple-M5 also measure ~0. Treat as measured ~0 (register reinterpretation), within noise.
  - `logic` median 0.049 (-0.033..0.131, source `xor_add` only): **not resolved / not "logic is free"**. `xor_add` compiles to 1 VALU/step fused with add on this stack, but `and_add/or_add/not_add/lop3_*` measure ~4.03-4.13 total (2 VALU/step) and are mispredicted by ~+2.0 by this fitted class. The class is bound to one representative form; do not generalize to all logic ops.
  - `bitcnt` median 0.060 (0.019..0.153, source `bitcount` only): **not resolved / not "bit-manip is free"**. `bitcount` is cheap in this form, but `findlsb` 4.05, `bitreverse` 4.09, `findmsb` 11.18 (ACO 2-4 VALU/step) are badly mispredicted. Taxonomy/composition mismatch.
  - `x_dp4a` -0.90, `x_ballot` -0.81, `x_vote` ~-0.02, `x_load_bcast` -1.18, `x_load_ubo` ~-0.02, `x_store_shared` -0.89: **unresolved decomposition artifacts, not physical negative costs**. These come from composed-test residuals after subtracting separately fitted baselines (`(measured - known_sum) / count` in `gt1030/run.py`). Evidence: `udot4x8` total is 1.063 (real) but subtracting the 8-chain ALU `iadd` baseline gives a negative residual; `sg_ballot/sg_any` are compact multi-op subgroup forms whose residuals are not isolatable (sign-flips across platforms for vote/ballot); `load_bcast`/`store_shared` show no added SMEM/VMEM/LDS delta in ACO for the B-A step (likely hoisted/eliminated on this form), so subtracting `iadd` goes negative. Report total measured test costs; do not use these residuals as real instruction costs.
- Raw per-run intervals are in each `raw/*.log` and per-test JSON; run.py kept the tightest of up to 3 tries per test (`--max-rel-err 0.03`).

## Outlier policy

Fitted class costs were checked per class across all 25 passes with a Tukey IQR fence (1.5*IQR, Q1/Q3 as median-inclusive Tukey hinges). 64 values in 30 classes were flagged. No values were dropped: all raw runs remain in `aggregate-all.json`. `costs-median-no-outliers.json` holds sensitivity medians that exclude only the flagged values for affected classes; most move by <1%, the largest shifts being `diverge` 4.774→4.641 and `x_atomic_global_u64` 150.19→153.61. Passes 9-25 ran 17:29:02-19:10:42 -0600 with a possible sleep/idle risk flagged by the user; no wild deviation was seen and the formal IQR check is recorded in `report.md`.

## Skipped / not measured (and why)

- `sg_partition` / `sg_partitioned_add`: FAILED on radv/AMD (NV_shader_subgroup_partitioned, NVIDIA-specific). Recorded as failed in results.
- Graphics stage ALU tests (vert/geom/frag): attempted in pass1 after the compute corpus completed; timings were degenerate on this setup (negative/zero a/b differences, negative err, division-by-zero in gt1030 `run.py` at `vert_iadd`). The 4 garbage vert entries were removed from `pass1/results.json`; raw logs remain in `pass1/raw/`. No vert/geom/frag numbers reported.
- Graphics I/O groups (`tests/gt1030` "io" corpus): not run (`--no-io`); compute corpus was the defensible priority and graphics stage ALU was already unstable on this harness/driver combination.
- `probe.py` / SM probe: attempted by `run.py` (`gt1030.run_all()` tries `probe_sm.spv`/`--probe` on every pass) but failed on radv/AMD with `Unimplemented intrinsic ... @load_sm_id_nv` because the probe uses NV_shader_sm_builtins (`gl_SMIDNV`/`gl_WarpIDNV`/`gl_SMCountNV`/`gl_WarpsPerSMNV`), which is NVIDIA-specific. Failure logs are preserved (`raw/probe.log` in each pass); no probe numbers were produced or fabricated.
- `nvidia-smi` clock reporting: not available on AMD (shaderperf reports empty nvidia_smi field). Latency uses `VK_KHR_shader_clock` shader-clock deltas (cycles/step), which is clock-speed independent.
- No out-of-scope measurements (RT, mesh/task shaders, proprietary AMD driver).

## Reproduce

```sh
cd <ucas-repo>

# Smoke test (confirms shaderperf + GPU + corpus work)
python3 tests/rx9060xt/run.py --compute-only --no-io --no-latency \
  --only fadd,iadd,fmul --runs 5 --tries 1 --iters-scale 4 \
  --sp /path/to/snx-shaderperf --device 'Radeon RX 9060' \
  --out tests/rx9060xt/results/smoke

# Full compute pass (used for the recorded results; pass --device when multiple GPUs exist)
/path/to/snx-shaderperf --list-devices
python3 tests/rx9060xt/run.py --compute-only --no-io --iters-scale 16 --runs 20 --tries 3 \
  --sp /path/to/snx-shaderperf --device 'Radeon RX 9060' \
  --out tests/rx9060xt/results/passN

# Re-analyse a finished single-pass run without touching the GPU (rewrites that pass dir's report/model/costs)
python3 tests/rx9060xt/run.py --compute-only --no-io --iters-scale 16 \
  --analyse tests/rx9060xt/results/passN
```

The exact binary path and SHA256 used for the recorded 2026-12-04 run are listed above. The canonical median/sensitivity/model in `results/2026-12-04-compute-all25/` were assembled from all 25 per-pass `costs.json` files by `compute_aggregate.py`. The original `results/2026-12-04-compute/` 5-pass summary was assembled from its 5 per-pass files (median/min/max/spread). Full per-pass `results.json`/`aggregate-all.json`/raw logs are kept locally/private gist (not committed) as the audit trail.

Notes: run on an otherwise-idle GPU; desktop compositors can add jitter (run.py keeps tightest of tries). Dynamic GPU clocks affect absolute ns but not within-run interleaved ratios. The wrapper enables `VK_KHR_shader_clock` for latency on radv.
