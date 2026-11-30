"""Audit actual GLB metadata; no third-party model content is modified."""
import json, struct
from pathlib import Path

NAMES = [
    "free_rigged_male_basemesh.glb", "male_base_mesh_t-_poserigged.glb",
    "bearded_man.glb", "male_head_textured.glb", "kimono.glb",
    "black_leather_coat_3d_model.glb", "medieval_clothing_free.glb",
    "medieval_peasant_outfit_free.glb", "free_21_realtime_man_hairstyles_collection.glb",
    "free_male_fashion_hair_collection_01_lowpoly.glb", "hair_pack_part_1.glb",
]
def inspect(path):
    with path.open("rb") as f:
        magic, version, total = struct.unpack("<4sII", f.read(12))
        if magic != b"glTF" or version != 2:
            raise ValueError("not GLB 2")
        size, kind = struct.unpack("<I4s", f.read(8))
        if kind != b"JSON":
            raise ValueError("missing JSON chunk")
        d = json.loads(f.read(size))
    nodes = d.get("nodes", [])
    skins = d.get("skins", [])
    accessors = d.get("accessors", [])
    meshes = []
    for m in d.get("meshes", []):
        primitives = []
        for p in m.get("primitives", []):
            attr = p.get("attributes", {})
            acc = accessors[attr["POSITION"]] if "POSITION" in attr else {}
            primitives.append({"vertices":acc.get("count"),"min":acc.get("min"),"max":acc.get("max"),"weighted":"JOINTS_0" in attr and "WEIGHTS_0" in attr})
        meshes.append({"name":m.get("name"),"primitives":primitives})
    return {"asset":d.get("asset"),"meshes":meshes,"nodes":[{"name":n.get("name"),"mesh":n.get("mesh"),"skin":n.get("skin"),"translation":n.get("translation"),"rotation":n.get("rotation"),"scale":n.get("scale")} for n in nodes if "mesh" in n],"skins":[[nodes[j].get("name",str(j)) for j in s.get("joints",[])] for s in skins],"materials":[m.get("name") for m in d.get("materials",[])],"images":len(d.get("images",[])),"animations":[a.get("name") for a in d.get("animations",[])]}

report = {}
for name in NAMES:
    p = Path(name)
    if p.exists():
        try: report[name] = inspect(p)
        except Exception as e: report[name] = {"error":str(e)}
Path("preview-human").mkdir(exist_ok=True)
Path("preview-human/asset-audit.json").write_text(json.dumps(report,indent=2,ensure_ascii=False))
for name, data in report.items():
    print(name, "skins=",len(data.get("skins",[])),"meshes=",len(data.get("meshes",[])),"images=",data.get("images"))
