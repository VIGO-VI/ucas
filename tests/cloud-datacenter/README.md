<!-- SPDX-License-Identifier: GPL-3.0-or-later -->
# Cloud / Datacenter Chip Metrics

Measurements collected on isolated Google Colab runtimes (each chip measured in its own dedicated session) for UCAS cost-model calibration.

## 1. CPUs (`tools/x86bench.c`)

Compiled with `gcc -O2 -march=native` (GCC 13.3.0, Ubuntu 24.04) and run 10 times per CPU; values below are medians.

### Intel Xeon (Broadwell, Family 6 Model 79 Stepping 0)

- Machine: 2 vCPUs (1 core x 2 threads), L1d 32 KiB, L1i 32 KiB, L2 256 KiB, L3 55 MiB, AVX2/FMA/BMI1/BMI2/ADX.
- `scale`: `0.8151`

| class | latency (cycles) | rthroughput (cycles) |
|---|---:|---:|
| `add` | 1.00 | 0.25 |
| `imul` | 3.00 | 1.00 |
| `popcnt` | 3.00 | 1.00 |
| `pext` (`pdep`) | 3.00 | 1.00 |
| `vpaddd` | 1.00 | 0.33 |
| `vpshufb` | 1.00 | 1.00 |
| `vpmulld` | 10.00 | 1.59 |
| `vaddps` | 4.00 | 0.56 |
| `vfmadd` | 4.00 | 0.56 |
| `div64` | 35.50 | - |

### AMD EPYC 7B12 (Zen 2 Rome, Family 23 Model 49 Stepping 0)

- Machine: 8 vCPUs (4 cores x 2 threads), L1d 128 KiB (4 instances), L1i 128 KiB (4 instances), L2 2 MiB (4 instances), L3 16 MiB, AVX2/FMA/BMI1/BMI2/CLWB/SHA/RDPID.
- `scale`: `0.6915` (9 of 10 runs identical; 1 run had a frequency-scaling outlier at `0.8645`).

| class | latency (cycles) | rthroughput (cycles) |
|---|---:|---:|
| `add` | 1.00 | 0.25 |
| `imul` | 3.00 | 1.00 |
| `popcnt` | 1.00 | 0.25 |
| `pext` (`pdep`) | 3.00 | 1.00 |
| `vpaddd` | 1.00 | 0.25 |
| `vpshufb` | 1.00 | 0.50 |
| `vpmulld` | 3.00 | 0.50 |
| `vaddps` | 3.00 | 0.50 |
| `vfmadd` | 4.00 | 0.50 |
| `div64` | 6.97 | - |

### Intel Xeon Platinum 8481C (Sapphire Rapids, Family 6 Model 143 Stepping 8, GCP `c3-standard-4`)

- Machine: 4 vCPUs (2 cores x 2 threads), L1d 96 KiB (2 instances), L1i 64 KiB (2 instances), L2 4 MiB (2 instances), L3 105 MiB, AVX-512 (VBMI, VBMI2, VNNI, BITALG, VPOPCNTDQ, BF16, FP16), AMX (BF16, INT8, TILE), GFNI, VAES.
- `scale`: `0.9007`

| class | latency (cycles) | rthroughput (cycles) |
|---|---:|---:|
| `add` | 1.00 | 0.21 |
| `imul` | 3.00 | 1.00 |
| `popcnt` | 3.00 | 1.00 |
| `pext` (`pdep`) | 3.00 | 1.00 |
| `vpaddd` | 1.00 | 0.33 |
| `vpshufb` | 1.00 | 0.50 |
| `vpmulld` | 9.99 | 1.40 |
| `vaddps` | 2.00 | 0.50 |
| `vfmadd` | 4.00 | 0.50 |
| `div64` | 12.00 | - |

### Intel Xeon Platinum 8581C (Emerald Rapids, Family 6 Model 207 Stepping 2, GCP `c4-standard-4`)

- Machine: 4 vCPUs (2 cores x 2 threads), L1d 96 KiB (2 instances), L1i 64 KiB (2 instances), L2 4 MiB (2 instances), L3 260 MiB, AVX-512 (VBMI, VBMI2, VNNI, BITALG, VPOPCNTDQ, BF16, FP16), AMX (BF16, INT8, TILE), GFNI, VAES.
- `scale`: `0.7425`

| class | latency (cycles) | rthroughput (cycles) |
|---|---:|---:|
| `add` | 1.00 | 0.21 |
| `imul` | 3.00 | 1.00 |
| `popcnt` | 3.00 | 1.00 |
| `pext` (`pdep`) | 3.00 | 1.00 |
| `vpaddd` | 1.00 | 0.33 |
| `vpshufb` | 1.00 | 0.50 |
| `vpmulld` | 9.99 | 1.42 |
| `vaddps` | 2.00 | 0.50 |
| `vfmadd` | 4.00 | 0.50 |
| `div64` | 12.00 | - |

### AMD EPYC 9B14 (Zen 4 Genoa, Family 25 Model 17 Stepping 1, GCP `c3d-standard-4`)

- Machine: 4 vCPUs (2 cores x 2 threads), L1d 64 KiB (2 instances), L1i 64 KiB (2 instances), L2 2 MiB (2 instances), L3 32 MiB, AVX-512 (VBMI, VBMI2, VNNI, BITALG, VPOPCNTDQ, BF16), GFNI, VAES.
- `scale`: `0.7528`

| class | latency (cycles) | rthroughput (cycles) |
|---|---:|---:|
| `add` | 1.00 | 0.25 |
| `imul` | 3.00 | 1.00 |
| `popcnt` | 1.00 | 0.25 |
| `pext` (`pdep`) | 3.00 | 1.00 |
| `vpaddd` | 1.00 | 0.25 |
| `vpshufb` | 2.00 | 0.50 |
| `vpmulld` | 3.00 | 0.50 |
| `vaddps` | 3.00 | 0.50 |
| `vfmadd` | 4.00 | 0.54 |
| `div64` | 6.97 | - |

### AMD EPYC 9B45 (Zen 5 Turin, Family 26 Model 2 Stepping 1, GCP `c4d-standard-4`)

- Machine: 4 vCPUs (2 cores x 2 threads), L1d 96 KiB (2 instances), L1i 64 KiB (2 instances), L2 2 MiB (2 instances), L3 32 MiB, AVX-512 (VBMI, VBMI2, VNNI, BITALG, VPOPCNTDQ, BF16, IFMA), GFNI, VAES.
- `scale`: `0.6510`

| class | latency (cycles) | rthroughput (cycles) |
|---|---:|---:|
| `add` | 1.00 | 0.19 |
| `imul` | 3.00 | 0.38 |
| `popcnt` | 1.00 | 0.19 |
| `pext` (`pdep`) | 3.00 | 0.38 |
| `vpaddd` | 2.00 | 0.25 |
| `vpshufb` | 2.00 | 0.50 |
| `vpmulld` | 3.00 | 0.50 |
| `vaddps` | 2.00 | 0.50 |
| `vfmadd` | 4.00 | 0.54 |
| `div64` | 7.93 | - |

## 2. GPU + Tensor Cores: NVIDIA Tesla T4 (`t4_bench.cu`)

- Device: `Tesla T4`, `cc=7.5` (Turing), 40 SMs, warp size 32, 1590 MHz GPU clock, 5001 MHz memory clock (256-bit), 4 MiB L2, 64 KiB shared memory/SM. Driver `580.82.07`, CUDA `13.0.88`.
- Method: A-vs-2A unroll difference with 8-chain rings (throughput, 65536 threads, 11 interleaved runs with `fadd` reference) and 1-warp serial chains with `clock64()` (latency).
- Results: [t4_measured.json](results/t4_measured.json) and [t4_measured.model.ucas](results/t4_measured.model.ucas).
- Tensor Core (`wmma_f16_f32`, `m16n16k16`): throughput ratio `16.6893x` `fadd` per `mma_sync`, latency `32.10` SM cycles.

## 3. GPU (Vulkan `snx-shaderperf`): NVIDIA L4 (Ada Lovelace, AD104, `sm_89`)

- Device: `NVIDIA L4` (GCP `g2-standard-4` Spot VM, Ubuntu 24.04, driver `580.196.07`, Vulkan 1.3).
- Method: `tests/gt1030/run.py --no-io --runs 6` using `snx-shaderperf` across all 145 compute-kind tests (`alu`/`mem`/`branch`), with `KHR_shader_clock` latency (`lat ... clk`).
- Raw measurements: [l4_vulkan_compute.txt](results/l4_vulkan_compute.txt) (145 tests: `fadd 1.000 lat 4.1 clk`, `iadd 1.088 lat 5.1 clk`, `ffma 1.499`, `fmad_precise 2.021`, `imul 1.997 lat 4.1 clk`, `udiv 27.746 lat 115.2 clk`, `fdiv 8.337 lat 25.3 clk`, `fsqrt 7.995 lat 17.0 clk`, `dadd 74.361 lat 48.0 clk`, `udot4x8 2.095 lat 10.3 clk`, `load_shared 7.974`, `load_dram 21.041`, `barrier 27.519`).

## 4. Environment Limitations Observed

- **Vulkan (`snx-shaderperf` and `xspe/tools/vkcost`)**: Colab GPU containers expose `/dev/nvidia0`, `/dev/nvidiactl`, and `/dev/nvidia-uvm`, but do not mount `/dev/nvidia-modeset` or `/dev/dri*`. Although `libGLX_nvidia.so.0` and `libvulkan.so.1` are present, `vkCreateInstance` fails with `-9` (`VK_ERROR_INCOMPATIBLE_DRIVER` / `Could not get 'vkCreateInstance' via 'vk_icdGetInstanceProcAddr'`). Vulkan command/shader benchmarks require a VM with full Vulkan ICD access (such as a Compute Engine VM).
- **Other accelerators**: `A100`, `L4`, `G4`, and TPUs (`V5E1`, `V6E1`) did not allocate during this session (503 / capacity timeout).
