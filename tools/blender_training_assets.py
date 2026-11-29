"""The selected deadlift platform, measured in studs. Blender Z=0 is ground."""

import math

import bpy


def paint(name, color, roughness, metallic=0):
    mat = bpy.data.materials.new(name)
    srgb = [int(color[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    rgba = tuple(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in srgb) + (1,)
    mat.diffuse_color = rgba
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = rgba
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return mat


def mat_panel(name, center, size, material, radius):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    panel = bpy.context.object
    panel.name = name
    panel.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    panel.data.materials.append(material)
    bevel = panel.modifiers.new("Pressed rubber edges", "BEVEL")
    bevel.width = radius
    bevel.segments = 2
    bevel.harden_normals = True
    normals = panel.modifiers.new("Flat rubber panels", "WEIGHTED_NORMAL")
    normals.keep_sharp = True


def turn(name, center_x, center_z, profile, materials, face_slots, *, bore=False, sides=20):
    """Revolve an axial section. A half-segment offset gives the plate a flat foot."""
    vertices = []
    for x, radius in profile:
        for side in range(sides):
            angle = math.tau * (side + 0.5) / sides
            vertices.append((center_x + x, -0.13 + radius * math.cos(angle), center_z + radius * math.sin(angle)))
    faces = []
    slots = []
    for ring, slot in enumerate(face_slots):
        following = (ring + 1) % len(profile)
        for side in range(sides):
            other = (side + 1) % sides
            faces.append((ring*sides + side, ring*sides + other, following*sides + other, following*sides + side))
            slots.append(slot)
    if not bore:
        last = (len(profile) - 1) * sides
        faces.extend([tuple(reversed(range(sides))), tuple(last + i for i in range(sides))])
        slots.extend((0, 0))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    for material in materials:
        mesh.materials.append(material)
    for polygon, slot in zip(mesh.polygons, slots, strict=True):
        polygon.material_index = slot
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)


def weight_plate(center_x, bar_z, radius, width, materials):
    # Recessed annular face, thick rim and open center around the loading sleeve.
    profile = [
        (-0.50, 0.193), (-0.50, radius*0.56), (-0.40, radius*0.66), (-0.40, radius*0.82),
        (-0.50, radius*0.88), (-0.50, radius*0.94), (-0.29, radius), (0.29, radius),
        (0.50, radius*0.94), (0.50, radius*0.88), (0.40, radius*0.82),
        (0.40, radius*0.66), (0.50, radius*0.56), (0.50, 0.193),
    ]
    turn("Cast iron plate", center_x, bar_z, [(dx*width, r) for dx, r in profile],
         materials, (2, 1, 1, 2, 2, 0, 0, 0, 2, 2, 1, 1, 2, 1), bore=True)


def build_assets(kit):
    kit.begin("DeadliftPlatform")
    sole = paint("Rubber substrate", "2C3334", 0.90)
    mat = paint("Rubber mat", "3E4745", 0.90)
    edge = paint("Cast graphite", "383D40", 0.59, 0.13)
    rubber = paint("Plate tread", "24292C", 0.77)
    recess = paint("Iron recess", "202528", 0.64, 0.14)
    steel = paint("Brushed steel", "A4ADAA", 0.37, 0.41)
    bright = paint("Turned bright steel", "C7CFCB", 0.28, 0.52)

    mat_panel("Mat substrate", (0, 0, 0.091), (9.70, 6.00, 0.182), sole, 0.085)
    mat_panel("Standing mat", (0, 0, 0.213), (9.52, 5.84, 0.080), mat, 0.038)
    for side in (-1, 1):
        mat_panel("Impact pad", (side*3.22, 0, 0.2715), (2.44, 4.84, 0.057), edge, 0.025)

    plate_radius = 1.075
    bar_z = 0.300 + plate_radius * math.cos(math.pi / 20)
    # A continuous shaft with satin grip bands, raised shoulders and bright end caps.
    # The collars and loading sleeves are stepped independently of the removable plates.
    half_profile = [(0, 0.130), (0.73, 0.130), (0.74, 0.139), (1.53, 0.139),
                    (1.54, 0.130), (2.57, 0.130), (2.58, 0.286), (2.61, 0.301),
                    (2.68, 0.301), (2.70, 0.182), (3.74, 0.182), (3.75, 0.256),
                    (3.77, 0.277), (3.89, 0.277), (3.92, 0.182), (4.19, 0.182),
                    (4.20, 0.186), (4.29, 0.186), (4.31, 0.164)]
    half_slots = (0, 1, 1, 1, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 0, 0, 0)
    mirrored = [(-x, r) for x, r in reversed(half_profile[1:])]
    turn("Olympic steel bar", 0, bar_z, mirrored + half_profile, (bright, steel),
         tuple(reversed(half_slots)) + half_slots)
    for side in (-1, 1):
        for offset, radius, width in ((2.88, plate_radius, 0.292), (3.23, plate_radius, 0.292), (3.57, 0.91, 0.258)):
            weight_plate(side*offset, bar_z, radius, width, (rubber, recess, edge))
    kit.finish()
