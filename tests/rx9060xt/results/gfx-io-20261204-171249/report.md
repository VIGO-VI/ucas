# AMD Radeon RX 9060 XT (RADV GFX1200, RDNA4/Navi 44) calibration run
SM clock after the runs: None MHz (nvidia-smi). Costs are throughput ratios to fadd in the same run.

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

## Every test

measured: cost of one step / fadd. fitted, prelude: the step priced by the fitted costs and by the prelude model. B/step: driver binary bytes a step (GFX1200/RDNA4 ISA (radv, Mesa 26.3.1): see driver Code size/VALU/VMEM stats). lat: SM clocks a step in one warp.

| test | ops | measured | fitted | prelude | B/step | lat | note |
|---|---|---:|---:|---:|---:|---:|---|

`*` primary test of a class (used in the fit).

## Stages

The same steps in a compute, vertex, geometry and fragment shader, each a ratio to the fadd of its own stage (the stage's I/O is fixed and cancels).

| test | compute | vertex | geometry | fragment |
|---|---:|---:|---:|---:|
| fadd | - | - | - | - |
| fmul | - | - | - | - |
| ffma | - | - | - | - |
| iadd | - | - | - | - |
| xor_add | - | - | - | - |
| shl_var | - | - | - | - |
| imul | - | - | - | - |
| udiv | - | - | - | - |
| udiv_const | - | - | - | - |
| cmp_select | - | - | - | - |
| umin_add | - | - | - | - |
| bitcount | - | - | - | - |
| f2u2f | - | - | - | - |
| fdiv | - | - | - | - |
| fsqrt | - | - | - | - |
| exp2 | - | - | - | - |
| sin | - | - | - | - |
| pow | - | - | - | - |
| dadd | - | - | - | - |
| udot4x8 | - | - | - | - |
| sg_add | - | - | - | - |
| sg_shuffle | - | - | - | - |

## Stage I/O

ns a unit (vertex, input primitive, pixel) over the whole GPU, the ratio to the group's first item, and the same time in fadd steps of that stage (its fadd's ns a lane-step). "run" groups share one run; "sweep" items are runs of their own (other options), so their ratios carry the clock drift between runs.

### vs_outputs (run, a vertex)

vec4 varyings a vertex shader writes (rasterizer discard)

| item | ns | ratio | fadd steps |
|---|---:|---:|---:|
| vs_out1 | 69.19 ± 0.17 | 1.00 | - |
| vs_out2 | 68.92 ± 0.38 | 1.00 | - |
| vs_out4 | 68.93 ± 0.36 | 1.00 | - |
| vs_out8 | 68.99 ± 0.22 | 1.00 | - |
| vs_out16 | 69.1 ± 0.35 | 1.00 | - |

### gs_amplify (run, a primitive)

points a geometry shader emits for each input point (one vec4 each)

| item | ns | ratio | fadd steps |
|---|---:|---:|---:|
| gs_emit1 | 0.5615 ± 0.035 | 1.00 | - |
| gs_emit2 | 0.7086 ± 0.019 | 1.26 | - |
| gs_emit4 | 1.026 ± 0.031 | 1.83 | - |
| gs_emit8 | 1.631 ± 0.032 | 2.91 | - |
| gs_emit16 | 2.826 ± 0.089 | 5.03 | - |
| gs_emit32 | 5.35 ± 0.023 | 9.53 | - |

### fs_inputs (run, a pixel)

vec4 inputs a fragment shader interpolates

| item | ns | ratio | fadd steps |
|---|---:|---:|---:|
| fs_in1 | 0.007673 ± 0.00015 | 1.00 | - |
| fs_in2 | 0.007613 ± 0.00015 | 0.99 | - |
| fs_in4 | 0.007602 ± 9.5e-05 | 0.99 | - |
| fs_in8 | 0.007635 ± 7.4e-05 | 0.99 | - |

### fs_rt_format (sweep, a pixel)

the render target format (bytes a pixel: 4, 4, 8, 8, 16, 4, 4, 4)

| item | ns | ratio | fadd steps |
|---|---:|---:|---:|
| fs_rt_rgba8_unorm | 0.01061 ± 8.2e-05 | 1.00 | - |
| fs_rt_rgba8_srgb | 0.009425 ± 0.00024 | 0.89 | - |
| fs_rt_rgba16_sfloat | 0.01452 ± 0.00015 | 1.37 | - |
| fs_rt_rgba16_unorm | 0.01178 ± 6e-05 | 1.11 | - |
| fs_rt_rgba32_sfloat | 0.03234 ± 9.6e-06 | 3.05 | - |
| fs_rt_r32_sfloat | 0.01356 ± 4e-05 | 1.28 | - |
| fs_rt_a2bgr10_unorm | 0.0106 ± 0.00011 | 1.00 | - |
| fs_rt_b10g11r11_ufloat | 0.01062 ± 4.4e-05 | 1.00 | - |

### fs_targets (sweep, a pixel)

rgba8_unorm render targets a fragment shader writes

| item | ns | ratio | fadd steps |
|---|---:|---:|---:|
| fs_out1 | 0.009835 ± 0.00022 | 1.00 | - |
| fs_out2 | 0.01203 ± 0.00014 | 1.22 | - |
| fs_out4 | 0.02149 ± 0.0001 | 2.19 | - |
| fs_out8 | 0.04164 ± 0.00045 | 4.23 | - |

### fs_depth (sweep, a pixel)

a depth attachment, tested and written (cleared each pass)

| item | ns | ratio | fadd steps |
|---|---:|---:|---:|
| fs_depth_none | 0.01065 ± 0.00011 | 1.00 | - |
| fs_depth_d16 | 0.01314 ± 0.00014 | 1.23 | - |
| fs_depth_d24s8 | FAILED | | |
| fs_depth_d32 | 0.01293 ± 5.6e-05 | 1.21 | - |

## Model

```
# measured on the AMD Radeon RX 9060 XT (RADV GFX1200, RDNA4/Navi 44) by tests/rx9060xt/run.py
model rx9060xt_measured {
  fadd: 1.00
}
```
