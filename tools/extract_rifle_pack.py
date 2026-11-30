from pathlib import Path
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1]
source = root / "assets/animations/agent/Pro Rifle Pack.zip"
dest = root / "assets/animations/rifle"
dest.mkdir(parents=True, exist_ok=True)
with ZipFile(source) as archive:
    count = 0
    for item in archive.infolist():
        name = Path(item.filename).name
        if not name.lower().endswith(".fbx") or name.lower() == "x bot.fbx":
            continue
        if name != item.filename:
            raise ValueError(f"Unexpected archive path: {item.filename}")
        (dest / name).write_bytes(archive.read(item))
        count += 1
    if count != 49:
        raise ValueError(f"Expected 49 rifle clips, got {count}")
print(f"Extracted {count} rifle clips; existing X Bot untouched")

from extract_sword_pack import main as extract_sword_pack
extract_sword_pack()

# Prepare credited M4 prop and inventory icon before Godot imports resources.
from prepare_m4 import main as prepare_m4
prepare_m4()

# Prepare bounded green effects without altering the original portal structure.
from prepare_portal import main as prepare_portal
prepare_portal()

# Prepare selected zombie clips before Godot imports them.
from prepare_zombies import main as prepare_zombies
prepare_zombies()
