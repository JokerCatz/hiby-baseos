#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0
"""tables.py <module.ko>: the sound card's declared tables, word by word, with every pointer said as the
string or the symbol it leads to. harness.c runs the code; this is what it does not run."""
import struct
import sys

TABLES = ('codec_board_dais', 'codec_board_controls', 'codec_snd_card', 'i2s_ops', 'codec_board_driver', 'codec_board_device',
          '__compound_literal.0', '__compound_literal.1', '__compound_literal.2')
data = open(sys.argv[1], 'rb').read()
e_shoff, = struct.unpack_from('<I', data, 32)
shentsize, shnum, shstrndx = struct.unpack_from('<HHH', data, 46)
sec = [dict(zip(('name', 'type', 'flags', 'addr', 'off', 'size', 'link', 'info', 'align', 'ent'),
                struct.unpack_from('<10I', data, e_shoff + i * shentsize))) for i in range(shnum)]
def cstr(off):
    return data[off:data.index(b'\0', off)].decode('latin1')
for s in sec:
    s['sname'] = cstr(sec[shstrndx]['off'] + s['name'])
symtab = next(s for s in sec if s['type'] == 2)
syms = []
for o in range(symtab['off'], symtab['off'] + symtab['size'], 16):
    n, value, size, info, other, shndx = struct.unpack_from('<IIIBBH', data, o)
    syms.append((cstr(sec[symtab['link']]['off'] + n), value, size, info & 15, shndx))
rel = {}
for s in sec:
    if s['type'] == 9:
        for o in range(s['off'], s['off'] + s['size'], 8):
            where, info = struct.unpack_from('<II', data, o)
            rel[(s['info'], where)] = info >> 8

def target(symidx, addend):
    name, value, size, kind, shndx = syms[symidx]
    if kind != 3:                       # a named symbol
        return '&' + (name or '?') + (f'+{addend}' if addend else '')
    at = value + addend                 # a section and an offset into it
    if '.str' in sec[shndx]['sname']:
        return repr(cstr(sec[shndx]['off'] + at))
    for n2, v2, sz2, k2, sh2 in syms:
        if sh2 == shndx and k2 in (1, 2) and v2 <= at < v2 + max(sz2, 1):
            return '&' + n2 + (f'+{at - v2}' if at != v2 else '')
    if sec[shndx]['sname'].startswith('.rodata'):
        return repr(cstr(sec[shndx]['off'] + at))
    return f'&{sec[shndx]["sname"]}+{at}'

for want in TABLES:
    found = [x for x in syms if x[0] == want]
    if not found:
        print(want, 'not there')
        continue
    name, value, size, kind, shndx = found[0]
    print(f'== {want} ({size} bytes)')
    for off in range(0, size, 4):
        word, = struct.unpack_from('<I', data, sec[shndx]['off'] + value + off)
        if (shndx, value + off) in rel:
            print(f'  +{off}: {target(rel[(shndx, value + off)], word)}')
        elif word:
            print(f'  +{off}: {word:#x}')
