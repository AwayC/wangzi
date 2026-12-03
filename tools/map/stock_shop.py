"""按固定货位重新生成 shop.tscn 的商品实例，保留已有家具和场景节点。"""

import json
import math
import re
import struct
import sys
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(PROJECT / "tools/blender"))
from shop_catalog import PRODUCTS

SCENE = PROJECT / "scenes/levels/demo/areas/shop.tscn"
ASSET_DIR = "assets/props/shop"
GONDOLAS = (
    (("chips_sea_salt", "lobster_chips", "chips_tomato"),
     ("biscuit_cocoa", "biscuit_rice", "raccoon_cookies")),
    (("latiao_chili", "purple_sweet_potato", "latiao_pepper"),
     ("sausage_smoked", "sausage_corn")),
    (("water_ridge",), ("water_spring",)),
    (("noodles_beef",), ("noodles_chicken",)),
)
SPECIALS = {
    "lobster_chips": ("养龙虾", "养龙虾"),
    "milk_tea": ("来杯好茶", "来杯好茶"),
    "coffee": ("加加加加不到厌倦", "加加加加不到厌倦"),
    "wild_dog_milk": ("野生狗奶", "wild_dog_milk"),
    "purple_sweet_potato": ("灭霸的爸爸叫压缩紫薯", "purple_sweet_potato"),
    "mung_bean_cake": ("绿豆饼", "mung_bean_cake"),
    "raccoon_cookies": ("火箭浣熊饼干", "raccoon_cookies"),
}


def vector(values):
    return "Vector3(" + ", ".join(f"{value:.6g}" for value in values) + ")"


def run(center, count, pitch):
    return [center + (i - (count - 1) / 2) * pitch for i in range(count)]


def model_path(sku):
    _, filename = SPECIALS.get(sku, (sku, sku))
    return f"{ASSET_DIR}/{filename}.glb"


def model_bounds(sku):
    glb = (PROJECT / model_path(sku)).read_bytes()
    length = struct.unpack_from("<I", glb, 12)[0]
    doc = json.loads(glb[20:20+length])
    bounds = [doc["accessors"][primitive["attributes"]["POSITION"]]
              for primitive in doc["meshes"][0]["primitives"]]
    return (
        [min(surface["min"][axis] for surface in bounds) for axis in range(3)],
        [max(surface["max"][axis] for surface in bounds) for axis in range(3)],
    )


class Stock:
    def __init__(self):
        self.catalog = {sku: (f"{brand}{title}", model_bounds(sku))
                        for sku, _, brand, title, *_ in PRODUCTS}
        self.catalog.update((sku, (label, model_bounds(sku)))
                            for sku, (label, _) in SPECIALS.items())
        self.nodes = []
        self.zones = {}

    def place(self, fixture, sku, slot, x, top, z, yaw=math.pi, flat=False):
        zone = self.zones.setdefault(sku, fixture)
        assert zone == fixture, f"{sku} 同时位于 {zone} 和 {fixture}"
        label, (low, high) = self.catalog[sku]
        size = tuple(b - a for a, b in zip(low, high))
        height = top + high[2] if flat else top - low[1]
        rotation = (math.pi / 2 if flat else 0, yaw, 0)
        address = f"Furniture/{fixture}/{label}"
        bounds = ", ".join(f"{v:.6g}" for v in (*low, *size))
        self.nodes.append(
            f'[node name="Stock_{sku}_{slot}" parent="{address}" instance=ExtResource("Stock_{sku}")]\n'
            f"position = {vector((x, height, z))}\n"
            f"rotation = {vector(rotation)}\n"
            f'metadata/product_id = &"{sku}"\n'
            f'metadata/product_name = "{label}"\n'
            f"metadata/product_bounds = AABB({bounds})\n\n"
        )

    def gondolas(self):
        for number, pair in enumerate(GONDOLAS, 1):
            fixture = f"Gondola{number}"
            for face, products in enumerate(pair):
                side = (-1, 1)[face]
                groups = len(products)
                spacing = 2.34 / groups
                count, pitch = {1: (5, .48), 2: (5, .20), 3: (4, .18)}[groups]
                for sku, center in zip(products, run(0, groups, spacing)):
                    for tier in range(4):
                        for column, z in enumerate(run(center, count, pitch)):
                            self.place(fixture, sku, f"{tier}_{column}", side*.256,
                                       .155+tier*.36, z, -side*math.pi/2,
                                       flat=sku.startswith("sausage"))

    def wall_shelves(self):
        for bay, center in enumerate(run(0, 6, .9)):
            sku = "milk_tea" if bay < 3 else "coffee"
            for tier in (2, 3):
                for column, x in enumerate(run(center, 3, .22)):
                    self.place("RearWallShelf", sku, f"{bay}_{tier}_{column}",
                               x, .1425+tier*.435, .142)
        for bay, center in enumerate(run(0, 6, .9)[1:4], start=1):
            for column, x in enumerate(run(center, 3, .22)):
                for row, z in enumerate((.142, .03)):
                    self.place("RearWallShelf", "mung_bean_cake", f"{bay}_{column}_{row}",
                               x, .1425+.435, z)
        milk = ("milk_classic", "milk_cocoa", "wild_dog_milk", "wild_dog_milk")
        for bay, (x_center, sku) in enumerate(zip(run(0, 4, .929), milk)):
            count, pitch = (3, .27) if sku == "wild_dog_milk" else (6, .126)
            for tier in range(1, 4):
                for column, x in enumerate(run(x_center, count, pitch)):
                    self.place("EastWallShelf", sku, f"{bay}_{tier}_{column}",
                               x, .1425+tier*.435, .142)

    def cold_cases(self):
        for tier, sku in enumerate(("soda_cola", "soda_lime", "tea_lemon", "tea_peach")):
            for column, x in enumerate(run(0, 6, .125)):
                for row, z in enumerate((.164, .069, -.026)):
                    self.place("DrinkCooler", sku, f"{column}_{row}", x, .3225+tier*.34, z)
        for center, sku in ((-.505, "icecream_cocoa"), (.505, "icecream_berry")):
            for column, x in enumerate(run(center, 4, .19)):
                for row, z in enumerate(run(0, 5, .109)):
                    self.place("WindowFreezer", sku, f"{column}_{row}", x, .62, z, flat=True)

    def checkout(self):
        trays = (
            (-.56, ("pen_clear", "pen_mint"), .15),
            (.56, ("eraser_paper", "eraser_duo"), .075),
        )
        for z, styles, pitch in trays:
            for column, x in enumerate(run(-.225, 3, pitch)):
                for row, pz in enumerate(run(z, 6, .034)):
                    sku = styles[row // 3]
                    self.place("Checkout", sku, f"{column}_{row}", x, .97, pz, flat=True)

    def write(self):
        parts = re.split(r"(?m)(?=^\[)", SCENE.read_text(encoding="utf-8"))
        kept = [part for part in parts if 'id="Stock_' not in part
                and 'instance=ExtResource("Stock_' not in part
                and 'metadata/stock_group = true' not in part]
        first_subresource = next(i for i, part in enumerate(kept) if part.startswith("[sub_resource"))
        assets = "".join(
            f'[ext_resource type="PackedScene" path="res://{model_path(sku)}" id="Stock_{sku}"]\n'
            for sku in self.zones
        )
        kept.insert(first_subresource, assets + "\n")
        groups = "".join(
            f'[node name="{self.catalog[sku][0]}" type="Node3D" parent="Furniture/{fixture}"]\n'
            'metadata/stock_group = true\n\n'
            for sku, fixture in self.zones.items()
        )
        SCENE.write_text("".join(kept).rstrip() + "\n\n" + groups + "".join(self.nodes).rstrip() + "\n",
                         encoding="utf-8")
        print(f"{len(self.nodes)} 件商品，{len(self.zones)} 个款式")


if __name__ == "__main__":
    stock = Stock()
    stock.gondolas()
    stock.wall_shelves()
    stock.cold_cases()
    stock.checkout()
    stock.write()
