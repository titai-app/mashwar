"""يرسم أيقونة تطبيق مشوار (مسار لدبوس) بكل المقاسات اللي أندرويد بيحتاجها.

بيتشاف تلقائيًا في GitHub Actions بعد flutter create.
"""
import os
import re
import sys

from PIL import Image, ImageDraw

WHITE = (255, 255, 255, 255)
INK = (20, 32, 26, 255)
GREEN = (47, 125, 93, 255)

DENSITIES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}

SCALE = 8  # نرسم كبير وبعدين نصغّر عشان الحواف تبقى ناعمة


def draw_icon(size: int) -> Image.Image:
    s = size * SCALE
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # المربع الأبيض بحدود سودا مدورة
    pad = int(s * 0.045)
    radius = int(s * 0.24)
    border = max(1, int(s * 0.055))
    d.rounded_rectangle(
        [pad, pad, s - pad, s - pad],
        radius=radius,
        fill=WHITE,
        outline=INK,
        width=border,
    )

    # المسار المنقط من نقطة سودا تحت شمال لحد الدبوس
    start = (s * 0.27, s * 0.755)
    c1 = (s * 0.43, s * 0.755)
    c2 = (s * 0.52, s * 0.70)
    mid = (s * 0.60, s * 0.575)
    c3 = (s * 0.63, s * 0.50)
    c4 = (s * 0.635, s * 0.45)
    end = (s * 0.665, s * 0.395)

    steps = 60
    pts = []
    for i in range(steps + 1):
        t = i / steps
        # منحنى تقريبي على مرحلتين
        if t < 0.5:
            u = t / 0.5
            x = (1 - u) ** 3 * start[0] + 3 * (1 - u) ** 2 * u * c1[0] + 3 * (1 - u) * u ** 2 * c2[0] + u ** 3 * mid[0]
            y = (1 - u) ** 3 * start[1] + 3 * (1 - u) ** 2 * u * c1[1] + 3 * (1 - u) * u ** 2 * c2[1] + u ** 3 * mid[1]
        else:
            u = (t - 0.5) / 0.5
            x = (1 - u) ** 3 * mid[0] + 3 * (1 - u) ** 2 * u * c3[0] + 3 * (1 - u) * u ** 2 * c4[0] + u ** 3 * end[0]
            y = (1 - u) ** 3 * mid[1] + 3 * (1 - u) ** 2 * u * c3[1] + 3 * (1 - u) * u ** 2 * c4[1] + u ** 3 * end[1]
        pts.append((x, y))

    # نرسم نقط كل مسافة معينة
    dot_r = s * 0.031
    gap = max(1, int(len(pts) / 6))
    for i in range(1, len(pts) - 1, gap):
        x, y = pts[i]
        d.ellipse([x - dot_r, y - dot_r, x + dot_r, y + dot_r], fill=GREEN)

    # نقطة البداية السودا
    sr = s * 0.062
    d.ellipse([start[0] - sr, start[1] - sr, start[0] + sr, start[1] + sr], fill=INK)

    # الدبوس الأخضر
    cx, cy = s * 0.695, s * 0.335
    head_r = s * 0.098
    d.ellipse([cx - head_r, cy - head_r, cx + head_r, cy + head_r], fill=GREEN)
    d.polygon(
        [(cx - head_r * 0.82, cy + head_r * 0.55), (cx + head_r * 0.82, cy + head_r * 0.55), (cx, cy + head_r * 2.5)],
        fill=GREEN,
    )
    # الدايرة البيضا جوه الدبوس
    ir = head_r * 0.42
    d.ellipse([cx - ir, cy - ir, cx + ir, cy + ir], fill=WHITE)

    return img.resize((size, size), Image.LANCZOS)


def set_app_label() -> None:
    """يخلي اسم التطبيق تحت الأيقونة بالعربي."""
    path = "android/app/src/main/AndroidManifest.xml"
    if not os.path.isfile(path):
        print(f"manifest not found: {path}")
        return
    with open(path, encoding="utf-8") as fh:
        text = fh.read()
    if 'android:label="مشوار"' in text:
        print("label already set")
        return
    text = re.sub(r'android:label="[^"]*"', 'android:label="مشوار"', text, count=1)
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text)
    for line in text.splitlines():
        if "android:label" in line:
            print("label line:", line.strip())


def main() -> int:
    base = sys.argv[1] if len(sys.argv) > 1 else "android/app/src/main/res"
    if not os.path.isdir(base):
        print(f"res folder not found: {base}")
        return 1
    for density, px in DENSITIES.items():
        folder = os.path.join(base, f"mipmap-{density}")
        os.makedirs(folder, exist_ok=True)
        icon = draw_icon(px)
        path = os.path.join(folder, "ic_launcher.png")
        icon.save(path)
        print(f"wrote {path} ({px}x{px})")
    set_app_label()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
