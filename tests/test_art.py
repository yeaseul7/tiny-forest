"""외부 제작 PNG와 AtlasTexture의 읽기 전용 규격 검증. 원화를 생성하지 않는다."""
import hashlib
import json
import re
import unittest
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
CONTRACT = json.loads((ROOT / 'assets/asset_contract.json').read_text())


class ArtTests(unittest.TestCase):
    def test_couple_front(self):
        folder = ROOT / 'assets/npcs'
        with Image.open(folder / 'farm_couple_idle.png') as front:
            face = front.crop((0, 0, 48, 18)).tobytes()
            for action, count, step, offset, foot in [
                ('rise', 6, 52, 2, 43), ('walk', 3, 52, 2, 43),
                ('tea', 4, 48, 0, 41), ('porch', 1, 48, 0, 42),
                ('idle', 1, 48, 0, 41),
            ]:
                with Image.open(folder / f'farm_couple_{action}.png') as sheet:
                    for index in range(count):
                        with self.subTest(action=action, frame=index):
                            x = index * step + offset
                            frame = sheet.crop((x, 0, x + 48, 44 if action == "walk" else sheet.height))
                            _, top, _, bottom = frame.getchannel('A').getbbox()
                            self.assertEqual(bottom, foot)
                            if action == 'tea' and index in (2, 3):
                                # 찻잔이 입을 가리는 두 자세는 해당 인물이 눈을 감은 정면과 비교한다.
                                left = (1 if index == 2 else 3) * 48
                                self.assertEqual(frame.crop((0, top, 48, top + 16)).tobytes(),
                                                 front.crop((left, 0, left + 48, 16)).tobytes())
                            else:
                                self.assertEqual(frame.crop((0, top, 48, top + 18)).tobytes(), face)

    def test_couple_rise(self):
        with Image.open(ROOT / 'assets/npcs/farm_couple_rise.png') as sheet:
            for index in range(6):
                with self.subTest(frame=index):
                    frame = sheet.crop((52 * index, 0, 52 * index + 52, 44))
                    left, top, right, bottom = frame.getchannel('A').getbbox()
                    self.assertEqual(bottom, 43)
                    self.assertGreaterEqual(right - left, 42)
                    self.assertGreaterEqual(bottom - top, 34)
            with Image.open(ROOT / 'assets/npcs/farm_couple_walk.png') as walk:
                self.assertEqual(sheet.crop((260, 0, 312, 44)).tobytes(),
                                 walk.crop((0, 0, 52, 44)).tobytes())

    def test_png_contract(self):
        for spec in CONTRACT['assets']:
            with self.subTest(path=spec['path']), Image.open(ROOT / spec['path']) as image:
                self.assertEqual(image.format, 'PNG')
                self.assertEqual(list(image.size), spec['size'])
                self.assertEqual(image.mode, 'RGBA')
                allowed = {0, 65, 90, 255} if spec['alpha'] == 'shadow' else {0, 255}
                alpha = image.getchannel('A')
                self.assertLessEqual(set(alpha.getdata()), allowed)
                if spec['category'] == 'items':
                    self.assertIsNotNone(alpha.getbbox(), '아이템 그림이 완전히 투명함')

    def test_dialogue_portraits(self):
        portraits = ROOT / 'assets/portraits'
        specs = {entry['path']: entry for entry in CONTRACT['assets']}
        frames = set()
        sheets = [portraits / (name + '.png') for name in
                  ('village_headman', 'shopkeeper', 'woody', 'seongho', 'eunju', 'farmer_thought')]
        sheets.append(ROOT / 'assets/npcs/sundeok_portrait.png')
        for path in sheets + sorted(portraits.glob('farm_couple*.png')):
            with self.subTest(path=path.name), Image.open(path) as sheet:
                spec = specs[path.relative_to(ROOT).as_posix()]
                self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), spec['sha256'])
                width, count = (440, 4) if path in sheets else (560, 1)
                self.assertEqual(sheet.size, (width * count, 440))
                for i in range(count):
                    face = sheet.crop((width * i, 0, width * (i + 1), 440))
                    self.assertIsNotNone(face.getbbox())
                    frames.add(face.tobytes())
        self.assertEqual(len(frames), 32)

    def test_couple_front_face_registration(self):
        directory = ROOT / 'assets/npcs'
        with Image.open(directory / 'farm_couple_idle.png') as idle:
            face = idle.crop((0, 0, 48, 19)).tobytes()
        for pose, width, count, x, y in [('tea', 48, 2, 0, 0), ('porch', 48, 1, 0, 1),
                                         ('walk', 52, 3, 2, 1)]:
            with Image.open(directory / f'farm_couple_{pose}.png') as sheet:
                for i in range(count):
                    left = i * width + x
                    top = y + int(pose == 'walk' and i == 1)
                    with self.subTest(pose=pose, frame=i):
                        self.assertEqual(sheet.crop((left, top, left + 48, top + 19)).tobytes(), face)

    def test_atlas_regions_fit_source(self):
        resources = list((ROOT / 'assets/player').rglob('*.tres')) + list((ROOT / 'assets/npcs').glob('*_frames.tres')) + list((ROOT / 'assets/items').rglob('*_frames.tres')) + list((ROOT / 'assets/field_events').glob('*.tres')) + list((ROOT / 'assets/effects').glob('*.tres'))
        for path in resources:
            text = path.read_text()
            texture_references = re.findall(
                r'\[ext_resource type="Texture2D"(?: uid="[^"]+")? path="res://([^"]+)" id="([^"]+)"\]', text
            )
            textures = {resource_id: target for target, resource_id in texture_references}
            for source, coords in re.findall(r'atlas = ExtResource\("([^"]+)"\)\s+region = Rect2\(([^)]+)\)', text):
                x, y, w, h = map(float, coords.split(','))
                with self.subTest(resource=str(path), region=coords), Image.open(ROOT / textures[source]) as image:
                    self.assertGreater(w, 0)
                    self.assertGreater(h, 0)
                    self.assertGreaterEqual(x, 0)
                    self.assertGreaterEqual(y, 0)
                    self.assertLessEqual(x + w, image.width)
                    self.assertLessEqual(y + h, image.height)
                    self.assertTrue(all(value.is_integer() for value in (x, y, w, h)))

    def test_category_paths_and_resource_references(self):
        for directory in ('player', 'terrain', 'structures', 'crops', 'items', 'ui'):
            self.assertTrue((ROOT / 'assets' / directory).is_dir())
        resources = list((ROOT / 'config/art').glob('*.tres')) + list((ROOT / 'config/items').glob('*.tres'))
        for path in resources:
            for target in re.findall(r'path="res://([^"]+)"', path.read_text()):
                self.assertTrue((ROOT / target).is_file(), (path, target))

    def test_png_import_is_lossless_without_mipmaps(self):
        for spec in CONTRACT['assets']:
            path = ROOT / (spec['path'] + '.import')
            with self.subTest(path=spec['path']):
                self.assertTrue(path.exists())
                text = path.read_text()
                self.assertIn('compress/mode=0', text)
                self.assertIn('mipmaps/generate=false', text)

    def test_shadow_is_separate_and_grounded(self):
        with Image.open(ROOT / 'assets/player/shadow.png') as shadow:
            box = shadow.getbbox()
            self.assertIsNotNone(box)
            self.assertGreaterEqual(box[1], 42)
            self.assertTrue(any(0 < a < 255 for a in shadow.getchannel('A').getdata()))

    def test_scallion_stage_alignment(self):
        with Image.open(ROOT / 'assets/crops/year_round/scallion_stages.png') as sheet:
            side = sheet.height
            for stage in range(sheet.width // side):
                frame = sheet.crop((stage * side, 0, (stage + 1) * side, side))
                left, top, right, bottom = frame.getchannel('A').getbbox()
                with self.subTest(stage=stage):
                    self.assertLessEqual(abs(left + right - side), 1)
                    self.assertLessEqual(abs(top + bottom - side), 1)

    def test_scallion_inventory_icon_fits_slot(self):
        with Image.open(ROOT / 'assets/items/year_round/scallion_produce.png') as icon:
            alpha = icon.getchannel('A')
            left, top, right, bottom = alpha.getbbox()
            self.assertLessEqual(abs(left + right - icon.width), 1)
            self.assertLessEqual(abs(top + bottom - icon.height), 1)
            self.assertGreaterEqual(bottom - top, 25)
            # 이웃 셀의 픽셀 조각이 함께 잘려 나오면 본체 옆에 빈 열이 생긴다.
            columns, _ = alpha.getprojection()
            self.assertTrue(all(columns[left:right]))

    def test_soil_connections_and_texture_variants(self):
        terrain = ROOT / 'assets/terrain'
        with Image.open(terrain / 'tilled_natural.png') as dry, Image.open(terrain / 'wet_natural.png') as wet:
            for atlas in (dry, wet):
                rows = [atlas.crop((0, y * 32, 32, (y + 1) * 32)) for y in range(47)]
                self.assertEqual(len({row.tobytes() for row in rows}), 47)
                variants = [atlas.crop((x * 32, 46 * 32, (x + 1) * 32, 47 * 32)) for x in range(8)]
                self.assertEqual(len({tile.tobytes() for tile in variants}), 8)
            alpha = wet.getchannel('A')
            self.assertEqual(alpha.crop((0, 46 * 32, 32, 47 * 32)).getextrema(), (255, 255))
            self.assertEqual(alpha.crop((0, 0, 32, 32)).getextrema(), (0, 255))

    def test_retired_undergrowth_assets_are_not_loaded(self):
        terrain = ROOT / 'assets/terrain'
        paths = [terrain / 'undergrowth.png'] + [terrain / 'seasons' / season / 'undergrowth.png' for season in ('summer', 'autumn', 'winter')]
        for path in paths:
            with self.subTest(path=path):
                self.assertFalse(path.exists())
                self.assertFalse(Path(str(path) + '.import').exists())
        art_config = (ROOT / 'config/art/default_farm_art.tres').read_text()
        art_script = (ROOT / 'config/art/farm_art.gd').read_text()
        self.assertNotIn('undergrowth', art_config)
        self.assertNotIn('undergrowth', art_script)

    def test_seasonal_world_sheets(self):
        assets = ROOT / 'assets'
        paths = [
            'terrain/terrain.png', 'terrain/footpath.png', 'terrain/bed_rim.png',
            'structures/woodland_trees.png', 'structures/cherry_blossom_trees.png',
            'terrain/meadow_details.png', 'terrain/spring_wildflowers.png',
            'effects/oak_leaf.png', 'effects/cherry_petal.png', 'terrain/forage/vine.png',
        ]
        for source in map(Path, paths):
            with Image.open(assets / source) as spring:
                variants = {spring.tobytes()}
                for season in ('summer', 'autumn', 'winter'):
                    path = assets / source.parent / 'seasons' / season / source.name
                    with self.subTest(path=path), Image.open(path) as image:
                        self.assertEqual(image.size, spring.size)
                        self.assertIsNotNone(image.getbbox())
                        variants.add(image.tobytes())
                        if source.name in ('footpath.png', 'bed_rim.png'):
                            self.assertEqual(image.getchannel('A').tobytes(), spring.getchannel('A').tobytes())
                        if source.name in ('terrain.png', 'meadow_details.png'):
                            rect = (0, 32, 128, 96) if source.name == 'terrain.png' else (64, 0, 96, 32)
                            self.assertEqual(image.crop(rect).tobytes(), spring.crop(rect).tobytes())
                self.assertEqual(len(variants), 4, source)

    def test_common_crop_base_frames_match_art_record(self):
        sheets = {
            'spring/lettuce_stages.png': '99bd3b605941f6b1903c539f55275d1062a1f2d2421a07ae906878ad51159bf1',
            'year_round/scallion_stages.png': '32c77e117e70c55beeb9927b01621f79bc53a8a41ef131b97290f33a55c4fcd9',
        }
        for path, expected in sheets.items():
            with self.subTest(path=path), Image.open(ROOT / 'assets/crops' / path) as sheet:
                original = sheet.crop((0, 0, 160, 32))
                self.assertEqual(hashlib.sha256(original.tobytes()).hexdigest(), expected)

    def test_repeat_harvest_frames_at_game_size(self):
        for resource in (ROOT / 'config/crops').glob('*.tres'):
            text = resource.read_text()
            cycles = re.search(r'^harvests_per_plant = ([23])$', text, re.M)
            if not cycles:
                continue
            path = re.search(r'path="res://([^"]+_stages.png)"', text)[1]
            with self.subTest(crop=resource.stem), Image.open(ROOT / path) as sheet:
                for cut in range(5, 5 + 3 * (int(cycles[1]) - 1), 3):
                    frames = []
                    for frame in range(cut, cut + 3):
                        side = sheet.height
                        tile = sheet.crop((frame * side, 0, (frame + 1) * side, side))
                        tile = tile.resize((24, 24), Image.Resampling.NEAREST)
                        self.assertIsNotNone(tile.getchannel('A').getbbox())
                        frames.append(tile.tobytes())
                    self.assertEqual(len(set(frames)), 3, '밑동·재성장·재성숙 원화')

    def test_validation_does_not_import_legacy_generator(self):
        self.assertNotIn('ImageDraw', Path(__file__).read_text().split('class ArtTests')[0])
        self.assertEqual(CONTRACT['selected_front_design'], 'C')


if __name__ == '__main__':
    unittest.main()
