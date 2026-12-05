# AMD Radeon RX 9060 XT (RADV GFX1200, RDNA4/Navi 44) calibration run
SM clock after the runs: None MHz (nvidia-smi). Costs are throughput ratios to fadd in the same run.
Probe: 1024 warps/subgroups, SM count unknown (portable probe), max subgroup slot 1, loop clocks median 52.

## Fitted classes

| class | prelude | measured | from test |
|---|---:|---:|---|
| iadd | 1 | - |  |
| logic | 1 | - |  |
| shift | 2 | - |  |
| imul | 3 | - |  |
| idiv | 28.5 | - |  |
| idivk | 8.75 | - |  |
| cmp | 2.375 | - |  |
| select | 1.625 | - |  |
| minmax | 1 | - |  |
| bitcnt | 3 | - |  |
| conv | 3 | - |  |
| bitcast | 0 | - |  |
| fadd | 1 | 1.00 | fadd (the reference) |
| fmul | 1 | - |  |
| fdiv | 3 | - |  |
| fsqrt | 4 | - |  |
| ftrans | 4 | - |  |
| fpow | 8 | - |  |
| f64 | 32.375 | - |  |
| load | 6.875 | - |  |
| branch | 6.25 | - |  |
| diverge | 14.375 | - |  |
| barrier | 9.125 | - |  |
| atomic_shared | 6.625 | - |  |
| atomic_global | 50 | - |  |
| store | 15 | - |  |
| x_deriv | - | 3.71 | frag_dfdx |

## Every test

measured: cost of one step / fadd. fitted, prelude: the step priced by the fitted costs and by the prelude model. B/step: driver binary bytes a step (GFX1200/RDNA4 ISA (radv, Mesa 26.3.1): see driver Code size/VALU/VMEM stats). lat: SM clocks a step in one warp.

| test | ops | measured | fitted | prelude | B/step | lat | note |
|---|---|---:|---:|---:|---:|---:|---|
| vert_fadd | fadd | 1.00 ± 0.04 | 1.00 | 1 | - | - | the reference: every cost is a ratio to it (this stage) |
| vert_fmul | fmul | 1.24 ± 0.13 | - | 1 | - | - |  |
| vert_ffma | fmul | 0.99 ± 0.15 | - | 1 | - | - | ucas prices Fma as fmul |
| vert_iadd | iadd | 4.26 ± 0.43 | - | 1 | - | - |  |
| vert_xor_add | logic iadd | 6.55 ± 1.60 | - | 2 | - | - |  |
| vert_shl_var | shift | 12.09 ± 2.15 | - | 2 | - | - | counts past 31 are undefined in SPIR-V; the hardware clamps |
| vert_imul | imul | 59.92 ± 16.97 | - | 3 | - | - | XMAD sequence on sm_61 |
| vert_udiv | idiv iadd | -4.43 ± 6.11 | - | 29.5 | - | - | emulated: no divide unit |
| vert_udiv_const | idivk iadd | 7.50 ± 4.32 | - | 9.75 | - | - | multiply-high and shift |
| vert_cmp_select | cmp select | 0.95 ± 0.53 | - | 4 | - | - | the values only move between chains, nothing to fold |
| vert_umin_add | minmax iadd | 0.96 ± 0.93 | - | 2 | - | - |  |
| vert_bitcount | bitcnt iadd | 26.75 ± 18.94 | - | 4 | - | - |  |
| vert_f2u2f | 2×conv fmul fadd | 1.66 ± 1.77 | - | 8 | - | - |  |
| vert_fdiv | fdiv fadd | -0.43 ± 2.26 | - | 4 | - | - |  |
| vert_fsqrt | fsqrt | -0.88 ± 1.63 | - | 4 | - | - |  |
| vert_exp2 | ftrans | 1.62 ± 1.59 | - | 4 | - | - |  |
| vert_sin | ftrans | 0.85 ± 0.46 | - | 4 | - | - |  |
| vert_pow | fpow | 0.05 ± 0.50 | - | 8 | - | - |  |
| vert_dadd | f64 | 166.11 ± 164.83 | - | 32.375 | - | - | fp64 is 1/32 rate on GP108 |
| vert_udot4x8 | x_dp4a iadd | 0.38 ± 0.33 | - | - | - | - |  |
| vert_sg_add | x_sg_reduce iadd | 7.95 ± 15.86 | - | - | - | - |  |
| vert_sg_shuffle | x_shfl | 1.28 ± 3.01 | - | - | - | - | index out of range reads an undefined value; timing is the same |
| geom_fadd | fadd | 1.00 ± 0.01 | 1.00 | 1 | - | - | the reference: every cost is a ratio to it (this stage) |
| geom_fmul | fmul | 0.99 ± 0.01 | - | 1 | - | - |  |
| geom_ffma | fmul | 1.15 ± 0.01 | - | 1 | - | - | ucas prices Fma as fmul |
| geom_iadd | iadd | 1.87 ± 0.02 | - | 1 | - | - |  |
| geom_xor_add | logic iadd | 1.98 ± 0.04 | - | 2 | - | - |  |
| geom_shl_var | shift | 1.97 ± 0.03 | - | 2 | - | - | counts past 31 are undefined in SPIR-V; the hardware clamps |
| geom_imul | imul | 8.07 ± 0.25 | - | 3 | - | - | XMAD sequence on sm_61 |
| geom_udiv | idiv iadd | 64.86 ± 6.83 | - | 29.5 | - | - | emulated: no divide unit |
| geom_udiv_const | idivk iadd | 12.42 ± 0.13 | - | 9.75 | - | - | multiply-high and shift |
| geom_cmp_select | cmp select | 4.65 ± 0.23 | - | 4 | - | - | the values only move between chains, nothing to fold |
| geom_umin_add | minmax iadd | 4.43 ± 0.15 | - | 2 | - | - |  |
| geom_bitcount | bitcnt iadd | 1.95 ± 0.07 | - | 4 | - | - |  |
| geom_f2u2f | 2×conv fmul fadd | 6.86 ± 0.23 | - | 8 | - | - |  |
| geom_fdiv | fdiv fadd | 8.39 ± 0.30 | - | 4 | - | - |  |
| geom_fsqrt | fsqrt | 8.06 ± 0.32 | - | 4 | - | - |  |
| geom_exp2 | ftrans | 7.76 ± 0.31 | - | 4 | - | - |  |
| geom_sin | ftrans | 7.65 ± 0.35 | - | 4 | - | - |  |
| geom_pow | fpow | 8.35 ± 0.36 | - | 8 | - | - |  |
| geom_dadd | f64 | 76.16 ± 12.56 | - | 32.375 | - | - | fp64 is 1/32 rate on GP108 |
| geom_udot4x8 | x_dp4a iadd | 1.05 ± 0.07 | - | - | - | - |  |
| geom_sg_add | x_sg_reduce iadd | 27.93 ± 0.99 | - | - | - | - |  |
| geom_sg_shuffle | x_shfl | 17.68 ± 0.54 | - | - | - | - | index out of range reads an undefined value; timing is the same |
| frag_fadd | fadd | 1.00 ± 0.01 | 1.00 | 1 | - | - | the reference: every cost is a ratio to it (this stage) |
| frag_fmul | fmul | 1.00 ± 0.02 | - | 1 | - | - |  |
| frag_ffma | fmul | 1.03 ± 0.02 | - | 1 | - | - | ucas prices Fma as fmul |
| frag_iadd | iadd | 1.83 ± 0.04 | - | 1 | - | - |  |
| frag_xor_add | logic iadd | 2.02 ± 0.05 | - | 2 | - | - |  |
| frag_shl_var | shift | 2.02 ± 0.03 | - | 2 | - | - | counts past 31 are undefined in SPIR-V; the hardware clamps |
| frag_imul | imul | 7.73 ± 0.11 | - | 3 | - | - | XMAD sequence on sm_61 |
| frag_udiv | idiv iadd | 57.71 ± 0.90 | - | 29.5 | - | - | emulated: no divide unit |
| frag_udiv_const | idivk iadd | 14.01 ± 0.08 | - | 9.75 | - | - | multiply-high and shift |
| frag_cmp_select | cmp select | 3.72 ± 0.06 | - | 4 | - | - | the values only move between chains, nothing to fold |
| frag_umin_add | minmax iadd | 4.01 ± 0.07 | - | 2 | - | - |  |
| frag_bitcount | bitcnt iadd | 2.07 ± 0.03 | - | 4 | - | - |  |
| frag_f2u2f | 2×conv fmul fadd | 6.05 ± 0.14 | - | 8 | - | - |  |
| frag_fdiv | fdiv fadd | 8.10 ± 0.07 | - | 4 | - | - |  |
| frag_fsqrt | fsqrt | 7.80 ± 0.08 | - | 4 | - | - |  |
| frag_exp2 | ftrans | 7.90 ± 0.13 | - | 4 | - | - |  |
| frag_sin | ftrans | 7.99 ± 0.09 | - | 4 | - | - |  |
| frag_pow | fpow | 7.90 ± 0.17 | - | 8 | - | - |  |
| frag_dadd | f64 | 63.22 ± 0.74 | - | 32.375 | - | - | fp64 is 1/32 rate on GP108 |
| frag_udot4x8 | x_dp4a iadd | 1.12 ± 0.03 | - | - | - | - |  |
| frag_sg_add | x_sg_reduce iadd | 24.54 ± 0.16 | - | - | - | - |  |
| frag_sg_shuffle | x_shfl | 16.12 ± 0.28 | - | - | - | - | index out of range reads an undefined value; timing is the same |
| frag_dfdx * | x_deriv fadd | 4.71 ± 0.07 | 4.71 | - | - | - | a quad shuffle and a subtract |
| frag_dfdy_fine | x_deriv fadd | 4.69 ± 0.07 | 4.71 | - | - | - |  |
| frag_fwidth | 2×x_deriv 2×minmax 2×fadd | 7.45 ± 0.11 | - | - | - | - |  |
| frag_tex_implicit * | x_tex_implicit fmul 2×fadd | 62.75 ± 1.66 | - | - | - | - | implicit LOD: the derivatives come from the quad |

`*` primary test of a class (used in the fit).

## Stages

The same steps in a compute, vertex, geometry and fragment shader, each a ratio to the fadd of its own stage (the stage's I/O is fixed and cancels).

| test | compute | vertex | geometry | fragment |
|---|---:|---:|---:|---:|
| fadd | - | 1.00 ± 0.04 | 1.00 ± 0.01 | 1.00 ± 0.01 |
| fmul | - | 1.24 ± 0.13 | 0.99 ± 0.01 | 1.00 ± 0.02 |
| ffma | - | 0.99 ± 0.15 | 1.15 ± 0.01 | 1.03 ± 0.02 |
| iadd | - | 4.26 ± 0.43 | 1.87 ± 0.02 | 1.83 ± 0.04 |
| xor_add | - | 6.55 ± 1.60 | 1.98 ± 0.04 | 2.02 ± 0.05 |
| shl_var | - | 12.09 ± 2.15 | 1.97 ± 0.03 | 2.02 ± 0.03 |
| imul | - | 59.92 ± 16.97 | 8.07 ± 0.25 | 7.73 ± 0.11 |
| udiv | - | -4.43 ± 6.11 | 64.86 ± 6.83 | 57.71 ± 0.90 |
| udiv_const | - | 7.50 ± 4.32 | 12.42 ± 0.13 | 14.01 ± 0.08 |
| cmp_select | - | 0.95 ± 0.53 | 4.65 ± 0.23 | 3.72 ± 0.06 |
| umin_add | - | 0.96 ± 0.93 | 4.43 ± 0.15 | 4.01 ± 0.07 |
| bitcount | - | 26.75 ± 18.94 | 1.95 ± 0.07 | 2.07 ± 0.03 |
| f2u2f | - | 1.66 ± 1.77 | 6.86 ± 0.23 | 6.05 ± 0.14 |
| fdiv | - | -0.43 ± 2.26 | 8.39 ± 0.30 | 8.10 ± 0.07 |
| fsqrt | - | -0.88 ± 1.63 | 8.06 ± 0.32 | 7.80 ± 0.08 |
| exp2 | - | 1.62 ± 1.59 | 7.76 ± 0.31 | 7.90 ± 0.13 |
| sin | - | 0.85 ± 0.46 | 7.65 ± 0.35 | 7.99 ± 0.09 |
| pow | - | 0.05 ± 0.50 | 8.35 ± 0.36 | 7.90 ± 0.17 |
| dadd | - | 166.11 ± 164.83 | 76.16 ± 12.56 | 63.22 ± 0.74 |
| udot4x8 | - | 0.38 ± 0.33 | 1.05 ± 0.07 | 1.12 ± 0.03 |
| sg_add | - | 7.95 ± 15.86 | 27.93 ± 0.99 | 24.54 ± 0.16 |
| sg_shuffle | - | 1.28 ± 3.01 | 17.68 ± 0.54 | 16.12 ± 0.28 |

## Model

```
# measured on the AMD Radeon RX 9060 XT (RADV GFX1200, RDNA4/Navi 44) by tests/rx9060xt/run.py
model rx9060xt_measured {
  fadd: 1.00
}
```
