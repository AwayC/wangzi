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
    ("chips_sea_salt", "chips_tomato"),
    ("biscuit_cocoa", "biscuit_rice"),
    ("latiao_chili", "latiao_pepper"),
    ("noodles_beef", "noodles_chicken"),
)


def vector(values):
    return "Vector3(" + ", ".join(f"{value:.6g}" for value in values) + ")"


def run(center, count, pitch):
    return [center + (i - (count - 1) / 2) * pitch for i in range(count)]


def model_bounds(sku):
    glb = (PROJECT / ASSET_DIR / f"{sku}.glb").read_bytes()
    length = struct.unpack_from("<I", glb, 12)[0]
    doc = json.loads(glb[20:20+length])
    primitive, = doc["meshes"][0]["primitives"]
    bounds = doc["accessors"][primitive["attributes"]["POSITION"]]
    return bounds["min"], bounds["max"]


class Stock:
    def __init__(self):
        self.catalog = {sku: (f"{brand}{title}", model_bounds(sku))
                        for sku, _, brand, title, *_ in PRODUCTS}
        self.nodes = []
        self.zones = {}

    def place(self, fixture, sku, slot, x, top, z, yaw=math.pi, flat=False):
        zone = self.zones.setdefault(sku, fixture)
        assert zone == fixture, f"{sku} 同时位于 {zone} 和 {fixture}"
        label, (low, high) = self.catalog[sku]
        size = tuple(b - a for a, b in zip(low, high))
        height = top + high[2] if flat else top - low[1]
        rotation = (math.pi / 2 if flat else 0, yaw, 0)
        address = f"Furniture/{fixture}"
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
            for face, sku in enumerate(pair):
                side = (-1, 1)[face]
                _, (low, high) = self.catalog[sku]
                pitch = max(high[0] - low[0] + .027, .155)
                for tier in range(4):
                    count = min(int(2.49 / pitch), 14) - (tier == 0)
                    for column, z in enumerate(run(0, count, pitch)):
                        self.place(fixture, sku, f"{tier}_{column}", side*.256,
                                   .155+tier*.36, z, -side*math.pi/2)

    def wall_shelves(self):
        drinks = ("water_ridge", "water_ridge", "water_spring",
                  "milk_classic", "milk_classic", "milk_cocoa")
        for bay, (center, sku) in enumerate(zip(run(0, 6, .9), drinks)):
            tiers = range(3) if sku.startswith("water") else range(1, 4)
            for tier in tiers:
                for column, x in enumerate(run(center, 7, .101)):
                    self.place("RearWallShelf", sku, f"{bay}_{tier}_{column}",
                               x, .1425+tier*.435, .142)
        for bay, x_center in enumerate(run(0, 4, .929)):
            sku = "sausage_smoked" if bay < 2 else "sausage_corn"
            for tier in range(1, 4):
                for column, x in enumerate(run(x_center, 4, .19)):
                    for row, z in enumerate((.095, .03)):
                        self.place("EastWallShelf", sku, f"{bay}_{tier}_{column}_{row}",
                                   x, .1425+tier*.435, z, flat=True)

    def cold_cases(self):
        for tier, sku in enumerate(("tea_lemon", "tea_peach", "soda_cola", "soda_lime")):
            for column, x in enumerate(run(0, 8, .089)):
                for row, z in enumerate((.164, .069, -.026)):
                    self.place("DrinkCooler", sku, f"{column}_{row}", x, .3225+tier*.34, z)
        for center, sku in ((-.505, "icecream_cocoa"), (.505, "icecream_berry")):
            for column, x in enumerate(run(center, 4, .19)):
                for row, z in enumerate(run(0, 5, .109)):
                    self.place("WindowFreezer", sku, f"{column}_{row}", x, .62, z, flat=True)

    def checkout(self):
        for x, z, sku in ((-.225, -.56, "pen_clear"), (.225, -.56, "pen_mint"),
                          (-.225, .56, "eraser_paper"), (.225, .56, "eraser_duo")):
            is_pen = sku.startswith("pen")
            for column, px in enumerate(run(x, 1 if is_pen else 3, .075)):
                for row, pz in enumerate(run(z, 5 if is_pen else 3, .034)):
                    self.place("Checkout", sku, f"{column}_{row}", px, .97, pz, flat=True)

    def write(self):
        assert self.catalog.keys() == self.zones.keys()
        parts = re.split(r"(?m)(?=^\[)", SCENE.read_text(encoding="utf-8"))
        kept = [part for part in parts if 'id="Stock_' not in part
                and 'instance=ExtResource("Stock_' not in part]
        first_subresource = next(i for i, part in enumerate(kept) if part.startswith("[sub_resource"))
        assets = "".join(
            f'[ext_resource type="PackedScene" path="res://{ASSET_DIR}/{sku}.glb" id="Stock_{sku}"]\n'
            for sku in self.catalog
        )
        kept.insert(first_subresource, assets + "\n")
        SCENE.write_text("".join(kept).rstrip() + "\n\n" + "".join(self.nodes).rstrip() + "\n",
                         encoding="utf-8")
        print(f"{len(self.nodes)} 件商品，{len(self.catalog)} 个款式")


if __name__ == "__main__":
    stock = Stock()
    stock.gondolas()
    stock.wall_shelves()
    stock.cold_cases()
    stock.checkout()
    stock.write()
