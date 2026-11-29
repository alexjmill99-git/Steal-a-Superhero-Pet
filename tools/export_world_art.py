"""Blender background export: individual textured FBXs and editable asset libraries."""

import argparse
import hashlib
import importlib
import json
import math
from pathlib import Path
import shutil
import struct
import sys
import zlib

import bpy
import numpy as np
from mathutils import Vector

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
ART = ROOT / "world/art"
FAMILIES = {"HubPaint": "blender_hub_assets", "BiomePaint": "blender_field_assets",
            "CourtPaint": "blender_court_assets", "EncounterPaint": "blender_encounter_assets",
            "MarketPaint": "blender_market_assets", "LodgePaint": "blender_lodge_assets",
            "BlockTerrain": "blender_block_terrain", "StrengthTraining": "blender_training_assets",
            "BlockGates": "blender_block_gates", "BlockShops": "blender_block_shops",
            # World 1 zones 5-10: one painted family per late zone (tools/world_zones).
            "CinderPaint": "blender_cinder_assets", "ReclaimPaint": "blender_reclaim_assets",
            "ConductorPaint": "blender_conductor_assets", "BulwarkPaint": "blender_bulwark_assets",
            "MeridianPaint": "blender_meridian_assets", "SealPaint": "blender_seal_assets"}


def finish_type(asset, obj, mat):
    word = (obj + " " + mat).lower()
    if asset.endswith(("Ridge", "Talus")):
        return "brickface"
    if any(w in word for w in ("wood", "bark", "trunk", "plank", "oak", "timber", "stave")):
        return "wood"
    if any(w in word for w in ("fabric", "cloth", "canvas", "coat", "awning", "mantle", "wrap", "rope")):
        return "weave"
    if any(w in word for w in ("brass", "gold", "metal", "iron", "dial", "rivet", "bronz", "steel", "strap")):
        return "metal"
    if any(w in word for w in ("fur", "wool", "feather", "ear", "haunch", "cheek", "scale")):
        return "fur"
    if any(w in word for w in ("stone", "rock", "talus", "shelf", "crag", "bluff", "stratum")) or "Ridge" in asset:
        return "stone"
    if any(w in word for w in ("leaf", "needle", "canopy", "crown", "frond", "snow")):
        return "foliage"
    return "enamel"


def srgb(rgb):
    return tuple(min(255, max(0, round(255 * (12.92*c if c <= 0.0031308 else 1.055*c**(1/2.4)-0.055))))
                 for c in rgb[:3])


def atlas(keys, destination, scratch):
    side = 512
    grid = math.ceil(math.sqrt(len(keys)))
    cell = side // grid
    locations = {}
    pixels = np.zeros((side, side, 3), dtype=np.uint8)
    yy, xx = np.mgrid[:cell, :cell] / cell
    for index, (grain, rgb) in enumerate(sorted(keys)):
        row, col = divmod(index, grid)
        origin = (col * cell, row * cell)
        seed = int.from_bytes(hashlib.sha256(bytes(rgb) + grain.encode()).digest()[:4], "little")
        rng = np.random.default_rng(seed)
        waves = np.sin(2 * math.pi * (xx*3 + yy*0.6))
        noise = rng.normal(0, 0.011, xx.shape)
        if grain == "wood":
            pattern = 0.045*np.sin(2*math.pi*(yy*7 + 0.30*waves)) + 0.023*waves
        elif grain == "weave":
            pattern = 0.023*np.cos(xx*math.tau*15) + 0.026*np.cos(yy*math.tau*13) + noise
        elif grain == "metal":
            pattern = 0.018*np.sin(yy*math.tau*15) + 0.043*np.cos((xx+yy)*math.pi)
        elif grain == "fur":
            pattern = 0.034*np.sin(math.tau*(xx*11 + 0.6*np.sin(yy*math.tau))) + 0.45*noise
        elif grain == "tread":
            pitch = (cell-6)/4
            x, y = (xx*cell-3)/pitch, (yy*cell-3)/pitch
            direction = np.where((np.floor(x)+np.floor(y)) % 2, -1., 1.)
            dx, dy = x % 1 - .5, y % 1 - .5
            along, across = dx+direction*dy, dy-direction*dx
            tread = np.clip((1-np.abs(along)/.76-np.abs(across)/.19)*pitch, 0, 1)
            pattern = tread*np.where(across<0, .21, -.23)
        elif grain == "studs":
            # Eight studs span one eight-stud chart. Its three-pixel bleed repeats
            # the pattern outside the usable chart, keeping adjacent panels in phase.
            pitch = (cell-6)/8
            dx = ((xx*cell-3)/pitch) % 1
            dy = ((yy*cell-3)/pitch) % 1
            edge = np.minimum.reduce((dx-.19,.78-dx,dy-.23,.75-dy))
            relief = np.clip(edge*pitch,0,1)
            upper = np.clip((.40-dy)*pitch,0,1)
            left = np.clip((.34-dx)*pitch,0,1)
            lower = np.clip((dy-.52)*pitch,0,1)
            right = np.clip((dx-.61)*pitch,0,1)
            pattern = relief*(.035+.24*np.maximum(upper,left)-.32*np.maximum(lower,right))
        elif grain == "brickface":
            # Moulded square studs on the stepped cliff panels match the studded floor.
            # Sunward and shadowed lips survive filtering at ordinary player distances.
            dx, dy = (xx*6) % 1, (yy*5) % 1
            inside = (dx > 0.24) & (dx < 0.78) & (dy > 0.26) & (dy < 0.75)
            light_lip = (dy < 0.41) | (dx < 0.35)
            shade_lip = (dy > 0.60) | (dx > 0.66)
            pattern = noise*0.6 + np.where(inside, 0.028 + light_lip*0.22 - shade_lip*0.24, 0)
        elif grain == "stone":
            strata = np.cos(math.tau * (yy*3.5 + 0.08*waves))
            pattern = noise*1.6 + 0.038*strata - 0.036*(strata < -0.88)
        elif grain == "foliage":
            pattern = 0.034*np.cos((xx-0.50)*4.5) - 0.022*(np.abs(xx - 0.5) < 0.035) + noise
        else:
            pattern = 0.025*np.cos((xx+yy)*math.pi) + 0.3*noise
        patch = np.clip(np.array(rgb)[None,None,:] * (1+pattern[:,:,None]), 0, 255).astype(np.uint8)
        pixels[row*cell:(row+1)*cell, col*cell:(col+1)*cell] = patch
        # Map inside a padded tile to protect the palette from adjacent mip colors.
        locations[(grain,rgb)] = tuple((v+3)/side for v in origin) + ((cell-6)/side,)
    def chunk(kind, data):
        return struct.pack(">I", len(data))+kind+data+struct.pack(">I", zlib.crc32(kind+data))
    raw = b"".join(b"\0"+line.tobytes() for line in pixels)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", side,side,8,2,0,0,0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))+chunk(b"IEND",b"")
    scratch.mkdir(parents=True,exist_ok=True)
    image_file = scratch / destination.name
    image_file.write_bytes(png)
    shutil.copyfile(image_file, destination)
    return locations


class AssetKit:
    def __init__(self):
        self.assets = {}

    def begin(self, name):
        self.name = name
        self.previous = set(bpy.data.objects)

    def finish(self):
        bpy.context.view_layer.update()
        self.assets[self.name] = sorted((o for o in set(bpy.data.objects)-self.previous if o.type == "MESH"),
                                        key=lambda obj: obj.name)
        if not self.assets[self.name]:
            raise ValueError(f"No mesh objects for {self.name}")


def clip_chart(polygon, axis, boundary, direction):
    clipped = []
    for i, b in enumerate(polygon):
        a = polygon[i-1]
        da = (a[axis]-boundary)*direction
        db = (b[axis]-boundary)*direction
        if (da>0) != (db>0) and da != 0 and db != 0:
            t = da/(da-db)
            clipped.append(tuple(x+(y-x)*t for x,y in zip(a,b)))
        if db >= 0:
            clipped.append(b)
    return clipped


def tile_charts(points, faces, normals, finishes, coords):
    """Split only at chart boundaries so one stud retains its physical size."""
    vertices, indices, directions, colors, uvs = [], [], [], [], []
    lookup = {}
    for f, face in enumerate(faces):
        polygon = [(*coords[f][i], *points[key], *normals[3*f+i]) for i,key in enumerate(face)]
        (x0,x1),(y0,y1) = [(math.floor(min(v[i] for v in polygon)),
                              math.ceil(max(v[i] for v in polygon))) for i in (0,1)]
        for x in range(x0,max(x0+1,x1)):
            strip = clip_chart(clip_chart(polygon,0,x,1),0,x+1,-1)
            if len(strip)<3:
                continue
            for y in range(y0,max(y0+1,y1)):
                cell = clip_chart(clip_chart(strip,1,y,1),1,y+1,-1)
                for i in range(2,len(cell)):
                    tri = (cell[0], cell[i-1], cell[i])
                    a,b,c = (Vector(v[2:5]) for v in tri)
                    if (b-a).cross(c-a).length_squared < 1e-12:
                        continue
                    face_indices = []
                    for v in tri:
                        key = tuple(round(n,6) for n in v[2:5])
                        if key not in lookup:
                            lookup[key] = len(vertices)
                            vertices.append(key)
                        face_indices.append(lookup[key])
                        directions.append(tuple(Vector(v[5:8]).normalized()))
                    indices.append(tuple(face_indices))
                    colors.append(finishes[f])
                    uvs.append([(v[0]-x,v[1]-y) for v in tri])
    return vertices, indices, directions, colors, uvs


def read_geometry(name, objects, tiled=False):
    points, faces, normals, finishes, uvs = [], [], [], [], []
    deps = bpy.context.evaluated_depsgraph_get()
    for source in objects:
        evaluated = source.evaluated_get(deps)
        mesh = evaluated.to_mesh()
        mesh.calc_loop_triangles()
        matrix = evaluated.matrix_world
        normal_matrix = matrix.to_3x3().inverted_safe().transposed()
        base = len(points)
        coords = [matrix @ v.co for v in mesh.vertices]
        points.extend(tuple(v) for v in coords)
        bbox = np.array(coords)
        low, high = bbox.min(axis=0), bbox.max(axis=0)
        extent = np.maximum(high-low,0.001)
        for tri in mesh.loop_triangles:
            poly = mesh.polygons[tri.polygon_index]
            mat = mesh.materials[poly.material_index] if mesh.materials else None
            paint = srgb(mat.diffuse_color) if mat else (205,212,212)
            if tiled:
                finish = "tread" if source.name.startswith("DiamondPlate") else "studs"
            else:
                finish = finish_type(name, source.name, mat.name if mat else "")
            finishes.append((finish, paint))
            normal = (normal_matrix @ poly.normal).normalized()
            axis = max(range(3),key=lambda a: abs(normal[a]))
            plane = ((1,2),(0,2),(0,1))[axis]
            uvs.append([tuple(coords[i][a]/8 if tiled else (coords[i][a]-low[a])/extent[a]
                              for a in plane) for i in tri.vertices])
            faces.append(tuple(base+i for i in tri.vertices))
            normals.extend(tuple((normal_matrix @ mesh.corner_normals[i].vector).normalized()) for i in tri.loops)
        evaluated.to_mesh_clear()
    if tiled:
        points,faces,normals,finishes,uvs = tile_charts(points,faces,normals,finishes,uvs)
    if not 0 < len(faces) <= 20000:
        raise ValueError(f"{name} has {len(faces)} triangles")
    return points, faces, normals, finishes, uvs


def export(family, scratch):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version = 0
    kit = AssetKit()
    importlib.import_module(FAMILIES[family]).build_assets(kit)
    tiled = family in ("BlockTerrain", "BlockGates", "BlockShops")
    geometry = {name:read_geometry(name, objects, tiled) for name, objects in kit.assets.items()}
    for folder in ("meshes", "textures", "blender"):
        (ART / folder).mkdir(parents=True,exist_ok=True)
    texture = ART / "textures" / (family+".png")
    tiles = atlas({key for data in geometry.values() for key in data[3]}, texture, scratch)
    image = bpy.data.images.load(str(texture))
    image.pack()
    material = bpy.data.materials.new(family)
    material.use_nodes = True
    graph = material.node_tree
    tex = graph.nodes.new("ShaderNodeTexImage")
    tex.image = image
    shader = graph.nodes.get("Principled BSDF")
    graph.links.new(tex.outputs["Color"],shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = .70
    catalog_file = ART / "catalog.json"
    catalog = json.loads(catalog_file.read_text()) if catalog_file.exists() else {}
    for order,(name,data) in enumerate(geometry.items()):
        points, faces, normals, finishes, uvs = data
        mesh = bpy.data.meshes.new(name+" export")
        mesh.from_pydata(points,[],faces)
        mesh.update()
        mesh.materials.append(material)
        uv = mesh.uv_layers.new(name="Paint")
        for poly, key, projected in zip(mesh.polygons, finishes, uvs):
            u,v,span = tiles[key]
            for i,(s,t) in zip(poly.loop_indices,projected):
                uv.data[i].uv = (u+s*span,1-v-(1-t)*span)
            poly.use_smooth = True
        mesh.normals_split_custom_set(normals)
        obj = bpy.data.objects.new(name+" Render",mesh)
        bpy.context.collection.objects.link(obj)
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        # Blender -Y faces Roblox -Z in the game. The standard FBX Y-up conversion
        # maps Blender +Y to -Z, so turn the sculpture around before export.
        obj.rotation_euler.z = math.pi
        bpy.ops.object.transform_apply(location=False,rotation=True,scale=False)
        bpy.ops.export_scene.fbx(filepath=str(ART / "meshes" / (name+".fbx")),use_selection=True,
            object_types={"MESH"},axis_forward="-Z",axis_up="Y",global_scale=1,apply_unit_scale=True,
            apply_scale_options="FBX_SCALE_UNITS",bake_anim=False,mesh_smooth_type="FACE",
            path_mode="STRIP",embed_textures=False,use_custom_props=False)
        coords = np.array(points)
        lo, hi = coords.min(axis=0),coords.max(axis=0)
        extent, center = hi-lo,(hi+lo)/2
        catalog[name] = {"atlas":family,"triangles":len(faces),
            "size":[round(float(extent[i]),5) for i in (0,2,1)],
            "center":[round(float(v),5) for v in (-center[0],center[2],center[1])]}
        # Keep the labeled source islands editable in an asset-marked collection.
        collection = bpy.data.collections.new(name)
        collection.asset_mark()
        for source in kit.assets[name]:
            for old in list(source.users_collection): old.objects.unlink(source)
            collection.objects.link(source)
        bpy.data.objects.remove(obj,do_unlink=True)
        instance = bpy.data.objects.new(name+" • library",None)
        instance.instance_type="COLLECTION"
        instance.instance_collection=collection
        bpy.context.scene.collection.objects.link(instance)
        instance.location=((order%4)*48,(order//4)*48,0)
        print(f"{name}: {len(faces):,} triangles",flush=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(ART / "blender" / (family+".blend")),compress=True)
    catalog_file.write_text(json.dumps(catalog,indent=2,sort_keys=True)+"\n",encoding="utf-8")


if __name__ == "__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("families",nargs="+",choices=FAMILIES)
    parser.add_argument("--scratch",type=Path,default=Path("D:/Roblox/SuperheroPets/ref/blender-world"))
    args=parser.parse_args(sys.argv[sys.argv.index("--")+1:])
    for requested in args.families:
        export(requested,args.scratch)
