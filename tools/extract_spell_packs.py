#!/usr/bin/env python3
"""Safely unpack the three spell sampler archives before Godot imports resources."""
from pathlib import Path
from zipfile import ZipFile
from shutil import rmtree

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "assets" / "spell_packs" / "imported"
PACKS = [
    ROOT / "assets" / "godot-earth-water-wind-spells-vfx-sfx-sampler-sampler.zip",
    ROOT / "assets" / "spell_packs" / "godot-elemental-spells-vfx-sfx-sampler-sampler.zip",
    ROOT / "assets" / "spell_packs" / "godot-poison-holy-shadow-spells-vfx-sfx-sampler-sampler.zip",
]
DEST.mkdir(parents=True, exist_ok=True)
for archive in PACKS:
    if not archive.is_file():
        raise SystemExit(f"Pacote de habilidades ausente: {archive}")
    target = DEST / archive.stem
    if target.exists():
        rmtree(target)
    target.mkdir(parents=True)
    with ZipFile(archive) as zf:
        for info in zf.infolist():
            output = (target / info.filename).resolve()
            if not output.is_relative_to(target.resolve()):
                raise SystemExit(f"Caminho inseguro no ZIP: {info.filename}")
        zf.extractall(target)
    print(f"Extraído: {archive.name} -> {target.relative_to(ROOT)}")
