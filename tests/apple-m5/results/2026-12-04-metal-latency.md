# Apple M5 Native Metal Dependent-Chain Latency

Single 32-lane simdgroup (`threads=32`, `threadsPerThreadgroup=32`), unroll `A=32` vs `64`, `60` ABBA-mirrored cycles.

| test | ns/op | err (ns) | ratio to `lat_fadd` | approx clk (at 1.577 GHz) | note |
|---|---:|---:|---:|---:|---|
| `lat_fadd` | 1.268 | 0.000 | 1.00x | 2.0 | 2-chain serial dependency ring, single 32-lane simdgroup |
| `lat_fmul` | 1.268 | 0.000 | 1.00x | 2.0 | 2-chain serial dependency ring, single 32-lane simdgroup |
| `lat_ffma` | 1.268 | 0.000 | 1.00x | 2.0 | 1-chain nonlinear FMA latency, single 32-lane simdgroup |
| `lat_iadd` | 1.268 | 0.000 | 1.00x | 2.0 | 2-chain serial integer add latency, single 32-lane simdgroup |
| `lat_imul` | 3.170 | 0.000 | 2.50x | 5.0 | 2-chain serial integer mul latency, single 32-lane simdgroup |
| `lat_fdiv` | 5.711 | 0.001 | 4.50x | 9.0 | 1-chain reciprocal divide latency, single 32-lane simdgroup |
| `lat_fsqrt` | 5.711 | 0.001 | 4.50x | 9.0 | 1-chain sqrt latency, single 32-lane simdgroup |
| `lat_exp2` | 4.438 | 0.001 | 3.50x | 7.0 | 1-chain exp2 latency, single 32-lane simdgroup |
| `lat_hadd` | 1.268 | 0.000 | 1.00x | 2.0 | 2-chain serial FP16 add latency, single 32-lane simdgroup |
| `lat_hfma` | 1.269 | 0.000 | 1.00x | 2.0 | 1-chain FP16 FMA latency, single 32-lane simdgroup |
| `lat_load_l1` | 29.938 | 0.003 | 23.61x | 47.2 | 1 KiB L1-resident pointer chase, single 32-lane simdgroup |
| `lat_load_shared` | 29.792 | 0.003 | 23.49x | 47.0 | 1 KiB threadgroup pointer chase (full 256-cycle), single 32-lane simdgroup |
