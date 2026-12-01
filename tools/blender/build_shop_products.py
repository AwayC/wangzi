"""生成小卖部 GLB 道具及 Godot 预览场景。

先运行 make_shop_labels.py，再执行：
blender -b --factory-startup --python-exit-code 1 --python build_shop_products.py -- <贴图目录> [可编辑的 blend 输出路径]
"""

import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector


HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from shop_catalog import BACK, FRONT, LID, PRODUCTS, SWATCH_Y, SWATCHES

HORIZONTAL = ("sausage", "icecream", "pen", "eraser")
PROJECT = HERE.parents[1]
ASSETS = PROJECT / "assets/props/shop"
# Four edges, sampled evenly across the print area, with chamfered corners.
FRONT_EDGE = ((-.92, .92), (-.5, 1), (0, 1), (.5, 1))
BOX_RING = tuple((x, y) for edge in (FRONT_EDGE,
                                     tuple((y, -x) for x, y in FRONT_EDGE),
                                     tuple((-x, -y) for x, y in FRONT_EDGE),
                                     tuple((-y, x) for x, y in FRONT_EDGE))
                 for x, y in edge)


def pixel_uv(x, y):
    return x / 512, 1 - y / 512


def panel_uv(rect, u, v):
    left, top, right, bottom = rect
    return pixel_uv(left + u * (right - left), bottom - v * (bottom - top))


def solid_uv(color):
    return pixel_uv(193 + 41 * SWATCHES.index(color), SWATCH_Y)


class Model:
    def __init__(self, name, width, height, depth, horizontal):
        self.name = name
        self.width = width
        self.height = height
        self.depth = depth
        self.horizontal = horizontal
        self.vertices = []
        self.faces = []
        self.uvs = []
        self.smooth = []

    def face(self, indices, uv, smooth=False):
        self.faces.append(tuple(indices))
        self.uvs.append(tuple(uv))
        self.smooth.append(smooth)

    def loft(self, profile, bands, *, segments=20, boxy=False, bottom="base", top="base"):
        """Build a closed stack of rings. Each ring is (height, width, optional depth)."""
        start = len(self.vertices)
        angles = [math.tau * (i / segments - 0.125) for i in range(segments)]
        ring = BOX_RING if boxy else [(math.sin(angle), math.cos(angle)) for angle in angles]
        for level, wf, *df in profile:
            depth_factor = df[0] if df else wf
            for x, y in ring:
                self.vertices.append((x * self.width * wf / 2, y * self.depth * depth_factor / 2,
                                      level * self.height))
        label_bands = [i for i, color in enumerate(bands) if color == "label"]
        if label_bands:
            label_min = profile[label_bands[0]][0]
            label_span = profile[label_bands[-1] + 1][0] - label_min
        quarter = segments // 4
        for j, color in enumerate(bands):
            for i in range(segments):
                a = start + j * segments + i
                b = start + j * segments + (i + 1) % segments
                uv = [solid_uv(color if color != "label" else "base")] * 4
                if color == "label" and (i < quarter or 2 * quarter <= i < 3 * quarter):
                    is_front = i < quarter
                    rect = FRONT if is_front else BACK
                    u0 = (i % (2 * quarter)) / quarter
                    v0 = (profile[j][0] - label_min) / label_span
                    v1 = (profile[j + 1][0] - label_min) / label_span
                    uv = []
                    for u, v in ((u0, v0), (u0, v1), (u0 + 1 / quarter, v1), (u0 + 1 / quarter, v0)):
                        if self.horizontal:
                            u, v = (1 - v, 1 - u) if is_front else (v, u)
                        else:
                            u = 1 - u
                        uv.append(panel_uv(rect, u, v))
                self.face((a, a + segments, b + segments, b), uv, not boxy)
        first = list(range(start, start + segments))
        last = list(range(len(self.vertices) - 1, len(self.vertices) - segments - 1, -1))
        self.face(first, [solid_uv(bottom)] * segments)
        if top == "lid":
            uv = [panel_uv(LID, 0.5 - self.vertices[i][0] / self.width,
                           0.5 - self.vertices[i][1] / self.depth) for i in last]
        else:
            uv = [solid_uv(top)] * segments
        self.face(last, uv)

    def block(self, center, size, color):
        start = len(self.vertices)
        cx, cy, cz = center
        sx, sy, sz = (value / 2 for value in size)
        self.vertices.extend((cx + sx*x, cy + sy*y, cz + sz*z) for z in (-1, 1)
                             for x, y in ((-1, -1), (-1, 1), (1, 1), (1, -1)))
        for corners in ((0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2),
                        (2, 6, 7, 3), (3, 7, 4, 0)):
            self.face((start + i for i in corners), [solid_uv(color)] * 4)

    def object(self, material):
        vertices = self.vertices
        if self.horizontal:
            offset = max(p[0] for p in vertices)
            vertices = [(z - self.height / 2, y, offset - x) for x, y, z in vertices]
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(vertices, [], self.faces)
        mesh.update()
        mesh.materials.append(material)
        uv_layer = mesh.uv_layers.new()
        for polygon, uv, smooth in zip(mesh.polygons, self.uvs, self.smooth):
            polygon.use_smooth = smooth
            for index, point in zip(polygon.loop_indices, uv):
                uv_layer.uv[index].vector = point
        mesh.calc_loop_triangles()
        if len(mesh.loop_triangles) > 500:
            raise ValueError(f"{self.name} has {len(mesh.loop_triangles)} triangles")
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def build_geometry(model, kind, alternate):
    m = model
    if kind in ("water", "tea"):
        water = kind == "water"
        body = "plastic" if water else "liquid"
        shoulder = 0.80 if alternate else 0.74
        m.loft([(0,.78), (.025,.95), (.08,1), (.16,.94), (.20,.98), (.32,.98), (.66,1),
                (shoulder,.96), (.89,.49), (.915,.34), (.925,.42), (1,.42)],
               [body, body, body, "plastic", body, "label", body, body, "plastic", "cap", "cap"],
               segments=20, top="cap", bottom=body)
    elif kind == "soda":
        m.loft([(0,.78), (.022,.85), (.065,1), (.84,1), (.94,.83), (.97,.86), (1,.86)],
               ["silver", "silver", "label", "base", "silver", "silver"], top="silver", bottom="silver")
        # A scored drinking aperture and the raised aluminium pull tab.
        m.block((0, m.depth*.17, m.height+.00015), (m.width*.27, m.depth*.23, .0003), "dark")
        for x in (-.07, .07):
            m.block((m.width*x, -m.depth*.02, m.height+.0007), (m.width*.05, m.depth*.27, .0014), "silver")
        for y in (-.15, .10):
            m.block((0, m.depth*y, m.height+.0007), (m.width*.19, m.depth*.048, .0014), "silver")
    elif kind in ("chips", "latiao", "rice", "icecream"):
        pinch = .85 if alternate else .91
        m.loft([(0,pinch,.11), (.065,1,.16), (.18,.95,.70), (.48 if alternate else .61,1,1),
                (.85,.93,.72), (.942,1,.15), (1,pinch,.10)],
               ["base", "label", "label", "label", "label", "base"],
               segments=16, boxy=True, top="base")
    elif kind == "biscuit":
        m.loft([(0,.91,.89), (.035,1,1), (.965,1,1), (1,.91,.89)],
               ["base", "label", "base"], segments=16, boxy=True)
    elif kind == "milk":
        m.loft([(0,.95,.94), (.026,1,1), (.83,1,1), (.96,.97,.26 if alternate else .86), (1,.94,.16 if alternate else .76)],
               ["base", "label", "light", "base"], segments=16, boxy=True, top="light")
        m.block((m.width*.32,-m.depth*.51,m.height*.52), (.004,.003,.081), "white")
    elif kind == "noodles":
        m.loft([(0,.69), (.04,.71), (.89,.94), (.94,1), (.971,1), (.977,1.02), (1,1.02)],
               ["light", "label", "base", "light", "silver", "silver"],
               top="lid", bottom="light")
    elif kind == "sausage":
        m.loft([(0,.12), (.042,.16), (.09,.26), (.15,1), (.85,1), (.91,.26), (.958,.16), (1,.12)],
               ["base", "silver", "base", "label", "base", "silver", "base"],
               segments=16, top="base")
    elif kind == "pen":
        m.loft([(0,.17), (.019,.2), (.023,.3), (.10,.79), (.31,.79), (.34,.84),
                (.83,.84), (.93,.79), (.95,.56), (1,.54)],
               ["silver", "silver", "silver", "dark" if not alternate else "base", "dark",
                "label", "light", "base", "base"], segments=16, top="base", bottom="silver")
        m.block((0,m.depth*.48,m.height*.82), (m.width*.28, m.depth*.35, m.height*.20), "base")
        m.block((0,m.depth*.38,m.height*.92), (m.width*.27, m.depth*.26, m.height*.04), "base")
    else:
        m.loft([(0,.84,.88), (.055,.99,1), (.22,.99,1), (.23,1,1.01), (.77,1,1.01),
                (.78,.99,1), (.945,.99,1), (1,.84,.88)],
               ["white", "white", "base", "label", "base", "light" if alternate else "white", "white"],
               segments=16, boxy=True, bottom="white", top="light" if alternate else "white")


def material_for(name, artwork):
    material = bpy.data.materials.new(f"M_{name}")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 1
    bsdf.inputs["Metallic"].default_value = 0
    settings = bpy.data.node_groups.get("glTF Material Output")
    if not settings:
        settings = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        settings.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
        settings.nodes.new("NodeGroupInput")
    output = nodes.new("ShaderNodeGroup")
    output.node_tree = settings
    for channel, socket in (("albedo", bsdf.inputs["Base Color"]), ("ao", output.inputs["Occlusion"])):
        texture = nodes.new("ShaderNodeTexImage")
        texture.image = bpy.data.images.load(str(artwork / f"{name}_{channel}.png"))
        if channel == "ao":
            texture.image.colorspace_settings.name = "Non-Color"
        links.new(texture.outputs["Color"], socket)
    return material


def write_preview():
    lines = ["[gd_scene format=3]", ""]
    for product in PRODUCTS:
        name = product[0]
        lines.append(f'[ext_resource type="PackedScene" path="res://assets/props/shop/{name}.glb" id="{name}"]')
    lines.extend(['''
[sub_resource type="Environment" id="Environment"]
background_mode = 1
background_color = Color(0.073, 0.102, 0.131, 1)
ambient_light_source = 2
ambient_light_color = Color(0.93, 0.96, 1, 1)
ambient_light_energy = 0.38
tonemap_mode = 2

[sub_resource type="StandardMaterial3D" id="PedestalMaterial"]
albedo_color = Color(0.24, 0.31, 0.36, 1)
roughness = 1.0

[sub_resource type="BoxMesh" id="PedestalMesh"]
material = SubResource("PedestalMaterial")
size = Vector3(0.251, 0.014, 0.194)

[node name="ShopProducts" type="Node3D"]

[node name="Environment" type="WorldEnvironment" parent="."]
environment = SubResource("Environment")

[node name="Key" type="DirectionalLight3D" parent="."]
rotation_degrees = Vector3(-33, 150, 0)
light_color = Color(1, 0.941, 0.851, 1)
light_energy = 0.37
shadow_enabled = true

[node name="Fill" type="DirectionalLight3D" parent="."]
rotation_degrees = Vector3(-25, -147, 0)
light_color = Color(0.82, 0.90, 1, 1)
light_energy = 0.19

[node name="OverviewCamera" type="Camera3D" parent="."]
position = Vector3(0, 0.99, -3)
rotation_degrees = Vector3(-10, 180, 0)
projection = 1
size = 1.29
current = true
'''])
    for i, product in enumerate(PRODUCTS):
        name = product[0]
        column = i % 6
        row = i // 6
        x = (2.5 - column) * .278 + (.017 if column < 2 else -.017 if column > 3 else 0)
        y = .815 - row * .291
        width, height, depth = product[-1]
        # 预览统一小件的可读尺寸，原模型仍按厘米换算为米导出。
        scale = round(.179 / max(height / 100, width / 112, depth / 95), 4)
        angle = 0.15 if i % 2 == 0 else -0.15
        lines.extend([
            f'[node name="{name}_stand" type="MeshInstance3D" parent="."]',
            f'position = Vector3({x:.4f}, {y-.007:.4f}, 0)',
            'mesh = SubResource("PedestalMesh")', '',
            f'[node name="{name}" parent="." instance=ExtResource("{name}")]',
            f'position = Vector3({x:.4f}, {y:.4f}, 0)',
            f'rotation = Vector3(0, {angle}, 0)',
            f'scale = Vector3({scale}, {scale}, {scale})', '',
        ])
    (PROJECT / "scenes/dev/shop_products.tscn").write_text("\n".join(lines), encoding="utf-8")


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    artwork = Path(args[0]).resolve()
    ASSETS.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    bpy.context.scene.unit_settings.system = "METRIC"
    objects = []
    for i, product in enumerate(PRODUCTS):
        name, kind, *_, size = product
        width, height, depth = (value / 100 for value in size)
        horizontal = kind in HORIZONTAL
        if horizontal:
            width, height = height, width
            if kind == "pen":
                width = depth
        model = Model(name, width, height, depth, horizontal)
        build_geometry(model, kind, i % 2 == 1)
        obj = model.object(material_for(name, artwork))
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.export_scene.gltf(filepath=str(ASSETS / f"{name}.glb"), export_format="GLB",
                                  use_selection=True, export_yup=True)
        obj.select_set(False)
        objects.append(obj)
    write_preview()
    if len(args) > 1:
        for i, obj in enumerate(objects):
            obj.location = ((2.5 - i % 6) * .24, 0, (.5 - i // 6) * .27)
        view_rotation = Vector((0.15, 1, .32)).to_track_quat("Z", "Y")
        for screen in bpy.data.screens:
            for area in screen.areas:
                if area.type == "VIEW_3D":
                    space = area.spaces.active
                    space.shading.type = "MATERIAL"
                    space.overlay.show_overlays = False
                    space.region_3d.view_rotation = view_rotation
                    space.region_3d.view_location = (0, 0, -.15)
                    space.region_3d.view_distance = 2.4
        bpy.ops.file.pack_all()
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(Path(args[1]).resolve()))


if __name__ == "__main__":
    main()
