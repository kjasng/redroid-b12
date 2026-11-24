"""Patch pinned Redroid libcutils: seal memfd sizes after successful ftruncate.

Chrome requires F_SEAL_GROW|F_SEAL_SHRINK on shared memory. The original
Redroid Android 12 memfd implementation omits both. Requires Python lief.
"""
from pathlib import Path
import struct
import lief
import sys
import hashlib

source = Path(__file__).with_name('libcutils-vndk-original.so' if '--vndk' in sys.argv else 'libcutils-original.so')
if '--vndk' not in sys.argv:
    assert hashlib.sha256(source.read_bytes()).hexdigest() == '74833290aab697a3a958fa225f85963e8537cf56a70198f9ec9892c1e2acf3e0', 'Unexpected source library'
binary = lief.parse(str(source))
call = binary.get_symbol('ashmem_create_region').value + 0x8f
original = bytes(binary.get_content_from_virtual_address(call, 5))
assert original in (bytes.fromhex('e80c470000'), bytes.fromhex('e81c440000')), 'Unexpected libcutils build'
# Entry is called with fd in edi, size in rsi. Keep fd across ftruncate.
code = bytearray.fromhex('57 e800000000 85c0 781b 5f be09040000 ba06000000 31c0 4883ec08 e800000000 4883c408 c3 5f c3')
segment = lief.ELF.Segment()
segment.type = lief.ELF.Segment.TYPE.LOAD
segment.flags = lief.ELF.Segment.FLAGS.R | lief.ELF.Segment.FLAGS.X
segment.content = list(code)
added = binary.add(segment)
address = added.virtual_address
# LIEF may shift existing segments when expanding the program header table.
call = binary.get_symbol('ashmem_create_region').value + 0x8f
# Locate fcntl's PLT slot from the dynamic relocation table.
relocs = list(binary.pltgot_relocations)
def plt_for(name):
    index = next(i for i, r in enumerate(relocs) if r.symbol.name == name)
    return binary.get_section('.plt').virtual_address + 16 * (index + 1)
struct.pack_into('<i', code, 2, plt_for('ftruncate') - (address + 6))
plt = plt_for('fcntl')
struct.pack_into('<i', code, 28, plt - (address + 32))
binary.patch_address(address, list(code))
binary.patch_address(call, [0xe8] + list(struct.pack('<i', address - (call + 5))))
binary.write(str(source.with_name('libcutils-vndk-memfd.so' if '--vndk' in sys.argv else 'libcutils-memfd.so')))
