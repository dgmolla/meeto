"""Write a fixed date into an iPad capture's status bar. Usage: status_date.py in.png out.png yyyy-mm-dd

The simulator's status bar override fixes the time, but on iPad the date beside it stays the day of the capture,
even when the override is given a whole ISO date (iOS 26.5). So the frames would change with the day they were
taken. This paints the date over with the bar's own background, row by row, and draws the given day in its place.

The font is the system's SF Pro at the size, weight and offset that redraw a real capture's "Sat Dec 5" closest to
the original (iPad Pro 13-inch simulator, iOS 26.5, 2x). The script stops with an error, writing nothing, when the
bar's left side is not a time, a gap and a date, so a changed status bar never yields a wrong frame."""
import datetime
import sys
from PIL import Image, ImageDraw, ImageFont

FONT = "/System/Library/Fonts/SFNS.ttf"
SIZE, OPTICAL, WEIGHT = 28.5, 20, 460
NUDGE = (-1.5, -1)      # from the calibration: where SF's own ink box puts the first letter against the real one
BAND = (12, 52)         # rows that hold the bar's text, with its anti-aliasing
CLEAR_X = 420           # a column right of the date and left of the bar's middle, never under text


def fail(why):
    sys.exit(f"status_date: {why}")


src, dst, day = sys.argv[1], sys.argv[2], sys.argv[3]
label = datetime.date.fromisoformat(day).strftime("%a %b ") + str(datetime.date.fromisoformat(day).day)
im = Image.open(src).convert("RGB")
px = im.load()
top, bottom = BAND
ground = {y: px[CLEAR_X, y] for y in range(top, bottom)}
far = lambda p, q: sum(abs(a - b) for a, b in zip(p, q))
inked = [x for x in range(CLEAR_X) if any(far(px[x, y], ground[y]) > 60 for y in range(top, bottom))]
if not inked:
    fail("no status bar text on the left")
runs, start = [], inked[0]
for a, b in zip(inked, inked[1:] + [None]):
    if b is None or b > a + 1:
        runs.append((start, a))
        start = b
# The time and the date are each a run of letters with gaps of a few pixels; between them sits the widest gap.
gaps = [(runs[i + 1][0] - runs[i][1], i) for i in range(len(runs) - 1)]
if not gaps:
    fail("only one word in the status bar")
gap, split = max(gaps)
time_end, date_start, date_end = runs[split][1], runs[split + 1][0], runs[-1][1]
if not (15 <= gap <= 40 and 80 <= time_end - runs[0][0] <= 130):
    fail(f"the bar's left side is not a time and a date (runs {runs})")
ink = max((px[x, y] for x in range(runs[0][0], time_end + 1) for y in range(top, bottom)), key=lambda p: far(p, ground[top]))
baseline = max(y for y in range(top, bottom) if any(far(px[x, y], ground[y]) > 60 for x in range(runs[0][0], time_end + 1)))

draw = ImageDraw.Draw(im)
for y in range(top, bottom):
    draw.line([(date_start - 4, y), (min(date_end + 8, CLEAR_X), y)], fill=ground[y])
font = ImageFont.truetype(FONT, SIZE)
font.set_variation_by_axes([100, OPTICAL, 400, WEIGHT])
left = draw.textbbox((0, 0), label, font=font, anchor="ls")[0]
draw.text((date_start - left + NUDGE[0], baseline + 1 + NUDGE[1]), label, font=font, fill=ink, anchor="ls")
im.save(dst)
print("status date", label, "at", date_start)
