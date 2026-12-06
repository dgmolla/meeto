"""Crop an iPad grown-up page to its floating sheet: the iPad shows these pages as a sheet over a dimmed list,
and the frame should show the page, not the list behind it. Usage: crop_sheet.py in.png out.png [trim]

The app's sheet scrolls past the iPad screen, so a capture can end mid-line. `trim` pixels are cut from the
bottom, above the cut line, and the same amount of sheet paper is added back so the card ends on whole content."""
import sys
from PIL import Image

PAPER = (251, 244, 226)
im = Image.open(sys.argv[1]).convert("RGB")
w, h = im.size
px = im.load()
near = lambda p: all(abs(a - b) <= 2 for a, b in zip(p, PAPER))
rows = [y for y in range(0, h, 4) if sum(near(px[x, y]) for x in range(0, w, 8)) > w // 8 * 0.3]
cols = [x for x in range(0, w, 4) if sum(near(px[x, y]) for y in range(0, h, 8)) > h // 8 * 0.2]
box = (min(cols), min(rows), max(cols) + 4, max(rows) + 4)
# A hair inside the detected edge; compose.html rounds the corners so the dimmed page behind never shows.
INSET = 2
box = (box[0] + INSET, box[1] + INSET, box[2] - INSET, box[3] - INSET)
out = im.crop(box)
trim = int(sys.argv[3]) if len(sys.argv) > 3 else 0
if trim:
    padded = Image.new("RGB", out.size, PAPER)
    padded.paste(out.crop((0, 0, out.width, out.height - trim)), (0, 0))
    out = padded
out.save(sys.argv[2])
print("sheet", box)
