#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0
"""Writes expect.h from the stock soc_aic.ko: the words of aic_dma_pcm_hw_params that no relocation
touches, and the one to change.  usage: gen_expect.py soc_aic.ko expect.h"""
import hashlib, struct, sys

MD5 = "403e8f2ca8ba1a8135b1ecb8ddb1a30e"
FN = "aic_dma_pcm_hw_params"
AT, OLD, NEW = 0x4c, 0x8ca20140, 0x8ca2014c        # lw v0,320(a1) -> lw v0,332(a1)

data = open(sys.argv[1], "rb").read()
if hashlib.md5(data).hexdigest() != MD5:
    sys.exit("not the soc_aic.ko that was read (md5 differs)")
assert data[:6] == b"\x7fELF\x01\x01", "not a 32-bit little-endian ELF"
shoff, = struct.unpack_from("<I", data, 32)
shentsize, shnum, shstrndx = struct.unpack_from("<HHH", data, 46)
secs = [struct.unpack_from("<10I", data, shoff + i * shentsize) for i in range(shnum)]
def cstr(base, off):
    return data[base + off:data.index(b"\0", base + off)].decode()
names = [cstr(secs[shstrndx][4], s[0]) for s in secs]
sec = {n: s for n, s in zip(names, secs)}
text = sec[".text"]
strtab = sec[".strtab"]
sym = sec[".symtab"]
found = []
for off in range(sym[4], sym[4] + sym[5], sym[9]):
    name, value, size, info, other, shndx = struct.unpack_from("<IIIBBH", data, off)
    if shndx == names.index(".text") and cstr(strtab[4], name) == FN:
        found.append((value, size))
assert len(found) == 1, "function not found once"
start, size = found[0]
rel = sec[".rel.text"]
touched = {struct.unpack_from("<I", data, off)[0] for off in range(rel[4], rel[4] + rel[5], rel[9])}
words = [(o - start, struct.unpack_from("<I", data, text[4] + o)[0])
         for o in range(start, start + size, 4) if o not in touched]
assert dict(words)[AT] == OLD, "the target word is not the one expected"
with open(sys.argv[2], "w") as f:
    f.write("/* Made by gen_expect.py from the stock soc_aic.ko. Not to be committed. */\n")
    f.write(f'#define AIC_FN "{FN}"\n#define AIC_AT 0x{AT:x}\n#define AIC_OLD 0x{OLD:08x}u\n#define AIC_NEW 0x{NEW:08x}u\n')
    f.write("static const struct { unsigned short off; unsigned int word; } aic_expect[] __initconst = {\n")
    f.writelines(f"\t{{ 0x{o:x}, 0x{w:08x}u }},\n" for o, w in words)
    f.write("};\n")
print(f"{FN}: at .text+0x{start:x}, {size} bytes, {len(words)} words compared, {size // 4 - len(words)} left out (relocated)")
