# Ours – Projektwissen für Claude

Ours ist eine private Web-App für ein Paar bzw. eine WG (Niklas, GitHub `Nkllasbus`).
**Alle Texte in der App und alle Antworten an Niklas auf Deutsch.**

## Arbeitsregeln (von Niklas festgelegt)
- **Nach jeder fertigen, getesteten Änderung sofort hochladen** (push auf `main` in `Nkllasbus/OursApp`). Niklas will nicht jedes Mal darum bitten.
- Das alte Repo `Nkllas/Dateideen` **nicht anfassen**.
- Firebase-Regeln und Cloudflare-Worker kann Claude nicht selbst ändern: Datei an Niklas geben, er fügt sie ein.
- **Niemals** API-Schlüssel, den Enable-Banking-Schlüssel (.pem), `FIN_SECRET` oder Client-Secrets im Chat oder auf GitHub. Sie gehören nur in die Cloudflare-Secrets. Bank-PINs/Passwörter werden nirgends gespeichert.
- Niklas möchte Schritt-für-Schritt-Anleitungen: immer nur den nächsten Schritt geben, wenn er „gib mir den nächsten Schritt“ sagt.
- Wenig Text: kleine Erklärungen/Hinweistexte weglassen, nur wenn wirklich nötig.
- Design: konsequent Apple-Stil (iOS 26: helle Systemfarben, große Titel, Kapsel-Knöpfe, Segmented Controls, schwebende Glas-Leiste, Sheets von unten, Haptik). **Vorerst nur ein heller Modus** – den Dunkelmodus machen wir später wieder.

## Arbeitsweise seit 14.12.2026: Die Webseite ist die App
- Alles wird **auf der Webseite** gebaut. Die iPhone-App (Capacitor, `app/`) lädt die Webseite live – Änderungen sind nach ~1 Minute in der App, ohne neuen Build.
- Niklas installiert die App mit Sideloadly aus dem Release `app-neueste` (`Ours.ipa`). Neu bauen nur bei Änderungen in `app/` (Plugins, Symbol, Info.plist) – **und nur, wenn Niklas es sagt** (ein Push in `app/` startet den Build).
- App-Version 1.1.0 (gebaut 14.12.2026): heller Hintergrund, nur heller Modus, URL-Schema `ours://` + Plugin `@capacitor/app` für den Bank-Rückweg.
- Seiten immer so bauen, dass sie in der App funktionieren: iPhone-Format, Safe Areas, kein Hover-only, `window.Capacitor` erkennen. Neue native Funktionen über Capacitor-Plugins (in `app/package.json` + Workflow).
- Die Swift-App (`ios-native/`) ruht und wird nicht weiterentwickelt. Gleiche Bundle-ID `de.nkllasbus.ours` – die Capacitor-App ersetzt sie beim Installieren.
- Bank-Rückweg in der App (ab App-Version 1.1.0): Bank öffnet sich in Safari → `budget.html` leitet auf `ours://bank?code=…` → App (Plugin `@capacitor/app`, `appUrlOpen` in `auth.js`) öffnet `budget.html?code=…`.
- Seite `budget.html` heißt in der App **„Finanzen“** (Farbe Dunkelrot `#7d1426` wie das App-Logo). Reiter unten: Übersicht (Konten), Verträge, Budgets, Analyse – ohne eigene Überschrift. Aktualisieren nur per Runterziehen (+ automatisch). Budget-Zeitraum ändert man über „Zeitraum ändern“ unter dem Monatsnamen.
- Verträge (`contracts()` in `budget.html`): automatisch aus regelmäßigen Abbuchungen; unsichere Treffer werden gefragt („Ist das ein Vertrag?“ in Übersicht und Reiter Verträge). `fin.contracts/<key>` = {ok, hidden, cancelBy, cancelled}; eigene Verträge `fin.contracts/m_<id>` = {manual, name, amount, every, next, cat, sub}. „Neuer Vertrag“ (`conForm`/`conRender`): Liste wie das Umsatz-Fenster, Kategorie über `catPicker()`, „Aus deinen Abbuchungen wählen“ (`conPick`) bzw. im Umsatz-Fenster „Als Vertrag markieren“ → `markContract()` setzt `fin.contracts/<händler>.force` (zählt auch ohne erkannten Rhythmus).
- Eigene Reihenfolge: Knopf mit drei Linien oben rechts neben dem Profilbild (`#sortTop`) → Anordnen im aktuellen Reiter (Konten, Verträge, Kategorien) per Griff ziehen. Gespeichert in `fin.meta.order.{acc,con,cat}` (Liste von Schlüsseln).
- „Alle Buchungen“ (`txView`/`txGroup` in `budget.html`): Gesamtsaldo antippen = alle Konten; oberste Zeile in „Tägliche Konten“ bzw. „Sparkonten“ = nur diese Gruppe: Suche, Filter nach Konto, nach Tagen gruppiert, Runterziehen aktualisiert. Händler-Logos über `MERCH_DOM` (Name → Webseite → Symbol von Google, sonst DuckDuckGo, sonst Buchstabe). Einzelnes Konto antippen = nur dessen Umsätze (`txOne`), „Konto-Details“ öffnet das Bearbeiten (`accSheet`). Saubere Händlernamen wie Finanzguru: `aiNames()` schickt neue Händler an den Worker (`fin-name`, Claude) → `fin.ai/<händler>` = {n Name, c Kategorie, s sicher, d Webseite fürs Logo}; Reihenfolge Name: eigener Name > `fin.ai` > lokale Bereinigung (`tidyName`: ohne Orte `CITIES`, Zusätze `NAME_DROP`, max. 3 Wörter; `merchKey` bleibt unverändert). Logo: bekannte Webseite (`fin.ai.d`, `MERCH_DOM`), sonst aus dem Namen geraten (`guessDomain`, nicht bei Privatpersonen). Umsatz antippen: Notiz (`fin.tx/<id>/note`, erscheint in der Liste und ist durchsuchbar) und Kategorie (Auswahl aufklappbar).
- Reiter „Analyse“ (`renderAna()`/`anaSheet()` in `budget.html`): „Frage etwas“ (Worker `fin-ask`, Claude bekommt `finSummary()` ohne IBAN), Monatsrückblick, Durchschnitt pro Monat, letzte Monate (Einnahmen blau `#3f70b8` / Ausgaben rot `#c7514a`), Ausgaben-Hochrechnung, eigene Analysen `fin.analyses/<id>` = {name, cats, merch, accs, type out|in|all, kind time|dist|io|avg}, Vermögen (Entwicklung aus Kontostand minus späterer Umsätze, Verteilung nach Kontoart, Notgroschen mit Ziel `fin.meta.emergency`). Ausgaben ohne Umbuchungen und ohne „Sparen & Investieren“ (zählt als gespart). Kategorien wie Finanzguru (seit 14.12.2026, `CATS`): Drogerie, Essen & Trinken, Finanzen, Freizeit, Gesundheit, Haustiere, Kinder, Lifestyle, Mobilität, Sonstiges, Sparen, Versicherungen, Wohnen, Einnahmen + intern Gehalt, Rückzahlung, Umbuchung. Alte Namen werden einmalig per `migrateCats()` umgestellt (`CAT_MAP`, Kennzeichen `fin.meta.catv=2`). Rückblick (12 Budget-Zeiträume, `yearReview()`) steht im Reiter Analyse, Antippen öffnet den Monat in Budgets; im Reiter Budgets ist der Monatswechsel unten. Unterkategorien `SUBCATS` (Umsatz: `t.sub`, Händler-Regel: `fin.ruleSub/<händler>`; „Lohn / Gehalt“ → Gehalt, „Erstattung“ → Rückzahlung), Kategorie-Auswahl `catPicker()` mit Suche und aufklappbaren Hauptkategorien, eigene Kategorien mit Bildchen `fin.meta.catEmoji`. Umbuchungen zwischen eigenen Konten automatisch (`trPairs()`, Ausnahme `fin.meta.trKeep`; PayPal weiter `ppPairs()`), im Umsatz-Fenster Schalter „Umbuchung“ mit Von/An-Anzeige. Kategorie-Bildchen: `catIc(c)` (Emoji aus `CAT_EMOJI` auf hellem Kategorie-Farbgrund) überall statt Farbpunkten.
- Gym (`gym.html`): eigene Reiter unten Plan (`week`) · Übungen (`ex`) · Essen (`food`, ohne Essen-Tagebuch mit „Einschalten“ → `Auth.setKcal`) · Statistiken (`prog`); Freunde und Meine Angaben als Knöpfe oben rechts (`gymTop()`, `setView()`). „In den Plan“ (`openWEdit`/`renderDay`): aufklappbare Abschnitte; Plan-Eintrag `workouts/<id>` zusätzlich `ex` (eigene Übungsauswahl, wird beim Start als Session-`ex` übernommen), `place`, `note`, `rep.wn` (alle n Wochen ab `rep.start`), `rep.until` (Enddatum).
- Gym-Maskottchen: Hirschkuh (eigene Figur, `mascot(mode,size)` als SVG mit CSS-Animationen: wave, peek, cheer, idle; `bubble(text)` mit Sprechblase). Start-Fragen beim ersten Öffnen (`openOnb()`, nur ohne Größe/Gewicht und ohne `body.onb`): Geschlecht + Geburtsjahr, Größe/Gewicht (Lineal `ruler()`), Alltag, Ziel, Trainingstage → `users/<uid>/body` (+ `days`, `onb:true`). Im Reiter Plan ＋-Fächer (`planFab()`, Klassen `gpf-*`): Starten (`startPick()`), In den Plan, Neues Workout. In Testdaten `users.u1.body.onb=true` setzen, sonst verdecken die Start-Fragen alles.
- Bank aktualisieren: `OursBank` in `auth.js`. Finanzen: beim Öffnen immer, dann alle 10 Minuten und per Runterziehen; andere Seiten höchstens alle 10 Minuten; bei „zu viele Abrufe“ 15 Min. Pause. Seiten können eigene Reiter unten haben: `window.OursTabs={items:[{id,label,ic}],current}` vor `Auth.start`, Ereignis `ours-tab`.

## Adressen
- Webseite (GitHub Pages): https://nkllasbus.github.io/OursApp/ (Start: `home.html`)
- Firebase Realtime Database, Projekt `oursapp-ff4cf` (europe-west1). Die Firebase-Konfiguration in den Seiten ist öffentlich und kein Geheimnis.
- Cloudflare Worker („Helfer“): https://oursapp.niklasbergnerbus.workers.dev
- iPhone-App (unsigniert, Installation mit Sideloadly): https://github.com/Nkllasbus/OursApp/releases/download/app-neueste/Ours.ipa

## Aufbau
- Jede Seite ist eine einzelne HTML-Datei im Hauptordner: `home` (Start), `rezepte`, `haushalt`, `budget`, `gym`, `kalender`, `reise`, `chat`, `feed`, `datenschutz`. `index.html` ist nur noch eine Weiterleitung auf `home.html` (behält `#friend-…`/`#join-…`). (Entfernt seit 19.11.2026: Dateideen und Mail – die Daten in Firebase unter `spaces/<dates-sid>/ideas` bleiben erhalten; der Kalender lädt sie nicht mehr. Räume und Smart Home kommen später.)
- **`entwicklung/auth.js`** ist der gemeinsame Kern und steckt eingebettet in jeder Seite: Anmeldung, Bereiche (`spaces/<id>`), Seitenmenü, Einstellungen, Hell/Dunkel (`OursTheme`), Apple-Design-Schicht (Schrift, Farben, Drück-Gefühl, Haptik `OursHaptic`, Bögen, Seitenübergänge), Offline-Schicht (Zwischenspeicher `ofl:c:` + Warteschlange `ofl:outbox`, Daten sofort aus dem Speicher), Mitteilungen (`OursPush`), Kurzbefehle-Links, Freunde/Chat.
  - **Nach JEDER Änderung an einer Seite (nicht nur `auth.js`) vor dem Push `python3 entwicklung/build.py` ausführen.** Es baut `auth.js` in alle Seiten ein und setzt eine neue Version in `version.json`. Ohne neue Version zeigt die App weiter die alte Seite aus dem Zwischenspeicher.
  - **Navigation (seit 12.11.2026, Stil wie Instagram/YouTube):** Leiste unten `#oursTabs` mit Home · Feed · **+** (Bogen `#newMenu`, Liste `NEW`: Direkt-Links `<seite>.html?neu=1` – Kalender, Haushalt, Rezepte, Gym, Budget, Reisen öffnen damit gleich das Anlegen; Variable `ourNeu` in den Seiten) · Seiten (Raster `#pgMenu`, Liste `GRID`) · Chats (Zähler `#oursChatN`) · Du (Profilbild `#pfBtn`, Menü `#pfMenu` als Bogen). Kopfzeile schlicht (Hintergrund `--bg`, Titel links). `.wrap` endet über der Leiste (`--tab-h`). Kein Logo und kein schwebender Chat-Knopf mehr.
- `sw.js`: Service Worker. Seiten zuerst aus dem Speicher, im Hintergrund aktualisieren. Bei Bild-/Dateiänderungen `CACHE` (z. B. `ours-v7`) hochzählen und denselben Namen in `auth.js` (Versionsprüfung, `caches.open(...)`) anpassen.
- `entwicklung/cloudflare-worker.js`: aktueller Worker-Code (Rezept-Import, Nährwerte, Raumdesign mit Gemini, Bank über Enable Banking `fin-*`, Mitteilungen `push-*`, Cron für Erinnerungen und neue Umsätze).
- `entwicklung/firebase/regeln.json`: aktuelle Firebase-Regeln (Bereiche generisch über `spaces/$sid/access`).
- `app/` + `.github/workflows/ios-app.yml`: iPhone-App mit Capacitor 7. Lädt live `home.html` (server.url), Plugins: Haptics, LocalNotifications, Keyboard. GitHub Actions baut bei Änderungen in `app/` eine unsignierte IPA und legt sie als Release `app-neueste` ab. (macOS-Runner werden manchmal nach 15 Min. Wartezeit abgebrochen – dann einfach erneut anstoßen.)

## Verknüpfungen zwischen den Seiten (Stand 19.11.2026)
- Home „Alles für heute“: Termine, Training, Haushalt, Budget-Rest, Reise; plant lokale Erinnerungen.
- Kalender zeigt: Gym-Plan, **Haushalt** (eigene Aufgaben, heute abhakbar → gleiche Felder/Punkte wie `haushalt.html` `complete()`), Reisen (Zeitraum + Plan mit Uhrzeit), Budget (Verträge, Gehalt, Käufe, Einnahmen aus `users/<uid>/home/budget`).
- Rezepte → „Kochen planen“ (`#cookModal`): Termin `spaces/<kal>/events` (mit `recipe`) + Essen-Tagebuch `users/<uid>/meals/<datum>/<lunch|dinner>`.
- Gym: Essen-Tagebuch aus Rezepten; **Kosten pro Training** aus `home/budget/cons` (Studio-Erkennung `GYM_RX`).
- Reisen → Kosten: eigene Abbuchungen im Reisezeitraum aus `home/budget/buys` übernehmen (Feld `bank` verhindert Doppelte).
- Feed/Freundesprofil/Chat: Rezepte, Trainings, geteilte Termine.

## Daten (Firebase)
- `spaces/<sid>/…` gemeinsame Bereiche je Seite (`users/<uid>/spaces/<typ>` zeigt auf den Bereich). Typen: dates, recipes, chores, budget, gym, calendar, trips.
  - Kalender: `events/<id>` mit `rep` ({f:day|week|month|year, n, days, until}), `skip`, `al` (Hinweise je Nutzer: Minuten vorher), `kind:"rem"` (Erinnerung, abhaken über `doneOn[datum]`), `inv` (Eingeladene), `url`.
  - Reisen: `trips/<id>` mit pack, todo, plan, costs, info.
  - Gym: `workouts/<id>` mit `al` (Hinweise).
- `users/<uid>/fin/…` privates Budget (Konten, Umsätze `tx`, Regeln, Verträge, Enable-Banking-Sitzungen `eb`). Konten: `logo` (beim Verbinden), `atype` giro|tagesgeld|wallet|spar|depot (Sortierung/Gruppen in der Swift-App; sonst erraten), `product`.
  - Reiter „Budgets“ (Gehalt einteilen): `fin.budgets` (Kategorie → Cent je Gehaltszeitraum), `fin.meta.salaryAmt` (eigener Gehaltsbetrag), `fin.meta.extraInc` (weitere Einnahmen {n,a,m: jeden Monat, p: Zeitraum-Start}), `fin.meta.countOtherInc`. Zeitraum = Kalendermonat ab Stichtag `fin.meta.periodDay` (1 = ganzer Monat, z. B. 23 → 23. bis 22.), gleich in Webseite und Swift-App. Korrekturen je Kategorie: `fin.adj/<id>` = {cat, a (Cent; >0 Geld zurück, <0 Ausgabe dazu), n, d, tx (verknüpfter Eingang)} – fließen in `periodSpend` ein. PayPal-Doppelungen: `ppPairs()` gleicht Girokonto-Abbuchungen „PayPal“ mit dem PayPal-Konto ab (Umbuchung), Ausnahme `fin.meta.ppKeep`. Warnungen bei 80 %/100 % schickt der Worker (`push-budget`, auch für Abbuchungen aus dem Cron).
- `users/<uid>/home/{budget,gym}` Kurzinfos für Startseite und Kalender.
- Feed (`feed.html`, Tab in der Leiste): zeigt nur Freunde-Aktivität – Rezepte (`posts/<uid>`), abgeschlossene Trainings (`shelf/<uid>/gym` → `sessions`) und neue Termine anderer im geteilten Kalender (nur wenn `access` > 1 Person). Budget, Mail, Haushalt und der Rest erscheinen bewusst nicht. Kommentare wie bei Instagram: Rezepte `posts/<uid>/<pid>/comments`, Trainings `posts/<uid>/g_<sessionId>/comments` (ohne `at`, erscheint daher nicht als Beitrag), Termine `spaces/<kal>/events/<id>/comments`; Kommentar = {by,name,text,at}.
- Freundesprofil (`friendProfile(uid,back)` in `auth.js`, auch `Auth.openFriend(uid)`; geöffnet aus Einstellungen → Freunde, Feed und „Mein Profil“ → „So sehen dich deine Freunde“): zeigt `pub/<uid>`, geteilte Rezepte (`shelf/<uid>/recipes`), Training (`shelf/<uid>/gym`: Monat, Minuten, Wochen in Folge, 8-Wochen-Balken), Beiträge, „Gemeinsam“ (eigene Bereiche, in deren `access` der Freund steht) und „Einladen“ zu eigenen Seiten. Budget und Mail nie. Rezepte öffnen über `rezepte.html#frr~uid~sid~rid` bzw. `#prof~uid`.
- `users/<uid>/settings` (kcal-Schalter, theme, push-Kategorien).

## Cloudflare-Einstellungen (macht Niklas)
- Secrets: `ANTHROPIC_API_KEY`, `GEMINI_API_KEY`, `EB_PRIVATE_KEY`, `FIN_SECRET`; Text: `ALLOWED_ORIGIN`, `EB_APP_ID`.
- KV-Bindung **`PUSH`** (Mitteilungen; VAPID-Schlüssel erzeugt der Worker selbst) und Cron-Trigger `*/15 * * * *`.
- Apple-Kalender-Abo: Worker liefert `GET /cal/<schlüssel>/<kalender>.ics` (KV: `calu:<uid>`→Schlüssel, `calt:<schlüssel>`→{uid,sid}, `cals:<sid>` gemeinsame Termine je Farbe, `calp:<uid>` private Arten Gym/Dates/Verträge/Reisen). Die Kalender-Seite schickt den Stand mit `cal-publish`, sobald `spaces/<kal>/meta/calFeed` an ist. Je Terminart ein Abo, weil Apple bei Abos nur eine Farbe pro Kalender kennt.

## Swift-App (ios-native/, Stand 28.11.2026)
- SwiftUI, Firebase-SDK, Build per GitHub Actions → Release `swift-neueste` (Ours-Swift.ipa). Soll die Webseite ersetzen (`budget.html` bleibt als Bank-Weiterleitung `ours://bank`).
- Gruppen: `groups/<gid>` {name, kind couple|family|flat|friends, color, by, state (Bundesland), members{uid:{role,name,color,birth,kid,code}}, kids{kid:{name,color,birth}}, spaceIds{sid:{type,adults,parents,owner}}}, `groupIndex/<uid>`, `groupInvites/<code>` {gid, role, kid?}.
  - **Familien-Funktionen nur bei kind = family**: Rollen parent (verwaltet), adult (alles außer `parents`-Bereiche), child (keine Finanzen; unter 12 nur ansehen). Kinderprofile ohne Konto (`kids`), per Einladung mit `kid` mit einem Konto verbunden. Paar/WG/Freunde: alle „adult“ = gleichberechtigt.
  - Familienkalender: Termin-Felder `who` {personId:true}, `bring`, `fetch`, `priv`; Filter nach Person; Feiertage lokal, Schulferien von openholidaysapi.org.
- Offline: Firebase-Persistenz + `keepSynced`; lesen mit `DatabaseQuery.cached()` statt `getData()`; schreiben mit `put/merge/drop` (nicht awaiten). Banner `OfflineBanner`.
- Mitteilungen lokal (`Notifier`): Training, Essen, Kalender, Bringen/Abholen, Budget 80/100 %, Pausentimer.

## Testen
Seiten lokal mit `python3 -m http.server` ausliefern und mit Playwright (Chromium ist vorinstalliert) testen. Vor jedem Push die betroffenen Abläufe durchklicken.
- `entwicklung/test/firebase-attrappe.js`: Firebase-Attrappe mit angemeldetem Nutzer „Niklas“ (uid `u1`), Startdaten über `window.__SEED`.
- `python3 entwicklung/test/screens.py <ordner> [seiten…] [--dark]`: Screenshots aller Seiten im iPhone-Format.
- `python3 entwicklung/test/leiste.py`: Ablauftest der Navigationsleiste (Handy und PC).
- Wichtig: im Kontext `service_workers="block"` setzen und die Route als Regex `gstatic\.com/firebasejs/` angeben (ein Glob `**/gstatic.com/…` trifft `www.gstatic.com` nicht).

## Offene Punkte (Stand 12.11.2026)
- Apple-Gestaltung (Stylesheet `ours-apple` in `auth.js`, je Seite eine Tint-Farbe über `data-hig-page`) – Niklas gibt weitere Anweisungen, danach Dunkelmodus.
- Budget: Umsätze vom selben Tag kommen bei der Sparkasse teils nicht an. Diagnose eingebaut (Meldung nach „Aktualisieren“ zeigt Anzahl und Datum des neuesten Umsatzes). Auf der Webseite geht es, in der App noch prüfen (neue App-Version installieren).
- iPhone-App: nächster Schritt für Niklas = automatische Verlängerung alle 7 Tage (kostenlose Apple-ID; Sideloadly „Auto Refresh“ o. Ä.).
- Dateideen und Mail: entfernt (19.11.2026), Dateideen evtl. später wieder (Code in Git-Verlauf, Kalender-Verknüpfung in `kalender.html` mit `if(false)` stillgelegt).
- Smart Home und Räume: später (Seiten entfernt; Smart-Home-Fragen offen: IKEA-Hub, TV-Marke, Home Assistant).
