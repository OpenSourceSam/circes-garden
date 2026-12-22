"""Art for the brewing scene and the pig pen: Circe's raise, pat and toss (LPC spellcast, thrust and
slash frames, same layers as her walk), a contented pig, the apple basket, hearts, and the brewing
table, pot, liquid and spoon (drawn here).

Usage: python tools/pixelart/flourish.py   (Circe's sheets need the LPC layers, see lpc_compose.py)
"""
from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).parent))
import lpc_compose as lpc  # noqa: E402

RAW = lpc.REPO / "assets/image_pipeline/generated/raw/sprites"
O = (42, 29, 20, 255)


def circe_sheets() -> dict[str, Image.Image]:
    """raise: 5 frames facing us. pet and toss: 4 frames x 2 rows (left, right)."""
    poses = {a: lpc.tone(lpc.compose(lpc.CIRCE, a), **lpc.MOOD) for a in ("spellcast", "thrust", "slash")}
    up = Image.new("RGBA", (5 * 64, 64))
    for i, c in enumerate((0, 2, 3, 4, 5)):
        up.alpha_composite(lpc.frame(poses["spellcast"], c, lpc.LPC_ROWS["down"]), (i * 64, 0))
    out = {"raise": up}
    for name, src, cols in (("pet", "thrust", (2, 3, 4, 5)), ("toss", "slash", (1, 5, 4, 3))):
        s = Image.new("RGBA", (4 * 64, 2 * 64))
        for r, d in enumerate(("left", "right")):
            for i, c in enumerate(cols):
                s.alpha_composite(lpc.frame(poses[src], c, lpc.LPC_ROWS[d]), (i * 64, r * 64))
        out[name] = s
    return out


def pig_happy() -> Image.Image:
    """4 frames x 2 rows (left, right): eyes shut, leaning up into the hand, tail and head bobbing;
    then settling down on its belly with its legs tucked under."""
    idle = Image.open(RAW / "characters/pig/pig_idle.png").convert("RGBA")
    left = idle.crop((0, 0, 64, 64))
    eye = find_eye(left)
    shut = left.copy()
    ex, ey = eye
    skin = shut.getpixel((ex + 3, ey - 1))
    for dx in range(-1, 2):
        for dy in range(-1, 2):
            if sum(shut.getpixel((ex + dx, ey + dy))[:3]) < 300 or sum(shut.getpixel((ex + dx, ey + dy))[:3]) > 720:
                shut.putpixel((ex + dx, ey + dy), skin)
    for dx, dy in ((-1, 0), (0, -1), (1, 0)):                      # a small happy arch
        shut.putpixel((ex + dx, ey + dy), O)

    def lift_head(im: Image.Image, n: int) -> Image.Image:
        """Moves the head (left third) up n px, smoothly into the neck."""
        a = np.array(im); b = a.copy()
        bb = im.getbbox()
        for x in range(bb[0], bb[0] + 20):
            k = n if x < bb[0] + 14 else max(0, n - (x - bb[0] - 13))
            if k:
                col = a[:, x].copy()
                # only the head's pixels, not the front leg under it
                bottom = ey + 11
                b[: bottom + 1, x] = 0
                b[: bottom + 1 - k, x] = col[k: bottom + 1]
                if bottom + 1 < 64 and col[bottom + 1][3]:
                    b[bottom + 1 - k: bottom + 1, x] = col[bottom]
        return Image.fromarray(b, "RGBA")

    def lie(im: Image.Image, n: int) -> Image.Image:
        """The body sinks n px and the legs fold away under it."""
        o = Image.new("RGBA", (64, 64))
        ground = im.getbbox()[3]
        o.alpha_composite(im.crop((0, 0, 64, ground - n)), (0, n))
        a = np.array(o)
        for x in range(64):                                        # close the outline along the ground
            if a[ground - 1, x, 3]:
                a[ground - 1, x] = O
        return Image.fromarray(a, "RGBA")

    frames = [shut, lift_head(shut, 1), lie(shut, 5), lie(shut, 9)]
    s = Image.new("RGBA", (256, 128))
    for i, f in enumerate(frames):
        s.alpha_composite(f, (i * 64, 0))
        s.alpha_composite(f.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (i * 64, 64))
    return s


def find_eye(im: Image.Image) -> tuple[int, int]:
    """The darkest interior pixel of the head (left third, not on the outline)."""
    bb = im.getbbox(); a = np.array(im).astype(int); best = None
    for y in range(bb[1] + 3, bb[1] + 18):
        for x in range(bb[0] + 5, bb[0] + 16):
            ring = [a[y + j, x + i] for i in (-2, 2) for j in (-2, 0, 2)]
            if min(r[3] for r in ring) == 0:
                continue
            v = a[y, x, :3].sum() - 0.4 * sum(r[:3].sum() for r in ring) / 6
            if best is None or v < best[0]:
                best = (v, x, y)
    return best[1], best[2]


def basket() -> Image.Image:
    im = Image.new("RGBA", (32, 32)); d = ImageDraw.Draw(im)
    for x, y in ((8, 11), (15, 9), (22, 11), (12, 13), (19, 13)):
        d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=(190, 48, 40, 255), outline=O)
        d.rectangle((x - 2, y - 2, x - 1, y - 1), fill=(246, 150, 120, 255)); d.point((x, y - 5), fill=(74, 110, 44, 255))
    d.polygon([(2, 14), (29, 14), (26, 28), (5, 28)], fill=(168, 116, 62, 255), outline=O)
    for r in range(16, 28, 3):
        for x in range(4 + (r - 14) // 4, 28 - (r - 14) // 4, 4):
            d.rectangle((x + (r // 3 % 2) * 2, r, x + (r // 3 % 2) * 2 + 1, r + 1), fill=(116, 74, 38, 255))
            d.point((x + 2 - (r // 3 % 2) * 2, r), fill=(206, 156, 96, 255))
    d.rectangle((1, 13, 30, 16), fill=(196, 144, 84, 255), outline=O)
    return im


def apple() -> Image.Image:
    im = Image.new("RGBA", (12, 12)); d = ImageDraw.Draw(im)
    d.ellipse((1, 2, 10, 11), fill=(200, 50, 42, 255), outline=O); d.rectangle((3, 4, 4, 5), fill=(250, 160, 130, 255))
    d.line((6, 0, 6, 2), fill=(74, 50, 30, 255)); d.point((7, 1), fill=(96, 150, 60, 255)); return im


def heart() -> Image.Image:
    rows = ["0110110", "1111111", "1111111", "0111110", "0011100", "0001000"]
    im = Image.new("RGBA", (11, 10))
    for dx, dy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
        for j, r in enumerate(rows):
            for i, v in enumerate(r):
                if v == "1": im.putpixel((i + 2 + dx, j + 2 + dy), (74, 20, 32, 255))
    for j, r in enumerate(rows):
        for i, v in enumerate(r):
            if v == "1": im.putpixel((i + 2, j + 2), (232, 78, 100, 255) if i + j < 8 else (196, 48, 78, 255))
    im.putpixel((3, 3), (255, 196, 206, 255)); im.putpixel((4, 3), (255, 196, 206, 255)); return im


# ---- the brewing scene, drawn at half size (shown at 2x)
def table() -> Image.Image:
    im = Image.new("RGBA", (540, 620), (66, 42, 28, 255)); d = ImageDraw.Draw(im); rng = random.Random(3)
    for r in range(0, 620, 62):
        k = rng.randrange(-5, 6); c = (104 + k, 68 + k, 44 + k, 255)
        d.rectangle((0, r, 540, r + 60), fill=c); d.line((0, r, 540, r), fill=(132, 92, 58, 255)); d.line((0, r + 60, 540, r + 60), fill=(50, 31, 21, 255))
        for _ in range(11):
            x, y = rng.randrange(540), r + rng.randrange(8, 54); d.line((x, y, x + rng.randrange(20, 90), y), fill=(88, 58, 37, 255))
        jx = rng.randrange(80, 460); d.line((jx, r + 1, jx, r + 59), fill=(60, 38, 26, 255))
        d.point([(jx - 4, r + 8), (jx + 4, r + 8), (jx - 4, r + 52), (jx + 4, r + 52)], fill=(40, 26, 18, 255))
    return im


POT_W, POT_H, RIM_Y = 300, 220, 48


def pot() -> Image.Image:
    im = Image.new("RGBA", (POT_W, POT_H)); d = ImageDraw.Draw(im); cx, w, h = POT_W // 2, 134, 38
    for s in (-1, 1):
        x = cx + s * 74; d.rectangle((x - 9, 158, x + 9, 206), fill=(94, 58, 34, 255), outline=O); d.rectangle((x - 5, 158, x - 2, 204), fill=(150, 98, 54, 255))
    H = 132
    for i in range(H):
        hw = w * math.sqrt(max(0, 1 - (i / H) ** 2.4)) * (1.06 - .06 * (1 - i / H)); y = RIM_Y + i
        d.line((cx - hw - 2, y, cx + hw + 2, y), fill=O)
        for a, b, c in ((-1, -.78, (94, 58, 34)), (-.78, -.5, (134, 86, 48)), (-.5, -.3, (184, 130, 74)), (-.3, -.18, (228, 180, 112)), (-.18, .2, (160, 106, 58)), (.2, .6, (126, 80, 45)), (.6, 1, (86, 52, 31))):
            d.line((cx + hw * a, y, cx + hw * b, y), fill=c + (255,))
    for i in range(-5, 6):                                         # a band of small bronze studs
        x = cx + i * 23; y = RIM_Y + 62 - abs(i) * abs(i) * .55; d.ellipse((x - 4, y - 4, x + 4, y + 4), fill=(222, 172, 100, 255), outline=O)
    d.ellipse((cx - w - 8, RIM_Y - h - 6, cx + w + 8, RIM_Y + h + 6), fill=(206, 150, 86, 255), outline=O, width=2)
    d.arc((cx - w - 5, RIM_Y - h - 3, cx + w + 5, RIM_Y + h + 3), 200, 300, fill=(246, 206, 140, 255), width=2)
    d.ellipse((cx - w + 3, RIM_Y - h + 3, cx + w - 3, RIM_Y + h - 3), fill=(0, 0, 0, 0), outline=O, width=2)
    return im


def liquid() -> Image.Image:
    """8 frames of a turning whirl in greys; the game tints it. 264x70 each, stacked."""
    W, H, N = 264, 70, 8
    sheet = Image.new("RGBA", (W, H * N))
    yy, xx = np.mgrid[0:H, 0:W]; u = (xx - W / 2 + .5) / (W / 2 - 1); v = (yy - H / 2 + .5) / (H / 2 - 1)
    r = np.hypot(u, v); th = np.arctan2(v, u)
    for f in range(N):
        s = np.cos(3 * (th - f / N * 2 * math.pi / 3) + 7.5 * r)
        g = np.where(s > .72, 250, np.where(s > .3, 205, np.where(s < -.7, 140, 172)))
        g = np.where(r < .1, 120, g); g = np.where(r > .93, 130, g)
        a = np.zeros((H, W, 4), np.uint8); a[..., :3] = g[..., None]; a[..., 3] = np.where(r <= 1, 255, 0)
        sheet.paste(Image.fromarray(a, "RGBA"), (0, f * H))
    return sheet


def spoon() -> Image.Image:
    im = Image.new("RGBA", (24, 150)); d = ImageDraw.Draw(im)
    d.rounded_rectangle((8, 2, 15, 128), 3, fill=(176, 122, 72, 255), outline=O); d.rectangle((10, 5, 11, 122), fill=(222, 172, 112, 255))
    d.ellipse((6, 0, 17, 11), fill=(196, 142, 86, 255), outline=O); d.ellipse((2, 118, 21, 148), fill=(150, 98, 56, 255), outline=O); return im


if __name__ == "__main__":
    for n, im in circe_sheets().items():
        im.save(RAW / f"characters/circe/circe_{n}.png")
    pig_happy().save(RAW / "characters/pig/pig_happy.png")
    for n, f in (("entities/apple_basket", basket), ("ui/apple", apple), ("ui/heart", heart), ("ui/brew_table", table), ("ui/brew_pot", pot), ("ui/brew_liquid", liquid), ("ui/brew_spoon", spoon)):
        f().save(RAW / f"{n}.png")
    print("flourish art written")
