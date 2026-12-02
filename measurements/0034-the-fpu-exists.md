# 0034 - the CPU has a hardware FPU

2026-11-27. `tools/fbench.c`, static, hard-float ABI, `-O2 -march=mips32r2 -ffp-contract=off
-fno-tree-vectorize`, run from the SD card, three runs agreeing within 1 %. Read-only on the device.

| dependent chain | ns/op | integer counterpart | ns/op |
|---|---|---|---|
| float add | 9.1 | int32 add + xor | 3.6 |
| float mul | 7.3 | int32 mul + add | 4.6 |
| float multiply, then add | 14.6 | int64 multiply-accumulate | 9.1 |
| double multiply, then add | 15.5 | | |
| float divide (one value pair) | 14.6 | | |
| 64-tap FIR, per tap | 15.0 | the same in Q15 | 12.1 |

Each time includes the loop. The disassembly holds FPU instructions (`add.s`, `mul.s`, ...).

**Finding.** These are hardware speeds; trapping and emulating each instruction in the kernel would
cost far more than this (expectation, not measured here: hundreds of ns and up). `FPU V0.0` in
`/proc/cpuinfo` is the FPU's version number: Linux prints that field only for a CPU it found an FPU
on. Measurements 0011, 0015 and 0025 read it as "no FPU"; that reading is wrong.

**What it does not say.** Float is still not free: integer code that exists is as cheap or cheaper and
has no reason to change. Whether faad2 would be faster in its float build is not measured. Libraries
that need float (some decoders, effects) can no longer be ruled out for that reason alone; each still
needs its own measurement.
