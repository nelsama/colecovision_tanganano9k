#!/usr/bin/env python3
"""mkimg.py out.img [dir/]file.col ... : FAT32 image for the simulation (SDIMG).
A path with a folder (JUEGOS/x.col) goes into a subfolder of the root."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from fatimg import Img, dirent
im = Img(2048, 8)
root = b''
subs = {}
for p in sys.argv[2:]:
    if '::' in p:
        folder, p = p.split('::', 1)
        d = open(p, 'rb').read()
        subs.setdefault(folder, b'')
        subs[folder] += dirent(os.path.basename(p), im.alloc(d, True), len(d))
    else:
        d = open(p, 'rb').read()
        root += dirent(os.path.basename(p), im.alloc(d, True), len(d))
for folder, ents in subs.items():
    cl = im.alloc(b'\0' * 32, False)
    sub = dirent('..', 0, 0, True) + ents
    # re-allocate with content: free the placeholder cluster first
    im.free.insert(0, cl); im.fat.pop(cl)
    cl = im.alloc(sub, False)
    root += dirent(folder, cl, 0, True)
im.alloc(root, False, first=2)
im.write(sys.argv[1])
