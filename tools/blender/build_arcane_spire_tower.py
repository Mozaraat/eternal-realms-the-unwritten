# Headless Blender source for the pilot authored asset: the Arcane Spire main tower.
#
# Run (from the project root, with no GUI):
#   "C:/Program Files/Blender Foundation/Blender 5.1/blender.exe" --background \
#       --factory-startup --python tools/blender/build_arcane_spire_tower.py -- \
#       assets/models/arcane_spire_tower.glb
#
# The geometry is authored in the same local frame as BuildingKit.make_spire():
# +Y is up, the courtyard gate and the great doors face +Z, and the origin is the
# centre of the courtyard at the plateau surface. Every dimension below is copied
# from buildings_kit.gd make_spire() so the footprint, height and collision match.
# Units are metres (glTF 1 unit = 1 m).
#
# The mesh is built from explicit, deterministic primitives - no random values and
# no scene state - so two runs export byte-identical files. Flat shading only.

import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

TAU = math.pi * 2.0

# ---------------------------------------------------------------------------
# Palette copied from BuildingKit._create_material() so the authored tower sits
# in the same value range as the procedural courtyard and wings.
# ---------------------------------------------------------------------------
MATERIALS = [
    # name, base colour (linear), roughness, metallic, emission colour, emission strength
    ("StoneBlue", (0.36, 0.39, 0.49), 0.90, 0.0, None, 0.0),
    ("StoneTrim", (0.46, 0.44, 0.40), 0.85, 0.0, None, 0.0),
    ("RoofBlue", (0.20, 0.27, 0.52), 0.55, 0.0, None, 0.0),
    ("RoofDark", (0.11, 0.15, 0.36), 0.60, 0.0, None, 0.0),
    ("Gold", (0.95, 0.74, 0.25), 0.30, 0.95, None, 0.0),
    ("WoodDark", (0.21, 0.13, 0.07), 0.80, 0.0, None, 0.0),
    ("Wood", (0.42, 0.28, 0.16), 0.80, 0.0, None, 0.0),
    ("ArcaneGlass", (0.22, 0.17, 0.40), 0.15, 0.2, (0.55, 0.40, 1.0), 2.2),
]
MAT_INDEX = {name: index for index, (name, *_rest) in enumerate(MATERIALS)}

# Accumulated geometry in Godot/BuildingKit space (Y up, +Z = gate side).
_VERTS = []
_FACES = []
_FACE_MATS = []


def _add_part(material, verts, faces):
    base = len(_VERTS)
    _VERTS.extend(verts)
    for face in faces:
        _FACES.append(tuple(base + i for i in face))
        _FACE_MATS.append(MAT_INDEX[material])


def frustum(material, base_y, r_bottom, r_top, height, segments,
            cap_bottom=True, cap_top=True, phase=0.0):
    """Vertical frustum/cone. Origin is the centre of the base, matching MeshKit."""
    verts = []
    for i in range(segments):
        a = phase + TAU * float(i) / float(segments)
        verts.append((math.cos(a) * r_bottom, base_y, math.sin(a) * r_bottom))
    for i in range(segments):
        a = phase + TAU * float(i) / float(segments)
        verts.append((math.cos(a) * r_top, base_y + height, math.sin(a) * r_top))
    faces = []
    for i in range(segments):
        j = (i + 1) % segments
        faces.append((i, j, segments + j, segments + i))
    if cap_bottom:
        faces.append(tuple(range(segments - 1, -1, -1)))
    if cap_top and r_top > 0.001:
        faces.append(tuple(range(segments, segments * 2)))
    _add_part(material, verts, faces)


def box(material, center, size, yaw=0.0):
    """Axis-aligned box rotated about +Y by yaw, centred on center (X, Y, Z)."""
    hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
    cos_y, sin_y = math.cos(yaw), math.sin(yaw)
    local = [
        (-hx, -hy, -hz), (hx, -hy, -hz), (hx, hy, -hz), (-hx, hy, -hz),
        (-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz),
    ]
    verts = []
    for x, y, z in local:
        rx = x * cos_y + z * sin_y
        rz = -x * sin_y + z * cos_y
        verts.append((center[0] + rx, center[1] + y, center[2] + rz))
    faces = [
        (0, 3, 2, 1), (4, 5, 6, 7),   # -Z, +Z
        (0, 4, 7, 3), (1, 2, 6, 5),   # -X, +X
        (0, 1, 5, 4), (3, 7, 6, 2),   # bottom, top (Y)
    ]
    _add_part(material, verts, faces)


def sphere(material, center, radius, segments=12, rings=7):
    verts = [(center[0], center[1] + radius, center[2])]
    for r in range(1, rings):
        phi = math.pi * float(r) / float(rings)
        for s in range(segments):
            theta = TAU * float(s) / float(segments)
            verts.append((
                center[0] + radius * math.sin(phi) * math.cos(theta),
                center[1] + radius * math.cos(phi),
                center[2] + radius * math.sin(phi) * math.sin(theta),
            ))
    verts.append((center[0], center[1] - radius, center[2]))
    bottom = len(verts) - 1
    faces = []
    for s in range(segments):
        n = (s + 1) % segments
        faces.append((0, 1 + s, 1 + n))
    for r in range(rings - 2):
        row = 1 + r * segments
        nxt = row + segments
        for s in range(segments):
            n = (s + 1) % segments
            faces.append((row + s, nxt + s, nxt + n, row + n))
    last = 1 + (rings - 2) * segments
    for s in range(segments):
        n = (s + 1) % segments
        faces.append((last + s, bottom, last + n))
    _add_part(material, verts, faces)


def window_ring(y, radius, count, skip_gate):
    """Same layout as BuildingKit._arcane_windows()."""
    for i in range(count):
        a = TAU * (float(i) + 0.5) / float(count)
        if skip_gate and abs(math.atan2(math.sin(a - math.pi * 0.5), math.cos(a - math.pi * 0.5))) < 0.5:
            continue
        yaw = math.pi * 0.5 - a
        center = (math.cos(a) * radius, y, math.sin(a) * radius)
        box("StoneTrim", center, (0.95, 1.75, 0.3), yaw)
        outward = (math.cos(a) * 0.1, 0.0, math.sin(a) * 0.1)
        glass_center = (center[0] + outward[0], y, center[2] + outward[2])
        box("ArcaneGlass", glass_center, (0.6, 1.4, 0.2), yaw)
        mullion = (center[0] + math.cos(a) * 0.21, y, center[2] + math.sin(a) * 0.21)
        box("StoneTrim", mullion, (0.08, 1.4, 0.06), yaw)


# ---------------------------------------------------------------------------
# Build the tower. Dimensions mirror make_spire() line for line.
# ---------------------------------------------------------------------------
frustum("StoneBlue", 0.0, 5.45, 5.40, 0.45, 18)                 # authored plinth (inside the 5.7 trim ring)
frustum("StoneBlue", 0.45, 5.165, 4.50, 8.55, 18)               # tier 1 (r 5.2 -> 4.5 across 0..9)
frustum("StoneTrim", 9.0, 5.70, 5.70, 0.45, 18)                 # balcony 1
frustum("StoneBlue", 9.45, 3.80, 3.30, 7.0, 16)                 # tier 2
frustum("StoneTrim", 16.45, 4.30, 4.30, 0.40, 16)               # balcony 2
frustum("StoneBlue", 16.85, 2.50, 2.20, 5.2, 14)                # tier 3
frustum("StoneTrim", 22.05, 3.10, 3.10, 0.35, 14)               # roof collar
frustum("RoofBlue", 22.40, 3.00, 0.0, 7.50, 14)                 # cone roof

# Tile courses on the cone: short, slightly proud rings at fixed heights.
for band_y in (24.2, 26.4, 28.2):
    r = 3.0 * (1.0 - (band_y - 22.40) / 7.50)
    frustum("RoofDark", band_y, r + 0.045, r + 0.045, 0.16, 14, cap_bottom=True, cap_top=True)

# Finial: gold collar, mast and tip.
sphere("Gold", (0.0, 29.95, 0.0), 0.28)
frustum("Gold", 29.8, 0.06, 0.03, 1.6, 6)
sphere("Gold", (0.0, 31.45, 0.0), 0.13)

# Balcony 1 crenellations (matches the procedural 18 boxes at radius 5.45).
for i in range(18):
    a = TAU * float(i) / 18.0
    center = (math.cos(a) * 5.45, 9.80, math.sin(a) * 5.45)
    box("StoneTrim", center, (1.0, 0.7, 0.45), -(a + math.pi * 0.5))

# Cornice brackets under the first balcony: authored silhouette detail that stays
# inside the trim ring radius.
for i in range(18):
    a = TAU * float(i) / 18.0
    center = (math.cos(a) * 5.30, 8.62, math.sin(a) * 5.30)
    box("StoneTrim", center, (0.5, 0.55, 0.5), -(a + math.pi * 0.5))

window_ring(4.2, 4.90, 7, True)
window_ring(12.4, 3.60, 6, False)
window_ring(19.2, 2.30, 5, False)

# Great doors on the +Z face, matching the procedural boxes.
box("WoodDark", (0.0, 1.8, 5.0), (2.9, 3.8, 0.5))
box("Wood", (0.0, 1.7, 5.3), (2.4, 3.4, 0.2))
box("Gold", (0.0, 1.8, 5.45), (0.12, 0.3, 0.08))
box("ArcaneGlass", (0.0, 4.45, 5.45), (1.0, 0.6, 0.16))         # rune keystone above the doors

# ---------------------------------------------------------------------------
# Blender scene assembly. Godot space (x, y, z) -> Blender (x, -z, y) so the
# exporter's +Y-up conversion lands the tower back in the same orientation.
# ---------------------------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0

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
mesh = bpy.data.meshes.new("ArcaneSpireTower")
mesh.from_pydata(blender_verts, [], _FACES)
mesh.validate(verbose=False)
for mat in materials:
    mesh.materials.append(mat)
for polygon, mat_index in zip(mesh.polygons, _FACE_MATS):
    polygon.material_index = mat_index
    polygon.use_smooth = False

# Consistent outward winding for every closed shell (boxes, frustums, spheres).
bm = bmesh.new()
bm.from_mesh(mesh)
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bm.to_mesh(mesh)
bm.free()
mesh.update()

obj = bpy.data.objects.new("ArcaneSpireTower", mesh)
scene.collection.objects.link(obj)
obj.location = (0.0, 0.0, 0.0)
obj.rotation_euler = (0.0, 0.0, 0.0)
obj.scale = (1.0, 1.0, 1.0)

# Deterministic metadata: no random names, no timestamps.
mesh.name = "ArcaneSpireTower"
obj.name = "ArcaneSpireTower"

out_path = None
if "--" in sys.argv:
    extra = sys.argv[sys.argv.index("--") + 1:]
    if extra:
        out_path = extra[0]
if not out_path:
    out_path = os.path.join(os.getcwd(), "arcane_spire_tower.glb")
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
print("AUTHORED_ASSET name=ArcaneSpireTower verts=%d faces=%d tris=%d materials=%d" % (
    len(_VERTS), len(_FACES), triangles, len(MATERIALS)))
print("AUTHORED_ASSET exported=%s bytes=%d" % (out_path, os.path.getsize(out_path)))
