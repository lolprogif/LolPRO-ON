"""Correct oversized green portal meshes only; retain all skin and animation data."""
import json
import math
import struct
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/portal.glb"
DEST = ROOT / "assets/portal_fixed.glb"
# These three emissive meshes are malformed in the original: radii 83, 171 and
# 564 in skin-bind space, vs an inner opening of about 4 source units.
EFFECTS = {
    "Cylinder.001_Material.007_0": 3.4,
    "Cylinder.002_Material.006_0": 3.4,
    "Cylinder.041_Material.002_0": 3.6,
}
# All three are singly weighted to the portal's revolving bones, sharing this
# bind-space pivot (verified from their inverse-bind matrices).
PIVOT = (0.0, 4.0000005, 0.0)

def main():
    src = SOURCE.read_bytes()
    assert src[:4] == b"glTF" and struct.unpack_from("<I", src, 4)[0] == 2
    n = struct.unpack_from("<I", src, 12)[0]
    doc = json.loads(src[20:20+n])
    data = bytearray(src[28+n:])
    before = bytes(data)
    ranges = []
    corrected = set()
    for mesh in doc["meshes"]:
        name = mesh.get("name","")
        if name not in EFFECTS:
            continue
        for prim in mesh["primitives"]:
            index = prim["attributes"]["POSITION"]
            a = doc["accessors"][index]
            v = doc["bufferViews"][a["bufferView"]]
            assert a["componentType"] == 5126 and a["type"] == "VEC3" and "sparse" not in a
            start = v.get("byteOffset",0)+a.get("byteOffset",0)
            stride = v.get("byteStride",12)
            offsets = [start+i*stride for i in range(a["count"])]
            points = [struct.unpack_from("<3f",data,o) for o in offsets]
            radius = max(math.dist(pt,PIVOT) for pt in points)
            assert radius>20, (name,radius)
            factor = EFFECTS[name]/radius
            out = [tuple(c+(x-c)*factor for x,c in zip(pt,PIVOT)) for pt in points]
            for o,pt in zip(offsets,out):
                struct.pack_into("<3f",data,o,*pt)
                ranges.append((o,o+12))
            a["min"] = [min(pt[i] for pt in out) for i in range(3)]
            a["max"] = [max(pt[i] for pt in out) for i in range(3)]
            assert max(math.dist(pt,PIVOT) for pt in out) <= EFFECTS[name]+1e-6
            print(f"Portal green mesh {name}: radius {radius:.2f} -> {EFFECTS[name]:.2f}")
        corrected.add(name)
    assert corrected == set(EFFECTS), corrected
    # No material, joint, animation, frame, ramp or other binary data modified.
    cursor=0
    for lo,hi in sorted(ranges):
        assert before[cursor:lo]==data[cursor:lo]
        cursor=hi
    assert before[cursor:]==data[cursor:]
    payload=json.dumps(doc,separators=(",",":")).encode()
    payload+=b" "*((-len(payload))%4)
    data+=b"\0"*((-len(data))%4)
    chunks=struct.pack("<I4s",len(payload),b"JSON")+payload+struct.pack("<I4s",len(data),b"BIN\0")+data
    DEST.write_bytes(struct.pack("<4sII",b"glTF",2,12+len(chunks))+chunks)

if __name__=="__main__":
    main()
