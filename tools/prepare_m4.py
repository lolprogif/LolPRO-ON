"""Build a third-person game prop and its inventory icon from the credited original GLB.
No first-person arms or spare magazine are included. The source remains unchanged.
"""
import bisect
import json
import math
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/m4_-_fps_weapon_animations_pack_v.1.glb"
DEST = ROOT / "assets/weapons"
PARTS = ["Main_M4_D_0", "Mag1_M4_D_0", "Bolt_M4_D_0",
         "BoltCatch_M4_D_0", "Trigger_M4_D_0", "Safety_M4_D_0"]
# Local prop origin near the right grip, barrel toward +Z, units in metres.
ANCHOR = (-0.073, 1.360, 0.065)
I = [[float(i == j) for j in range(4)] for i in range(4)]

def mul(a, b):
    return [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]

def local(n):
    if "matrix" in n:
        return [[n["matrix"][4*j+i] for j in range(4)] for i in range(4)]
    x,y,z,w = n.get("rotation", [0,0,0,1])
    r = [[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],
         [2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],
         [2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]
    m = [row[:] for row in I]
    s = n.get("scale",[1,1,1])
    for i in range(3):
        for j in range(3): m[i][j] = r[i][j]*s[j]
        m[i][3] = n.get("translation",[0,0,0])[i]
    return m

def transform(m, p):
    return tuple(sum(m[i][j]*p[j] for j in range(3))+m[i][3] for i in range(3))

def chunk(typ, data, pad=b"\x00"):
    data += pad*((-len(data))%4)
    return struct.pack("<I4s",len(data),typ)+data

def png(path, rgba, size):
    def ch(t,d): return struct.pack(">I",len(d))+t+d+struct.pack(">I",zlib.crc32(t+d)&0xffffffff)
    raw = b"".join(b"\0"+bytes(rgba[y*size*4:(y+1)*size*4]) for y in range(size))
    path.write_bytes(b"\x89PNG\r\n\x1a\n"+ch(b"IHDR",struct.pack(">IIBBBBB",size,size,8,6,0,0,0))+ch(b"IDAT",zlib.compress(raw,9))+ch(b"IEND",b""))

def main():
    src = SOURCE.read_bytes()
    assert src[:4] == b"glTF"
    length = struct.unpack_from("<I",src,12)[0]
    doc = json.loads(src[20:20+length])
    binary = src[28+length:]
    nodes = doc["nodes"]
    parents = {c:i for i,n in enumerate(nodes) for c in n.get("children",[])}
    def global_matrix(i):
        m = local(nodes[i])
        return mul(global_matrix(parents[i]),m) if i in parents else m
    names = {n.get("name"):i for i,n in enumerate(nodes)}
    flat = []
    triangles = []
    def values(ai):
        a = doc["accessors"][ai]
        v = doc["bufferViews"][a["bufferView"]]
        fmt = {5121:"B",5123:"H",5125:"I",5126:"f"}[a["componentType"]]
        count = {"SCALAR":1,"VEC2":2,"VEC3":3,"VEC4":4}[a["type"]]
        fmt = "<"+fmt*count
        stride = v.get("byteStride",struct.calcsize(fmt))
        start = v.get("byteOffset",0)+a.get("byteOffset",0)
        return [struct.unpack_from(fmt,binary,start+i*stride) for i in range(a["count"])]
    for name in PARTS:
        idx = names[name]
        m = global_matrix(idx)
        for i in range(3): m[i][3] -= ANCHOR[i]
        mesh = nodes[idx]["mesh"]
        flat.append({"name":name,"mesh":mesh,"matrix":[m[i][j] for j in range(4) for i in range(4)]})
        for p in doc["meshes"][mesh]["primitives"]:
            verts = [transform(m,v) for v in values(p["attributes"]["POSITION"])]
            ids = [v[0] for v in values(p["indices"])]
            for j in range(0,len(ids)-2,3):
                triangles.append(tuple(verts[ids[j+k]] for k in range(3)))
    # Keep original materials, embedded textures and buffer references.
    # Only selected meshes are reachable in the exported scene.
    selected = [n["mesh"] for n in flat]
    meshes = [doc["meshes"][i] for i in selected]
    for i,n in enumerate(flat): n["mesh"] = i
    result = {k:doc[k] for k in ("asset","buffers","bufferViews","accessors","materials","textures","images","samplers","extensionsUsed","extensionsRequired") if k in doc}
    result["asset"]["extras"]["modifications"] = "Third-person rifle prop: removed FPS arms and spare magazine, adjusted origin, generated inventory icon."
    # Preserve the original weapon-part animations without importing the FPS arms.
    # Rebuild the animated parts relative to the stationary main model.
    def trs(m):
        pos = [m[i][3] for i in range(3)]
        scale = [math.sqrt(sum(m[i][j]**2 for i in range(3))) for j in range(3)]
        q = [[m[i][j]/max(scale[j],1e-12) for j in range(3)] for i in range(3)]
        tr = q[0][0]+q[1][1]+q[2][2]
        if tr > 0:
            s = math.sqrt(tr+1)*2
            rot = [(q[2][1]-q[1][2])/s,(q[0][2]-q[2][0])/s,(q[1][0]-q[0][1])/s,s/4]
        else:
            i = max(range(3),key=lambda j:q[j][j])
            j,k = (i+1)%3,(i+2)%3
            s = math.sqrt(max(1e-12,1+q[i][i]-q[j][j]-q[k][k]))*2
            rot = [0.0]*4
            rot[i],rot[j],rot[k],rot[3] = s/4,(q[j][i]+q[i][j])/s,(q[k][i]+q[i][k])/s,(q[k][j]-q[j][k])/s
        norm = math.sqrt(sum(v*v for v in rot))
        return pos,[v/norm for v in rot],scale

    # Appended accessors reference the same embedded GLB buffer.
    buffer = bytearray(binary)
    def accessor(rows, typ):
        width = len(rows[0])
        buffer.extend(b"\0"*((-len(buffer))%4))
        offset = len(buffer)
        for row in rows: buffer.extend(struct.pack("<"+"f"*width,*row))
        view = len(result["bufferViews"])
        result["bufferViews"].append({"buffer":0,"byteOffset":offset,"byteLength":len(buffer)-offset})
        idx = len(result["accessors"])
        acc = {"bufferView":view,"componentType":5126,"count":len(rows),"type":typ}
        if typ=="SCALAR": acc.update(min=[min(row[0] for row in rows)],max=[max(row[0] for row in rows)])
        result["accessors"].append(acc)
        return idx

    def sample(times, vals, t, rotation):
        i = bisect.bisect_right(times,t)-1
        if i<0: return list(vals[0])
        if i>=len(times)-1: return list(vals[-1])
        u=(t-times[i])/max(1e-9,times[i+1]-times[i])
        a,b=vals[i],vals[i+1]
        if rotation and sum(x*y for x,y in zip(a,b))<0: b=[-v for v in b]
        v=[x+(y-x)*u for x,y in zip(a,b)]
        if rotation:
            n=math.sqrt(sum(x*x for x in v))
            v=[x/max(n,1e-12) for x in v]
        return v

    joints = {"Mag1_M4_D_0":"Mag1_j_050","Bolt_M4_D_0":"Bolt_j_052",
              "BoltCatch_M4_D_0":"BoltCatch_j_053","Trigger_M4_D_0":"Trigger_j_054"}
    for part,joint in joints.items():
        idx = PARTS.index(part)
        m=global_matrix(names[part])
        for i in range(3): m[i][3]-=ANCHOR[i]
        pos,rot,sc=trs(m)
        flat[idx].pop("matrix")
        flat[idx].update(translation=pos,rotation=rot,scale=sc)
    animations=[]
    for original in doc.get("animations",[]):
        if original["name"] not in ("Fire","Reload","Reload_Empty"): continue
        anim={"name":original["name"],"channels":[],"samplers":[]}
        for part,joint in joints.items():
            jidx=names[joint]
            channels={}
            for c in original["channels"]:
                if c["target"]["node"]!=jidx or c["target"]["path"] not in ("translation","rotation"): continue
                s=original["samplers"][c["sampler"]]
                if s.get("interpolation","LINEAR")!="LINEAR": continue
                channels[c["target"]["path"]]=([v[0] for v in values(s["input"])],values(s["output"]))
            if not channels: continue
            times=sorted({t for ts,vs in channels.values() for t in ts})
            # The parent and descendants are kept in their original reference pose.
            parent=global_matrix(parents[jidx])
            child=I
            chain=[]
            i=names[part]
            while i!=jidx:
                chain.append(i)
                i=parents[i]
            for i in reversed(chain): child=mul(child,local(nodes[i]))
            positions,rotations=[],[]
            for time in times:
                node=dict(nodes[jidx])
                for key,(ts,vs) in channels.items(): node[key]=sample(ts,vs,time,key=="rotation")
                m=mul(mul(parent,local(node)),child)
                for i in range(3): m[i][3]-=ANCHOR[i]
                pos,rot,_=trs(m)
                if rotations and sum(a*b for a,b in zip(rot,rotations[-1]))<0: rot=[-v for v in rot]
                positions.append(pos)
                rotations.append(rot)
            time_idx=accessor([(t,) for t in times],"SCALAR")
            for key,rows,typ in (("translation",positions,"VEC3"),("rotation",rotations,"VEC4")):
                si=len(anim["samplers"])
                anim["samplers"].append({"input":time_idx,"output":accessor(rows,typ),"interpolation":"LINEAR"})
                anim["channels"].append({"sampler":si,"target":{"node":PARTS.index(part),"path":key}})
        if anim["channels"]: animations.append(anim)
    if animations: result["animations"]=animations
    # Scene marker for purely graphical shot effects, derived from the visible mesh.
    all_points=[v for tri in triangles for v in tri]
    end=max(v[2] for v in all_points)
    tip=[v for v in all_points if v[2]>end-0.012]
    flat.append({"name":"M4Effect","translation":[sum(v[0] for v in tip)/len(tip),sum(v[1] for v in tip)/len(tip),end]})
    binary=bytes(buffer)
    result["buffers"][0]["byteLength"]=len(binary)
    result.update(scene=0,scenes=[{"name":"M4ThirdPerson","nodes":list(range(len(flat)))}],nodes=flat,meshes=meshes)
    DEST.mkdir(parents=True,exist_ok=True)
    payload = chunk(b"JSON",json.dumps(result,separators=(",",":")).encode(),b" ")+chunk(b"BIN\0",binary)
    (DEST/"M4ThirdPerson.glb").write_bytes(struct.pack("<4sII",b"glTF",2,12+len(payload))+payload)

    # Actual side projection of the selected model, with a transparent background.
    # Depth buffer and directional lighting give a legible icon at tiny HUD sizes.
    size = 128
    rgba = bytearray(size*size*4)
    depth = [-math.inf]*(size*size)
    pts = [p for t in triangles for p in t]
    zlo,zhi=min(p[2] for p in pts),max(p[2] for p in pts)
    ylo,yhi=min(p[1] for p in pts),max(p[1] for p in pts)
    scale = 116/max(zhi-zlo,yhi-ylo)
    def screen(p):
        return (64-(p[2]-(zlo+zhi)/2)*scale,64-(p[1]-(ylo+yhi)/2)*scale,p[0])
    for tri in triangles:
        a,b,c = map(screen,tri)
        area=(b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
        if abs(area)<1e-7: continue
        u=[tri[1][i]-tri[0][i] for i in range(3)]
        v=[tri[2][i]-tri[0][i] for i in range(3)]
        normal=[u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
        length=math.sqrt(sum(x*x for x in normal))
        light=abs((0.55*normal[0]+0.75*normal[1]+0.35*normal[2])/max(length,1e-12))
        shade=int(65+min(1.0,light)*105)
        for y in range(max(0,int(min(a[1],b[1],c[1]))),min(size,int(max(a[1],b[1],c[1]))+2)):
            for x in range(max(0,int(min(a[0],b[0],c[0]))),min(size,int(max(a[0],b[0],c[0]))+2)):
                px,py=x+0.5,y+0.5
                wb=((px-a[0])*(c[1]-a[1])-(py-a[1])*(c[0]-a[0]))/area
                wc=((b[0]-a[0])*(py-a[1])-(b[1]-a[1])*(px-a[0]))/area
                wa=1-wb-wc
                if min(wa,wb,wc)<-1e-6: continue
                d=wa*a[2]+wb*b[2]+wc*c[2]
                k=y*size+x
                if d>depth[k]:
                    depth[k]=d
                    rgba[4*k:4*k+4]=bytes((shade,shade+3,shade+7,255))
    png(DEST/"M4Icon.png",rgba,size)
    print("M4 prop and icon generated:",len(triangles),"triangles; source animations preserved in original GLB")

if __name__ == "__main__":
    main()
