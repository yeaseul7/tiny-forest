"""PNG 납품 규격과 타일 연결·재생성 검증. 표준 unittest만 사용한다."""

import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageColor

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("generate_assets", ROOT / "tools/generate_assets.py")
art = importlib.util.module_from_spec(spec)
spec.loader.exec_module(art)


class ArtTests(unittest.TestCase):
    def test_dimensions(self):
        sizes = {"terrain/grass.png": (32, 32), "terrain/soil.png": (32, 32),
                 "terrain/tilled.png": (32, 32), "terrain/terrain.png": (128, 96),
                 "terrain/grass_soil.png": (256, 192), "terrain/tilled_variants.png": (256, 32),
                 "terrain/tilled_connected.png": (256, 512),
                 "terrain/untilled.png": (128, 32), "terrain/woodland_trees.png": (192, 112),
                 "terrain/grass_corners.png": (32, 32), "terrain/wooden_fence.png": (64, 64),
                 "effects/hoe_dust.png": (192, 32),
                 "player/farmer.png": (256, 128), "player/farmer_hoe.png": (288, 192)}
        sizes.update({"player/farmer_hands.png": (288, 192), "items/hoe_work.png": (288, 192),
                      "items/held_items.png": (64, 48), "items/hoe.png": (32, 32),
                      "items/lettuce_seed.png": (32, 32), "items/watering_can.png": (32, 32)})
        for name, size in sizes.items():
            with Image.open(art.ASSETS / name) as image:
                self.assertEqual(image.size, size, name)
                self.assertEqual(image.mode, "RGBA", name)

    def test_palette_and_no_antialiasing(self):
        manifest = json.loads((art.ASSETS / "manifest.json").read_text())
        colors = {ImageColor.getrgb(c) + (255,) for c in manifest["palette"].values()}
        colors.add((0, 0, 0, 0))
        for folder in ("terrain", "player", "effects", "items"):
            for path in (art.ASSETS / folder).glob("*.png"):
                with Image.open(path) as image:
                    self.assertLessEqual(set(image.getdata()), colors, path.name)

    def test_character_frames_stay_inside_cells(self):
        with Image.open(art.ASSETS / "player/farmer.png") as sheet:
            for row in range(4):
                for col in range(8):
                    cell = sheet.crop((col * 32, row * 32, col * 32 + 32, row * 32 + 32))
                    box = cell.getbbox()
                    self.assertIsNotNone(box)
                    self.assertTrue(box[0] > 0 and box[1] > 0 and box[2] < 32 and box[3] < 32, (row, col, box))

    def test_directions_and_animation_frames_are_distinct(self):
        with Image.open(art.ASSETS / "player/farmer.png") as sheet:
            rows = []
            for row in range(4):
                cells = [sheet.crop((col * 32, row * 32, col * 32 + 32, row * 32 + 32)).tobytes() for col in range(8)]
                rows.append(cells[0])
                self.assertGreaterEqual(len(set(cells[:4])), 2, "Idle breathing or blinking")
                self.assertGreaterEqual(len(set(cells[4:])), 3, "Walk poses")
            self.assertEqual(len(set(rows)), 4, "Four separately drawn directions")

    def test_hoe_animation_has_six_poses_per_direction(self):
        with Image.open(art.ASSETS / "player/farmer_hoe.png") as sheet:
            for row in range(4):
                cells = [sheet.crop((col * 48, row * 48, col * 48 + 48, row * 48 + 48)) for col in range(6)]
                self.assertGreaterEqual(len({cell.tobytes() for cell in cells}), 4)
                for cell in cells:
                    box = cell.getbbox()
                    self.assertTrue(box[0] > 0 and box[1] > 0 and box[2] < 48 and box[3] < 48, (row, box))

    def test_tools_are_separate_from_body_sprites(self):
        metal = {ImageColor.getrgb(art.C[name]) + (255,) for name in ("tool_metal", "tool_metal_light")}
        for name in ("farmer_hoe.png", "farmer_hands.png"):
            with Image.open(art.ASSETS / "player" / name) as body:
                self.assertFalse(set(body.getdata()) & metal, "Body sprite must not include equipment")
        with Image.open(art.ASSETS / "items/hoe_work.png") as tool:
            self.assertTrue(set(tool.getdata()) & metal)

    def test_dust_burst_dissipates_without_clipping(self):
        with Image.open(art.ASSETS / "effects/hoe_dust.png") as sheet:
            cells = [sheet.crop((i * 32, 0, (i + 1) * 32, 32)) for i in range(6)]
            self.assertIsNone(cells[-1].getbbox())
            self.assertGreater(cells[2].getchannel("A").histogram()[255], cells[0].getchannel("A").histogram()[255])
            self.assertEqual(len({cell.tobytes() for cell in cells}), 6)
            for cell in cells[:-1]:
                box = cell.getbbox()
                self.assertTrue(box[0] > 0 and box[1] > 0 and box[2] < 32 and box[3] < 32)

    def test_grass_edges_connect_in_every_neighborhood(self):
        masks = {mask: art.grass_mask(mask) for mask in {art.normalize(i) for i in range(256)}}
        self.assertEqual(len(masks), 47)
        # 인접한 두 잔디 칸 주변 10개 칸의 모든 조합을 가로·세로로 검증한다.
        for vertical in (False, True):
            width, height = (3, 4) if vertical else (4, 3)
            centers = [(1, 1), (1, 2) if vertical else (2, 1)]
            slots = [(x, y) for y in range(height) for x in range(width) if (x, y) not in centers]
            for combination in range(1 << len(slots)):
                cells = set(centers)
                cells.update(slot for index, slot in enumerate(slots) if combination & (1 << index))
                images = []
                for cx, cy in centers:
                    mask = sum(bit for dx, dy, bit in art.NEIGHBORS if (cx + dx, cy + dy) in cells)
                    images.append(masks[art.normalize(mask)])
                edge_a = [images[0].getpixel((p, 31) if vertical else (31, p)) for p in range(32)]
                edge_b = [images[1].getpixel((p, 0) if vertical else (0, p)) for p in range(32)]
                self.assertEqual(edge_a, edge_b, (vertical, combination))

    def test_variants_share_the_same_edges(self):
        for kind in ("grass", "soil", "tilled"):
            images = [art.terrain(kind, variant) for variant in range(4)]
            for x, y in [(x, y) for y in range(32) for x in range(32) if x in (0, 31) or y in (0, 31)]:
                self.assertEqual(len({image.getpixel((x, y)) for image in images}), 1, (kind, x, y))

    def test_tilled_cells_connect_without_gaps(self):
        with Image.open(art.ASSETS / "terrain/tilled_variants.png") as atlas:
            tiles = [atlas.crop((i * 32, 0, (i + 1) * 32, 32)) for i in range(8)]
            self.assertEqual(len({tile.tobytes() for tile in tiles}), 8)
            for tile in tiles:
                # 내부 타일은 가장자리까지 경작된 흙이 차 있어야 한다.
                for x, y in [(x, y) for y in range(32) for x in range(32) if x in (0, 1, 31) or y in (0, 1, 31)]:
                    self.assertIn(tile.getpixel((x, y)), {ImageColor.getrgb(art.C[name]) + (255,) for name in ("tilled", "furrow_edge")})
        for variant in range(8):
            connected = art.tilled_tile(variant, 15)
            isolated = art.tilled_tile(variant, 0)
            self.assertEqual(connected.getpixel((31, 16)), ImageColor.getrgb(art.C["tilled"]) + (255,))
            self.assertEqual(isolated.getpixel((31, 16)), ImageColor.getrgb(art.C["furrow"]) + (255,))

    def test_reproducible_outputs(self):
        original = art.ASSETS
        try:
            with tempfile.TemporaryDirectory() as directory:
                art.ASSETS = Path(directory)
                art.main()
                for path in art.ASSETS.rglob("*"):
                    if path.is_file():
                        self.assertEqual(path.read_bytes(), (original / path.relative_to(art.ASSETS)).read_bytes(), path.name)
        finally:
            art.ASSETS = original


if __name__ == "__main__":
    unittest.main()
