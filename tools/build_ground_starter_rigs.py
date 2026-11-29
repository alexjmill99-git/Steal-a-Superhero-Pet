"""Rig the two authored quadruped sculpts and export their vertex-painted skins.

blender -b --python-exit-code 1 --python tools/build_ground_starter_rigs.py
Coordinates in the sculpt library are studs, Z up and -Y forward.
"""
import math
import sys
from pathlib import Path
import bpy
from mathutils import Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import blender_hub_assets as art

OUT = Path(__file__).resolve().parents[1] / "world/art/Starters"
LIMBS = ("Curved foreleg", "Broad paddle paw", "Ivory foreclaw", "Tapered leg", "Fetlock", "Split hoof")
BODY = ("Boxy indigo fleece", "Fleece lock", "Almond body", "Soft belly", "Embossed copper scute", "Upturned tail")

def axes(p):
    return Vector((-p[0], -p[1], p[2]))

def coil(i):
    a = math.radians(-48 + 306*i/22)
    r = 0.84 - 0.31*i/22
    return (r*math.cos(a), 1.36+0.26*i/22, 1.59+r*math.sin(a))

def build(name, pangolin):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    (art.pangolin if pangolin else art.ram)()
    parts = list(bpy.context.scene.objects)
    joints = {"Body": (None,(0,0,1.05)), "Head": ("Body",(0,-0.83,1.28) if pangolin else (0,-0.47,1.87))}
    for end, y in (("Front",-0.65),("Hind",0.70)):
        for side, x in (("L",-0.65),("R",0.65)):
            joints[end+side] = ("Body",(x,y,1.0))
    if pangolin:
        joints.update(TailBase=("Body",(0,0.86,0.94)),TailArc=("TailBase",coil(6)),TailTip=("TailArc",coil(14)))
    arm = bpy.data.armatures.new(name)
    rig = bpy.data.objects.new(name,arm)
    bpy.context.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for joint,(parent,pos) in joints.items():
        b = arm.edit_bones.new(joint)
        b.head = axes(pos)
        b.tail = b.head + Vector((0,0,0.16))
        if parent:
            b.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    verts, faces, paint, normals, weights = [], [], [], [], {}
    for obj in parts:
        obj = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
        mesh = obj.to_mesh()
        coords = [obj.matrix_world @ v.co for v in mesh.vertices]
        center = sum(coords, Vector()) / len(coords)
        joint = "Head"
        if obj.name.startswith(LIMBS):
            # Hind claws reach forward, but remain behind the front legs.
            joint = ("Front" if center.y < 0 else "Hind")+("L" if center.x < 0 else "R")
        elif obj.name.startswith(BODY):
            joint = "Body"
        elif obj.name.startswith("Spring tip"):
            joint = "TailTip"
        offset = len(verts)
        for i, pos in enumerate(coords):
            influences = [(joint,1.0)]
            if obj.name.startswith(("Open spring tail","Warm tail pinstripe")):
                ring = i//9-3 if obj.name.startswith("Open") else i//6
                a = min(1,max(0,(ring-4)/4))
                b = min(1,max(0,(ring-12)/4))
                influences = [("TailBase",1-a),("TailArc",a-b),("TailTip",b)]
            verts.append(axes(pos))
            for bone, weight in influences:
                if weight:
                    weights.setdefault(bone,[]).append((offset+i,weight))
        for face in mesh.polygons:
            faces.append(tuple(offset+i for i in face.vertices))
            paint.append(mesh.materials[face.material_index].diffuse_color[:])
            normals.append(face.use_smooth)
        obj.to_mesh_clear()
    for obj in parts:
        bpy.data.objects.remove(obj,do_unlink=True)
    skin = bpy.data.meshes.new(name+"Skin")
    skin.from_pydata(verts,[],faces)
    skin.update()
    obj = bpy.data.objects.new(name+"Skin",skin)
    bpy.context.collection.objects.link(obj)
    obj.parent = rig
    obj.modifiers.new("Skeleton","ARMATURE").object = rig
    colors = skin.color_attributes.new(name="Pigment",type="BYTE_COLOR",domain="CORNER")
    for face, color, smooth in zip(skin.polygons,paint,normals):
        face.use_smooth = smooth
        for loop in face.loop_indices:
            colors.data[loop].color = color
    mat = bpy.data.materials.new("Pigment")
    mat.use_nodes = True
    node = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    node.layer_name = "Pigment"
    mat.node_tree.links.new(node.outputs["Color"],mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"])
    skin.materials.append(mat)
    for bone, weighted in weights.items():
        group = obj.vertex_groups.new(name=bone)
        for i, weight in weighted:
            group.add([i],weight,"REPLACE")
    skin.calc_loop_triangles()
    print(name, len(skin.loop_triangles),"triangles",len(joints),"bones")
    OUT.mkdir(exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=str(OUT/(name+".glb")),export_format="GLB",export_all_vertex_colors=True)

build("Springback",True)
build("Prismhorn",False)

