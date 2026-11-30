"""Extract the entire sword animation pack, without replacing the playable model."""
from pathlib import Path
from zipfile import ZipFile

def main():
    root = Path(__file__).resolve().parents[1]
    source = root / "Pro Sword and Shield Pack.zip"
    dest = root / "assets/animations/sword_pack"
    dest.mkdir(parents=True, exist_ok=True)
    with ZipFile(source) as archive:
        items = [item for item in archive.infolist()
                 if not item.is_dir() and item.filename.lower().endswith(".fbx")
                 and Path(item.filename).name.lower() != "zombiegirl w kurniawan.fbx"]
        if len(items) != 51:
            raise ValueError(f"Expected 51 sword animation files, got {len(items)}")
        for item in items:
            name = Path(item.filename).name
            if name != item.filename:
                raise ValueError(f"Unexpected archive path: {item.filename}")
            (dest / name).write_bytes(archive.read(item))
    print("Extracted all 51 sword clips; existing character and unarmed/rifle assets untouched")

if __name__ == "__main__":
    main()
