# RX 9060 XT compute all-runs aggregate (25 passes)

## Scope
- Output dir: `tests/rx9060xt/results/2026-12-04-compute-all25/`
- Canonical 5-pass dir NOT overwritten: `tests/rx9060xt/results/2026-12-04-compute/`
- Generated mechanically by `compute_aggregate.py` in this directory.

## Passes included (25)
All complete pass dirs under `tests/rx9060xt/results/` with `results.json`, `costs.json`, `model.ucas`, `report.md` present:

pass1, pass2, pass3, pass4_clean, pass5_clean, pass6_clean, pass7_clean, pass8_clean, pass9_clean, pass10_clean, pass11_clean, pass12_clean, pass13_clean, pass14_clean, pass15_clean, pass16_clean, pass17_clean, pass18_clean, pass19_clean, pass20_clean, pass21_clean, pass22_clean, pass23_clean, pass24_clean, pass25_clean

## Method
- Extracted fitted class costs (all numeric keys from `costs.json`, excluding `_from`/metadata) for each pass. 64 class keys.
- Per-class stats: n, median, min, max, spread% = (max-min)/median*100 (null if median==0), mean, sample stdev (ddof=1).
- Outlier flagging: Tukey IQR fence (1.5*IQR) per class across runs. Q1/Q3 computed as Tukey hinges (median-inclusive halves). Fences: [Q1 - 1.5*IQR, Q3 + 1.5*IQR]. Values outside fences flagged.
- **No outliers silently dropped.** Raw data kept in `aggregate-all.json`.
- Sensitivity check: `costs-median-no-outliers.json` recomputes median excluding flagged outlier VALUES only for affected classes. Classes with no outliers identical to all-runs median.
- All-runs median model: `model.ucas` / `costs-median-all.json`.

## Sleep/power-state risk note
Passes 9-25 ran 2026-12-04 17:29:02-06:00 to 19:10:42-06:00 (from pass-run-summary.txt). User warned device may enter idle/sleep during runs. Pass-run-summary spot-check vs pass6-8 reported no wild deviation. Formal Tukey IQR (1.5*IQR) outlier check across all 25 passes is reported below; any flagged values are kept and also shown as sensitivity exclusion.

## Outliers (Tukey 1.5*IQR)
Total flagged outlier values: 64 across 30 classes.

| class | pass | value | all-runs median | fence [lo, hi] | quartiles |
|---|---|---:|---:|---:|---|
| atomic_shared | pass7_clean | 19.2059 | 18.3025 | [17.559, 19.0244] | Q1=18.1085 Q3=18.4749 IQR=0.366331 |
| atomic_shared | pass24_clean | 20.1704 | 18.3025 | [17.559, 19.0244] | Q1=18.1085 Q3=18.4749 IQR=0.366331 |
| bitcast | pass12_clean | 0.0342579 | -0.0015154 | [-0.0198463, 0.020038] | Q1=-0.00488972 Q3=0.00508137 IQR=0.00997109 |
| bitcast | pass21_clean | -0.0198922 | -0.0015154 | [-0.0198463, 0.020038] | Q1=-0.00488972 Q3=0.00508137 IQR=0.00997109 |
| bitcnt | pass12_clean | 0.153329 | 0.0603431 | [-0.0280676, 0.151112] | Q1=0.0391249 Q3=0.0839199 IQR=0.044795 |
| diverge | pass7_clean | 13.1688 | 4.77442 | [0.918711, 9.01292] | Q1=3.95404 Q3=5.97759 IQR=2.02355 |
| f64 | pass3 | 48.316 | 62.6178 | [59.4267, 66.8283] | Q1=62.2023 Q3=64.0527 IQR=1.8504 |
| f64 | pass10_clean | 58.9116 | 62.6178 | [59.4267, 66.8283] | Q1=62.2023 Q3=64.0527 IQR=1.8504 |
| f64 | pass12_clean | 69.5686 | 62.6178 | [59.4267, 66.8283] | Q1=62.2023 Q3=64.0527 IQR=1.8504 |
| f64 | pass13_clean | 67.0325 | 62.6178 | [59.4267, 66.8283] | Q1=62.2023 Q3=64.0527 IQR=1.8504 |
| fsqrt | pass6_clean | 7.59387 | 7.73908 | [7.68232, 7.80346] | Q1=7.72775 Q3=7.75803 IQR=0.0302858 |
| fsqrt | pass12_clean | 7.66362 | 7.73908 | [7.68232, 7.80346] | Q1=7.72775 Q3=7.75803 IQR=0.0302858 |
| ftrans | pass2 | 7.63947 | 7.84899 | [7.71961, 7.96284] | Q1=7.81082 Q3=7.87163 IQR=0.060805 |
| ftrans | pass3 | 7.66733 | 7.84899 | [7.71961, 7.96284] | Q1=7.81082 Q3=7.87163 IQR=0.060805 |
| ftrans | pass4_clean | 7.53497 | 7.84899 | [7.71961, 7.96284] | Q1=7.81082 Q3=7.87163 IQR=0.060805 |
| ftrans | pass8_clean | 8.02616 | 7.84899 | [7.71961, 7.96284] | Q1=7.81082 Q3=7.87163 IQR=0.060805 |
| iadd | pass12_clean | 1.88128 | 1.98323 | [1.89842, 2.07038] | Q1=1.96291 Q3=2.0059 IQR=0.0429899 |
| idiv | pass5_clean | 63.7242 | 55.9777 | [52.3948, 59.8279] | Q1=55.1822 Q3=57.0405 IQR=1.85828 |
| load | pass5_clean | 7.81651 | 7.70166 | [7.60375, 7.80001] | Q1=7.67735 Q3=7.72641 IQR=0.049066 |
| load | pass20_clean | 7.59343 | 7.70166 | [7.60375, 7.80001] | Q1=7.67735 Q3=7.72641 IQR=0.049066 |
| select | pass3 | 1.015 | 0.922819 | [0.888069, 0.963376] | Q1=0.916309 Q3=0.935136 IQR=0.0188267 |
| select | pass4_clean | 0.970407 | 0.922819 | [0.888069, 0.963376] | Q1=0.916309 Q3=0.935136 IQR=0.0188267 |
| select | pass8_clean | 1.00885 | 0.922819 | [0.888069, 0.963376] | Q1=0.916309 Q3=0.935136 IQR=0.0188267 |
| store | pass7_clean | 25.9106 | 25.2671 | [24.9883, 25.6172] | Q1=25.2242 Q3=25.3814 IQR=0.157217 |
| store | pass12_clean | 25.7242 | 25.2671 | [24.9883, 25.6172] | Q1=25.2242 Q3=25.3814 IQR=0.157217 |
| store | pass19_clean | 24.9632 | 25.2671 | [24.9883, 25.6172] | Q1=25.2242 Q3=25.3814 IQR=0.157217 |
| x_atomic_global_dram | pass7_clean | 130.069 | 122.189 | [120.484, 124.124] | Q1=121.849 Q3=122.759 IQR=0.909926 |
| x_atomic_global_f32 | pass2 | 4272.48 | 3724.37 | [3645.56, 3803.21] | Q1=3704.68 Q3=3744.09 IQR=39.4123 |
| x_atomic_global_f32 | pass3 | 4213.1 | 3724.37 | [3645.56, 3803.21] | Q1=3704.68 Q3=3744.09 IQR=39.4123 |
| x_atomic_global_f32 | pass4_clean | 4224.23 | 3724.37 | [3645.56, 3803.21] | Q1=3704.68 Q3=3744.09 IQR=39.4123 |
| x_atomic_global_f32 | pass5_clean | 4247.02 | 3724.37 | [3645.56, 3803.21] | Q1=3704.68 Q3=3744.09 IQR=39.4123 |
| x_atomic_global_f32 | pass7_clean | 3385.12 | 3724.37 | [3645.56, 3803.21] | Q1=3704.68 Q3=3744.09 IQR=39.4123 |
| x_atomic_global_f32 | pass12_clean | 4260.95 | 3724.37 | [3645.56, 3803.21] | Q1=3704.68 Q3=3744.09 IQR=39.4123 |
| x_atomic_global_f32 | pass16_clean | 4265.32 | 3724.37 | [3645.56, 3803.21] | Q1=3704.68 Q3=3744.09 IQR=39.4123 |
| x_atomic_global_same | pass12_clean | 62.9734 | 62.5513 | [62.2086, 62.9236] | Q1=62.4767 Q3=62.6555 IQR=0.178748 |
| x_atomic_global_same | pass17_clean | 62.0835 | 62.5513 | [62.2086, 62.9236] | Q1=62.4767 Q3=62.6555 IQR=0.178748 |
| x_atomic_global_same | pass23_clean | 61.9973 | 62.5513 | [62.2086, 62.9236] | Q1=62.4767 Q3=62.6555 IQR=0.178748 |
| x_atomic_global_same | pass24_clean | 62.1209 | 62.5513 | [62.2086, 62.9236] | Q1=62.4767 Q3=62.6555 IQR=0.178748 |
| x_atomic_global_u64 | pass3 | 114.819 | 150.188 | [123.721, 173.406] | Q1=142.353 Q3=154.774 IQR=12.4214 |
| x_atomic_global_u64 | pass7_clean | 114.613 | 150.188 | [123.721, 173.406] | Q1=142.353 Q3=154.774 IQR=12.4214 |
| x_atomic_global_u64 | pass9_clean | 89.0651 | 150.188 | [123.721, 173.406] | Q1=142.353 Q3=154.774 IQR=12.4214 |
| x_atomic_global_u64 | pass15_clean | 114.249 | 150.188 | [123.721, 173.406] | Q1=142.353 Q3=154.774 IQR=12.4214 |
| x_atomic_global_u64 | pass24_clean | 113.938 | 150.188 | [123.721, 173.406] | Q1=142.353 Q3=154.774 IQR=12.4214 |
| x_atomic_global_u64 | pass25_clean | 112.694 | 150.188 | [123.721, 173.406] | Q1=142.353 Q3=154.774 IQR=12.4214 |
| x_cas_global | pass6_clean | 121.836 | 123.575 | [122.22, 124.836] | Q1=123.201 Q3=123.855 IQR=0.654 |
| x_dp4a | pass8_clean | -0.821328 | -0.899697 | [-0.978285, -0.821939] | Q1=-0.919655 Q3=-0.880569 IQR=0.0390866 |
| x_i64add | pass5_clean | 8.17785 | 7.90568 | [7.67058, 8.16714] | Q1=7.85679 Q3=7.98093 IQR=0.124139 |
| x_image_load | pass4_clean | 15.848 | 14.9424 | [13.9462, 15.7994] | Q1=14.6412 Q3=15.1045 IQR=0.463294 |
| x_imulhi | pass8_clean | 9.11379 | 8.01718 | [7.67314, 8.34544] | Q1=7.92525 Q3=8.09333 IQR=0.168073 |
| x_imulhi | pass16_clean | 8.43531 | 8.01718 | [7.67314, 8.34544] | Q1=7.92525 Q3=8.09333 IQR=0.168073 |
| x_load_dram | pass7_clean | 49.2164 | 53.7824 | [51.7031, 55.9518] | Q1=53.2964 Q3=54.3585 IQR=1.06217 |
| x_load_shared | pass22_clean | 1.96008 | 1.4402 | [1.24137, 1.66092] | Q1=1.3987 Q3=1.50359 IQR=0.104887 |
| x_load_shared_conflict | pass7_clean | 125.416 | 122.724 | [120.763, 124.831] | Q1=122.288 Q3=123.305 IQR=1.01701 |
| x_red_global | pass18_clean | 60.119 | 51.6658 | [47.3805, 56.1244] | Q1=50.6595 Q3=52.8454 IQR=2.18596 |
| x_red_global | pass24_clean | 58.2082 | 51.6658 | [47.3805, 56.1244] | Q1=50.6595 Q3=52.8454 IQR=2.18596 |
| x_shfl | pass2 | 15.281 | 15.9849 | [15.356, 16.7547] | Q1=15.8805 Q3=16.2301 IQR=0.349679 |
| x_shfl | pass3 | 16.8399 | 15.9849 | [15.356, 16.7547] | Q1=15.8805 Q3=16.2301 IQR=0.349679 |
| x_shfl | pass4_clean | 15.2905 | 15.9849 | [15.356, 16.7547] | Q1=15.8805 Q3=16.2301 IQR=0.349679 |
| x_store_dram | pass16_clean | 51.3859 | 46.2425 | [41.3858, 50.5341] | Q1=44.8164 Q3=47.1035 IQR=2.28708 |
| x_tex_bilinear | pass9_clean | 32.2586 | 30.5502 | [28.6813, 32.1014] | Q1=29.9638 Q3=30.8188 IQR=0.855028 |
| x_tex_bilinear_rgba32f | pass1 | 59.9975 | 62.1092 | [60.1057, 64.0075] | Q1=61.5689 Q3=62.5443 IQR=0.975444 |
| x_tex_bilinear_rgba32f | pass5_clean | 59.4796 | 62.1092 | [60.1057, 64.0075] | Q1=61.5689 Q3=62.5443 IQR=0.975444 |
| x_tex_fetch | pass7_clean | 16.5447 | 15.321 | [14.7324, 16.0493] | Q1=15.2262 Q3=15.5554 IQR=0.32923 |
| x_tex_fetch | pass14_clean | 16.0675 | 15.321 | [14.7324, 16.0493] | Q1=15.2262 Q3=15.5554 IQR=0.32923 |

## Key fitted medians (all runs, n=25)
Main model classes plus selected x_* diagnostics. "no-outlier median" shown only for classes with flagged outliers.

| class | median (all) | min | max | spread% | mean | stdev (sample) | median (no outliers) |
|---|---:|---:|---:|---:|---:|---:|---:|
| iadd | 1.98323 | 1.88128 | 2.03426 | 7.714% | 1.98354 | 0.0338957 | 1.98728 | **OUTLIER(S)**
| logic | 0.0490055 | -0.0325237 | 0.130914 | 333.508% | 0.0489126 | 0.0411391 | (same) |
| shift | 2.03029 | 1.98245 | 2.06568 | 4.099% | 2.02639 | 0.0210023 | (same) |
| imul | 8.00706 | 7.54724 | 8.33876 | 9.885% | 7.98458 | 0.218085 | (same) |
| idiv | 55.9777 | 52.4089 | 63.7242 | 20.214% | 56.278 | 2.3104 | 55.9598 | **OUTLIER(S)**
| idivk | 12.4606 | 11.6571 | 13.4923 | 14.728% | 12.5019 | 0.451602 | (same) |
| cmp | 3.22567 | 3.1384 | 3.33039 | 5.952% | 3.22991 | 0.0639408 | (same) |
| select | 0.922819 | 0.896736 | 1.015 | 12.815% | 0.931655 | 0.0294699 | 0.920727 | **OUTLIER(S)**
| minmax | 2.20511 | 2.07989 | 2.44063 | 16.359% | 2.21145 | 0.0899739 | (same) |
| bitcnt | 0.0603431 | 0.0188537 | 0.153329 | 222.851% | 0.0687015 | 0.0339543 | 0.0598151 | **OUTLIER(S)**
| conv | 2.32699 | 2.2521 | 2.6384 | 16.601% | 2.3865 | 0.111804 | (same) |
| bitcast | -0.0015154 | -0.0198922 | 0.0342579 | -3573.334% | -5.01514e-05 | 0.0122079 | -0.0015154 | **OUTLIER(S)**
| fadd | 1 | 1 | 1 | 0.000% | 1 | 0 | (same) |
| fmul | 0.996615 | 0.941016 | 1.02566 | 8.494% | 0.992795 | 0.0239371 | (same) |
| fdiv | 6.92387 | 6.51026 | 7.42818 | 13.257% | 6.96832 | 0.257655 | (same) |
| fsqrt | 7.73908 | 7.59387 | 7.7912 | 2.550% | 7.73408 | 0.0397166 | 7.74178 | **OUTLIER(S)**
| ftrans | 7.84899 | 7.53497 | 8.02616 | 6.258% | 7.82817 | 0.0970401 | 7.85024 | **OUTLIER(S)**
| fpow | 8.1301 | 7.90873 | 8.29881 | 4.798% | 8.12294 | 0.104589 | (same) |
| f64 | 62.6178 | 48.316 | 69.5686 | 33.940% | 62.5735 | 3.63156 | 62.6178 | **OUTLIER(S)**
| load | 7.70166 | 7.59343 | 7.81651 | 2.897% | 7.7009 | 0.0486404 | 7.70166 | **OUTLIER(S)**
| branch | 2.70631 | 1.1761 | 4.81727 | 134.544% | 2.76364 | 0.928378 | (same) |
| diverge | 4.77442 | 1.49116 | 13.1688 | 244.588% | 4.93026 | 2.19502 | 4.64068 | **OUTLIER(S)**
| barrier | 12.0697 | 11.1749 | 12.6975 | 12.615% | 12.0736 | 0.413981 | (same) |
| atomic_shared | 18.3025 | 17.8473 | 20.1704 | 12.692% | 18.3892 | 0.472637 | 18.2911 | **OUTLIER(S)**
| atomic_global | 28.9574 | 27.535 | 30.479 | 10.166% | 29.0202 | 0.728952 | (same) |
| store | 25.2671 | 24.9632 | 25.9106 | 3.750% | 25.3201 | 0.20722 | 25.2631 | **OUTLIER(S)**
| x_f64div | 386.781 | 328.336 | 512.938 | 47.728% | 416.288 | 54.8778 | (same) |
| x_f64sqrt | 681.233 | 599.088 | 700.518 | 14.889% | 671.313 | 27.4047 | (same) |
| x_i64mul | 32.4667 | 30.8358 | 35.0698 | 13.041% | 32.4579 | 1.15695 | (same) |
| x_load_dram | 53.7824 | 49.2164 | 55.2713 | 11.258% | 53.5378 | 1.22619 | 53.8066 | **OUTLIER(S)**
| x_store_dram | 46.2425 | 43.6519 | 51.3859 | 16.725% | 46.3634 | 1.81179 | 46.212 | **OUTLIER(S)**
| x_atomic_global_dram | 122.189 | 121.219 | 130.069 | 7.243% | 122.624 | 1.70884 | 122.17 | **OUTLIER(S)**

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
