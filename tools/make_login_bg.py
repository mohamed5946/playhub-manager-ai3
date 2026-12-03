"""Compose the v1.0.4 full-bleed login background from the real 41449 photo.

The source photo is nearly square (925x875). A plain cover-fit on a
landscape screen would crop the baked logo/chips, so the photo is scaled
to the screen height, placed on the left, feathered into the dark navy
canvas on its right edge, with a soft blue glow behind the area where
the glass login card floats. The photo's bottom (with the 3 feature
chips) ends above the 40px bottom bar, so the chips are never clipped.
"""
from PIL import Image, ImageDraw, ImageFilter

SRC = "/home/hatch/workspace/user/files/41449_9_nhsb.png"
OUT = "/home/hatch/workspace/playhub-ai3/assets/images/login_bg_wide.jpg"
W, H = 1920, 1080
NAVY = (11, 18, 32)
PHOTO_H = 1040  # leaves the bottom 40px for the bottom bar
FEATHER = 240   # px over which the photo fades into navy
GLOW_COLOR = (76, 131, 246)

photo = Image.open(SRC).convert("RGB")
pw = round(photo.width * PHOTO_H / photo.height)
photo = photo.resize((pw, PHOTO_H), Image.LANCZOS)

canvas = Image.new("RGB", (W, H), NAVY)

# Soft blue glow behind the card area (right side), blurred heavily.
glow = Image.new("RGB", (W, H), (0, 0, 0))
gd = ImageDraw.Draw(glow)
gd.ellipse([1180, 120, 1920, 900], fill=GLOW_COLOR)
glow = glow.filter(ImageFilter.GaussianBlur(180))
canvas = Image.blend(canvas, Image.blend(canvas, glow, 0.55), 0.5)

# Paste the photo with a left-to-right alpha feather on its right edge.
mask = Image.new("L", (pw, PHOTO_H), 255)
md = ImageDraw.Draw(mask)
for x in range(pw - FEATHER, pw):
    alpha = int(255 * (pw - x) / FEATHER)
    md.line([(x, 0), (x, PHOTO_H)], fill=alpha)
canvas.paste(photo, (0, 0), mask)

# A faint dark gradient at the very bottom keeps the bottom bar legible.
bottom = Image.new("RGB", (W, 60), (5, 7, 14))
bmask = Image.new("L", (W, 60), 0)
bd = ImageDraw.Draw(bmask)
for y in range(60):
    bd.line([(0, y), (W, y)], fill=int(110 * y / 60))
canvas.paste(bottom, (0, H - 60), bmask)

canvas.save(OUT, quality=88)
print("saved", OUT, canvas.size)
