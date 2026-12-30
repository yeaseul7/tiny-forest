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
    def test_rest_and_cooking_use_idle_faces(self):
        folder = ROOT / 'assets/player/c_farmer'
        with Image.open(folder / 'movement.png') as idle, Image.open(folder / 'rest.png') as rest:
            for i, top in enumerate([15, 17, 16, 15, 12, 11, 11, 11]):
                # 누워 쉴 때는 같은 얼굴의 눈 감은 대기 프레임을 쓴다.
                x = (3 if i < 3 else 1) * 48
                expected = idle.crop((x + 13, 11, x + 35, 32))
                actual = rest.crop((i * 48 + 13, top + 1, i * 48 + 35, top + 22))
                self.assertEqual(actual.tobytes(), expected.tobytes(), i)
            with Image.open(folder / 'fire_cook.png') as cooking:
                self.assertEqual(cooking.crop((5, 2, 27, 23)).tobytes(),
                                 idle.crop((157, 84, 179, 105)).tobytes())

    def test_winter_decoration_anchors(self):
        winter = ROOT / 'assets/structures/seasons/winter'
        with Image.open(winter / 'christmas_trees.png') as sheet:
            self.assertEqual(sheet.size, (192, 112))
            left, right = (sheet.crop((x, 0, x + 96, 112)) for x in (0, 96))
            self.assertNotEqual(left.tobytes(), right.tobytes())
            for tree in (left, right):
                # 수관 절단선 양쪽과 접지점 사이에 투명한 틈이 없어야 한다.
                self.assertTrue(all(tree.getpixel((48, y))[3] == 255 for y in range(93, 103)))
        with Image.open(winter / 'snowman.png') as snowman:
            self.assertEqual(snowman.getchannel('A').getbbox()[3], 38)

    def test_campfire_frames(self):
        with Image.open(ROOT / 'assets/structures/campfire.png') as sheet, \
                Image.open(ROOT / 'assets/items/campfire.png') as icon:
            self.assertEqual(sheet.size, (224, 32))
            frames = [sheet.crop((x, 0, x + 32, 32)) for x in range(0, 224, 32)]
            self.assertEqual(frames[0].tobytes(), icon.tobytes())
            self.assertEqual(len({f.crop((0, 18, 32, 32)).tobytes() for f in frames}), 1)
            self.assertEqual(len({f.tobytes() for f in frames}), 7)

    def test_life_site_icons(self):
        sites = ROOT / 'assets/structures/life'
        icons = ROOT / 'assets/items/life'
        for path in sites.glob('*.png'):
            if path.stem.endswith(('_start', '_busy')):
                base = sites / (path.stem.rsplit('_', 1)[0] + '.png')
                with self.subTest(stage=path.name), Image.open(path) as stage, Image.open(base) as idle:
                    self.assertEqual(stage.size, idle.size)
                    self.assertNotEqual(stage.tobytes(), idle.tobytes())
                continue
            if path.stem.endswith(('_ready', '_full', '_picked', '_lit', '_open')):
                continue
            with self.subTest(site=path.name), Image.open(path) as site, Image.open(icons / path.name) as icon:
                scale = 28 / max(site.size)
                size = tuple(round(n * scale) for n in site.size)
                x, y = ((32 - n) // 2 for n in size)
                body = icon.crop((x, y, x + size[0], y + size[1]))
                expected = site.resize(size, Image.Resampling.NEAREST)
                self.assertEqual(body.tobytes(), expected.tobytes())

    def test_seed_packets(self):
        items = ROOT / 'assets/items'
        packets = list(items.glob('*/*_seed.png'))
        self.assertEqual(len(packets), len({p.name for p in packets}))
        self.assertGreaterEqual(len(packets), 20)
        for path in packets:
            with self.subTest(path=path), Image.open(path) as icon:
                self.assertEqual(icon.size, (32, 32))
                self.assertEqual(icon.getchannel('A').getbbox(), (4, 2, 28, 30))

    def test_couple_front(self):
        folder = ROOT / 'assets/npcs'
        with Image.open(folder / 'farm_couple_idle.png') as front:
            face = front.crop((0, 0, 96, 36)).tobytes()
            for action, count, step, offset, foot in [
                ('rise', 6, 52, 2, 43), ('walk', 3, 52, 2, 43),
                ('tea', 4, 48, 0, 41), ('porch', 1, 48, 0, 42),
                ('idle', 1, 48, 0, 41),
            ]:
                with Image.open(folder / f'farm_couple_{action}.png') as sheet:
                    for index in range(count):
                        with self.subTest(action=action, frame=index):
                            x = (index * step + offset) * 2
                            frame = sheet.crop((x, 0, x + 96, 88 if action == "walk" else sheet.height))
                            _, top, _, bottom = frame.getchannel('A').getbbox()
                            self.assertEqual(bottom, foot * 2)
                            if action == 'tea' and index in (2, 3):
                                # 찻잔이 입을 가리는 두 자세는 해당 인물이 눈을 감은 정면과 비교한다.
                                left = (1 if index == 2 else 3) * 96
                                self.assertEqual(frame.crop((0, top, 96, top + 36)).tobytes(),
                                                 front.crop((left, 0, left + 96, 36)).tobytes())
                            else:
                                self.assertEqual(frame.crop((0, top, 96, top + 36)).tobytes(), face)

    def test_couple_rise(self):
        with Image.open(ROOT / 'assets/npcs/farm_couple_rise.png') as sheet:
            for index in range(6):
                with self.subTest(frame=index):
                    frame = sheet.crop((104 * index, 0, 104 * index + 104, 88))
                    left, top, right, bottom = frame.getchannel('A').getbbox()
                    self.assertEqual(bottom, 86)
                    self.assertGreaterEqual(right - left, 84)
                    self.assertGreaterEqual(bottom - top, 68)
            with Image.open(ROOT / 'assets/npcs/farm_couple_walk.png') as walk:
                self.assertEqual(sheet.crop((520, 0, 624, 88)).tobytes(),
                                 walk.crop((0, 0, 104, 88)).tobytes())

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
                if path.stem in ('woody', 'village_headman'):
                    count = 5
                self.assertEqual(sheet.size, (width * count, 440))
                first = sheet.crop((0, 0, width, 440))
                for i in range(count):
                    face = sheet.crop((width * i, 0, width * (i + 1), 440))
                    self.assertIsNotNone(face.getbbox())
                    if i:
                        # 표정이 바뀌어도 머리와 어깨의 실루엣, 의상은 고정한다.
                        self.assertEqual(face.getchannel('A').tobytes(), first.getchannel('A').tobytes())
                        for band in [(0, 0, width, 128), (0, 304, width, 440)]:
                            self.assertEqual(face.crop(band).tobytes(), first.crop(band).tobytes())
                    frames.add(face.tobytes())
        self.assertEqual(len(frames), 34)

    def test_couple_front_face_registration(self):
        directory = ROOT / 'assets/npcs'
        with Image.open(directory / 'farm_couple_idle.png') as idle:
            face = idle.crop((0, 0, 96, 38)).tobytes()
        for pose, width, count, x, y in [('tea', 48, 2, 0, 0), ('porch', 48, 1, 0, 1),
                                         ('walk', 52, 3, 2, 1)]:
            with Image.open(directory / f'farm_couple_{pose}.png') as sheet:
                for i in range(count):
                    left = (i * width + x) * 2
                    top = (y + int(pose == 'walk' and i == 1)) * 2
                    with self.subTest(pose=pose, frame=i):
                        self.assertEqual(sheet.crop((left, top, left + 96, top + 38)).tobytes(), face)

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

    def test_forage_ground_contact(self):
        folder = ROOT / 'assets/terrain/forage'
        # 채집물 중심에서 아래로 4px, 10px, 9px 떨어진 지면 그림자와 맞닿는다.
        for name, offset in [('pebble', 4), ('acorn', 10), ('wild_raspberry', 9), ('raspberry_bush', 9)]:
            with self.subTest(name=name), Image.open(folder / (name + '.png')) as sprite:
                left, _, right, bottom = sprite.getchannel('A').getbbox()
                self.assertLessEqual(abs(left + right - sprite.width), 1)
                self.assertLessEqual(abs(bottom - sprite.height // 2 - offset), 2)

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
            'spring/lettuce_stages.png': '26fa32bdfa25114d9509bc814b3754adda7db5146b2844bed72e2e25e2496fbf',
            'year_round/scallion_stages.png': '8e35d6383545eb1f79bef2a68d59f9fdc6dd775446c9ed1fcb575008a0d69c4a',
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
