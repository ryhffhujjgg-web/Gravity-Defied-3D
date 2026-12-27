import bpy
import math
import sys
from mathutils import Vector

# Free, procedural motocross asset generator for Gravity Defied 3D.
# Coordinates: +X forward, +Z up. No external assets or paid services.

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out = args[args.index("--output") + 1] if "--output" in args else "motorcycle-rider.glb"

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for block in bpy.data.materials:
    bpy.data.materials.remove(block)

def mat(name, color, metallic=0.0, rough=0.45):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1)
    m.use_nodes = True
    p = m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Metallic"].default_value = metallic
    p.inputs["Roughness"].default_value = rough
    return m

RED = mat("Racing red enamel", (0.72, 0.018, 0.028), .48, .25)
WHITE = mat("Pearl white plastics", (.86, .9, .88), .22, .28)
BLACK = mat("Matte graphite", (.018, .026, .032), .18, .38)
RUBBER = mat("Tire rubber", (.012, .014, .016), 0, .86)
METAL = mat("Brushed aluminum", (.42, .48, .5), .82, .24)
GOLD = mat("Anodized suspension", (.72, .39, .055), .72, .23)
SUIT = mat("Rider dark racing suit", (.035, .075, .095), .12, .48)
SUIT_RED = mat("Rider red armor", (.55, .018, .025), .25, .3)
HELMET = mat("Helmet pearl white", (.88, .9, .86), .28, .2)
VISOR = mat("Smoked visor", (.012, .035, .045), .72, .12)
ACCENT = mat("Safety accents", (.95, .53, .035), .18, .3)

def finish(obj, material, name):
    obj.name = name
    if material: obj.data.materials.append(material)
    if obj.type == "MESH":
        for p in obj.data.polygons: p.use_smooth = True
    obj["asset_role"] = name
    return obj

def uv(name, loc, scale, material, seg=24, rings=12):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, location=loc)
    o = bpy.context.object
    o.scale = scale
    return finish(o, material, name)

def cube(name, loc, scale, material, bevel=.04):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o=bpy.context.object; o.name=name; o.dimensions=scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        mod=o.modifiers.new("Machined edge radii","BEVEL"); mod.width=bevel; mod.segments=3
        o.modifiers.new("Weighted corner normals","WEIGHTED_NORMAL")
    return finish(o,material,name)

def cyl_between(name, a, b, radius, material, vertices=16, r2=None):
    a,b=Vector(a),Vector(b); d=b-a
    mid=(a+b)*.5
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius, radius2=radius if r2 is None else r2, depth=d.length, location=mid)
    o=bpy.context.object; o.rotation_mode="QUATERNION"; o.rotation_quaternion=d.to_track_quat("Z","Y")
    return finish(o,material,name)

def torus(name, loc, major, minor, material, rotate=True):
    bpy.ops.mesh.primitive_torus_add(major_segments=48, minor_segments=12, major_radius=major, minor_radius=minor, location=loc)
    o=bpy.context.object
    if rotate: o.rotation_euler[0]=math.pi/2
    return finish(o,material,name)

# Wheels: independently named groups for runtime animation.
wheels=[]
for label,x in (("rear",-.78),("front",.82)):
    bpy.ops.object.empty_add(type="PLAIN_AXES", location=(x,0,.49))
    pivot=bpy.context.object; pivot.name=f"wheel_{label}"; pivot.empty_display_size=.12
    wheels.append(pivot)
    tire=torus(f"{label} tire", (x,0,.49), .405,.105,RUBBER)
    rim=torus(f"{label} alloy rim", (x,0,.49), .305,.025,METAL)
    for obj in (tire,rim): obj.parent=pivot; obj.matrix_parent_inverse=pivot.matrix_world.inverted()
    # hub and paired brake discs
    hub=uv(f"{label} hub",(x,0,.49),(.095,.12,.095),METAL)
    hub.parent=pivot; hub.matrix_parent_inverse=pivot.matrix_world.inverted()
    for side in (-1,1):
        disc=torus(f"{label} brake rotor",(x,side*.075,.49),.215,.012,METAL)
        disc.parent=pivot; disc.matrix_parent_inverse=pivot.matrix_world.inverted()
        for i in range(12):
            ang=2*math.pi*i/12
            spoke=cyl_between(f"{label} spoke",(x,side*.012,.49),(x+math.cos(ang)*.29,side*.012,.49+math.sin(ang)*.29),.008,METAL,8)
            spoke.parent=pivot; spoke.matrix_parent_inverse=pivot.matrix_world.inverted()
    # chunky tread blocks around tire circumference
    for i in range(32):
        ang=2*math.pi*i/32
        block=cube(f"{label} tread",(x+math.cos(ang)*.505,0,.49+math.sin(ang)*.505),(.095,.19,.055),RUBBER,.012)
        block.rotation_euler[1]=-ang
        block.parent=pivot; block.matrix_parent_inverse=pivot.matrix_world.inverted()

# Main frame, swingarm, engine and drivetrain.
cyl_between("Upper frame rail",(-.56,0,.78),(.42,0,.91),.045,RED)
cyl_between("Lower frame rail",(-.48,0,.55),(.38,0,.58),.05,RED)
cyl_between("Seat subframe",(-.52,0,.82),(-.98,0,1.02),.035,METAL)
cyl_between("Front down tube",(.38,0,.88),(.02,0,.5),.05,RED)
cyl_between("Rear swingarm left",(-.48,-.13,.53),(-.78,-.13,.49),.055,METAL)
cyl_between("Rear swingarm right",(-.48,.13,.53),(-.78,.13,.49),.055,METAL)
cube("Engine crankcase",(-.04,0,.64),(.48,.43,.38),METAL,.09)
cube("Cylinder block",(.12,0,.91),(.28,.34,.32),BLACK,.055)
for i in range(7):
    cube("Engine cooling fin",(.12,0,.79+i*.035),(.34,.38,.018),METAL,.008)
uv("Clutch cover",(-.12,-.225,.62),(.16,.035,.15),METAL)
uv("Magneto cover",(-.12,.225,.62),(.14,.035,.13),METAL)
# Tank, seat, side panels and fenders.
uv("Fuel tank",(.18,0,1.08),(.43,.29,.25),RED)
cube("Tank top white number panel",(.26,0,1.285),(.42,.32,.035),WHITE,.045)
uv("Long motocross seat",(-.48,0,1.12),(.48,.22,.105),BLACK)
for s in (-1,1):
    cube("Rear number plate",(-.57,s*.205,.94),(.43,.035,.24),WHITE,.045)
    cube("Red side shroud",(.18,s*.24,.98),(.43,.035,.2),RED,.04)
    cyl_between("Foot peg",(-.22,s*.28,.48),(-.22,s*.42,.48),.035,METAL)
# Front and rear fenders as tapered curved-looking panels.
uv("Front fender",(.96,0,1.02),(.58,.19,.055),RED)
uv("Rear fender",(-1.0,0,1.1),(.48,.18,.055),WHITE)
# Front fork and triple clamps.
for s in (-1,1):
    cyl_between("Fork lower gold",(.9,s*.14,.55),(.55,s*.14,1.35),.055,GOLD,vertices=24,r2=.045)
    cyl_between("Fork upper stanchion",(.55,s*.14,1.12),(.48,s*.14,1.48),.035,METAL)
    cyl_between("Handlebar grip",(.43,s*.12,1.47),(.43,s*.36,1.47),.035,BLACK)
cyl_between("Handlebar",(.43,-.38,1.47),(.43,.38,1.47),.025,METAL)
cube("Front number plate",(.52,0,1.39),(.23,.32,.28),WHITE,.065)
# Rear shock and exhaust.
cyl_between("Rear monoshock",(-.45,0,.57),(-.18,0,1.02),.055,GOLD)
cyl_between("Exhaust header",(.02,-.2,.65),(-.35,-.2,.78),.045,METAL)
cyl_between("Muffler",(-.35,-.2,.78),(-.84,-.2,.94),.075,METAL,24,.055)
# Chain and sprockets, visible on near side.
torus("Rear sprocket",(-.78,-.145,.49),.17,.018,GOLD)
torus("Front sprocket",(-.2,-.145,.58),.09,.014,GOLD)
cyl_between("Chain upper run",(-.78,-.15,.66),(-.2,-.15,.67),.018,BLACK,10)
cyl_between("Chain lower run",(-.78,-.15,.32),(-.2,-.15,.49),.018,BLACK,10)

# Seated rider, assembled from distinct rigid parts as a first rig-ready asset.
# Pelvis, forward-leaning torso, armor, helmet and limbs.
uv("Rider pelvis",(-.36,0,1.28),(.23,.22,.19),SUIT)
torso=uv("Rider torso",(-.02,0,1.55),(.24,.25,.38),SUIT)
torso.rotation_euler[1]=-.38
uv("Chest protector",(.02,-.012,1.62),(.245,.255,.22),SUIT_RED)
uv("Back protector",(-.17,.0,1.55),(.12,.22,.27),BLACK)
# Neck and helmet
cyl_between("Rider neck",(.12,0,1.76),(.2,0,1.88),.09,SUIT)
helmet=uv("Full face motocross helmet",(.27,0,2.02),(.235,.205,.25),HELMET)
uv("Helmet peak",(.45,0,2.05),(.22,.22,.055),WHITE)
uv("Dark helmet visor",(.43,-.005,2.0),(.09,.185,.105),VISOR)
# Arms reaching handlebar, both sides.
for s in (-1,1):
    shoulder=(.04,s*.22,1.68); elbow=(.28,s*.29,1.49); wrist=(.43,s*.34,1.46)
    uv("Shoulder armor",shoulder,(.14,.13,.16),SUIT_RED)
    cyl_between("Upper arm",shoulder,elbow,.085,SUIT)
    uv("Elbow guard",elbow,(.095,.09,.095),ACCENT)
    cyl_between("Forearm",elbow,wrist,.075,SUIT_RED)
    uv("Glove",(.44,s*.35,1.45),(.11,.085,.075),BLACK)
# Bent legs, knees tucked to bike, boots on pegs.
for s in (-1,1):
    hip=(-.38,s*.16,1.28); knee=(-.02,s*.25,.99); ankle=(-.32,s*.3,.56)
    cyl_between("Thigh armor",hip,knee,.115,SUIT)
    uv("Knee guard",knee,(.13,.12,.13),SUIT_RED)
    cyl_between("Shin boot",knee,ankle,.095,BLACK)
    uv("Motocross boot",(-.23,s*.32,.52),(.22,.12,.12),BLACK)
    cube("Boot buckle",(-.2,s*.445,.54),(.09,.025,.035),METAL,.008)

# Add a simple armature with named bones to support future animation retargeting.
bpy.ops.object.armature_add(enter_editmode=True, location=(0,0,0))
rig=bpy.context.object; rig.name="Rider_Armature"
arm=rig.data; arm.name="Rider_Skeleton"
root=arm.edit_bones[0]; root.name="root"; root.head=(0,0,.5); root.tail=(0,0,1.0)
for name,head,tail,parent in [
    ("pelvis",(-.36,0,1.25),(-.12,0,1.48),"root"),
    ("spine",(-.12,0,1.48),(.08,0,1.72),"pelvis"),
    ("head",(.08,0,1.72),(.27,0,2.05),"spine"),
    ("upper_arm.L",(.04,.22,1.68),(.28,.29,1.49),"spine"),
    ("upper_arm.R",(.04,-.22,1.68),(.28,-.29,1.49),"spine"),
    ("thigh.L",(-.38,.16,1.28),(-.02,.25,.99),"pelvis"),
    ("thigh.R",(-.38,-.16,1.28),(-.02,-.25,.99),"pelvis"),
]:
    bone=arm.edit_bones.new(name); bone.head=head; bone.tail=tail; bone.parent=arm.edit_bones.get(parent)
bpy.ops.object.mode_set(mode="OBJECT")
rig.show_in_front=True
# Keep the armature as a clean skeleton reference; rigid pieces remain separate for later weighting.

# Apply transforms and export all visible meshes plus skeleton.
bpy.ops.object.select_all(action="DESELECT")
for obj in bpy.context.scene.objects:
    if obj.type in {"MESH","EMPTY","ARMATURE"}:
        obj.select_set(True)
bpy.context.view_layer.objects.active=rig
bpy.ops.export_scene.gltf(
    filepath=out, export_format="GLB", use_selection=True,
    export_apply=True, export_yup=True, export_texcoords=True,
    export_normals=True, export_materials="EXPORT", export_cameras=False,
    export_lights=False
)
print("EXPORTED_GLTF:", out)
