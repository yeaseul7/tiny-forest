"""우디의 승인된 원화와 도구 시트를 발선에 맞춰 작업 PNG로 내보낸다. 게임에서는 실행하지 않는다."""

from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[2]
NPC = ASSETS / "npcs"
CELL = (128, 116)
NEAREST = Image.Resampling.NEAREST


def read(path):
    return Image.open(path).convert("RGBA")


def save_strip(name, frames):
    strip = Image.new("RGBA", (CELL[0] * len(frames), CELL[1]))
    for index, frame in enumerate(frames):
        strip.paste(frame, (index * CELL[0], 0))
    strip.save(NPC / name)


def planing():
    source = read(HERE / "planing_source.png")
    source.putalpha(source.getchannel("A").point(lambda value: 255 if value >= 160 else 0))
    # 최초 자세의 신발을 모든 프레임에 고정한다. 손과 대패는 같은 작업면을 따라간다.
    palette = list(dict.fromkeys(p[:3] for p in read(NPC / "woody.png").getdata() if p[3]))
    swatches = Image.new("P", (1, 1))
    swatches.putpalette(bytes(v for c in palette + [palette[0]] * (256 - len(palette)) for v in c))
    frames = []
    for index, center in enumerate([291, 846, 1400, 1928]):
        # 100:15 최근접 축소. 원본에서 발이 닿는 y는 604다.
        rect = (center - 427, 604 - 747, center + 427, 604 + 27)
        pose = source.crop(rect).resize(CELL, NEAREST)
        quantized = pose.convert("RGB").quantize(palette=swatches, dither=Image.Dither.NONE).convert("RGBA")
        quantized.putalpha(pose.getchannel("A"))
        # 이웃 셀이 잘려 들어오지 않도록 원본 열 경계 밖은 비운다.
        x1 = max(0, round((543 * index - rect[0]) * CELL[0] / 854))
        x2 = min(CELL[0], round((543 * (index + 1) - rect[0]) * CELL[0] / 854))
        frame = Image.new("RGBA", CELL)
        frame.alpha_composite(quantized.crop((x1, 0, x2, CELL[1])), (x1, 0))
        if frames:
            frame.paste(frames[0].crop((0, 103, CELL[0], CELL[1])), (0, 103))
        frames.append(frame)
    return frames


def splitting():
    events = read(HERE.parent / "shop-repair" / "woody_events.png")
    poses = [events.crop((i * 64, 0, (i + 1) * 64, 108)) for i in range(3)]
    # 기존 수리 자세에서 작은 망치와 불꽃만 분리해 원래 소매·손·얼굴을 그대로 쓴다.
    erase = [
        [(0, 30), (16, 30), (19, 41), (15, 44), (17, 46), (14, 48), (0, 48)],
        [(42, 66), (63, 62), (63, 95), (41, 95), (40, 80), (39, 78), (41, 76)],
        [(44, 51), (63, 51), (63, 70), (46, 69), (44, 64), (46, 61), (42, 60)],
    ]
    for pose, polygon in zip(poses, erase):
        ImageDraw.Draw(pose).polygon(polygon, fill=(0, 0, 0, 0))

    swing = read(ASSETS / "items/axe_work.png")
    log = read(ASSETS / "items/wood.png").rotate(-135, resample=NEAREST, expand=True)
    log = log.crop(log.getbbox()).resize((13, 19), NEAREST)
    split = read(ASSETS / "items/split_firewood.png")
    split = split.crop(split.getbbox()).resize((25, 13), NEAREST)
    # 우디 수리 프레임, 기존 도끼 프레임, 도끼 자루의 손잡이, 우디 손의 중심.
    keys = [
        (2, 0, (27, 39), (41, 65)),
        (0, 1, (31, 31), (16, 50)),
        (0, 2, (33, 23), (16, 50)),
        (1, 5, (26, 39), (39, 76)),
        (1, 3, (31, 41), (39, 76)),
        (2, 0, (27, 39), (41, 65)),
    ]
    frames = []
    for index, (body, tool, grip, hand) in enumerate(keys):
        frame = Image.new("RGBA", CELL)
        # 장작은 별도로 놓인 받침대 윗면에 고정한다. 타격 후 갈라진 단면이 보인다.
        if index in (4, 5):
            frame.alpha_composite(split, (85, 91))
        else:
            frame.alpha_composite(log, (91, 84))
        sprite = swing.crop((tool * 48, 128, (tool + 1) * 48, 192)).resize((84, 112), NEAREST)
        tool_position = (32 + hand[0] - round(grip[0] * 1.75), 6 + hand[1] - round(grip[1] * 1.75))
        frame.alpha_composite(sprite, tool_position)
        frame.alpha_composite(poses[body], (32, 6))
        frames.append(frame)
    return frames


if __name__ == "__main__":
    save_strip("woody_plane.png", planing())
    save_strip("woody_split.png", splitting())
