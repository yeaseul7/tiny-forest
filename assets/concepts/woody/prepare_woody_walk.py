"""Build a clean front-facing walking loop from Woody's approved sprite."""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent
SOURCE = Image.open(ROOT.parent.parent / "npcs" / "woody.png").convert("RGBA")
CELL = (32, 48)
POSES = ((0, 1), (-1, 0), (0, -1), (1, 0))


def main() -> None:
    sheet = Image.new("RGBA", (CELL[0] * 4, CELL[1]))
    for index, (dx, dy) in enumerate(POSES):
        frame = Image.new("RGBA", CELL)
        frame.alpha_composite(SOURCE, (7 + dx, 4 + dy))
        sheet.alpha_composite(frame, (index * CELL[0], 0))
    sheet.save(ROOT / "woody_walk_draft.png")
    preview = Image.new("RGBA", (sheet.width * 5, sheet.height * 5), "#557f3b")
    preview.alpha_composite(sheet.resize((sheet.width * 5, sheet.height * 5), Image.Resampling.NEAREST))
    preview.save(ROOT / "woody_walk_comparison.png")


if __name__ == "__main__":
    main()
