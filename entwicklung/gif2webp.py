"""Gemini-GIF → kleines animiertes WebP mit durchsichtigem Hintergrund.
Aufruf: python3 entwicklung/gif2webp.py <eingabe.gif> <ausgabe.webp> <größe> [--edge]
--edge: Figur schaut über eine Kante (die gezeichnete Linie unten wird abgeschnitten)."""
import sys
from PIL import Image, ImageSequence
src, dst, size = sys.argv[1], sys.argv[2], int(sys.argv[3]); edge = "--edge" in sys.argv
im = Image.open(src)
frames = [f.convert("RGBA").copy() for f in ImageSequence.Iterator(im)]
durs = [f.info.get("duration", 100) for f in ImageSequence.Iterator(Image.open(src))]
# jedes 2. Bild reicht (halbe Dateigröße), Dauer verdoppeln
frames = frames[::2]; durs = [d * 2 for d in durs[::2]]
bb = None
for f in frames:
    b = f.convert("L").point(lambda v: 255 if v < 235 else 0).getbbox()
    if b: bb = b if not bb else (min(bb[0], b[0]), min(bb[1], b[1]), max(bb[2], b[2]), max(bb[3], b[3]))
x0, y0, x1, y1 = bb
if edge:  # Zeile der Kante finden: langer dunkler waagerechter Strich
    g = frames[0].convert("L"); W, H = g.size; px = g.load()
    best = max(range(y0, y1), key=lambda y: sum(1 for x in range(x0, x1) if px[x, y] < 120))
    y1 = best - 1
    w, h = x1 - x0, y1 - y0; pad = 8; box = (x0 - pad, y0 - pad, x1 + pad, y1)
else:
    w, h = x1 - x0, y1 - y0; s = max(w, h) + 16; cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
    box = (cx - s // 2, cy - s // 2, cx - s // 2 + s, cy - s // 2 + s)
bw, bh = box[2] - box[0], box[3] - box[1]; k = size / max(bw, bh); out = []
for f in frames:
    c = Image.new("RGBA", (bw, bh), (255, 255, 255, 0)); c.paste(f.crop(box), (0, 0)); p = c.load()
    for y in range(bh):
        for x in range(bw):
            r, g_, b, a = p[x, y]; m = min(r, g_, b)
            if max(r, g_, b) - m < 12:
                if m >= 245: p[x, y] = (r, g_, b, 0)
                elif m >= 232: p[x, y] = (r, g_, b, int(255 * (245 - m) / 13))
    out.append(c.resize((round(bw * k), round(bh * k)), Image.LANCZOS))
out[0].save(dst, save_all=True, append_images=out[1:], duration=durs, loop=0, quality=int(__import__("os").environ.get("Q","40")), method=6, alpha_quality=50, minimize_size=True)
import os; print(dst, out[0].size, os.path.getsize(dst) // 1024, "KB")
