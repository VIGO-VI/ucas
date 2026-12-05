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

## Every test

measured: cost of one step / fadd. fitted, prelude: the step priced by the fitted costs and by the prelude model. B/step: driver binary bytes a step (GFX1200/RDNA4 ISA (radv, Mesa 26.3.1): see driver Code size/VALU/VMEM stats). lat: SM clocks a step in one warp.

| test | ops | measured | fitted | prelude | B/step | lat | note |
|---|---|---:|---:|---:|---:|---:|---|
| fadd * | fadd | 1.00 ± 0.12 | 1.00 | 1 | - | - | the reference: every cost is a ratio to it |

`*` primary test of a class (used in the fit).

## Model

```
# measured on the AMD Radeon RX 9060 XT (RADV GFX1200, RDNA4/Navi 44) by tests/rx9060xt/run.py
model rx9060xt_measured {
  fadd: 1.00
}
```
