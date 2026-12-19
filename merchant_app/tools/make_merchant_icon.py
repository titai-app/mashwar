"""أيقونة تطبيق المحلات (الاختيار ٣: واجهة دكان فحمي وعنابي)."""
import sys, os
from PIL import Image, ImageDraw

S = 1024
AMBER = (245, 158, 11, 255)
CHAR = (31, 41, 55, 255)
WHITE = (243, 244, 246, 255)


def draw(size=S):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = int(size * 0.24)
    d.rounded_rectangle([0, 0, size - 1, size - 1], radius=r, fill=CHAR)

    def sc(v):
        return v / 1024.0 * size

    d.rounded_rectangle([sc(230), sc(360), sc(794), sc(800)], radius=int(sc(30)), fill=WHITE)
    y0, y1 = sc(300), sc(430)
    stripe = (sc(824) - sc(200)) / 6
    for i in range(6):
        x = sc(200) + stripe * i
        col = AMBER if i % 2 == 0 else (255, 255, 255, 255)
        d.rectangle([x, y0, x + stripe, y1], fill=col)
        d.ellipse([x, y1 - stripe * 0.45, x + stripe, y1 + stripe * 0.55], fill=col)
    d.rounded_rectangle([sc(320), sc(500), sc(520), sc(640)], radius=int(sc(18)), fill=CHAR)
    d.rounded_rectangle([sc(580), sc(500), sc(740), sc(800)], radius=int(sc(18)), fill=AMBER)
    return img


DENS = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}

if __name__ == "__main__":
    res = sys.argv[1] if len(sys.argv) > 1 else "res"
    base = draw()
    for name, px in DENS.items():
        folder = os.path.join(res, f"mipmap-{name}")
        os.makedirs(folder, exist_ok=True)
        base.resize((px, px), Image.LANCZOS).save(os.path.join(folder, "ic_launcher.png"))
        print("wrote", os.path.join(folder, "ic_launcher.png"))
    out = sys.argv[2] if len(sys.argv) > 2 else None
    if out:
        base.resize((1024, 1024), Image.LANCZOS).save(out)
        print("wrote", out)
