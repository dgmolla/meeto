"""Crop an iPad capture to its floating sheet: the iPad shows the plan editor as a sheet over the dimmed kid
page, and the frame should show the sheet, not the page behind it. Usage: crop_sheet.py in.png out.png"""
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
im.crop(box).save(sys.argv[2])
print("sheet", box)
