"""App Store header (21:9, 3840x1646) and search results (3:2, 3840x2560) images
for the GCC tariff app. Usage: python3 make-header-search-gcc.py <gcc-repo> <font.ttf> <outdir>
then render each HTML with headless Chrome at its size."""
import sys, os
R, FONT, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
font = f"file://{FONT}"
icon = f"file://{R}/assets/branding/icon-1024.png"
logo = f"file://{R}/assets/branding/midtrans-logo-white-full.png"
S = f"file://{R}/store/screenshots/gcc-iphone"
shots = {
 "ar": [f"{S}/{n}.png" for n in ("2-search", "1-home", "3-item")],
 "en": [f"{S}/{n}.png" for n in ("7-en-search", "1-home", "8-en-item")],
}
T = {
 "ar": dict(dir="rtl", title="التعرفة الجمركية الخليجية",
            sub="أكثر من 13,400 بند · رسوم الدول الست · يعمل بدون إنترنت",
            tag="ابحث برقم البند أو باسم البضاعة، واعرف الرسم وحاسبته بالدولار فوراً."),
 "en": dict(dir="ltr", title="GCC Customs Tariff",
            sub="13,400+ HS codes · All six GCC states · Works offline",
            tag="Search by HS code or goods name and get the duty in USD at once."),
}
CSS = """
@font-face{font-family:Cairo;src:url('%s')}
*{margin:0;box-sizing:border-box}
html,body{width:%dpx;height:%dpx;overflow:hidden}
body{font-family:Cairo,sans-serif;color:#E8ECEB;background:
 radial-gradient(ellipse 70%% 60%% at 50%% -10%%, #24456A 0%%, rgba(36,69,106,0) 70%%),
 linear-gradient(160deg,#17304A 0%%,#0A1C2E 55%%,#06121F 100%%);position:relative}
.gold{color:#D9C9A0}
.phone{position:absolute;border-radius:120px;background:#040C15;padding:26px;box-shadow:0 60px 120px rgba(0,0,0,.55),0 0 0 6px #B9A67D}
.phone img{display:block;width:100%%;height:100%%;border-radius:96px;object-fit:cover;object-position:top}
.icon{border-radius:22%%;box-shadow:0 30px 80px rgba(0,0,0,.5)}
.title{font-weight:800;background:linear-gradient(#F4F6F8,#B4BECA);-webkit-background-clip:text;color:transparent}
"""
def phone(src, x, y, w, rot):
    h = int(w * 2622 / 1206)
    return f'<div class="phone" style="left:{x}px;top:{y}px;width:{w}px;height:{h}px;transform:rotate({rot}deg)"><img src="{src}"></div>'

def header(l):
    W, H = 3840, 1646; t = T[l]; s = shots[l]; rtl = l == "ar"
    px = [140, 760, 1380] if rtl else [2020, 2640, 3260]
    ph = "".join(phone(src, x, y, 540, r) for src, x, y, r in zip(s, px, (260, 150, 260), (-6, 0, 6)))
    tx = "right:150px;text-align:right" if rtl else "left:150px;text-align:left"
    return f"""<!doctype html><html dir="{t['dir']}"><head><meta charset="utf-8"><style>{CSS % (font, W, H)}</style></head><body>
{ph}
<div style="position:absolute;top:260px;{tx};width:1750px">
 <img class="icon" src="{icon}" style="width:300px;height:300px">
 <div class="title" style="font-size:140px;line-height:1.3;margin-top:40px">{t['title']}</div>
 <div class="gold" style="font-size:60px;font-weight:600;margin-top:24px;line-height:1.5">{t['tag']}</div>
 <img src="{logo}" style="height:70px;margin-top:50px;opacity:.85">
</div></body></html>"""

def search(l):
    W, H = 3840, 2560; t = T[l]; s = shots[l]
    ph = phone(s[0], 760, 900, 640, -6) + phone(s[1], 1600, 820, 640, 0) + phone(s[2], 2440, 900, 640, 6)
    return f"""<!doctype html><html dir="{t['dir']}"><head><meta charset="utf-8"><style>{CSS % (font, W, H)}</style></head><body>
<div style="position:absolute;top:150px;left:0;right:0;text-align:center">
 <div style="display:inline-flex;align-items:center;gap:60px"><img class="icon" src="{icon}" style="width:300px;height:300px">
 <div class="title" style="font-size:165px">{t['title']}</div></div>
 <div class="gold" style="font-size:72px;font-weight:600;margin-top:30px">{t['sub']}</div>
</div>
{ph}</body></html>"""

os.makedirs(OUT, exist_ok=True)
for l in ("ar", "en"):
    open(f"{OUT}/header-{l}.html", "w").write(header(l))
    open(f"{OUT}/search-{l}.html", "w").write(search(l))
print("ok")
