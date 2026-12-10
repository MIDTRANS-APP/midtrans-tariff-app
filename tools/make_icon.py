"""Syrian tariff app icon (owner 2026-12-10): the MIDTRANS helm-and-wings mark in the
Syrian government gold on the government green, with a thin gold frame.
Colours from the Syrian state visual identity: green #054239 / #002623, gold #B9A779
(shade #988561, light #E2D3A6). Run with Pillow from the project root, then
dart run flutter_launcher_icons."""
from PIL import Image, ImageDraw, ImageChops
S = 1024
GREEN_C, GREEN_E = (7, 82, 70), (0, 38, 35)
GOLD_D, GOLD, GOLD_L = (120, 102, 66), (185, 167, 121), (250, 240, 205)

def lerp(a, b, t): return tuple(round(x + (y - x) * t) for x, y in zip(a, b))

def background(size):
    bg = Image.new('RGB', (size, size)); px = bg.load(); c = size / 2
    for y in range(size):
        for x in range(size):
            t = min(1, ((x - c) ** 2 + (y - c * 0.8) ** 2) ** 0.5 / (size * 0.75))
            px[x, y] = lerp(GREEN_C, GREEN_E, t)
    return bg

def gold_mark():
    m = Image.open('assets/branding/midtrans-symbol.png').convert('RGBA')
    m = m.crop(m.split()[3].getbbox())
    lum = m.convert('L'); lo, hi = lum.getextrema()
    ramp = []
    for v in range(256):
        t = max(0, min(1, (v - lo) / max(1, hi - lo)))
        ramp.append(lerp(GOLD_D, GOLD, t / 0.6) if t < 0.6 else lerp(GOLD, GOLD_L, (t - 0.6) / 0.4))
    r = lum.point([c[0] for c in ramp]); g = lum.point([c[1] for c in ramp]); b = lum.point([c[2] for c in ramp])
    return Image.merge('RGBA', (r, g, b, m.split()[3]))

def place(canvas, mark, width_frac):
    w = round(canvas.width * width_frac); h = round(mark.height * w / mark.width)
    mk = mark.resize((w, h), Image.LANCZOS)
    canvas.alpha_composite(mk, ((canvas.width - w) // 2, (canvas.height - h) // 2))

from PIL import ImageFilter
def shine(img, box_r=None):
    # glass sheen: soft diagonal light from the top-left, like the MIDTRANS framed icon
    w, h = img.size; sh = Image.new('L', (w, h), 0); dd = ImageDraw.Draw(sh)
    dd.polygon([(0, 0), (w * 0.95, 0), (0, h * 0.62)], fill=46)
    sh = sh.filter(ImageFilter.GaussianBlur(w * 0.03))
    if box_r: m = Image.new('L', (w, h), 0); ImageDraw.Draw(m).rounded_rectangle(box_r[0], radius=box_r[1], fill=255); sh = ImageChops.multiply(sh, m)
    white = Image.new('RGBA', (w, h), (255, 255, 255, 0)); white.putalpha(sh); img.alpha_composite(white)

def glow(canvas, mark, width_frac):
    g = Image.new('RGBA', canvas.size); place(g, mark, width_frac)
    a = g.split()[3].filter(ImageFilter.GaussianBlur(canvas.width * 0.025)).point(lambda v: int(v * 0.55))
    layer = Image.new('RGBA', canvas.size, GOLD + (0,)); layer.putalpha(a); canvas.alpha_composite(layer)

def mark_with_highlight(mark):
    # metallic: brighter upper half of the mark
    m = mark.copy(); w, h = m.size; grad = Image.new('L', (1, h))
    for y in range(h): grad.putpixel((0, y), int(70 * max(0, 1 - y / (h * 0.55))))
    grad = grad.resize((w, h)); hl = Image.new('RGBA', (w, h), (255, 248, 225, 0))
    hl.putalpha(ImageChops.multiply(grad, m.split()[3])); m.alpha_composite(hl); return m

mark = mark_with_highlight(gold_mark())
icon = background(S).convert('RGBA')
d = ImageDraw.Draw(icon)
for i, col in enumerate([GOLD_D, GOLD_L, GOLD]):      # bevelled gold frame
    o = 70 + i * 5
    d.rounded_rectangle([o, o, S - 1 - o, S - 1 - o], radius=190 - i * 5, outline=col, width=6)
glow(icon, mark, 0.70)
place(icon, mark, 0.70)
shine(icon, ([85, 85, S - 86, S - 86], 175))
icon = icon.convert('RGB')
icon.save('assets/branding/icon-1024.png')
icon.resize((96, 96), Image.LANCZOS).save('assets/branding/app-icon-96.png')
for s in (1024, 512, 216):
    icon.resize((s, s), Image.LANCZOS).save(f'store/icons/icon-{s}.png')
background(S).save('assets/branding/icon-background.png')
fg = Image.new('RGBA', (S, S)); glow(fg, mark, 0.50); place(fg, mark, 0.50)
fg.save('assets/branding/icon-foreground.png')
print('ok')
