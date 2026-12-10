"""생성 원본의 동작 부위를 기존 필드 정면에 맞추고 승인용 시트와 미리보기를 만든다."""
from pathlib import Path
from PIL import Image

HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[1]
NEAREST = Image.Resampling.NEAREST
RESIDENTS = [
    ("headman", "village_headman", "nod", 4, 300, 250, 2.5),
    ("shopkeeper", "shopkeeper", "dust", 6, 250, 150, 1.5),
    ("woody", "woody", "plane", 4, 300, 170, 2),
]


def band(image, start, end):
    return image.crop((0, start, image.width, end))


def palette_for(reference, extra):
    colors = list(dict.fromkeys(p[:3] for p in reference.getdata() if p[3]))
    colors.extend(extra)
    palette = Image.new("P", (1, 1))
    palette.putpalette(bytes(v for c in colors + [colors[0]] * (256-len(colors)) for v in c))
    return palette


class Strip:
    """원본의 각 포즈를 두 신발 중심에 정렬하고 같은 배율로 꺼낸다."""

    def __init__(self, name, count, palette):
        self.image = Image.open(HERE / (name + "_source.png")).convert("RGBA")
        alpha = self.image.getchannel("A").point(lambda a: 255 if a >= 160 else 0)
        self.image.putalpha(alpha)
        self.centers = []
        for col in range(count):
            lo, hi = (round(self.image.width * i / count) for i in (col, col+1))
            mask = alpha.crop((lo, 0, hi, alpha.height))
            bottom = mask.getbbox()[3]
            x1, _, x2, _ = mask.crop((0, bottom-20, hi-lo, bottom)).getbbox()
            self.centers.append(lo + (x1+x2)//2)
        self.palette = palette

    def part(self, index, top, bottom, source_width, height, logical_width=48):
        x = self.centers[index] - source_width//2
        part = self.image.crop((x, top, x+source_width, bottom))
        part = part.resize((logical_width, height), NEAREST)
        result = part.convert("RGB").quantize(palette=self.palette, dither=Image.Dither.NONE).convert("RGBA")
        result.putalpha(part.getchannel("A"))
        return result


def headman_frames(ref):
    # 손을 등 뒤로 감춘 자리는 같은 원화에서 손 바로 아래의 바지 윤곽으로 잇는다.
    lower = ref.copy()
    lower.paste((0, 0, 0, 0), (0, 0, 48, 78))
    for y in range(70, 78):
        lower.paste(band(ref, 78, 79), (0, y))

    head = band(ref, 0, 45)
    shirt = band(ref, 45, 70)
    # 소맷단 아래로 나온 두 손만 가리고 가운데 셔츠 밑단은 보존한다.
    shirt.paste((0, 0, 0, 0), (0, 23, 10, 25))
    shirt.paste((0, 0, 0, 0), (38, 23, 48, 25))

    def pose(shoulders, nod=0):
        frame = lower.copy()
        frame.alpha_composite(shirt, (0, 45 + shoulders))
        frame.alpha_composite(head, (0, shoulders + nod))
        return frame

    # 모자가 캔버스 위에 닿는 원래 위치에서 시작해 숨을 내쉬고 돌아온다.
    idle_frames = [pose(shoulders) for shoulders in (0, 1, 2, 0)]
    nod_frames = [pose(0, drop) for drop in (0, 1, 2, 0)]
    return idle_frames, nod_frames


def shopkeeper_frames(ref, idle, dust):
    head = band(ref, 0, 34)
    def pose(body, shift=0, hair_shift=0):
        frame = ref.copy()
        frame.paste((0, 0, 0, 0), (0, 0, 48, 55))
        frame.alpha_composite(body, (shift, 30))
        moved = head.copy()
        # 묶은 머리 끝은 어깨가 움직인 뒤에 따라온다.
        tail_box = (6, 20, 15, 30)
        tail = head.crop(tail_box)
        moved.paste((0, 0, 0, 0), tail_box)
        frame.alpha_composite(tail, (6+hair_shift, 20))
        frame.alpha_composite(moved, (shift, 0))
        return frame
    base = idle.part(0, 302, 543, 405, 26)
    idle_frames = [pose(base, shift, lag) for shift, lag in [(0,0),(-1,0),(1,-1),(0,0)]]
    actions = [idle_frames[0]]
    for i in range(1, 5):
        actions.append(pose(dust.part(i, 297, 526, 386, 26)))
    return idle_frames, actions + [idle_frames[0]]


def woody_idle_frames(ref, idle):
    head = band(ref, 0, 39)
    def pose(body, tilt=0):
        frame = ref.copy()
        frame.paste((0, 0, 0, 0), (0, 0, 48, 67))
        frame.alpha_composite(body, (0, 30))
        face = head if not tilt else head.rotate(-3, resample=NEAREST, center=(24, 36))
        frame.alpha_composite(face)
        return frame
    idle_frames = [pose(idle.part(i, 265, 533, 349, 38), i == 2) for i in range(3)]
    return idle_frames + [idle_frames[0]]


def field_frame(frame, density):
    size = tuple(round(v/density) for v in frame.size)
    return frame.resize(size, NEAREST)


def landscape(sprites, scale):
    canvas = Image.new("RGB", (60*len(sprites), 52), "#e8dfc9")
    for i, (sprite, foot) in enumerate(sprites):
        canvas.paste(sprite, (60*i + (60-sprite.width)//2, 47-foot), sprite)
    return canvas.resize((canvas.width*scale, canvas.height*scale), NEAREST)


def save_strip(name, frames, original, fixed_from, tick, density, foot, repeat):
    w, h = original.size
    sheet = Image.new("RGBA", (w*len(frames), h))
    assert frames[0].tobytes() == frames[-1].tobytes()
    for i, frame in enumerate(frames):
        assert band(frame, fixed_from, h).tobytes() == band(original, fixed_from, h).tobytes()
        assert set(frame.getchannel("A").getdata()) == {0, 255}
        sheet.paste(frame, (w*i, 0))
    sheet.save(HERE / (name + ".png"), optimize=True)
    previews = [landscape([(field_frame(f, density), round(foot/density))], 1) for f in frames]
    options = {"loop": 0} if repeat else {}
    previews[0].save(HERE / (name + ".gif"), save_all=True, append_images=previews[1:],
                     duration=tick, disposal=2, **options)


def build():
    board = Image.new("RGB", (540, 3*156), "#e8dfc9")
    timelines = []
    for row, (key, filename, action, count, idle_ms, action_ms, density) in enumerate(RESIDENTS):
        ref = Image.open(ASSETS / "npcs" / (filename+".png")).convert("RGBA")
        idle_name, action_name = key+"_idle", key+"_"+action
        if key == "headman":
            rest, gesture = headman_frames(ref)
        else:
            extras = {"shopkeeper": [(255,236,198),(230,194,146),(155,109,75)],
                      "woody": [(100,99,100),(152,153,157),(202,201,195),(178,118,62),(221,165,99)]}
            palette = palette_for(ref, extras[key])
            idle = Strip(idle_name, 4, palette)
            if key == "woody":
                rest = woody_idle_frames(ref, idle)
                with Image.open(ASSETS / "npcs" / (action_name + ".png")) as work:
                    width = work.width // count
                    gesture = [work.crop((i*width, 0, (i+1)*width, work.height)) for i in range(count)]
            else:
                rest, gesture = shopkeeper_frames(ref, idle, Strip(action_name, count, palette))
        foot = ref.getbbox()[3]
        fixed_from = dict(headman=79, shopkeeper=56, woody=68)[key]
        save_strip(idle_name, rest, ref, fixed_from, idle_ms, density, foot, True)
        if key != "woody":
            save_strip(action_name, gesture, ref, fixed_from, action_ms, density, foot, False)
        def at_field(f):
            return field_frame(f,density), round((foot + f.height - ref.height)/density)
        board.paste(landscape([at_field(f) for f in (ref,rest[0],gesture[0])],3), (0,156*row))
        sequence = rest + gesture
        timings = [idle_ms]*4 + [action_ms]*len(gesture)
        timelines.append(([at_field(f) for f in sequence], timings))
    board.save(HERE / "comparison.png", optimize=True)
    # 한 번의 대기와 행동을 각자 지정 속도로 재생한 뒤 같은 자세에서 다시 시작한다.
    bounds = {0, 2400}
    for _, timings in timelines:
        stamp = 0
        for value in timings:
            stamp += value
            bounds.add(stamp)
    bounds = sorted(bounds)
    frames, durations = [], []
    for start, end in zip(bounds, bounds[1:]):
        poses = []
        for sequence, timings in timelines:
            elapsed = 0
            pose = sequence[-1]
            for candidate, tick in zip(sequence, timings):
                elapsed += tick
                if start < elapsed:
                    pose = candidate
                    break
            poses.append(pose)
        frames.append(landscape(poses, 3))
        durations.append(end-start)
    frames[0].save(HERE / "animation_preview.gif", save_all=True, append_images=frames[1:],
                   duration=durations, loop=0, disposal=2)


if __name__ == "__main__":
    build()
