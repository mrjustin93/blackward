"""Build the original animated Night Field hare as a standard glTF 2.0 GLB.

The fur atlas is embedded in the model. Rebuild from the included pelt JPEG
or pass a four-quadrant source PNG. The node articulation and animation clips stay editable in Blender.
"""
import argparse
import io
import json
import math
from pathlib import Path
import struct

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "assets" / "night_field" / "reed_hare.glb"


def quaternion(x=0, y=0, z=0):
    x,y,z = (math.radians(v)/2 for v in (x,y,z))
    a,b,c = map(math.cos,(x,y,z))
    i,j,k = map(math.sin,(x,y,z))
    return [i*b*c-a*j*k, a*j*c+i*b*k, a*b*k-i*j*c, a*b*c+i*j*k]


class Model:
    def __init__(self, atlas):
        self.buf = bytearray()
        self.views = []
        self.accessors = []
        self.nodes = []
        self.meshes = []
        self.animations = []
        self.group = {}
        self.materials = [
            {"name":"Mottled pelt","pbrMetallicRoughness":{"baseColorTexture":{"index":0},
                "roughnessFactor":.94,"metallicFactor":0}},
            self.paint("Bruised eyelid",[.074,.031,.038,1]),
            self.paint("Clouded iris",[.82,.016,.012,1],[1,.009,.004]),
            self.paint("Black pupil",[.022,.015,.014,1]),
            self.paint("Old ivory",[.71,.63,.47,1]),
            self.paint("Dusky nose",[.084,.043,.051,1]),
            self.paint("Corneal haze",[.93,.044,.032,1],[1,.025,.012]),
            self.paint("Crusted abrasion",[.095,.036,.043,1]),
        ]
        if atlas.suffix.lower() in (".jpg",".jpeg"):
            self.atlas_view = self.view(atlas.read_bytes())
        else:
            image = Image.open(atlas).convert("RGB").resize((1024,1024),Image.Resampling.LANCZOS)
            jpeg = io.BytesIO()
            image.save(jpeg,"JPEG",quality=92)
            self.atlas_view = self.view(jpeg.getvalue())

    @staticmethod
    def paint(name, color, emission=None):
        mat = {"name":name,"pbrMetallicRoughness":{"baseColorFactor":color,
               "metallicFactor":0,"roughnessFactor":.54 if emission else .76}}
        if emission: mat["emissiveFactor"] = emission
        return mat

    def view(self, raw):
        while len(self.buf)%4: self.buf.append(0)
        i = len(self.views)
        self.views.append({"buffer":0,"byteOffset":len(self.buf),"byteLength":len(raw)})
        self.buf.extend(raw)
        return i

    def accessor(self, values, kind, indices=False, bounds=False):
        data = np.asarray(values,dtype="<u2" if indices else "<f4")
        item = {"bufferView":self.view(data.tobytes()),"componentType":5123 if indices else 5126,
                "count":len(data),"type":kind}
        if bounds:
            item["max"] = np.atleast_1d(data.max(axis=0)).tolist()
            item["min"] = np.atleast_1d(data.min(axis=0)).tolist()
        self.accessors.append(item)
        return len(self.accessors)-1

    def node(self,name,parent=None,pos=(0,0,0)):
        index = len(self.nodes)
        self.nodes.append({"name":name,"translation":list(pos)})
        if parent is not None: self.nodes[parent].setdefault("children",[]).append(index)
        return index

    def mesh(self,node,points,faces,uv,mat,normal=None):
        group = self.group.setdefault((node,mat),[[],[],[],[]])
        if normal is None:
            normal = np.zeros_like(points)
            for a,b,c in faces:
                n = np.cross(points[b]-points[a],points[c]-points[a])
                for v in (a,b,c): normal[v] += n
            normal /= np.maximum(1e-12,np.linalg.norm(normal,axis=1,keepdims=True))
        group[3].extend(np.asarray(faces,dtype=int).ravel()+len(group[0]))
        group[0].extend(points); group[1].extend(normal); group[2].extend(uv)

    def wrap(self, node, rings, tile=0, material=0, axis="z", sides=20, notch=False):
        # Each ring gives its longitudinal coordinate, centre offset, and radii
        # along the other two axes. Vary the rings to sculpt the profile.
        points, uv, faces = [], [], []
        for j,(length,a,b,ra,rb) in enumerate(rings):
            for i in range(sides+1):
                u = i/sides
                theta = 2*math.pi*u
                x,y = ra*math.sin(theta),rb*math.cos(theta)
                if notch and j==len(rings)-3 and x>0: x *= .12
                if notch and j==len(rings)-2 and x>0: x *= .52
                p = (a+x,b+y,length) if axis=="z" else (a+x,length,b+y)
                points.append(p)
                uv.append(((tile%2+.02+u*.96)/2,(tile//2+.02+(1-j/(len(rings)-1))*.96)/2))
        for j in range(len(rings)-1):
            for i in range(sides):
                a = j*(sides+1)+i; b=a+sides+1
                quad = [(a,b,a+1),(a+1,b,b+1)]
                faces.extend(quad if axis=="z" else [(i,k,j) for i,j,k in quad])
        p = np.array(points)
        f = np.array(faces)
        normals = np.zeros_like(p)
        for a,b,c in f:
            n = np.cross(p[b]-p[a],p[c]-p[a])
            for v in (a,b,c): normals[v] += n
        for j in range(len(rings)):
            a=j*(sides+1); b=a+sides
            normals[a]=normals[b]=normals[a]+normals[b]
        normals /= np.maximum(1e-12,np.linalg.norm(normals,axis=1,keepdims=True))
        self.mesh(node,p,f,uv,material,normals)

    def oval(self,node,center,radius,tile=0,mat=0,sides=16,rows=10):
        cx,cy,cz = center; rx,ry,rz = radius
        rings = []
        for j in range(rows+1):
            a = math.pi*j/rows
            r = max(.012,math.sin(a))
            rings.append((cz-rz*math.cos(a),cx,cy,rx*r,ry*r))
        self.wrap(node,rings,tile,mat,sides=sides)

    def animate(self,name,times,tracks):
        anim = {"name":name,"samplers":[],"channels":[]}
        clock = self.accessor(times,"SCALAR",bounds=True)
        for (node,path), poses in tracks.items():
            values = [quaternion(*p) for p in poses] if path=="rotation" else poses
            output=self.accessor(values,"VEC4" if path=="rotation" else "VEC3")
            anim["channels"].append({"sampler":len(anim["samplers"]),"target":{"node":node,"path":path}})
            anim["samplers"].append({"input":clock,"output":output,"interpolation":"LINEAR"})
        self.animations.append(anim)

    def export(self):
        for (node,mat),(p,n,uv,ids) in self.group.items():
            if "mesh" not in self.nodes[node]:
                self.nodes[node]["mesh"] = len(self.meshes)
                self.meshes.append({"name":self.nodes[node]["name"],"primitives":[]})
            self.meshes[self.nodes[node]["mesh"]]["primitives"].append({
                "attributes":{"POSITION":self.accessor(p,"VEC3",bounds=True),
                "NORMAL":self.accessor(n,"VEC3"),"TEXCOORD_0":self.accessor(uv,"VEC2")},
                "indices":self.accessor(ids,"SCALAR",True),"material":mat})
        doc={"asset":{"version":"2.0","generator":"Blackward / Night Field"},
             "scene":0,"scenes":[{"nodes":[0]}],"nodes":self.nodes,"meshes":self.meshes,
             "buffers":[{"byteLength":len(self.buf)}],"bufferViews":self.views,"accessors":self.accessors,
             "images":[{"name":"Reed hare pelt","bufferView":self.atlas_view,"mimeType":"image/jpeg"}],
             "textures":[{"source":0}],"materials":self.materials,"animations":self.animations}
        desc=json.dumps(doc,separators=(",",":")).encode()
        desc += b" "*(-len(desc)%4); self.buf.extend(b"\0"*(-len(self.buf)%4))
        length=28+len(desc)+len(self.buf)
        OUT.write_bytes(struct.pack("<4sII",b"glTF",2,length)+struct.pack("<I4s",len(desc),b"JSON")
                        +desc+struct.pack("<I4s",len(self.buf),b"BIN\0")+self.buf)


def build(atlas):
    m=Model(atlas)
    root=m.node("ReedHare")
    body=m.node("Spine",root,(0,.26,0))
    # Forward is -Z. A low tapered chest rises into the broad, arched saddle.
    m.wrap(body,[(-.285,0,.044,.023,.048),(-.22,0,.04,.113,.129),
           (-.103,0,.025,.142,.152),(.015,0,.033,.169,.170),
           (.12,0,.046,.182,.193),(.222,0,.024,.165,.169),
           (.293,0,.009,.116,.119),(.324,0,.004,.024,.040)],tile=0)
    m.oval(body,(0,-.037,-.166),(.107,.100,.127),1)
    m.oval(body,(.121,.047,-.033),(.041,.094,.121),3)
    m.oval(body,(-.137,.09,.081),(.038,.085,.104),3)
    m.oval(body,(0,.078,.323),(.071,.073,.094),1)
    head=m.node("Skull",body,(0,.103,-.205))
    m.wrap(head,[(-.232,0,.010,.018,.026),(-.191,0,.019,.064,.062),
           (-.134,0,.033,.093,.090),(-.067,0,.045,.107,.105),
           (.012,0,.042,.106,.108),(.078,0,.032,.077,.083),(.11,0,.017,.029,.044)],tile=0)
    for side in (-1,1):
        m.oval(head,(side*.041,-.002,-.177),(.049,.046,.055),1)
        # Both eyes glow red, with a paler haze over the right eye.
        m.oval(head,(side*.082,.071,-.113),(.023,.027,.036),mat=1)
        m.oval(head,(side*.095,.073,-.120),(.013,.017,.023),mat=2 if side<0 else 6)
        m.oval(head,(side*.105,.072,-.126),(.005,.011,.010),mat=3 if side<0 else 6)
        m.oval(head,(side*.106,.079,-.132),(.003,.003,.003),mat=4)
        m.oval(head,(side*.009,-.028,-.216),(.008,.012 if side<0 else .008,.008),mat=4,sides=10)
    m.oval(head,(0,.011,-.231),(.023,.014,.012),mat=5)
    # One sparse temple and two narrow fur breaks are visible in grazing light.
    m.oval(head,(.084,.086,-.062),(.024,.041,.068),3)
    m.oval(head,(.102,.084,-.068),(.006,.009,.043),mat=7)
    m.oval(body,(-.157,.085,.106),(.034,.108,.104),3)
    m.oval(body,(-.180,.075,.092),(.012,.009,.081),mat=7)
    ears=[]
    for side in (-1,1):
        ear=m.node("Ear_L" if side<0 else "Ear_R",head,(side*.054,.119,.012))
        ears.append(ear)
        ls=.72 if side<0 else 1.0
        outline=[(0,.017),(.05,.029),(.124,.041),(.214,.042),(.272,.033),(.308,.023),(.34,.003)]
        rings=[(y*ls,side*y*.23,y*y*.69,rx,max(.004,.015*(1-y*1.65))) for y,rx in outline]
        m.wrap(ear,rings,0,axis="y",sides=16,notch=side<0)
        inner=[(y*ls,side*y*.23,y*y*.69-.012,rx*.64,.005) for y,rx in outline[1:-1]]
        inner.insert(0,(.033*ls,side*.008,-.012,.003,.003))
        inner.append((.314*ls,side*.074,.055,.002,.002))
        m.wrap(ear,inner,2,axis="y",sides=12,notch=side<0)
    legs=[]; feet=[]; fore=[]
    for side in (-1,1):
        hip=m.node("Haunch_L" if side<0 else "Haunch_R",body,(side*.107,-.009,.129))
        m.oval(hip,(side*.021,-.024,0),(.095,.151,.152),0)
        ankle=m.node("Hock_L" if side<0 else "Hock_R",hip,(side*.019,-.177,.043))
        m.oval(ankle,(0,-.033,-.066),(.049,.040,.134),1)
        for k in (-1,0,1):
            m.oval(ankle,(k*.021,-.036,-.172),(.017,.021,.044),0,sides=10)
        arm=m.node("Fore_L" if side<0 else "Fore_R",body,(side*.074,-.030,-.174))
        m.oval(arm,(side*.004,-.077,0),(.037,.108,.042),0)
        m.oval(arm,(side*.006,-.182,-.041),(.037,.027,.079),1)
        legs.append(hip);feet.append(ankle);fore.append(arm)
    idle={(body,"scale"):[(1,1,1),(1.014,1.025,1),(1,1,1),(1,1,1),(1,1,1)],
          (head,"rotation"):[(-2,-6,-4),(3,8,-3),(0,9,-4),(-3,-3,-4),(-2,-6,-4)]}
    idle[(ears[0],"rotation")]=[(13,-15,24),(6,-16,21),(15,-19,25),(21,-19,45),(13,-15,24)]
    idle[(ears[1],"rotation")]=[(-8,10,-10),(-3,8,-6),(-10,15,-12),(-10,12,-11),(-8,10,-10)]
    m.animate("Listen",[0,1.3,2.65,2.83,3.3],idle)
    m.animate("Coil",[0,.20,.32],{
        (head,"rotation"):[(-2,0,-4),(-11,0,-12),(-14,0,-14)],
        (ears[0],"rotation"):[(13,-15,24),(55,-21,36),(59,-22,41)],
        (ears[1],"rotation"):[(-8,10,-10),(15,0,-4),(25,0,-5)]})
    angles=lambda values:[(x,0,0) for x in values]
    hop={(body,"rotation"):angles([8,-13,-8,12,8]),(head,"rotation"):angles([-4,-9,2,-11,-4]),
         (ears[0],"rotation"):[(12,0,23),(39,0,29),(50,0,27),(18,0,23),(12,0,23)],
         (ears[1],"rotation"):[(-7,0,-8),(27,0,-12),(40,0,-18),(5,0,-12),(-7,0,-8)]}
    for hip,ankle,arm in zip(legs,feet,fore):
        hop[(hip,"rotation")]=angles([-16,-48,24,8,-16])
        hop[(ankle,"rotation")]=angles([-8,34,-18,-10,-8])
        hop[(arm,"rotation")]=angles([-7,25,-38,-19,-7])
    m.animate("Bound",[0,.12,.26,.39,.52],hop)
    m.export()


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("fur_atlas",nargs="?",type=Path,default=OUT.with_name("reed_hare_Reed hare pelt.jpg"))
    build(parser.parse_args().fur_atlas)
