# Headless Blender source for an overgrown folk-mythic stone ruin arch.
#
# Run (from the project root, with no GUI):
#   "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" --background \
#       --factory-startup --python tools/blender/build_overgrown_ruin_arch.py -- \
#       assets/models/overgrown_ruin_arch.glb
#
# Local frame matches BuildingKit / Godot: +Y is up, archway opens along Z.
# Units are metres (glTF 1 unit = 1 m). Deterministic, flat-shaded masonry.

import math
import os
import sys

import bmesh
import bpy

TAU = math.pi * 2.0

MATERIALS = [
    # name, base colour (linear), roughness, metallic, emission colour, emission strength
    ("Limestone", (0.28, 0.27, 0.24), 0.92, 0.0, None, 0.0),
    ("LimestoneDark", (0.17, 0.17, 0.15), 0.95, 0.0, None, 0.0),
    ("Moss", (0.075, 0.135, 0.055), 0.96, 0.0, None, 0.0),
    ("OldRoot", (0.14, 0.10, 0.07), 0.93, 0.0, None, 0.0),
    ("Bronze", (0.48, 0.36, 0.18), 0.42, 0.85, None, 0.0),
    ("SpiritGlow", (0.38, 0.62, 0.48), 0.20, 0.0, (0.35, 0.72, 0.55), 1.8),
]
MAT_INDEX = {name: index for index, (name, *_rest) in enumerate(MATERIALS)}

_VERTS = []
_FACES = []
_FACE_MATS = []


def _add_part(material, verts, faces):
    base = len(_VERTS)
    _VERTS.extend(verts)
    for face in faces:
        _FACES.append(tuple(base + i for i in face))
        _FACE_MATS.append(MAT_INDEX[material])


def box(material, center, size, yaw=0.0, tilt=0.0):
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    cos_y, sin_y = math.cos(yaw), math.sin(yaw)
    cos_t, sin_t = math.cos(tilt), math.sin(tilt)
    local = [
        (-hx, -hy, -hz), (hx, -hy, -hz), (hx, hy, -hz), (-hx, hy, -hz),
        (-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz),
    ]
    verts = []
    for x, y, z in local:
        # Tilt around Z then yaw around Y
        tx = x * cos_t - y * sin_t
        ty = x * sin_t + y * cos_t
        rx = tx * cos_y + z * sin_y
        rz = -tx * sin_y + z * cos_y
        verts.append((center[0] + rx, center[1] + ty, center[2] + rz))
    faces = [
        (0, 3, 2, 1),
        (4, 5, 6, 7),
        (0, 1, 5, 4),
        (2, 3, 7, 6),
        (0, 4, 7, 3),
        (1, 2, 6, 5),
    ]
    _add_part(material, verts, faces)


def frustum(material, center, r_bottom, r_top, height, segments=8):
    verts = []
    for i in range(segments):
        a = TAU * float(i) / float(segments)
        verts.append((center[0] + math.cos(a) * r_bottom, center[1], center[2] + math.sin(a) * r_bottom))
    for i in range(segments):
        a = TAU * float(i) / float(segments)
        verts.append((center[0] + math.cos(a) * r_top, center[1] + height, center[2] + math.sin(a) * r_top))
    faces = []
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((i, j, segments + j, segments + i))
    faces.append(tuple(range(segments - 1, -1, -1)))
    if r_top > 0.001:
        faces.append(tuple(range(segments, segments * 2)))
    _add_part(material, verts, faces)


# Stepped mossy plinths & twin megalithic pillars
for side in (-1.0, 1.0):
    px = side * 2.15
    box("LimestoneDark", (px, 0.18, 0.0), (1.45, 0.36, 1.45))
    box("Moss", (px, 0.37, 0.0), (1.36, 0.06, 1.36))
    # Stacked slightly weathered ashlar courses
    courses = [
        (0.82, 1.15, 0.88, 0.02 * side),
        (1.66, 1.05, 0.80, -0.03 * side),
        (2.48, 0.98, 0.78, 0.015 * side),
        (3.26, 0.92, 0.76, -0.02 * side),
    ]
    for cy, bw, ch, yaw in courses:
        box("Limestone", (px, cy, 0.0), (bw, ch, bw), yaw=yaw)
    # Capital corbel + moss pad
    box("LimestoneDark", (px, 3.82, 0.0), (1.28, 0.34, 1.18))
    box("Moss", (px - side * 0.22, 4.01, 0.08), (0.72, 0.08, 0.88))

# Radial arch voussoirs spanning between pillars
ARCH_RADIUS = 2.15
ARCH_BASE_Y = 3.85
VOUSSOIRS = 9
for i in range(VOUSSOIRS):
    t = float(i) / float(VOUSSOIRS - 1)
    ang = math.pi * (1.0 - t)
    vx = math.cos(ang) * ARCH_RADIUS
    vy = ARCH_BASE_Y + math.sin(ang) * 1.65
    tilt = ang - math.pi * 0.5
    mat = "LimestoneDark" if i == 4 else "Limestone"
    h_mod = 0.82 if i == 4 else 0.64
    box(mat, (vx, vy, 0.0), (0.68, h_mod, 0.98), tilt=tilt)
    if i in (1, 3, 4, 6, 7):
        box("Moss", (vx, vy + 0.34, 0.04), (0.52, 0.12, 0.72), tilt=tilt)

# Twisted climbing roots wrapping the left pillar and arch shoulder
root_segments = [
    ((-2.65, 0.25, 0.55), 0.18, 0.15, 1.15),
    ((-2.52, 1.35, 0.50), 0.15, 0.12, 1.25),
    ((-2.35, 2.52, 0.42), 0.12, 0.09, 1.20),
    ((-1.92, 3.62, 0.36), 0.09, 0.06, 0.95),
]
for pos, rb, rt, h in root_segments:
    frustum("OldRoot", pos, rb, rt, h, segments=7)

# Hanging bronze spirit lantern beneath the keystone
frustum("Bronze", (0.0, 4.92, 0.0), 0.03, 0.03, 0.42, segments=6)
frustum("Bronze", (0.0, 4.78, 0.0), 0.16, 0.11, 0.14, segments=6)
frustum("SpiritGlow", (0.0, 4.54, 0.0), 0.11, 0.13, 0.24, segments=6)
frustum("Bronze", (0.0, 4.46, 0.0), 0.09, 0.15, 0.08, segments=6)

# Export deterministic glTF/GLB
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

materials = []
for name, color, roughness, metallic, emission, strength in MATERIALS:
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = (color[0], color[1], color[2], 1.0)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    materials.append(mat)

blender_verts = [(x, -z, y) for (x, y, z) in _VERTS]
mesh = bpy.data.meshes.new("OvergrownRuinArch")
mesh.from_pydata(blender_verts, [], _FACES)
mesh.validate(verbose=False)
for mat in materials:
    mesh.materials.append(mat)
for polygon, mat_index in zip(mesh.polygons, _FACE_MATS):
    polygon.material_index = mat_index
    polygon.use_smooth = False

bm = bmesh.new()
bm.from_mesh(mesh)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(mesh)
bm.free()
mesh.update()

obj = bpy.data.objects.new("OvergrownRuinArch", mesh)
scene.collection.objects.link(obj)
mesh.name = "OvergrownRuinArch"
obj.name = "OvergrownRuinArch"

out_path = None
if "--" in sys.argv:
    extra = sys.argv[sys.argv.index("--") + 1:]
    if extra:
        out_path = extra[0]
if not out_path:
    out_path = os.path.join(os.getcwd(), "overgrown_ruin_arch.glb")
out_path = os.path.abspath(out_path)
os.makedirs(os.path.dirname(out_path), exist_ok=True)

bpy.ops.export_scene.gltf(
    filepath=out_path,
    export_format='GLB',
    use_selection=False,
    export_apply=False,
    export_yup=True,
    export_materials='EXPORT',
    export_normals=True,
    export_texcoords=False,
    export_cameras=False,
    export_lights=False,
    export_animations=False,
    export_skins=False,
    export_morph=False,
    export_extras=False,
    export_copyright="Eternal Realms authored asset",
)

triangles = sum(len(face) - 2 for face in _FACES)
print("AUTHORED_ASSET name=OvergrownRuinArch verts=%d faces=%d tris=%d materials=%d" % (
    len(_VERTS), len(_FACES), triangles, len(MATERIALS)))
print("AUTHORED_ASSET exported=%s bytes=%d" % (out_path, os.path.getsize(out_path)))
