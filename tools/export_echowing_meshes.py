"""Export each audition rig as one vertex-painted, skinned GLB with its three clips.

Run with Blender --background --python tools/export_echowing_meshes.py.
"""
import math
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0,str(Path(__file__).resolve().parent))
sys.dont_write_bytecode = True
import build_echowing_rigs as art


# Convert the Studio coordinate basis to Blender with a proper rotation.
BASIS = np.array([[1,0,0],[0,0,-1],[0,1,0]])
original_rig = art.Rig


class MeshRig(original_rig):
    def __init__(self,*args):
        super().__init__(*args)
        self.vertices, self.faces, self.colors, self.weights, self.smooth = [], [], [], {}, []
        self.sockets = []
        MeshRig.current = self

    def primitive(self,bone,vertices,faces,color,smooth=False,closed=True):
        start=len(self.vertices)
        vertices=np.array(vertices)
        center=np.mean(vertices,axis=0)
        self.vertices.extend(vertices @ BASIS.T)
        self.weights.setdefault(bone,[]).extend(range(start,start+len(vertices)))
        for face in faces:
            pts=vertices[list(face)]
            if closed and np.cross(pts[1]-pts[0],pts[2]-pts[0]) @ (pts[0]-center)<0:
                face=tuple(reversed(face))
            self.faces.append(tuple(start+i for i in face))
            self.colors.append(color)
            self.smooth.append(smooth and len(face)<=4)

    def shape(self,bone,name,pos,size,color,rot=art.I,shape="Ball",material=272):
        vertices,faces=[],[]
        if shape=="Ball":
            sides=20 if max(size)>.45 else 12
            rows=10 if sides==20 else 6
            vertices=[(0,-.5,0)]
            for j in range(1,rows):
                lat=math.pi*j/rows
                for i in range(sides):
                    a=math.tau*i/sides
                    vertices.append((.5*math.sin(lat)*math.cos(a),-.5*math.cos(lat),.5*math.sin(lat)*math.sin(a)))
            top=len(vertices)
            vertices.append((0,.5,0))
            for i in range(sides):
                n=(i+1)%sides
                faces.extend([(0,1+i,1+n),(top,top-sides+n,top-sides+i)])
                for j in range(rows-2):
                    off=1+j*sides
                    faces.append((off+i,off+n,off+n+sides,off+i+sides))
        elif shape=="Cylinder":
            sides=8
            for end in (-.5,.5):
                for i in range(sides):
                    a=math.tau*i/sides
                    vertices.append((end,.5*math.sin(a),.5*math.cos(a)))
            for i in range(sides):
                n=(i+1)%sides
                faces.append((i,n,n+sides,i+sides))
            faces.extend([tuple(range(sides)),tuple(range(sides,2*sides))])
        else:
            raise ValueError(shape)
        self.primitive(bone,(np.array(vertices)*size) @ rot.T+pos,faces,color,True)

    def tris(self,bone,name,a,b,c,color,thickness=.024,material=272):
        # A thin, closed triangular prism replaces the two native Studio wedges.
        pts=np.array([a,b,c])
        normal=art.unit(np.cross(pts[1]-pts[0],pts[2]-pts[0]))*thickness/2
        self.primitive(bone,np.concatenate((pts+normal,pts-normal)),[
            (0,1,2),(3,4,5),(0,1,4,3),(1,2,5,4),(2,0,3,5)],color)

    def socket(self,name,bone,position):
        self.sockets.append((name,bone,position))


def linear_color(hex_code):
    rgb=[int(hex_code[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4 for c in rgb)+(1,)


def export(k):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    xml=art.build_rig(ET.Element("roblox"),k)
    rig=MeshRig.current
    name=art.STYLES[k]
    arm=bpy.data.armatures.new(name)
    skeleton=bpy.data.objects.new(name,arm)
    bpy.context.collection.objects.link(skeleton)
    bpy.context.view_layer.objects.active=skeleton
    bpy.ops.object.mode_set(mode="EDIT")
    for joint,(_,pivot,parent) in rig.bones.items():
        b=arm.edit_bones.new(joint)
        b.head=BASIS @ pivot
        b.tail=b.head+Vector((0,.12,0))
        if parent: b.parent=arm.edit_bones[parent]
    for socket,parent,position in rig.sockets:
        b=arm.edit_bones.new(socket)
        b.head=BASIS @ position
        b.tail=b.head+Vector((0,.06,0))
        b.parent=arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh=bpy.data.meshes.new(name+" surface")
    mesh.from_pydata(rig.vertices,[],rig.faces)
    mesh.update()
    obj=bpy.data.objects.new(name+" skin",mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent=skeleton
    mod=obj.modifiers.new("Skin","ARMATURE")
    mod.object=skeleton
    for bone,indices in rig.weights.items():
        obj.vertex_groups.new(name=bone).add(indices,1,"REPLACE")
    palette={color:linear_color(color) for color in set(rig.colors)}
    paint=mesh.color_attributes.new(name="Pigment",type="BYTE_COLOR",domain="CORNER")
    for poly,color,smooth in zip(mesh.polygons,rig.colors,rig.smooth):
        poly.use_smooth=smooth
        for idx in poly.loop_indices: paint.data[idx].color=palette[color]
    mat=bpy.data.materials.new("Pigment")
    mat.use_nodes=True
    shader=mat.node_tree.nodes.get("Principled BSDF")
    vertex=mat.node_tree.nodes.new("ShaderNodeVertexColor")
    vertex.layer_name="Pigment"
    mat.node_tree.links.new(vertex.outputs["Color"],shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value=(.76,.51,.32)[k]
    shader.inputs["Metallic"].default_value=(.0,.05,.22)[k]
    mesh.materials.append(mat)
    bpy.context.scene.render.fps=60
    anim=skeleton.animation_data_create()
    for clip in xml.findall(".//Item[@class='KeyframeSequence']"):
        clip_name=clip.findtext("Properties/string")
        action=bpy.data.actions.new(clip_name)
        anim.action=action
        previous={}
        for key in clip.findall("Item[@class='Keyframe']"):
            frame=round(60*float(key.findtext("Properties/float")))+1
            for pose in key.findall(".//Item[@class='Pose']"):
                joint=pose.findtext("Properties/string")
                cf=pose.find("Properties/CoordinateFrame")
                pos=np.array([float(cf.findtext(axis)) for axis in "XYZ"])
                rot=np.array([[float(cf.findtext(f"R{i}{j}")) for j in range(3)] for i in range(3)])
                bone=skeleton.pose.bones[joint]
                bone.location=BASIS @ pos
                q=Matrix(BASIS @ rot @ BASIS.T).to_quaternion()
                if joint in previous: q.make_compatible(previous[joint])
                previous[joint]=q.copy()
                bone.rotation_quaternion=q
                for channel in ("location","rotation_quaternion"): bone.keyframe_insert(channel,frame=frame,group=joint)
        anim.action=None
        track=anim.nla_tracks.new()
        track.name=clip_name
        track.strips.new(clip_name,1,action)
        track.mute=True
    for bone in skeleton.pose.bones: bone.matrix_basis=Matrix.Identity(4)
    skeleton.scale=(.28,)*3  # glTF uses metres; one Roblox stud is 0.28 m.
    bpy.ops.export_scene.gltf(filepath=str(art.OUT/(name.replace(" ","")+".glb")),
        export_format="GLB",export_animation_mode="NLA_TRACKS",export_frame_range=False,
        export_def_bones=False,export_all_vertex_colors=True,export_yup=True)


art.Rig=MeshRig
for style in range(len(art.STYLES)): export(style)
