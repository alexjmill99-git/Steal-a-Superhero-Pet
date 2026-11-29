"""Bake the species face drawing onto the existing muzzle triangles in design space."""
import math
from pathlib import Path

import bpy
import numpy as np


def paint_muzzle(obj, spec, stud_m, out):
    mesh = obj.data
    art = bpy.data.images.load(str(Path(spec["image"]).resolve()))
    # Work in the PNG's encoded values so the saved atlas keeps the artist's colours.
    art.colorspace_settings.name = "Non-Color"
    w, h = art.size
    source = np.empty(w * h * 4, dtype=np.float32)
    art.pixels.foreach_get(source)
    source = source.reshape(h, w, 4)

    resolution = 1024
    cells = math.ceil(math.sqrt(len(mesh.polygons)))
    cell = resolution // cells
    padding = 4
    span = cell - 2 * padding
    atlas = np.empty((resolution, resolution, 4), dtype=np.float32)
    atlas[:] = source[0, 0]
    uv_layer = mesh.uv_layers.new(name="FacePaint")
    # Allocate one UV island per triangle. Extend the paint around each edge for mipmaps.
    yy, xx = np.mgrid[:cell, :cell]
    bx = np.maximum((xx + 0.5 - padding) / span, 0.0)
    by = np.maximum((yy + 0.5 - padding) / span, 0.0)
    norm = np.maximum(1.0, bx + by)
    weights = np.stack((1 - (bx + by) / norm, bx / norm, by / norm), axis=-1)
    for face in mesh.polygons:
        if len(face.vertices) != 3:
            raise ValueError("Paint the triangulated delivery copy")
        ox, oy = face.index % cells * cell, face.index // cells * cell
        for loop, (u, v) in zip(face.loop_indices, ((0, 0), (1, 0), (0, 1))):
            uv_layer.data[loop].uv = ((ox + padding + u * span) / resolution,
                                      (oy + padding + v * span) / resolution)
        corners = [mesh.vertices[i].co + obj.location for i in face.vertices]
        xyz = weights @ np.array([(p.x, p.z, -p.y) for p in corners]) / stud_m
        x, y, z = xyz.transpose(2, 0, 1)
        across = np.abs(x)
        blend = np.clip(across / spec["nose_half_width"], 0, 1)
        blend = blend * blend * (3 - 2 * blend)
        distance = spec["side_projection"][0] * across + spec["side_projection"][1] * blend * np.maximum(0, z - spec["nose_z"])
        u = .5 + np.sign(x) * distance / spec["width"]
        v = 1 - (spec["top"] - y) / spec["height"]
        ix = np.clip(np.rint(u * (w - 1)).astype(int), 0, w - 1)
        iy = np.clip(np.rint(v * (h - 1)).astype(int), 0, h - 1)
        block = atlas[oy:oy + cell, ox:ox + cell]
        visible = z < spec["back_z"]
        block[visible] = source[iy[visible], ix[visible]]

    baked = bpy.data.images.new("Muzzle paint", resolution, resolution, alpha=False)
    baked.colorspace_settings.name = "Non-Color"
    baked.pixels.foreach_set(atlas.ravel())
    baked.filepath_raw = str(out / "muzzle-color.png")
    baked.file_format = "PNG"
    baked.save()
    texture = bpy.data.images.load(baked.filepath_raw)
    texture.pack()
    mat = bpy.data.materials.new("PaintedFace")
    mat.use_nodes = True
    sample = mat.node_tree.nodes.new("ShaderNodeTexImage")
    sample.image = texture
    shader = mat.node_tree.nodes.get("Principled BSDF")
    mat.node_tree.links.new(sample.outputs["Color"], shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = 0.85
    mesh.materials.append(mat)
    obj.name = obj.name.split("__")[0] + "__paintedFace"
