"""Gemini-GIF → kleines animiertes WebP mit durchsichtigem Hintergrund.
Aufruf: python3 entwicklung/gif2webp.py <eingabe.gif|.mp4> <ausgabe.webp> <größe> [--edge] [--half]
--edge: Figur schaut über eine Kante (die gezeichnete Linie unten wird abgeschnitten)."""
import sys
from PIL import Image, ImageSequence
src, dst, size = sys.argv[1], sys.argv[2], int(sys.argv[3]); edge = "--edge" in sys.argv; still = "--still" in sys.argv
if src.lower().endswith((".mp4", ".mov", ".webm")):
    # Video: mit ffmpeg in Einzelbilder zerlegen (höchstens 30 Bilder pro Sekunde)
    import subprocess, tempfile, glob, json
    tmp = tempfile.mkdtemp()
    info = json.loads(subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=r_frame_rate", "-of", "json", src], capture_output=True, text=True).stdout)
    n, d = info["streams"][0]["r_frame_rate"].split("/"); fps = min(30, float(n) / float(d))
    subprocess.run(["ffmpeg", "-v", "error", "-i", src, "-vf", f"fps={fps}", f"{tmp}/f%04d.png"], check=True)
    frames = [Image.open(f).convert("RGBA") for f in sorted(glob.glob(f"{tmp}/f*.png"))]
    durs = [round(1000 / fps)] * len(frames)
else:
    im = Image.open(src)
    frames = [f.convert("RGBA").copy() for f in ImageSequence.Iterator(im)]
    durs = [f.info.get("duration", 100) for f in ImageSequence.Iterator(Image.open(src))]
if "--half" in sys.argv:  # nur wenn die Datei zu groß wird: jedes 2. Bild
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
from collections import deque
def cut(c):
    """Hintergrund vom Rand aus wegnehmen: helle, graue Pixel, die mit dem Rand verbunden sind (auch Gemini-Rauschen)."""
    w, h = c.size; p = c.load(); bg = bytearray(w * h); q = deque()
    light = lambda x, y: (lambda r, g, b, a: min(r, g, b) >= 196 and max(r, g, b) - min(r, g, b) < 26)(*p[x, y])
    for x in range(w):
        for y in (0, h - 1):
            if light(x, y) and not bg[y * w + x]: bg[y * w + x] = 1; q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            if light(x, y) and not bg[y * w + x]: bg[y * w + x] = 1; q.append((x, y))
    while q:
        x, y = q.popleft()
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= nx < w and 0 <= ny < h and not bg[ny * w + nx] and light(nx, ny): bg[ny * w + nx] = 1; q.append((nx, ny))
    # eingeschlossene weiße Flächen (z. B. innerhalb eines Geräterahmens): größere, fast reinweiße Bereiche ebenfalls weg
    white = lambda x, y: (lambda r, g, b, a: min(r, g, b) >= 234 and max(r, g, b) - min(r, g, b) < 16)(*p[x, y])
    seenw = bytearray(w * h)
    for sy in range(h):
        for sx in range(w):
            i0 = sy * w + sx
            if bg[i0] or seenw[i0] or not white(sx, sy): continue
            comp = [i0]; seenw[i0] = 1; q3 = deque([(sx, sy)])
            while q3:
                x, y = q3.popleft()
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < w and 0 <= ny < h:
                        j = ny * w + nx
                        if not bg[j] and not seenw[j] and white(nx, ny): seenw[j] = 1; comp.append(j); q3.append((nx, ny))
            if len(comp) >= max(150, w * h // 2500):
                for j in comp: bg[j] = 1
    # kleine freistehende Inseln (Rauschen) ebenfalls zum Hintergrund
    seen = bytearray(w * h)
    for sy in range(h):
        for sx in range(w):
            i0 = sy * w + sx
            if bg[i0] or seen[i0]: continue
            comp = [i0]; seen[i0] = 1; q2 = deque([(sx, sy)])
            while q2:
                x, y = q2.popleft()
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < w and 0 <= ny < h:
                        j = ny * w + nx
                        if not bg[j] and not seen[j]: seen[j] = 1; comp.append(j); q2.append((nx, ny))
            if len(comp) < 60:
                for j in comp: bg[j] = 1
    for y in range(h):
        for x in range(w):
            if bg[y * w + x]: r, g, b, a = p[x, y]; p[x, y] = (r, g, b, 0)
            else:  # weicher Rand: Pixel neben Hintergrund, die hell sind, halb durchsichtig
                n = sum(bg[yy * w + xx] for xx, yy in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)) if 0 <= xx < w and 0 <= yy < h)
                if n:
                    r, g, b, a = p[x, y]; m = min(r, g, b)
                    if m > 170: p[x, y] = (r, g, b, max(60, 255 - (m - 170) * 2))
    return c
for f in frames:
    c = Image.new("RGBA", (bw, bh), (255, 255, 255, 255)); c.paste(f.crop(box), (0, 0)); cut(c)
    out.append(c.resize((round(bw * k), round(bh * k)), Image.LANCZOS))
out[0].save(dst, save_all=True, append_images=out[1:], duration=durs, loop=0, quality=int(__import__("os").environ.get("Q","40")), method=6, alpha_quality=50, minimize_size=True)
import os; print(dst, out[0].size, os.path.getsize(dst) // 1024, "KB")
