<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Cloud Arm64 CPU Metrics (`tools/armbench.c`)

Measurements collected on isolated Google Cloud Arm64 Spot VMs using `tools/armbench.c` (from #662), compiled with `gcc -O2 -march=native` (GCC 13.3.0, Ubuntu 24.04) and run 10 times per machine; values below are medians.

## 1. Google Axion (`Neoverse-V2`, Model 1, Stepping r0p1, GCP `c4a-standard-4`)

- Machine: 4 vCPUs (4 cores x 1 thread), L1d 256 KiB (4 instances), L1i 256 KiB (4 instances), L2 8 MiB (4 instances), L3 80 MiB, NEON + SVE (`sve_vl 128`) + SVE2 + `i8mm` + `bf16`.
- `cntfrq`: `1000000000`, `scale`: `0.333342`

| class | latency (cycles) | rthroughput (cycles) |
|---|---:|---:|
| `add` | 1.00 | 0.24 |
| `mul` | 2.00 | 0.50 |
| `madd` | 2.00 | 1.00 |
| `clz` | 1.00 | 0.25 |
| `rbit` | 1.00 | 0.25 |
| `udiv64` | 18.00 | - |
| `vadd.4s` | 2.00 | 0.25 |
| `vtbl.16b` | 2.00 | 0.25 |
| `vmul.4s` | 4.01 | 0.50 |
| `vcnt.16b` | 2.00 | 0.25 |
| `vfadd.4s` | 2.00 | 0.25 |
| `vfmla.4s` | 4.01 | 0.25 |
| `vfmla_acc.4s` | 2.00 | 0.25 |
| `vfadd.2d` | 2.00 | 0.25 |
| `vfmla.2d` | 4.01 | 0.25 |
| `vfdiv.4s` | 8.02 | 3.01 |
| `sve_add.s` | 2.00 | 0.25 |
| `sve_tbl.b` | 2.00 | 0.25 |
| `sve_mul.s` | 4.01 | 0.50 |
| `sve_cnt.b` | 2.00 | 0.25 |
| `sve_fadd.s` | 2.00 | 0.25 |
| `sve_fmla.s` | 4.01 | 0.25 |
| `sve_fmla_acc.s` | 2.00 | 0.25 |
| `sve_fadd.d` | 2.00 | 0.25 |
| `sve_fmla.d` | 4.01 | 0.25 |
| `sve2_eor3.d` | 2.00 | 1.00 |
| `sve2_bcax.d` | 2.00 | 1.00 |
| `sve2_pmul.b` | 2.00 | 0.50 |
| `sve2_mul.s` | 4.01 | 0.50 |
| `sve2_xar.d` | 2.00 | 1.00 |
| `sve2_tbl2.b` | 2.00 | 0.25 |

## 2. Ampere Altra (`Neoverse-N1`, Model 1, Stepping r3p1, GCP `t2a-standard-4`)

- Machine: 4 vCPUs (4 cores x 1 thread), L1d 256 KiB (4 instances), L1i 256 KiB (4 instances), L2 4 MiB (4 instances), L3 32 MiB, NEON (`asimd`, `asimddp`, no SVE).
- `cntfrq`: `25000000`, `scale`: `0.008334`

| class | latency (cycles) | rthroughput (cycles) |
|---|---:|---:|
| `add` | 1.00 | 0.34 |
| `mul` | 4.05 | 3.03 |
| `madd` | 4.05 | 3.03 |
| `clz` | 1.00 | 0.34 |
| `rbit` | 1.00 | 0.34 |
| `udiv64` | 18.00 | - |
| `vadd.4s` | 2.01 | 0.50 |
| `vtbl.16b` | 2.01 | 0.50 |
| `vmul.4s` | 5.03 | 2.02 |
| `vcnt.16b` | 2.01 | 0.50 |
| `vfadd.4s` | 2.01 | 0.50 |
| `vfmla.4s` | 4.02 | 0.50 |
| `vfmla_acc.4s` | 2.01 | 0.50 |
| `vfadd.2d` | 2.00 | 0.50 |
| `vfmla.2d` | 4.02 | 0.50 |
| `vfdiv.4s` | 8.06 | 6.05 |
