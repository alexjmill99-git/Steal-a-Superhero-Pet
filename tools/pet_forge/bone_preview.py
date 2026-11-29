import bpy,sys,colorsys
from mathutils import Vector
import numpy as np
glb,out=sys.argv[-2],sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=glb)
s=bpy.context.scene; objs=[o for o in s.objects if o.type=="MESH"]
bones=sorted({o.name.split("__")[0] for o in objs})
for o in objs:
    i=bones.index(o.name.split("__")[0]); o.color=(*colorsys.hsv_to_rgb(i/len(bones),0.7,0.9),1)
s.render.engine="BLENDER_WORKBENCH"; s.display.shading.color_type="OBJECT"; s.display.shading.light="STUDIO"
s.render.resolution_x=900; s.render.resolution_y=600; s.render.film_transparent=True
cam=bpy.data.objects.new("c",bpy.data.cameras.new("c")); s.collection.objects.link(cam); s.camera=cam; cam.data.type="ORTHO"
v=np.array([list(o.matrix_world@x.co) for o in objs for x in o.data.vertices]); c=(v.min(0)+v.max(0))/2; span=float((v.max(0)-v.min(0)).max())*1.1
cam.data.ortho_scale=span; d=Vector((0,1,0)); cam.location=Vector(c.tolist())+d*span*3; cam.rotation_euler=(-d).to_track_quat("-Z","Y").to_euler()
s.render.filepath=out; bpy.ops.render.render(write_still=True); print("BONES",bones)
