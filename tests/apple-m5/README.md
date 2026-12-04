<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
<!-- Copyright 2026 the ScarletNX contributors -->
# The Apple M5 calibration run

`apple-m5` measures Apple M5 (`applegpu_g17g`, 10-core GPU, 32-lane simdgroup) on a MacBook Air (`Mac17,4`, 24 GB unified memory, AC power, macOS 27.2.1 `26B131`, Metal 4 `metalfe-32023.922.4`) across three software paths:

1. **MoltenVK 1.4.2** (Vulkan 1.4.357, `snx-shaderperf`): full `../gt1030` corpus (135 compute/memory/branch tests, 26 fragment tests, 13 Stage I/O groups) plus `../gt1030/probe.py` (119 non-latency probes) and an independent Pass 2 verification of all primary classes.
2. **KosmicKrisp Mesa 26.3.1** (Vulkan 1.4.363, `snx-shaderperf`): wall-clock primary cross-check and all 7 `probe.py` value/info probes. KosmicKrisp fires both `vkCmdWriteTimestamp` writes at command buffer completion (0 ns GPU delta), which makes `snx-shaderperf` `--reps auto` loop forever, so `metal/run_kk_wall.py` runs `--reps 1 --iters-scale 8` and fits `wall_ns_per_sample` medians.
3. **Native Metal / AIR** (`metal/`): an Objective-C (`-fno-objc-arc`) runner loading a binary `.metallib` via `newLibraryWithData:error:` and timing mirrored ABBA cycles with `MTLCommandBuffer` GPU timestamps (`GPUStartTime`/`GPUEndTime`), resolving SPIRV-Cross translation effects, dead-store elimination on `store_shared`, native FP16 (`half`), 16-bit integer, `simdgroup_multiply_accumulate`, and Metal API encoder/state-switch latencies.

## Fitted `ucas` cost classes (`fadd = 1.00`, 60 interleaved runs)

| class | MoltenVK (verified) | MoltenVK Pass 2 | KosmicKrisp (wall) | Native Metal Pass 1 | Native Metal Pass 2 |
|---|---:|---:|---:|---:|---:|
| `iadd` | 1.02 | 1.23 | 1.03 | 1.02 | 1.01 |
| `logic` | 0.99 | 0.78 | 1.05 | 0.98 | 1.10 |
| `shift` | 2.02 | 2.02 | 2.02 | 2.13 | 2.09 |
| `imul` | 2.00 | 2.00 | 1.92 | 2.04 | 2.00 |
| `idiv` | 23.27 | 23.04 | 18.25 | 25.89 | 27.64 |
| `idivk` | 3.58 | 3.37 | 3.70 | 3.59 | 3.58 |
| `cmp` | 0.11 | 0.11 | 2.35 | 0.11 | 0.11 |
| `select` | 0.87 | 0.87 | 0.87 | 0.88 | 0.88 |
| `minmax` | 1.01 | 0.79 | 1.02 | 0.99 | 1.04 |
| `bitcnt` | 1.02 | 0.81 | 1.04 | 1.02 | 1.11 |
| `conv` | 1.04 | 1.04 | 0.68 | 1.08 | 1.04 |
| `bitcast` | -0.01 | -0.08 | -0.01 | -0.01 | -0.00 |
| `fadd` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 |
| `fmul` | 1.00 | 1.00 | 1.00 | 1.00 | 1.00 |
| `fdiv` | 1.02 | 1.01 | 1.06 | 1.04 | 1.04 |
| `fsqrt` | 2.00 | 2.00 | 1.78 | 2.00 | 2.00 |
| `ftrans` | 2.01 | 2.00 | 2.02 | 2.00 | 2.00 |
| `fpow` | 2.45 | 2.44 | 3.47 | 4.13 | 4.13 |
| `load` | 2.96 | 2.75 | 3.22 | 3.08 | 3.09 |
| `branch` | 1.41 | 1.47 | 0.45 | 1.25 | 1.12 |
| `diverge` | -1.10 | -1.10 | -9.95 | -1.02 | -1.21 |
| `barrier` | 8.42 | | 7.69 | 6.97 | 6.97 |
| `atomic_shared` | 6.92 | 6.71 | 6.76 | 6.93 | 6.94 |
| `atomic_global` | 29.95 | 29.49 | 18.96 | 28.73 | 32.27 |
| `store` | 10.97 | 10.77 | 11.15 | 11.11 | 11.13 |

## Key compiler and hardware findings

- **`umulhi`**: MoltenVK/SPIRV-Cross emulates `umulExtended` (`19.29`, and `19.35` on `probe.py`), whereas native Metal `mulhi(uint, uint)` costs `4.13 ± 0.06` (`~3.11` net after `iadd`) and KosmicKrisp measures `3.28`.
- **`fmad_precise`**: MoltenVK emulates `NoContraction` at `16.84` (`17.26` on `probe.py`), whereas native Metal `#pragma clang fp contract(off)` (`2.002 ± 0.000`) and KosmicKrisp (`2.07`) emit one `fmul` plus one `fadd`.
- **`store_shared`**: `../gt1030/src/store_shared.a.comp` writes `sh[]` without reading it back, so the Metal compiler removes the shared stores (`-0.01` MVK, `0.07` KK). Reading slices back into `outb` after the loop (`store_shared_live` in `metal/gen_shaders.py`) measures `2.973 ± 0.019` (`2.965 ± 0.015` Pass 2).
- **Subgroup ops**: `sg_add` uses hardware `simd_sum` in MoltenVK (`7.12`) and Native Metal (`7.25 ± 0.07`), while KosmicKrisp lowers to a shuffle tree (`66.34`). Dynamic arbitrary-lane `sg_shuffle` is expensive on all three (`15.97` MVK, `13.75` KK, `18.36` Native Metal), while `simd_shuffle_xor` (`2.04`) and `simd_broadcast` (`2.05`) are 1 cycle net over `iadd`.
- **`simdgroup_barrier`**: MoltenVK `subgroupBarrier` measures `44.09`, while native Metal `simdgroup_barrier(mem_flags::mem_threadgroup)` costs `8.355 ± 0.003` (`8.353 ± 0.002` Pass 2).
- **Apple Silicon 16-bit and matrix rates (Native Metal)**: FP16 (`hadd` `0.508 ± 0.000`, `hmul` `0.507 ± 0.000`, `hfma` `0.546 ± 0.008`) runs at twice FP32 rate, `u16_add`/`u16_mul` run at 32-bit rate (`1.018`/`2.001`), and `simdgroup_multiply_accumulate` measures `16.36` (`f32`) and `16.20` (`f16`).
- **Metal API overhead (`results/2026-12-04-metal-api.json`)**: empty CB GPU `125.0 ns` (wall `12541.0 ns`), single compute dispatch `1291.7 ns`, compute PSO switch plus dispatch `649.1 ns`, single render draw `11000.0 ns`, render PSO+DSS switch plus draw `182.4 ns`.
- **Dependent-chain latencies (`results/2026-12-04-metal-latency.md`)**: because MoltenVK lacks `KHR_shader_clock`, single-simdgroup (32-lane) serial dependency latency was measured natively (`A=32` vs `64`, 60 ABBA cycles). Basic scalar and half-precision ALU ops (`fadd`, `fmul`, `ffma`, `iadd`, `hadd`, `hfma`) all measure `1.268 ns` (`0.634 ns` per half-unit at ~1.58 GHz = 2 clocks), `imul` `3.170 ns` (5 clocks), `exp2` `4.438 ns` (7 clocks), `fdiv` and `fsqrt` `5.711 ns` (9 clocks), `load_shared` `29.792 ns` (47 clocks), and `load_l1` `29.938 ns` (~47 clocks).
- **Cache hierarchy and texture/ROP precision (`results/2026-12-04-probe.md`)**: random-walk steps transition at `128 KiB` (`13.31`), `256 KiB` (`46.33`), and `512 KiB` (`125.39`). Both MoltenVK and KosmicKrisp report `subTexelPrecisionBits = 8`, a 12-bit bilinear weight grid (`0.498` max 8-bit step error), `4096/4096` round-to-nearest `rgba8_unorm` and `R32_SFLOAT` ADD blend, FMA alpha blending, `0/5120` large-coordinate REPEAT errors, `56/96` BC4 palette mismatches up to `1.71/255`, and `float_controls: rte16 rte32 szinp16 szinp32`.

## Limitations and skipped items

- **`vert_*` and `geom_*` stage tests**: Metal dead-code-eliminates rasterizer-discard vertex and geometry shaders that produce no side effects (`vert_fadd` stayed at ~36 us at 256x iteration scaling, causing `geom_udiv` to divide by zero in `run.py`), so compute and fragment stages were measured and merged cleanly.
- **Unsupported Vulkan/GPU features**: Apple GPUs lack FP64 (`d*`, `f32_f64_roundtrip`), `NV_shader_subgroup_partitioned`, `KHR_shader_clock` (`clock_*`, all 28 `lat_*` latency probes), `atomic_global_u64`, `atomic_shared_f32`, and `fs_depth_d24s8` (`D24S8`).
- **`src/parse.c` prelude**: untouched in this calibration branch because `bmake` is not installed on the test machine to rebuild `./ucas` and regenerate goldens.

## Reproducing

```sh
# 1. MoltenVK compute + fragment + Stage I/O (pass --loader /opt/homebrew/lib/libMoltenVK.dylib via wrapper)
python3 tests/gt1030/run.py --sp /path/to/sp-mvk.sh --iters-scale 4 --runs 60 --tries 5 --max-rel-err 0.015 --no-latency
python3 tests/gt1030/probe.py --sp /path/to/sp-mvk.sh --runs 60 --tries 3

# 2. KosmicKrisp wall-clock primary cross-check (requires Mesa libvulkan with libvulkan_kosmickrisp)
python3 tests/apple-m5/metal/run_kk_wall.py --sp /path/to/snx-shaderperf --runs 60 --iters-scale 8

# 3. Native Metal / AIR microbenchmark harness
cd tests/apple-m5/metal
clang -fno-objc-arc -O2 -framework Metal -framework Foundation bench.m -o bench
python3 gen_shaders.py
python3 run_metal.py --runs 60 --tries 4 --max-rel-err 0.015
python3 run_metal.py --runs 60 --tries 4 --latency --out out-lat
```

## Results

- [2026-12-04.md](results/2026-12-04.md), [2026-12-04.model.ucas](results/2026-12-04.model.ucas), [2026-12-04.costs.json](results/2026-12-04.costs.json): merged and recheck-verified MoltenVK calibration (`apple_m5_measured`).
- [2026-12-04-verify.md](results/2026-12-04-verify.md): Pass 2 MoltenVK primary verification.
- [2026-12-04-probe.md](results/2026-12-04-probe.md), [2026-12-04-probe.model.ucas](results/2026-12-04-probe.model.ucas): extended MoltenVK hardware probes.
- [2026-12-04-kosmickrisp.md](results/2026-12-04-kosmickrisp.md), [2026-12-04-kosmickrisp.costs.json](results/2026-12-04-kosmickrisp.costs.json), [2026-12-04-kosmickrisp-probe.md](results/2026-12-04-kosmickrisp-probe.md): KosmicKrisp wall-clock and value probe data.
- [2026-12-04-metal.md](results/2026-12-04-metal.md), [2026-12-04-metal.model.ucas](results/2026-12-04-metal.model.ucas), [2026-12-04-metal.costs.json](results/2026-12-04-metal.costs.json), [2026-12-04-metal-pass2.md](results/2026-12-04-metal-pass2.md), [2026-12-04-metal-api.json](results/2026-12-04-metal-api.json), [2026-12-04-metal-latency.md](results/2026-12-04-metal-latency.md), [2026-12-04-metal-latency.json](results/2026-12-04-metal-latency.json): Native Metal/AIR calibration (`apple_m5_metal`), Pass 2, API timings, and dependent-chain latencies.
- [2026-12-04-env-moltenvk.json](results/2026-12-04-env-moltenvk.json), [2026-12-04-env-kosmickrisp.json](results/2026-12-04-env-kosmickrisp.json), [2026-12-04-env-metal.json](results/2026-12-04-env-metal.json): device capability snapshots.
