"""Select zombie animation FBXs from the original Mixamo archive; retain it unchanged."""
from pathlib import Path
import re
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/animations/Not So Scary Zombie Pack.zip"
DEST = ROOT / "assets/animations/zombies"
PATTERNS = {
    "Idle": (r"\bzombie idle\b", r"\bidle\b"),
    "Walk": (r"\bzombie walk(?:ing)?\b", r"\bwalk(?:ing)?\b", r"\bshuffle\b"),
    "Run": (r"\bzombie run(?:ning)?\b", r"\brun(?:ning)?\b", r"\bsprint\b"),
    "Attack": (r"\bzombie attack\b", r"\battack\b", r"\b(?:bite|punch(?:ing)?|slash|claw|strike)\b"),
    "Death": (r"\bzombie death\b", r"\b(?:death|dying|die|dead)\b", r"\bfall(?:ing)?\b"),
    "Rise": (r"\b(?:zombie )?(?:stand|get|rise)[ ]?up\b", r"\b(?:rising|resurrection|emerge|getting up|standing up)\b"),
    "Hit": (r"\b(?:hit|reaction|impact|damage|stagger)\b",),
}
def main():
    DEST.mkdir(parents=True, exist_ok=True)
    with ZipFile(SOURCE) as z:
        files = [x for x in z.infolist() if not x.is_dir() and x.filename.lower().endswith(".fbx")]
        assert files, "Zombie pack has no FBX animations"
        print("ZOMBIE ARCHIVE:", [x.filename for x in files])
        selected = {}
        for state, patterns in PATTERNS.items():
            for pattern in patterns:
                matches = []
                for entry in files:
                    name = re.sub(r"[^a-z0-9]+", " ", Path(entry.filename).stem.lower()).strip()
                    if re.search(pattern, name):
                        matches.append((len(name), name, entry.filename, entry))
                if matches:
                    entry = min(matches, key=lambda row:row[:3])[3]
                    (DEST / (state + ".fbx")).write_bytes(z.read(entry))
                    selected[state] = entry.filename
                    break
            if state not in selected:
                target = DEST / (state + ".fbx")
                if target.exists(): target.unlink()
        print("ZOMBIE SELECTED:", selected)
        print("Missing clips will use existing bot animations or procedural emergence:", sorted(set(PATTERNS)-set(selected)))
        assert len(selected)>=2, "Zombie pack filenames need manual mapping"
if __name__ == "__main__":
    main()
