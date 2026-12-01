"""Extract only the texture maps from user-provided Poly Haven ZIPs.
Do not import the .blend files or bundle the source archives."""
from pathlib import Path
from zipfile import ZipFile
from PIL import Image
import re

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "valoria_materials"
ASSETS = ("grass_ground", "medieval_wood", "rock_wall_09", "rock_wall_10", "stone_block_wall", "burned_ground_01", "volcanic_rock_tiles", "grey_roof_01")
MAPS = {"albedo": ("diff", "diffuse", "albedo", "basecolor", "base_color", "color"), "normal": ("nor_gl", "normal_gl", "normal"), "rough": ("rough", "roughness"), "arm": ("arm",)}

def pick(names, tags):
    for tag in tags:
        for name in names:
            stem = Path(name).stem.lower()
            if re.search(r"(?:^|_)" + re.escape(tag) + r"(?:_|$)", stem):
                if "nor_dx" not in stem and "normal_dx" not in stem:
                    return name
    return None

def main():
    optional = ("stone_tiles",) if (ROOT / "stone_tiles_4k.blend.zip").exists() else ()
    for asset in ASSETS + optional:
        archive = ROOT / (asset + "_4k.blend.zip")
        if not archive.exists():
            raise FileNotFoundError(archive)
        with ZipFile(archive) as z:
            names = [n for n in z.namelist() if Path(n).suffix.lower() in (".jpg", ".jpeg", ".png", ".webp", ".tif", ".tiff")]
            print(asset, "maps:", names)
            maps = {}
            for kind, tags in MAPS.items():
                name = pick(names, tags)
                if name:
                    with z.open(name) as f:
                        im = Image.open(f).convert("RGB")
                    maps[kind] = im.getchannel("G") if kind == "arm" else im
            if "albedo" not in maps:
                raise ValueError(f"{asset}: missing diffuse map: {names}")
            if "rough" not in maps and "arm" in maps:
                maps["rough"] = maps["arm"]
            for quality, limit in (("pc",2048),("mobile",1024)):
                folder = OUT / quality
                folder.mkdir(parents=True, exist_ok=True)
                for kind in ("albedo","normal","rough"):
                    if quality == "mobile" and kind != "albedo":
                        continue
                    if kind not in maps:
                        print("Optional map unavailable:", asset, kind)
                        continue
                    im = maps[kind].copy()
                    size = 512 if quality == "mobile" and asset in ("medieval_wood","grey_roof_01","stone_block_wall") else limit
                    im.thumbnail((size,size), Image.Resampling.LANCZOS)
                    im.save(folder / (asset+"_"+kind+".jpg"), quality=92 if kind=="normal" else 88, subsampling=0 if kind=="normal" else 2)
    print("Valoria PBR textures prepared")

if __name__=="__main__":
    main()
