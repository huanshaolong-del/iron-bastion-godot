"""Offline art pass. Coordinates below are in character space, X / up / forward."""
import bpy, os, sys, math, random
from math import sin, cos, pi, sqrt
from mathutils import Vector
from pathlib import Path

assert bpy.app.version[:2] == (5, 2)
here = Path(__file__).resolve().parent
stage = Path(bpy.data.filepath).parent
rig = bpy.data.objects["Armature"]
# Retire the body-derived collar and toe shells where independent pieces replace them.
import bmesh
bpy.data.objects.remove(bpy.data.objects["Nord_CollarMantle"],do_unlink=True)
boot=bpy.data.objects["Nord_LeatherBoots"].data
bm=bmesh.new()
bm.from_mesh(boot)
bmesh.ops.delete(bm,geom=[v for v in bm.verts if v.co.z<.104],context="VERTS")
bm.to_mesh(boot)
bm.free()
rng = random.Random(8571)
V = Vector
def world(p):
    return V((p[0], -p[2], p[1]))
def local(p):
    return V((p.x,p.z,-p.y))

class Detail:
    def __init__(self, name, rough, metal):
        self.v,self.f,self.b,self.c=[],[],[],[]
        self.name,self.rough,self.metal=name,rough,metal
        self.coords=[]
    def ring(self, pts, bone, color, prev=None):
        r = len(self.v)
        for j,p in enumerate(pts):
            self.coords.append((j/len(pts),0 if prev is None else self.coords[prev][1]+.333))
            self.v.append(world(p))
            self.b.append(bone)
            self.c.append((*color,1))
        if prev is not None:
            for i in range(len(pts)):
                j=(i+1)%len(pts)
                self.f.append((prev+i,prev+j,r+j,r+i))
        return r
    def band(self,bone,c,layers,n=28):
        # Layer = center, radii. Closed edge loops keep a rounded, worn silhouette.
        last=None
        for x,y,z,rx,rz in layers:
            last=self.ring([(x+rx*sin(i*2*pi/n),y,z+rz*cos(i*2*pi/n)) for i in range(n)],bone,c,last)
    def stud(self,bone,p,rad,c):
        x,y,z=p
        self.band(bone,c,[(x,y+h*rad,z,rad*w,rad*w) for h,w in ((-1,.05),(-.6,.82),(.22,1),(.82,.56),(1,.04))],7)
    def cord(self,bone,c,path,radii,n=5):
        path=list(map(V,path))
        last=None
        normal=V((0,0,1))
        for i,(pt,r) in enumerate(zip(path,radii)):
            t=(path[min(i+1,len(path)-1)]-path[max(i-1,0)]).normalized()
            if abs(t.dot(normal))>.985: normal=V((1,0,0))
            a=t.cross(normal).normalized()
            normal=a.cross(t).normalized()
            last=self.ring([pt+r*(a*sin(j*2*pi/n)+normal*cos(j*2*pi/n)) for j in range(n)],bone,c,last)
    def ribbon(self,bone,c,path,radii,n=0):
        # Layered cards aligned to the local body surface, axis U runs across hairs.
        start=len(self.v)
        angle=math.atan2(path[0][0],path[0][2]) + rng.uniform(-.24,.24)
        side=V((cos(angle),0,-sin(angle)))
        for row,(pt,r) in enumerate(zip(path,radii)):
            t=row/(len(path)-1)
            for j in range(3):
                self.coords.append((.5*j,t))
                self.v.append(world(V(pt)+side*((j-1)*r)+V((0,0,r*.16*(j%2)))))
                self.b.append(bone)
                self.c.append((*tint(c,.70+t*.60),1))
                if j>0 and row>0:
                    a=start+row*3+j
                    self.f.append((a-4,a-1,a,a-3))
    def finish(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.v, [], self.f)
        mesh.update()
        col=mesh.color_attributes.new('Col','FLOAT_COLOR','POINT')
        for i,x in enumerate(self.c): col.data[i].color=x
        obj=bpy.data.objects.new(self.name,mesh)
        bpy.context.collection.objects.link(obj)
        mat=bpy.data.materials.new(self.name)
        mat.diffuse_color=(1,1,1,1)
        mat.roughness=self.rough
        mat.metallic=self.metal
        mat.use_nodes=True
        nt=mat.node_tree
        v=nt.nodes.new('ShaderNodeVertexColor')
        v.layer_name='Col'
        bsdf=next(n for n in nt.nodes if n.type=='BSDF_PRINCIPLED')
        bsdf.inputs['Roughness'].default_value=self.rough
        bsdf.inputs['Metallic'].default_value=self.metal
        nt.links.new(v.outputs['Color'],bsdf.inputs['Base Color'])
        mesh.materials.append(mat)
        for face in mesh.polygons: face.use_smooth=True
        for b in sorted(set(self.b)):
            assert rig.data.bones.get(b)
            obj.vertex_groups.new(name=b).add([i for i,k in enumerate(self.b) if k==b],1.0,"REPLACE")
        # Pin the belt. Transfer the free ends and their metalwork together to
        # the matching thigh, with a falloff from the hip crease to the hem.
        if 'Hips' in obj.vertex_groups:
            hip=obj.vertex_groups['Hips']
            thigh=[obj.vertex_groups.new(name=side+'UpLeg') for side in ('Right','Left')]
            for i,bone in enumerate(self.b):
                if bone!='Hips' or self.v[i].z>1.08: continue
                weight=min(.97,max(0.,(1.08-self.v[i].z)/.195))
                thigh[int(self.v[i].x>0.)].add([i],weight,'REPLACE')
                hip.add([i],1.-weight,'REPLACE')
        obj.parent=rig
        obj.modifiers.new("Skin","ARMATURE").object=rig
        # Force consistent outside normals on cover plates.
        import bmesh
        bm=bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(mesh)
        bm.free()
        uv=mesh.uv_layers.new(name='DetailUV')
        for poly in mesh.polygons:
            coords=[self.coords[mesh.loops[li].vertex_index] for li in poly.loop_indices]
            wrap=max(v[0] for v in coords)-min(v[0] for v in coords) > .5
            for li,(u,v) in zip(poly.loop_indices,coords):
                uv.data[li].uv=(u+float(wrap and u==0),v)
        print('DETAIL',self.name,len(mesh.polygons))

def tint(c,t): return tuple(x*t for x in c)
trim=Detail('BronzeFiligree',.43,.81)
plate=Detail('Lamellar',.40,.78)
cloth=Detail('HideSeams',.84,.02)
locks=Detail('WalnutLocks',.85,0.)
fur=Detail('WolfMantle',.94,0.)
gold=(.246,.137,.056)
iron=(.22,.25,.29)
hide=(.081,.036,.019)
walnut=(.035,.020,.014)
# Independent curved plates, rolled edges, spaced fasteners and central inlay.
for k in range(3):
    y=1.155+.074*k
    rad=.193+.009*k
    depth=.155+.005*k
    bn=['Spine02','Spine01','Spine01'][k]
    plate.band(bn,tint(iron,1+.14*k),[(0,y+h,.034,rad*w,depth*w) for h,w in [(0,.91),(.005,1),(.015,1.015),(.072,1.01),(.11,.95)]])
    trim.band(bn,tint(gold,.66),[(0,y+h,.034,rad*w,depth*w) for h,w in [(.009,1.01),(.013,1.025),(.019,1.01)]])
    for a in [-.93,-.52,0,.52,.93]:
        trim.stud(bn,(rad*sin(a),y+.034,.034+depth*cos(a)+.003),.006,gold)
for side,sg in [('Left',1),('Right',-1)]:
    arm=side+"Arm"
    # Shoulder lames move as rigid pieces instead of stretching with the cloth.
    for j in range(2):
        x=sg*(.266-.026*j)
        y=1.373+j*.080
        radius=.114+j*.023
        plate.band(arm,tint(iron,1.18+.2*j),[(x,y+h,.016,radius*w,radius*w*1.18) for h,w in [(0,.88),(.008,1),(.05,.98),(.10,.84),(.14,.51),(.16,.05)]])
        trim.band(arm,tint(gold,.78),[(x,y+h,.016,radius*w,radius*w*1.18) for h,w in [(.008,.99),(.013,1.02),(.021,.99)]])
        for t in [-1.6,-.78,0,.78,1.6]:
            trim.stud(arm,(x+radius*sin(t),y+.038,.016+radius*1.17*cos(t)),.0063,gold)
    path=[(.133*sg,1.552,.136),(.138*sg,1.475,.17),(.086*sg,1.427,.195),(.02*sg,1.414,.212)]
    cloth.cord('Spine',hide,path,[.024,.027,.023,.016],8)
    trim.cord('Spine',gold,[(x,y,z+.023)for x,y,z in path],[.003]*4)
    for p in path[1:]: trim.stud('Spine',(p[0],p[1],p[2]+.022),.006,gold)
    # Structured boot uppers, hem and soles.
    foot=local(rig.data.bones[side+'Foot'].head_local)
    x=foot.x
    def welt(color,levels):
        last=None
        for height,center,width,depth in levels:
            toe=[]
            for j in range(32):
                a=2*pi*j/32
                # Rounded toe box with an inset heel and a slightly raised tip.
                def rounded(w): return math.copysign(abs(w)**.72,w)
                z=center+depth*rounded(cos(a))
                toe.append((x+width*rounded(sin(a))*(1+.10*cos(a)),height+.006*max(0.,(z-.16)/.076)**2,z))
            last=cloth.ring(toe,side+"Foot",color,last)
    welt((.039,.023,.014),[(-.006,.077,.001,.001),(-.004,.077,.071,.153),
                           (.008,.077,.076,.158),(.021,.077,.076,.158),(.024,.077,.071,.155)])
    welt((.14,.075,.044),[(.019,.077,.069,.154),(.03,.077,.073,.154),(.050,.077,.070,.153),
                          (.066,.075,.069,.143),(.085,.033,.063,.098),(.116,.015,.063,.078),
                          (.154,.009,.067,.074),(.157,.009,.057,.064)])
    for j in range(3):
        cloth.cord(side+'Foot',(.032,.018,.008),
                   [(x+.049*k/3,.083+.012*j-.016*(k/3)**2,.125-.018*j) for k in range(-3,4)],[.003]*7)
    for h in [.14,.18,.382]:
        leg=side+'Leg'
        lo=local(rig.data.bones[leg].head_local)
        cent=foot.lerp(lo,max(0,min(1,(h-foot.y)/(lo.y-foot.y))))
        rr=.074 if h>.21 else .064
        cloth.band(leg,tint(hide,.78),[(cent.x,h+y,cent.z,rr*w,rr*1.16*w) for y,w in [(-.019,.93),(-.015,1.1),(.012,1.1),(.017,.94)]])
# Belt, central decorated brooch and hanging buckle.
cloth.band('Hips',hide,[(0,y,.04,w,d) for y,w,d in [(1.064,.188,.141),(1.075,.209,.159),(1.149,.211,.16),(1.161,.196,.145)]])
for i in range(18):
    t=i*2*pi/18
    trim.stud('Hips',(.209*sin(t),1.112,.04+.158*cos(t)),.009,gold)
for bone,y,z,r in [('Spine',1.414,.222,.045),('Hips',1.111,.211,.039)]:
    for rd,f in [(r,1.),(r*.72,.55)]:
        trim.cord(bone,tint(gold,f),[(rd*sin(i*pi/12),y+rd*cos(i*pi/12),z)for i in range(25)],[.0058]*25,6)
    trim.stud(bone,(0,y,z),r*.37,gold)
    plate.stud(bone,(0,y,z+.011),r*.21,(.018,.14,.18))
# Lush sculpted wolf-pelt capelet: textured dark hide under-backing + 1,120 fine downward-draping silver-tipped tufts!
cloth.band('Spine',(.042,.032,.024),[(0,1.455,.012,.222,.162),(0,1.532,.014,.276,.170),(0,1.596,.014,.198,.140),(0,1.612,.012,.110,.104)])
for i in range(1120):
    a=i*2.39996
    t=rng.random()
    dx,dz=sin(a),cos(a)
    front_drop = .018 * max(0., dz - .25)
    start=V((dx*(.124+.086*t),1.630-.034*t-front_drop,.014+dz*(.112+.042*t)))
    v=V((dx*(.066+.056*t),-.082-.092*t-rng.uniform(-.018,.024),dz*(.052+.024*t)))
    c=tint(rng.choice([(.068,.058,.045),(.048,.038,.030),(.115,.098,.076)]),rng.uniform(.60,1.08))
    fur.ribbon('Spine',c,[start,start+v*.38+V((.018*dx,.006,.018*dz)),start+v*.76+V((.020*dx+.008*sin(a*54),-.004,.018*dz)),start+v],[.0052,.0086,.0058,.0008],4)
# Full layered Nord beard with fine wavy locks + fuller seamless moustache (ZERO solid band clipping!).
for sign in [-1,1]:
    for i in range(230):
        t=(i+rng.random())/230
        x=.078*t
        f=.156-.057*t*t
        h=1.682+.063*t**2.4+rng.uniform(-.006,.008)
        start=V((sign*x,h,f-.003))
        end=V((sign*x*.76,1.594+.072*t**1.7+rng.uniform(-.007,.007),.153-.050*t*t+rng.uniform(-.006,.006)))
        color=tint(walnut,rng.uniform(.60,1.38)) if i%12 else (.064,.042,.030)
        locks.ribbon('Head',color,[start,start.lerp(end,.33)+V((.004*sign,-.002,.011)),start.lerp(end,.72)+V((.004*sign,0,.008)),end],[.0032,.0050,.0036,.0006])
    for i in range(38):
        a=i/38
        locks.ribbon('Head',tint(walnut,rng.uniform(.46,1.65)),[(.0002*sign,1.718+.005*a,.164),(.0003*sign+.016*sign*a,1.711+.002*a,.1675),((.001+.028*a)*sign,1.705-.005*a,.1655),((.002+.044*a)*sign,1.698-.024*a*a+rng.uniform(-.002,.002),.160-.009*a)],[.0028,.0040,.0038,.0010],4)

# Curved leather panels with tooled hems and edge piping.
for sign in (-1,1):
    for i in range(6):
        a=sign*(.107+.214*i)
        color=tint((.151,.078,.045),1.04-.095*(i%2))
        drop=.765+.070*abs(a)
        def panel(t,w):
            u=a+sign*.102*w
            return ((.209+.061*t)*sin(u),1.086-(1.086-drop)*t+.014*t*w*w,
                    .034+(.171+.059*t)*cos(u)+.006*(1-w*w))
        start=len(cloth.v)
        for j,t in enumerate((0,.25,.57,.84,1.)):
            for k in range(5):
                w=k/2-1
                cloth.v.append(world(panel(t,w)))
                cloth.b.append('Hips')
                cloth.c.append((*tint(color,1-.41*abs(w)**4),1))
                cloth.coords.append((k*.067,t))
                n=start+j*5+k
                if j and k: cloth.f.append((n-6,n-5,n,n-1))
        for t in [.93,.96]:
            trim.cord("Hips",tint(gold,.78),[panel(t,w/4) for w in range(-4,5)],[.0018]*9)
        for t in [.18,.88]:
            trim.stud("Hips",panel(t,0),.0055,gold)
for batch in (plate,trim,cloth,fur,locks): batch.finish()
# Attach matching 3P conformal Fingerless 2K Stitched Leather Battle-Gloves on Vanguard's real MPFB2 hands!
sys.dont_write_bytecode=True
if str(here) not in sys.path: sys.path.insert(0,str(here))
from gloves3p import add_3p_battle_gloves
add_3p_battle_gloves(rig, bpy.data.objects["Nord_Body"])
# Eyelids use a morph channel, independent of the head-bone track.
skin=bpy.data.objects["Nord_Body"]
if skin.data.shape_keys is None:
    skin.shape_key_add(name="Basis")
blink=skin.shape_key_add(name="Blink",from_mix=False)
for v in blink.data:
    x,y,z=v.co
    dx=(abs(x)-.031)/.017
    if abs(dx)>=1 or y>-.141 or abs(z-1.768)>.013:continue
    w=(1-dx**4)*min(1.,(-y-.141)/.007)
    if z>1.7675:
        lift=-.0074*min(1.,(1.780-z)/.007)
    else:
        lift=.0028*min(1.,(z-1.755)/.007)
    v.co.z+=lift*w
    v.co.y-=.0016*w

# Existing 52-bone rig, marker empties are created in the portable glTF pass.
bpy.ops.object.select_all(action='DESELECT')
for ob in [rig]+[obj for obj in bpy.data.objects if obj.parent==rig and obj.type=='MESH']:
    ob.select_set(True)
bpy.context.view_layer.objects.active=rig
bpy.ops.wm.save_as_mainfile(filepath=str(stage/'nord_master52.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(stage/'atelier.glb'),export_format='GLB',
    use_selection=True,export_skins=True,export_animations=False,export_morph=True,
    export_tangents=True,export_normals=True,export_texcoords=True,export_materials='EXPORT')
sys.dont_write_bytecode=True
sys.path.insert(0,str(here))
from motion import build
build(here,stage)

