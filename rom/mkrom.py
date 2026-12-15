"""mkrom.py menu.bin bios.rom out.hex : 16 KB array = 8 KB menu program + 8 KB BIOS, one hex byte per line."""
import sys

menu = open(sys.argv[1], 'rb').read()
bios = open(sys.argv[2], 'rb').read()
assert len(menu) == 8192, 'the menu program must be padded to 8192 bytes'
assert len(bios) == 8192, 'the BIOS must be 8192 bytes'
data = menu + bios
open(sys.argv[3], 'w', newline='\n').write('\n'.join('%02x' % x for x in data) + '\n')
