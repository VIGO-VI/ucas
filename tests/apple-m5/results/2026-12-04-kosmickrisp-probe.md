# GT 1030 probes

Device: Apple M5 (vulkan-sdk-1.4.363 (git-269a955c89)). Step costs are ratios to fadd in the same run; units are in fadd steps by the fadd lane-step of the step run before them.

model.ucas: not read back: no ucas binary (give --ucas PATH)

## #116

- `filter_weights`: a 4x1 R8 ramp (0, 255, 37, 200) read bilinear at 4096 points across two texel pairs, and every 2^-20 of a texel over the first 1/16 of one. a weight grid of 12 bits, the weight neither truncated nor rounded to nearest (the results change at 0.469 of a grid step); 4081 distinct results of 4096 from 0 to 1; the blend is at most 0.00195 (0.498 of an 8-bit step) from the weighted sum at the exact weight

## #117

- `filter_weights`: a 4x1 R8 ramp (0, 255, 37, 200) read bilinear at 4096 points across two texel pairs, and every 2^-20 of a texel over the first 1/16 of one. a weight grid of 12 bits, the weight neither truncated nor rounded to nearest (the results change at 0.469 of a grid step); 4081 distinct results of 4096 from 0 to 1; the blend is at most 0.00195 (0.498 of an 8-bit step) from the weighted sum at the exact weight
- `subtexel_bits`: vulkaninfo: VkPhysicalDeviceLimits.subTexelPrecisionBits. subTexelPrecisionBits 8 on Apple M5

## #119

- `repeat_large`: NEAREST REPEAT on a 256x1 R32UI table at (i + 0.5) / 256 for i near 0 and near +-2^22. near_0: 0 of 1024 wrong; near_plus_2p22: 0 of 2048 wrong; near_minus_2p22: 0 of 2048 wrong

## #122

- `bc4_palette`: texelFetch of every palette entry of 12 endpoint pairs, both BC4 modes. at most 1.71/255 (2.26e+05 ulps) from the exact palette; 56 of 96 entries not the exact f32 (e.g. {'r0': 255, 'r1': 0, 'index': 2, 'got': 0.859375, 'exact_f32': 0.8571428656578064, 'ulps': 37449.0})

## #178

- `float_controls`: vulkaninfo: VkPhysicalDeviceFloatControlsProperties, the execution modes a module may declare. on Apple M5: rte16 rte32 szinp16 szinp32

## #211

- `blend_rounding`: two full-screen triangles into R32_SFLOAT, ADD ONE ONE: (0 + a) + b against round to nearest; and SRC_ALPHA, ONE_MINUS_SRC_ALPHA into RGBA32F: s a + d (1 - a), fused or not. ADD: 4096 of 4096 sums are round to nearest, 2110 toward zero; factors: fl(fl(s a) + fl(d fl(1 - a))) 3656 of 4096, fl(s a + fl(d fl(1 - a))) (an fma on s a) 4096 of 4096, fl(d fl(1 - a) + fl(s a)) (an fma on d) 3248 of 4096, fl(s a + d (1 - a)) (exact, one rounding) 3391 of 4096
- `unorm_rounding` (and FILA 107 (#10)): k/255 + e for small e of both signs, written into rgba8_unorm and read back. 4096 of 4096 to the nearest, 0 to the other neighbour

## Model

```
# measured on Apple M5 (vulkan-sdk-1.4.363 (git-269a955c89)) by tests/gt1030/probe.py, 2026-12-04
# ucas model.ucas, then `use gt1030_probed`
model gt1030_probed : gt1030 {
  # #117 vulkaninfo on Apple M5; the filter probe sees a weight grid of 12 bits
  subtexel: 8
  # #116 tex_within (ulps of the result) not written: the bilinear R8 result is at most 0.00195 (0.498 of an 8-bit step) from the weighted sum at the exact weight, an absolute error; weights on a grid of 12 bits, neither truncated nor to the nearest
  # #178 vulkaninfo on Apple M5: VkPhysicalDeviceFloatControlsProperties
  float_controls: rte16 rte32 szinp16 szinp32
}
```
