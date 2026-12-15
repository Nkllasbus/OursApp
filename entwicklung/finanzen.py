"""Erzeugt die eigenständige Finanzen-Webseite (Repo Nkllasbus/Finanzen) aus budget.html.
Aufruf: python3 entwicklung/finanzen.py <ordner des Finanzen-Repos>
Vorher in OursApp `python3 entwicklung/build.py` ausführen, damit budget.html aktuell ist.
Die Seite heißt dort ebenfalls budget.html (der Worker erlaubt den Bank-Rücksprung nur auf …/budget.html);
index.html leitet dorthin weiter. Gleiches Konto und gleiche Firebase-Daten wie Ours."""
import json, pathlib, re, shutil, sys
from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = pathlib.Path(sys.argv[1]); OUT.mkdir(parents=True, exist_ok=True)
RED = "#7d1426"

s = (ROOT / "budget.html").read_text(encoding="utf-8")
s = s.replace("<title>Ours · Finanzen</title>", "<title>Finanzen</title>", 1)
s = re.sub(r'<meta name="apple-mobile-web-app-title" content="[^"]*">', '<meta name="apple-mobile-web-app-title" content="Finanzen">', s, count=1)
s = s.replace('<link rel="icon" href="ours-logo.png">', '<link rel="icon" href="icon-192.png">', 1)
# sichtbare Texte: „Ours“ → „Finanzen“ (nur im Seiten-Teil, nicht im eingebauten Kern)
k = s.find("/* Anmeldung, Profil und Bereiche"); e = s.find("</script>", k)
head, core, tail = s[:k], s[k:e], s[e:]
for a2, b2 in [("Ours bekommt", "Finanzen bekommt"), ("Ours hat", "Finanzen hat"), ("erkennt Ours", "erkennt Finanzen"), ("Ours sieht", "Finanzen sieht"),
               ("in Ours erscheinen", "hier erscheinen"), ("Ours versucht", "Finanzen versucht"), ("Ours schaut", "Finanzen schaut"), ("Weiter zur Ours-App", "Weiter zur App")]:
    head = head.replace(a2, b2); tail = tail.replace(a2, b2)
s = head + core + tail
# vor dem ersten Skript: Eigenständig-Modus einschalten
i = s.find("<script")
s = s[:i] + '<script>window.OURS_STANDALONE={name:"Finanzen"};</script>\n' + s[i:]
(OUT / "budget.html").write_text(s, encoding="utf-8")

(OUT / "index.html").write_text("""<!doctype html><html lang="de"><head><meta charset="utf-8"><title>Finanzen</title>
<meta name="viewport" content="width=device-width,initial-scale=1">
<script>location.replace("budget.html"+location.search+location.hash);</script></head>
<body style="background:#f2f2f7"></body></html>
""", encoding="utf-8")

ver = json.loads((ROOT / "version.json").read_text())
(OUT / "version.json").write_text(json.dumps(ver), encoding="utf-8")

(OUT / "manifest.json").write_text(json.dumps({
    "name": "Finanzen", "short_name": "Finanzen", "description": "Konten, Verträge, Budgets und Analyse",
    "start_url": "budget.html", "display": "standalone", "background_color": "#f2f2f7", "theme_color": RED,
    "icons": [{"src": "apple-touch-icon.png", "sizes": "180x180", "type": "image/png"},
              {"src": "icon-192.png", "sizes": "192x192", "type": "image/png"},
              {"src": "icon-512.png", "sizes": "512x512", "type": "image/png", "purpose": "any"}]},
    ensure_ascii=False, indent=1), encoding="utf-8")

# App-Symbol: dunkelrot mit weißem Euro-Zeichen
def icon(n, path):
    im = Image.new("RGB", (n, n), RED); d = ImageDraw.Draw(im)
    f = None
    for name in ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/dejavu/DejaVuSans-Bold.ttf"]:
        try: f = ImageFont.truetype(name, int(n * .58)); break
        except Exception: pass
    f = f or ImageFont.load_default()
    b = d.textbbox((0, 0), "€", font=f); w, h = b[2] - b[0], b[3] - b[1]
    d.text(((n - w) / 2 - b[0], (n - h) / 2 - b[1]), "€", font=f, fill="#ffffff")
    im.save(OUT / path)
icon(180, "apple-touch-icon.png"); icon(192, "icon-192.png"); icon(512, "icon-512.png")

# eigener Service Worker: Seite zuerst aus dem Speicher, im Hintergrund aktualisieren
(OUT / "sw.js").write_text("""/* Finanzen: Seite für die Offline-Nutzung zwischenspeichern */
const CACHE="fin-v1";
const CORE=["./","index.html","budget.html","manifest.json","apple-touch-icon.png","icon-192.png"];
self.addEventListener("install",e=>{ e.waitUntil(caches.open(CACHE).then(c=>Promise.all(CORE.map(u=>c.add(new Request(u,{cache:"reload"})).catch(()=>{})))).then(()=>self.skipWaiting())); });
self.addEventListener("activate",e=>{ e.waitUntil((async()=>{ for(const k of await caches.keys()) if(k!==CACHE) await caches.delete(k); await self.clients.claim(); })()); });
self.addEventListener("push",e=>{ let d={}; try{ d=e.data?e.data.json():{}; }catch(err){ d={b:e.data?e.data.text():""}; }
  e.waitUntil(self.registration.showNotification(d.t||"Finanzen",{body:d.b||"",icon:"apple-touch-icon.png",badge:"icon-192.png",tag:d.id||undefined,data:{u:"budget.html"}})); });
self.addEventListener("notificationclick",e=>{ e.notification.close(); const url=new URL("budget.html",self.registration.scope).href;
  e.waitUntil((async()=>{ const all=await self.clients.matchAll({type:"window",includeUncontrolled:true});
    for(const c of all){ if("focus" in c){ await c.focus(); if("navigate" in c) return c.navigate(url).catch(()=>{}); return; } }
    return self.clients.openWindow(url); })()); });
self.addEventListener("fetch",e=>{
  const r=e.request; if(r.method!=="GET") return; const u=new URL(r.url);
  if(u.origin!==location.origin||u.pathname.endsWith("version.json")) return;
  e.respondWith((async()=>{ const c=await caches.open(CACHE), key=u.origin+u.pathname, hit=await c.match(key);
    const net=fetch(r).then(res=>{ if(res&&res.ok) c.put(key,res.clone()); return res; });
    if(hit){ e.waitUntil(net.catch(()=>{})); return hit; } try{ return await net; }catch(err){ return (await c.match("budget.html"))||Response.error(); } })());
});
""", encoding="utf-8")
(OUT / ".nojekyll").write_text("")
print("Finanzen-Webseite erzeugt in", OUT, "– Version", ver.get("v"))
