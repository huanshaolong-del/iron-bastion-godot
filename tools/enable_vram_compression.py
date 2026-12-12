#!/usr/bin/env python3
"""
Switch all 3D texture .import files in assets/ from uncompressed Lossless (mode=0, no mipmaps)
to hardware VRAM Compression S3TC/BPTC (mode=2, mipmaps=true), slashing VRAM ~6x and PCK size ~2x!
"""
import glob
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "assets"))
patched = 0
for imp in glob.glob(os.path.join(ROOT, "**", "*.import"), recursive=True):
    low = imp.lower()
    if not (low.endswith(".jpg.import") or low.endswith(".webp.import") or low.endswith(".png.import")):
        continue
    with open(imp, "r", encoding="utf-8") as f:
        txt = f.read()
    is_normal = ("normal" in low) or ("nor_gl" in low)
    txt2 = txt
    txt2 = re.sub(r'"vram_texture":\s*false', '"vram_texture": true', txt2)
    txt2 = re.sub(r'^compress/mode=\d+', 'compress/mode=2', txt2, flags=re.M)
    txt2 = re.sub(r'^compress/high_quality=true', 'compress/high_quality=false', txt2, flags=re.M)
    txt2 = re.sub(r'^mipmaps/generate=false', 'mipmaps/generate=true', txt2, flags=re.M)
    if is_normal:
        txt2 = re.sub(r'^compress/normal_map=\d+', 'compress/normal_map=1', txt2, flags=re.M)
    if txt2 != txt:
        with open(imp, "w", encoding="utf-8") as f:
            f.write(txt2)
        patched += 1

print(f"Patched {patched} texture .import files to VRAM Compressed (BC1/BC5/BC7) + Mipmaps!")
