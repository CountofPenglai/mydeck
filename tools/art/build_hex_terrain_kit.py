#!/usr/bin/env python3
"""Offline, deterministic art source for the MyDeck hex kit v1.

Builds the 17 original modules. To reproduce the 36-model release, follow the
additional masonry pass in docs/art/hex-environment-3d-style.md.

Writes standard glTF 2.0 binary meshes with normals, vertex paint and one shared
PBR material per file. No game RNG, external packages, textures or Blender needed.
Y is up; hex circumradius is 1; walkable surface is Y=0. Edges face +X.
"""
from pathlib import Path
import json
import math
import random
import struct

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'assets/art/environment_3d/hex_kit_v1'
APOTHEM = math.sqrt(3) / 2
HEX = [(math.cos(math.radians(i*60-30)), math.sin(math.radians(i*60-30))) for i in range(6)]
STONE = (.40, .44, .40)
MASONRY = (.53, .52, .45)
MOSS = (.28, .34, .22)


def add(a, b): return tuple(x+y for x, y in zip(a, b))
def sub(a, b): return tuple(x-y for x, y in zip(a, b))
def mul(a, s): return tuple(x*s for x in a)
def cross(a, b): return (a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0])
def dot(a, b): return sum(x*y for x, y in zip(a, b))
def norm(a): return mul(a, 1/max(1e-10, math.sqrt(dot(a,a))))
def tint(c, v): return tuple(max(.015,min(.95,x*v)) for x in c)
def linear(c): return tuple(x/12.92 if x <= .04045 else ((x+.055)/1.055)**2.4 for x in c)


class Mesh:
    def __init__(self, name, roughness=.92):
        self.name, self.roughness = name, roughness
        self.positions, self.normals, self.colors = [], [], []

    def tri(self, a, b, c, color, outward=None):
        n = norm(cross(sub(b,a),sub(c,a)))
        if outward is not None and dot(n,outward)<0:
            b,c=c,b
            n=mul(n,-1)
        assert dot(n,n)>.5, (self.name, a,b,c)
        for p in (a,b,c):
            self.positions.extend(p)
            self.normals.extend(n)
            self.colors.extend((*linear(color),1))

    def face(self, points, color, outward):
        for i in range(1,len(points)-1):
            self.tri(points[0],points[i],points[i+1],color,outward)

    def line(self, a, b, width, color):
        d=norm((b[0]-a[0],0,b[2]-a[2]))
        s=(-d[2]*width/2,0,d[0]*width/2)
        self.face([add(a,s),add(b,s),sub(b,s),sub(a,s)],color,(0,1,0))

    def block(self, center, size, color, bevel=.025, yaw=0, rng=None):
        rng=rng or random.Random(1)
        hx,hy,hz=(x/2 for x in size)
        b=min(bevel,hx*.35,hy*.35,hz*.35)
        outline=[(-hx+b,-hz),(hx-b,-hz),(hx,-hz+b),(hx,hz-b),
                 (hx-b,hz),(-hx+b,hz),(-hx,hz-b),(-hx,-hz+b)]
        rings=[]
        for y,inset in [(-hy,b),(-hy+b,0),(hy-b,0),(hy,b)]:
            ring=[]
            for x,z in outline:
                x*=1-inset/max(hx,.01); z*=1-inset/max(hz,.01)
                ring.append(add(center,(math.cos(yaw)*x+math.sin(yaw)*z,y,-math.sin(yaw)*x+math.cos(yaw)*z)))
            rings.append(ring)
        for j in range(3):
            for i in range(8):
                pts=[rings[j][i],rings[j][(i+1)%8],rings[j+1][(i+1)%8],rings[j+1][i]]
                n=sub(mul(add(pts[0],pts[2]),.5),center)
                shade=(1.08 if j==2 else .91 if j==0 else 1)*rng.uniform(.95,1.05)
                self.face(pts,tint(color,shade),n)
        self.face(rings[-1],tint(color,1.04),(0,1,0))
        self.face(rings[0],tint(color,.8),(0,-1,0))

    def rock(self, center, scale, color, rng, sides=9):
        angles=[2*math.pi*i/sides+rng.uniform(-.08,.08) for i in range(sides)]
        radii=[rng.uniform(.85,1.07) for _ in angles]
        rings=[]
        for height,rad in [(0,.72),(.13,.98),(.66,.91),(.95,.50)]:
            ring=[]
            for a,r in zip(angles,radii):
                ring.append(add(center,(math.cos(a)*r*rad*scale[0],
                    (height+rng.uniform(-.035,.035))*scale[1],math.sin(a)*r*rad*scale[2])))
            rings.append(ring)
        for j in range(3):
            for i in range(sides):
                k=(i+1)%sides
                pts=[rings[j][i],rings[j][k],rings[j+1][k],rings[j+1][i]]
                n=sub(mul(add(pts[0],pts[2]),.5),add(center,(0,.45*scale[1],0)))
                self.face(pts,tint(color,rng.uniform(.88,1.10)),n)
        top=add(center,(0,1.04*scale[1],0))
        for i in range(sides):
            self.tri(rings[-1][i],rings[-1][(i+1)%sides],top,tint(color,rng.uniform(.99,1.12)),(0,1,0))
        self.face(rings[0],tint(color,.7),(0,-1,0))

    def save(self):
        arrays=[self.positions,self.normals,self.colors]
        counts=[3,3,4]; blob=bytearray(); views=[]; access=[]
        for values,width in zip(arrays,counts):
            offset=len(blob)
            blob.extend(struct.pack('<%sf'%len(values),*values))
            views.append({'buffer':0,'byteOffset':offset,'byteLength':len(blob)-offset,'target':34962})
            acc={'bufferView':len(views)-1,'componentType':5126,'count':len(values)//width,'type':'VEC%d'%width}
            if width==3 and len(access)==0:
                acc['min']=[min(values[i::3]) for i in range(3)]
                acc['max']=[max(values[i::3]) for i in range(3)]
            access.append(acc)
        doc={'asset':{'version':'2.0','generator':'MyDeck offline hex kit v1'},'scene':0,
            'scenes':[{'nodes':[0]}],'nodes':[{'mesh':0,'name':self.name}],
            'meshes':[{'name':self.name,'primitives':[{'attributes':{'POSITION':0,'NORMAL':1,'COLOR_0':2},'material':0,'mode':4}]}],
            'materials':[{'name':'vertex_painted_stone','pbrMetallicRoughness':{'baseColorFactor':[1,1,1,1],
                'metallicFactor':0,'roughnessFactor':self.roughness}}],
            'buffers':[{'byteLength':len(blob)}],'bufferViews':views,'accessors':access,
            'extras':{'units':'meters','hex_circumradius':1,'up_axis':'Y','edge_normal':'+X','art_sample':True}}
        raw=json.dumps(doc,separators=(',',':')).encode()
        raw+=b' '*((-len(raw))%4)
        blob+=b'\0'*((-len(blob))%4)
        glb=struct.pack('<III',0x46546c67,2,12+8+len(raw)+8+len(blob))
        glb+=struct.pack('<II',len(raw),0x4e4f534a)+raw
        glb+=struct.pack('<II',len(blob),0x004e4942)+blob
        (OUT/'models'/f'{self.name}.glb').write_bytes(glb)
        return {'file':f'models/{self.name}.glb','triangles':len(self.positions)//9,'bytes':len(glb),'bounds':[access[0]['min'],access[0]['max']]}


def hex_top(mesh, color, rng, height=0, divisions=6, uneven=.001):
    # Every outer vertex lies on the exact shared hex boundary at fixed height.
    def point(a,b,u,v):
        x,z=a[0]*u+b[0]*v,a[1]*u+b[1]*v
        inner=max(0,1-u-v)
        y=height+inner*uneven*math.sin(x*13+z*8)
        return (x,y,z)
    for k in range(6):
        a,b=HEX[k],HEX[(k+1)%6]
        for i in range(divisions):
            for j in range(divisions-i):
                p0=point(a,b,i/divisions,j/divisions)
                p1=point(a,b,(i+1)/divisions,j/divisions)
                p2=point(a,b,i/divisions,(j+1)/divisions)
                variation=1+.010*math.sin(p0[0]*9+p0[2]*5)+rng.uniform(-.007,.007)
                mesh.tri(p0,p1,p2,tint(color,variation),(0,1,0))
                if i+j<divisions-1:
                    p3=point(a,b,(i+1)/divisions,(j+1)/divisions)
                    mesh.tri(p1,p3,p2,tint(color,variation*.998),(0,1,0))


def floor(name, masonry=False):
    m=Mesh(name); r=random.Random(22 if masonry else 11)
    hex_top(m,(.35,.365,.325) if masonry else (.285,.34,.30),r)
    if masonry:
        # Small paving fragments leave a quiet floor at tactical zoom.
        for z, widths in [(-.50,[.46,.52]),(0,[.43,.55,.40]),(.50,[.50,.47])]:
            x=-sum(widths)/2
            for w in widths:
                m.block((x+w/2,.012,z),(w-.018,.045,.45),tint(MASONRY,r.uniform(.75,.91)),.022,r.uniform(-.015,.015),r)
                x+=w
    else:
        for i in range(5):
            x,z=r.uniform(-.62,.62),r.uniform(-.50,.50)
            m.rock((x,.006,z),(r.uniform(.045,.14),r.uniform(.018,.045),r.uniform(.035,.11)),tint(STONE,r.uniform(.69,.82)),r,6)
        for i in range(5):
            x,z=r.uniform(-.55,.55),r.uniform(-.45,.45)
            m.line((x,.012,z),(x+.18,.012,z+.07),.009,(.19,.24,.20))
    return m


def cliff(name, height, color):
    m=Mesh(name); r=random.Random(41)
    # An exposed side only. Top/bottom endpoints are identical on every rotation.
    layers=[]
    for y,dx in [(0,0),(-height*.18,-.045),(-height*.61,-.02),(-height,.045)]:
        ring=[]
        for j in range(7):
            # Keep endpoints fixed at every height, including concave joins
            # between edges belonging to different cells. Relief stays inside.
            z=-.5+j/6
            x=APOTHEM if j in [0,6] else APOTHEM+dx+r.uniform(-.018,.018)
            ring.append((x,y,z))
        layers.append(ring)
    for k in range(3):
        for j in range(6):
            c=tint(color,r.uniform(.90,1.06)*(1-k*.08))
            m.face([layers[k][j],layers[k][j+1],layers[k+1][j+1],layers[k+1][j]],c,(1,0,0))
    return m


def pillar():
    m=Mesh('bastion_broken_pillar');r=random.Random(72)
    m.block((0,.10,0),(.68,.20,.65),tint(MASONRY,.85),.045,0,r)
    for i in range(4):
        m.block((.018*i,.27+.27*i,0),(.43,.24,.42),tint(MASONRY,r.uniform(.94,1.07)),.045,i*.025,r)
    m.rock((.07,1.18,0),(.23,.19,.23),MASONRY,r,7)
    m.block((.40,.08,.27),(.25,.15,.29),tint(MASONRY,.85),.025,.5,r)
    return m


def rubble():
    m=Mesh('bastion_rubble');r=random.Random(82)
    for x,y,z,s in [(-.27,.10,.17,.37),(.20,.12,-.16,.42),(-.16,.25,-.06,.35),(.22,.07,.31,.22),(-.41,.05,-.23,.18)]:
        m.block((x,y,z),(s,.16+s*.18,s*.64),tint(MASONRY,r.uniform(.76,1)),.038,r.uniform(-.7,.7),r)
    return m


def cistern():
    m=Mesh('reef_water_cistern',.74);r=random.Random(92);n=12
    rings=[]
    for y,rad in [(0,.21),(.07,.28),(.38,.33),(.65,.27),(.72,.22)]:
        rings.append([(math.cos(i*math.tau/n)*rad,y,math.sin(i*math.tau/n)*rad) for i in range(n)])
    for j in range(4):
        for i in range(n):
            k=(i+1)%n
            m.face([rings[j][i],rings[j][k],rings[j+1][k],rings[j+1][i]],tint((.25,.37,.36),r.uniform(.88,1.13)),(math.cos((i+.5)*math.tau/n),0,math.sin((i+.5)*math.tau/n)))
    for y,rad in [(.12,.30),(.59,.30),(.72,.235)]:
        for i in range(n):
            a,b=i*math.tau/n,(i+1)*math.tau/n
            m.face([(math.cos(a)*rad,y-.025,math.sin(a)*rad),(math.cos(b)*rad,y-.025,math.sin(b)*rad),
                    (math.cos(b)*rad,y+.025,math.sin(b)*rad),(math.cos(a)*rad,y+.025,math.sin(a)*rad)],(.29,.27,.21),(math.cos((a+b)/2),0,math.sin((a+b)/2)))
    m.face([(math.cos(i*math.tau/n)*.21,.69,math.sin(i*math.tau/n)*.21) for i in range(n)],(.075,.19,.20),(0,1,0))
    return m


def shoreline():
    m=Mesh('reef_shore_edge');r=random.Random(102)
    for j in range(5):
        z=-.43+j*.21+r.uniform(-.035,.035)
        m.rock((APOTHEM-.04,-.025,z),(.075,r.uniform(.025,.065),.075),tint(STONE,r.uniform(.66,.83)),r,6)
    m.face([(APOTHEM-.11,-.016,-.5),(APOTHEM,-.016,-.5),(APOTHEM,-.016,.5),(APOTHEM-.11,-.016,.5)],(.24,.34,.29),(0,1,0))
    m.face([(APOTHEM,0,-.5),(APOTHEM,0,.5),(APOTHEM,-.065,.5),(APOTHEM,-.065,-.5)],(.20,.28,.24),(1,0,0))
    return m


def water():
    m=Mesh('hex_shallow_water',.29);r=random.Random(112)
    hex_top(m,(.13,.30,.31),r,-.06,4,0)
    return m


def reef_cluster(link=False):
    m=Mesh('reef_rock_link' if link else 'reef_rock_cluster'); r=random.Random(131 if link else 130)
    # Footprints stay inside their logical cell; only the link crosses a shared solid edge.
    pieces=[(.87,0,0,.48,.78,.36),(.67,0,.12,.26,.98,.23)] if link else [
        (-.22,0,-.18,.55,1.25,.49),(.28,0,.20,.43,.93,.48),(-.18,0,.39,.35,.58,.32)]
    for x,y,z,sx,sy,sz in pieces:
        m.rock((x,y,z),(sx,sy,sz),tint(STONE,r.uniform(.86,1.04)),r,9)
    for i in range(4):
        x=(.8 if link else 0)+r.uniform(-.18,.18)
        m.rock((x,.02,r.uniform(-.25,.25)),(.13,.03,.09),MOSS,r,6)
    return m


def ruined_wall(link=False):
    m=Mesh('bastion_ruin_link' if link else 'bastion_ruined_wall'); r=random.Random(141 if link else 140)
    if link:
        # Low broken masonry joins standing fragments without overlapping their
        # vertical faces/coping. The continuous footprint remains a rule cell.
        m.block((.87,.16,.04),(.74,.29,.42),tint(MASONRY,.85),.04,.05,r)
        m.block((.92,.37,-.04),(.39,.16,.28),tint(MASONRY,.91),.03,-.12,r)
        m.rock((1.07,.35,.12),(.18,.20,.17),MASONRY,r,7)
    else:
        # A narrow ruined wall with a stepped break, rather than a full hex tower.
        for row,centers in enumerate([[-.48,0,.48],[-.48,0,.48],[-.48,0],[-.48]]):
            for x in centers:
                m.block((x,.13+row*.26,-.10+row*.01),(.46,.24,.37),tint(MASONRY,r.uniform(.82,1.03)),.032,r.uniform(-.02,.02),r)
        m.rock((-.48,1.04,-.07),(.23,.24,.19),tint(MASONRY,.97),r,7)
        for x,z in [(.42,.36),(.62,.28),(-.18,.35)]:
            m.block((x,.10,z),(.27,.19,.24),tint(MASONRY,.78),.03,r.uniform(-.6,.6),r)
    return m


def barrel():
    m=Mesh('explosive_barrel',.85); r=random.Random(150); n=12
    rings=[]
    for y,rad in [(0,.23),(.08,.28),(.35,.31),(.63,.28),(.68,.23)]:
        rings.append([(math.cos(i*math.tau/n)*rad,y,math.sin(i*math.tau/n)*rad) for i in range(n)])
    for j in range(4):
        for i in range(n):
            k=(i+1)%n; a=(i+.5)*math.tau/n
            m.face([rings[j][i],rings[j][k],rings[j+1][k],rings[j+1][i]],tint((.38,.19,.12),r.uniform(.85,1.1)),(math.cos(a),0,math.sin(a)))
    m.face(rings[-1],(.23,.14,.10),(0,1,0))
    for y,rad in [(.13,.29),(.56,.29)]:
        for i in range(n):
            a,b=i*math.tau/n,(i+1)*math.tau/n
            m.face([(math.cos(a)*rad,y-.022,math.sin(a)*rad),(math.cos(b)*rad,y-.022,math.sin(b)*rad),
                    (math.cos(b)*rad,y+.022,math.sin(b)*rad),(math.cos(a)*rad,y+.022,math.sin(a)*rad)],(.15,.16,.15),(math.cos(a),0,math.sin(a)))
    m.block((.04,.72,0),(.055,.09,.055),(.58,.38,.14),.008,.2,r)
    return m


def totem():
    m=Mesh('wind_totem'); r=random.Random(160)
    m.rock((0,0,0),(.36,.16,.34),STONE,r,8)
    m.block((0,.55,0),(.19,.94,.18),(.29,.32,.29),.035,0,r)
    m.block((0,1.00,0),(.78,.13,.20),(.44,.52,.50),.025,-.14,r)
    m.block((.26,.80,0),(.12,.32,.12),(.37,.47,.44),.02,.1,r)
    m.rock((-.14,1.04,0),(.18,.25,.15),(.42,.56,.53),r,7)
    return m


def trap():
    m=Mesh('elemental_trap'); r=random.Random(170)
    m.block((0,.045,0),(.68,.09,.68),(.31,.34,.32),.025,.22,r)
    for i in range(6):
        a=i*math.tau/6
        m.rock((math.cos(a)*.25,.08,math.sin(a)*.25),(.055,.07,.055),(.54,.42,.20),r,5)
    m.rock((0,.08,0),(.14,.16,.14),(.50,.41,.23),r,6)
    return m


def arm():
    m=Mesh('kraken_arm'); r=random.Random(180); n=9
    centers=[(-.18,.02,.10),(-.15,.25,.04),(-.07,.53,-.02),(.10,.82,-.03),(.27,1.03,0),(.40,1.04,.04),(.44,.91,.08)]
    radii=[.22,.20,.17,.14,.11,.075,.025]; rings=[]
    for i,(center,rad) in enumerate(zip(centers,radii)):
        tangent=norm(sub(centers[min(i+1,len(centers)-1)],centers[max(i-1,0)]))
        side=norm(cross(tangent,(0,0,1))); across=norm(cross(side,tangent))
        rings.append([add(center,add(mul(side,math.cos(k*math.tau/n)*rad),mul(across,math.sin(k*math.tau/n)*rad))) for k in range(n)])
    for j in range(len(rings)-1):
        for i in range(n):
            k=(i+1)%n; pts=[rings[j][i],rings[j][k],rings[j+1][k],rings[j+1][i]]
            m.face(pts,tint((.24,.37,.32),r.uniform(.88,1.08)),sub(pts[0],centers[j]))
    m.face(rings[-1],(.34,.44,.34),(1,0,0))
    for i in range(1,5):
        p=add(centers[i],(0,0,radii[i]*.94))
        m.rock(p,(.045,.035,.045),(.51,.51,.34),r,6)
    return m


def magma():
    m=Mesh('hex_magma_fissure');r=random.Random(190)
    hex_top(m,(.24,.25,.23),r)
    points=[(-.72,.012,-.32),(-.38,.012,-.12),(-.12,.012,-.26),(.16,.012,.15),(.51,.012,.28),(.66,.012,.55)]
    for a,b in zip(points,points[1:]):
        m.line(a,b,.10,(.16,.10,.08))
        m.line(add(a,(0,.001,0)),add(b,(0,.001,0)),.035,(.72,.22,.055))
    return m


def main():
    (OUT/'models').mkdir(parents=True,exist_ok=True)
    models=[floor('hex_reef_ground'),floor('hex_bastion_ground',True),water(),
            cliff('ground_exposed_edge',.50,(.29,.32,.28)),
            shoreline(),pillar(),rubble(),cistern(),reef_cluster(),reef_cluster(True),
            ruined_wall(),ruined_wall(True),barrel(),totem(),trap(),arm(),magma()]
    entries=[m.save() for m in models]
    report={'kit':'hex_kit_v1','status':'battle terrain kit with modular and irregular cover',
        'models':entries,'total_triangles':sum(x['triangles'] for x in entries),
        'total_glb_bytes':sum(x['bytes'] for x in entries),'textures':0,
        'generation':'python3 tools/art/build_hex_terrain_kit.py'}
    (OUT/'manifest.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n')
    print(json.dumps({'models':len(entries),'triangles':report['total_triangles'],'bytes':report['total_glb_bytes']},ensure_ascii=False))


if __name__=='__main__': main()
