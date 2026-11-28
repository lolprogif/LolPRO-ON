#!/usr/bin/env python3
"""Install only the Secret Agent elemental VFX at their original res://fx paths."""
from pathlib import Path, PurePosixPath
from zipfile import ZipFile
import re

ROOT = Path(__file__).resolve().parents[1]
ARCHIVE = ROOT / "assets/spell_packs/godot-elemental-spells-vfx-sfx-sampler-sampler.zip"
PREFIX = "Godot4_Elemental_Spells_VFX_SFX_Sampler/"
SKILLS = ("fire_aura", "fireball", "ice_impact", "ice_spikes", "lightning_cast", "lightning_strike")
files = {}
with ZipFile(ARCHIVE) as zf:
    bad = zf.testzip()
    if bad:
        raise SystemExit(f"Corrupt elemental archive: {bad}")
    for info in zf.infolist():
        if info.is_dir() or not info.filename.startswith(PREFIX + "fx/"):
            continue
        rel = PurePosixPath(info.filename[len(PREFIX):])
        if ".." in rel.parts or len(rel.parts) < 3 or rel.parts[1] not in (*SKILLS, "shared"):
            raise SystemExit(f"Unexpected resource path: {rel}")
        files[rel.as_posix()] = zf.read(info)

for skill in SKILLS:
    name = f"fx/{skill}/{skill}.tscn"
    if name not in files or b'type="Node3D"' not in files[name]:
        raise SystemExit(f"Missing original 3D effect: {name}")

for name, data in files.items():
    if name.endswith((".tscn", ".gd", ".gdshader", ".gdshaderinc")):
        for ref in re.findall(r'res://([^"\s)]+)', data.decode("utf-8-sig")):
            if ref.startswith("fx/") and ref not in files:
                raise SystemExit(f"Missing dependency {ref} in {name}")

for name, data in files.items():
    output = ROOT / name
    if not output.resolve().is_relative_to(ROOT.resolve()):
        raise SystemExit(f"Unsafe destination: {name}")
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_bytes(data)

print(f"Agent elemental VFX: {len(SKILLS)}/6 scenes, {len(files)} files; all fx dependencies present")
