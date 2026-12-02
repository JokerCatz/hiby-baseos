# 0035 - what audio effect kernels cost

2026-11-27. `tools/fxbench.c`, static, `-O2 -march=mips32r2 -ffp-contract=off`, two passes agreeing
within 0.5 %. Kernels, not ports: no parameter smoothing, one core otherwise idle, no audio running.

| per stereo frame | ns | CPU at 44.1 kHz | at 192 kHz |
|---|---|---|---|
| 10 biquads per channel, float | 1138 | 5.0 % | 21.9 % |
| the same, double | 1195-1200 | 5.3 % | 23.0 % |
| valve curve with antiderivative antialiasing (`expf`, `log1pf`, a divide) | 918 | 4.1 % | 17.6 % |
| velvet-noise widener, 25 taps | 430 | 1.9 % | 8.3 % |
| float to 16-bit with TPDF dither and clamp | 251 | 1.1 % | 4.8 % |

The input is converted to float outside the timed part. Percentages are of one core.

**Denormals:** a decaying recursion that spends about a quarter of its steps in the denormal range ran
at 20.5 ns a step, 21.1 with flush-to-zero set (FCSR was 0x0200000c before). No penalty was seen.
