"""Turn convert_rig's game-rig GLB into the stud-scale GLB that is uploaded for the cloud rig.

blender -b -P tools/pet_forge/batch/studs_glb.py -- <settings.json> [game-rig.glb] [out.glb]

convert_rig exports <Name>-game-rig.glb in Blender source units with the front along
settings rig.blender_front. Roblox imports an uploaded GLB at Blender scale and facing -Z
from -Y, so this scales by rig.studs_per_unit and turns the front to -Y, which makes the
skinned bind pose match the stud-space bones (S07, S28 and S53 cloud builds, 29 Nov 2026).
Defaults: <work>/tripo-rig/<Name>-game-rig.glb -> <Name>-game-rig-studs.glb next to it.
"""
import bpy, sys, json, math
from pathlib import Path
from mathutils import Matrix

a = sys.argv[sys.argv.index("--") + 1:]
S = json.loads(Path(a[0]).read_text(encoding="utf-8"))
R = S["rig"]
src = Path(a[1]) if len(a) > 1 else Path(S["work"]) / "tripo-rig" / f"{S['name']}-game-rig.glb"
dst = Path(a[2]) if len(a) > 2 else src.with_name(f"{S['name']}-game-rig-studs.glb")
turn = {"+X": -90, "-X": 90, "+Y": 180, "-Y": 0}[R.get("blender_front", "+X")]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(src))
objs = list(bpy.context.scene.objects)
M = Matrix.Rotation(math.radians(turn), 4, "Z") @ Matrix.Scale(R["studs_per_unit"], 4)
for o in [o for o in objs if o.parent is None]:
    o.matrix_world = M @ o.matrix_world
bpy.context.view_layer.update()
for o in objs:
    o.select_set(True)
arm = next(o for o in objs if o.type == "ARMATURE")
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
mesh = next(o for o in objs if o.type == "MESH")
zs = [(mesh.matrix_world @ v.co).z for v in mesh.data.vertices]
bpy.ops.export_scene.gltf(filepath=str(dst), export_format="GLB")
print("STUDS_GLB", dst, "bones", len(arm.data.bones), "height", round(max(zs) - min(zs), 3), "turn", turn)
