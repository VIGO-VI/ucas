# Apple M5 calibration via KosmicKrisp (Mesa 26.3.1, wall-clock)

Measured with `--reps 1 --runs 60 --iters-scale 8` using `wall_ns_per_sample` medians (KosmicKrisp reports 0 ns for GPU timestamps).

## Fitted classes

| class | cost |
|---|---:|
| iadd | 1.028 |
| logic | 1.049 |
| shift | 2.018 |
| imul | 1.916 |
| idiv | 18.249 |
| idivk | 3.696 |
| cmp | 2.348 |
| select | 0.872 |
| minmax | 1.017 |
| bitcnt | 1.036 |
| conv | 0.685 |
| bitcast | -0.007 |
| fadd | 1.000 |
| fmul | 0.998 |
| fdiv | 1.062 |
| fsqrt | 1.776 |
| ftrans | 2.020 |
| fpow | 3.474 |
| load | 3.218 |
| branch | 0.452 |
| diverge | -9.952 |
| barrier | 7.690 |
| atomic_shared | 6.762 |
| atomic_global | 18.960 |
| store | 11.154 |

## Measured tests

| test | cost | err |
|---|---:|---:|
| iadd | 1.028 | 0.056 |
| isub | 0.949 | 0.047 |
| xor_add | 2.077 | 0.096 |
| and_add | 2.089 | 0.079 |
| or_add | 2.063 | 0.051 |
| shl_var | 2.018 | 0.030 |
| imul | 1.916 | 0.160 |
| umulhi | 3.279 | 0.060 |
| udiv | 19.277 | 1.411 |
| udiv_const | 4.724 | 0.136 |
| cmp_select | 3.220 | 0.103 |
| select | 0.872 | 0.017 |
| umin_add | 2.045 | 0.039 |
| bitcount | 2.064 | 0.079 |
| f2u2f | 3.368 | 0.076 |
| bitcast | 1.008 | 0.027 |
| fadd | 1.000 | 0.015 |
| fmul | 0.998 | 0.026 |
| fmad_precise | 2.071 | 0.043 |
| fdiv | 2.062 | 0.082 |
| fsqrt | 1.776 | 0.097 |
| exp2 | 2.020 | 0.041 |
| pow | 3.474 | 0.079 |
| u64_add | 3.761 | 0.113 |
| u64_mul | 7.598 | 0.265 |
| udot4x8 | 7.391 | 0.311 |
| sdot4x8 | 10.290 | 0.369 |
| udot4x8_emul | 5.032 | 0.286 |
| sg_add | 66.338 | 3.046 |
| sg_inclusive_add | 72.478 | 3.100 |
| sg_clustered_add4 | 28.010 | 1.054 |
| sg_shuffle | 13.746 | 0.638 |
| sg_ballot | 2.429 | 0.118 |
| sg_any | 3.286 | 0.146 |
| load_dram | 5.793 | 0.215 |
| load_l2 | 4.246 | 0.117 |
| load_bcast | 1.942 | 0.065 |
| load_ubo | 1.871 | 0.059 |
| load_ubo_divergent | 8.862 | 0.101 |
| load_shared | 4.993 | 0.097 |
| load_shared_conflict | 27.085 | 1.632 |
| store_dram | 12.190 | 0.387 |
| store_l2 | 12.182 | 0.232 |
| store_shared | 0.073 | 0.041 |
| atomic_global_dram | 55.069 | 1.477 |
| atomic_global | 19.988 | 0.851 |
| atomic_global_red | 14.417 | 0.509 |
| atomic_global_same | 41.562 | 2.676 |
| atomic_global_cas | 51.709 | 1.822 |
| atomic_global_f32 | 73.083 | 1.390 |
| atomic_shared | 7.790 | 0.146 |
| atomic_shared_same | 23.498 | 1.096 |
| barrier | 19.417 | 0.676 |
| barrier_wg1024 | 15.175 | 0.523 |
| subgroup_barrier | 43.031 | 1.479 |
| tex_fetch | 23.112 | 0.712 |
| tex_bilinear | 7.858 | 0.501 |
| tex_bilinear_rgba32f | 40.744 | 1.765 |
| tex_trilinear | 29.931 | 0.980 |
| tex_compare | 34.843 | 2.834 |
| image_load | 16.086 | 0.544 |
| branch_uniform_m8 | 16.423 | 0.367 |
| branch_divergent_m8 | 16.120 | 0.289 |
| branch_uniform_m32 | 35.788 | 1.141 |
| branch_divergent_m32 | 57.775 | 4.161 |
