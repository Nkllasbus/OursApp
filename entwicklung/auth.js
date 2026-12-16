/* Anmeldung, Profil und Bereiche für alle Seiten
   - E-Mail und Passwort über Firebase Authentication
   - Jede Seite hat ihren eigenen Bereich unter spaces/<id> mit eigenen Personen (access/<uid>)
   - users/<uid>/spaces/<typ> merkt sich, welcher Bereich zu welcher Seite gehört
   Seiten rufen Auth.start(firebaseConfig, "recipes" | "chores" | "budget" | "gym", (ref, info) => { ... }) auf. */
/* ---------- Darstellung: Automatisch / Hell / Dunkel – gilt für alle Seiten ----------
   Seiten mit eigenem Dunkel-Design (@media prefers-color-scheme) werden umgeschaltet,
   alle anderen bekommen ein allgemeines dunkles Farbschema. */
(function(){
  const KEY="ours.theme", mq=matchMedia("(prefers-color-scheme: dark)");
  // Vorerst nur ein (heller) Modus – der Dunkelmodus kommt später wieder
  let pref="light";
  let rules=null;
  const find=()=>{ if(rules) return rules; rules=[]; for(const ss of document.styleSheets){ let rs; try{ rs=ss.cssRules; }catch(e){ continue; }
    for(const r of rs){ if(r.media&&/prefers-color-scheme:\s*dark/.test(r.media.mediaText)) rules.push({r,orig:r.media.mediaText}); } } return rules; };
  const css=document.createElement("style"); css.id="ours-theme-css";
  css.textContent=`html.ours-dark{color-scheme:dark;--page:#000;--bg:#121214;--surface:#1c1c1f;--surface2:#26262b;--ink:#ececf1;--muted:#9b9ba5;--line:#2f2f35;--btn:#2a2a30;--frame-line:#1a1a1e;--dots:rgba(255,255,255,.03);
      --accent:color-mix(in srgb,var(--band) 45%,#fff);--accent-soft:color-mix(in srgb,var(--band) 38%,#1c1c1f);--theirs:#26262b;--mine:color-mix(in srgb,var(--band) 45%,#1c1c1f);--shadow:rgba(0,0,0,.6)}
    html.ours-dark body{background-color:#000!important;background-image:none!important}
    html.ours-dark input,html.ours-dark textarea,html.ours-dark select{color-scheme:dark}`;
  function apply(){
    const dark=pref==="dark"||(pref==="auto"&&mq.matches), list=find(), root=document.documentElement;
    list.forEach(x=>{ try{ x.r.media.mediaText=pref==="auto"?x.orig:pref==="dark"?"all":"not all"; }catch(e){} });
    if(!css.isConnected) document.head.appendChild(css);
    root.classList.toggle("ours-dark",dark&&!list.some(x=>/--(bg|surface)\s*:/.test(x.r.cssText))); root.dataset.theme=dark?"dark":"light"; root.style.colorScheme=dark?"dark":"light";
    document.dispatchEvent(new CustomEvent("ours-theme",{detail:{pref,dark}}));
  }
  mq.addEventListener?mq.addEventListener("change",apply):mq.addListener(apply);
  window.OursTheme={get pref(){ return pref; },set(){ /* vorerst immer hell */ },apply};
  apply();
})();
/* ---------- Apple-Design für alle Seiten ----------
   Systemschrift (SF Pro), Systemfarben in Hell und Dunkel, gruppierte Flächen, weiches Federn beim Drücken,
   Haptik beim Umschalten (iPhone ab iOS 18), Bögen mit Feder-Animation, sanfte Übergänge zwischen den Seiten. */
(function(){
  const root=document.documentElement, pg=(location.pathname.split("/").pop()||"index.html").replace(/\.html$/,"")||"index";
  root.dataset.higPage=pg;
  const css=document.createElement("style"); css.id="ours-hig";
  css.textContent=`
  :root:root{--display:-apple-system,BlinkMacSystemFont,"SF Pro Display","Inter","Helvetica Neue",system-ui,sans-serif;--body:-apple-system,BlinkMacSystemFont,"SF Pro Text","Inter","Helvetica Neue",system-ui,sans-serif;
    --hig-spring:cubic-bezier(.32,.72,0,1);--hig-bounce:cubic-bezier(.25,1.45,.45,1)}
  :root:root[data-theme="light"]{--page:#f2f2f7;--bg:#f2f2f7;--surface:#ffffff;--surface2:#f2f2f7;--ink:#000000;--muted:#6e6e73;--line:#e3e3e8;--frame-line:#e3e3e8;--btn:#e9e9ee;--dots:transparent;
    --shadow:rgba(0,0,0,.06);--theirs:#e9e9eb;--accent-soft:color-mix(in srgb,var(--accent) 11%,#fff);--grouped:#f2f2f7;--cell:#fff;--sep:#d1d1d6;--red:#cf4b42;--minus:#cf4b42;--plus:#3e9e60;color-scheme:light}
  :root:root[data-theme="dark"]{--page:#000;--bg:#000;--surface:#1c1c1e;--surface2:#2c2c2e;--ink:#ffffff;--muted:#98989f;--line:#38383a;--frame-line:#2c2c2e;--btn:#2c2c2e;--dots:transparent;
    --shadow:rgba(0,0,0,.5);--theirs:#26252a;--accent:color-mix(in srgb,var(--band) 40%,#fff);--accent-soft:color-mix(in srgb,var(--band) 30%,#1c1c1e);--grouped:#000;--cell:#1c1c1e;--sep:#38383a;--red:#cf4b42;--minus:#cf4b42;--plus:#3e9e60;color-scheme:dark}
  /* Kalender und Reisen: weißer Hintergrund wie die Apple-Apps */
  :root:root[data-theme="light"][data-hig-page="kalender"],:root:root[data-theme="light"][data-hig-page="reise"]{--bg:#ffffff;--surface2:#f2f2f7}
  html{-webkit-text-size-adjust:100%;text-size-adjust:100%}
  body{font-family:var(--body)!important;-webkit-font-smoothing:antialiased;-moz-osx-font-smoothing:grayscale;text-rendering:optimizeLegibility;letter-spacing:-.01em;background-image:none!important}
  *{-webkit-tap-highlight-color:transparent}
  ::selection{background:color-mix(in srgb,var(--accent) 30%,transparent)}
  h1,h2,h3,h4,.wordmark,.auth-head h2,.auth-setup h3{font-family:var(--display)!important;font-weight:700!important;letter-spacing:-.022em!important}
  header.brand .wordmark{font-weight:800!important;letter-spacing:-.03em!important}
  button,input,select,textarea{font-family:inherit}
  button,[role=button],a{touch-action:manipulation}
  button,[role=button],label.auth-sw,.tile{-webkit-user-select:none;user-select:none;-webkit-touch-callout:none}
  @media (pointer:coarse){input:not([type=checkbox]):not([type=radio]):not([type=range]),select,textarea{font-size:max(16px,1em)!important}}
  /* Drücken: kleine Elemente federn, breite Zeilen werden hinterlegt */
  .hig-down{scale:.955;transition:scale .14s var(--hig-spring),filter .14s,opacity .14s!important}
  .hig-down.hig-wide{scale:.985}
  .hig-down.hig-row{scale:1;filter:brightness(.93)}
  :root[data-theme="dark"] .hig-down.hig-row{filter:brightness(1.4)}
  .hig-up{transition:scale .55s var(--hig-bounce),filter .3s ease-out!important}
  /* Bögen und Dialoge */
  .modal:not([hidden]),.auth-screen.dim{animation:hig-fade .28s ease-out backwards;-webkit-backdrop-filter:blur(8px) saturate(140%);backdrop-filter:blur(8px) saturate(140%)}
  .modal{background:rgba(0,0,0,.34)!important}
  .modal:not([hidden])>*,.auth-screen .auth-card{animation:hig-sheet .52s var(--hig-spring) backwards}
  .sheet,.auth-card{border-radius:20px!important}
  .sheet.ios{border-radius:16px!important}
  /* große Bögen kommen wie in iOS von unten */
  @media (max-width:600px){.modal:has(>.sheet.ios){place-items:end center!important;padding:max(44px,env(safe-area-inset-top,0px)) 0 0!important}
    .sheet.ios{max-width:none!important;width:100%!important;border-radius:14px 14px 0 0!important;max-height:100%!important;padding-bottom:calc(24px + env(safe-area-inset-bottom,0px))!important}
    .modal:not([hidden])>.sheet.ios{animation:hig-rise .55s var(--hig-spring) backwards}}
  @keyframes hig-rise{from{transform:translateY(100%)}}
  .dt input{padding:6px 7px!important}
  .ours-native .modal:not([hidden]),.ours-native .auth-screen.dim{-webkit-backdrop-filter:none!important;backdrop-filter:none!important}
  @keyframes hig-fade{from{opacity:0}}
  @keyframes hig-sheet{from{opacity:0;transform:translateY(48px) scale(.96)}}
  /* Seitenwechsel wie in iOS */
  @view-transition{navigation:auto}
  header.brand{view-transition-name:hig-head}
  ::view-transition-old(root){animation:.22s ease-in both hig-out}
  ::view-transition-new(root){animation:.42s var(--hig-spring) both hig-in}
  ::view-transition-group(hig-head){animation-duration:.42s;animation-timing-function:var(--hig-spring)}
  @keyframes hig-in{from{opacity:0;transform:translateY(14px) scale(.985)}}
  @keyframes hig-out{to{opacity:0;transform:scale(.985)}}
  @media (prefers-reduced-motion:reduce){*,*::before,*::after{animation-duration:.01ms!important;transition-duration:.01ms!important}.hig-down{scale:1}::view-transition-group(*),::view-transition-old(*),::view-transition-new(*){animation:none!important}}
  /* Schalter in iOS-Grün */
  input[type=checkbox][role=switch]:checked+i,.tgl input:checked+i{background:#3e9e60!important}
  :root[data-theme="dark"] input[type=checkbox][role=switch]:checked+i{background:#3e9e60!important}`;
  const put=()=>{ if(!css.isConnected) document.head.appendChild(css); }; put(); addEventListener("DOMContentLoaded",()=>document.head.appendChild(css));
  // Apple-Gestaltung als letztes Stylesheet (überschreibt die Seiten-Styles)
  const apple=document.createElement("style"); apple.id="ours-apple"; apple.textContent=`  /* ===== Apple-Gestaltung (iOS 26): eine helle Variante, Systemfarben, Glas-Leiste, Kapsel-Knöpfe ===== */
  :root:root:root{--page:#f2f2f7;--bg:#f2f2f7;--surface:#ffffff;--surface2:#f2f2f7;--ink:#000000;--muted:#6c6c70;--line:#e5e5ea;--frame-line:#e5e5ea;--sep:#c6c6c8;
    --fill:rgba(118,118,128,.12);--fill2:rgba(118,118,128,.08);--btn:rgba(118,118,128,.12);--dots:transparent;--shadow:rgba(0,0,0,.04);--theirs:#e9e9eb;--grouped:#f2f2f7;--cell:#ffffff;
    --red:#cf4b42;--minus:#cf4b42;--plus:#3e9e60;--on-band:#ffffff;--on-band-muted:rgba(255,255,255,.75);color-scheme:light;
    --accent:var(--tint);--band:var(--tint);--logo-bg:var(--tint);--accent-soft:color-mix(in srgb,var(--tint) 12%,#ffffff);--mine:var(--tint);
    --tint:#2f72c4;--glass:rgba(255,255,255,.72);--glass-line:rgba(255,255,255,.65);--glass-shadow:0 10px 30px -8px rgba(0,0,0,.18),0 1px 3px rgba(0,0,0,.08)}
  :root:root:root[data-hig-page="index"]{--tint:#d04d66}
  :root:root:root[data-hig-page="rezepte"]{--tint:#d98e30}
  :root:root:root[data-hig-page="haushalt"]{--tint:#9a60bd}
  :root:root:root[data-hig-page="budget"]{--tint:#7d1426}
  :root:root:root[data-hig-page="gym"]{--tint:#5a5bb8}
  :root:root:root[data-hig-page="kalender"]{--tint:#cf4b42;--bg:#ffffff;--surface2:#f2f2f7}
  :root:root:root[data-hig-page="reise"]{--tint:#25a199}
  html,body{background:var(--bg)!important}
  body{font-size:17px;line-height:1.35;letter-spacing:-.022em}
  .wrap{background:var(--bg)!important;border:0!important}
  /* Großer Titel wie in iOS */
  body.ours-tabbed :is(header,#head){padding:calc(2px + env(safe-area-inset-top,0px)) 18px 2px!important;margin-top:0!important;height:auto!important;overflow:visible!important;border:0!important}
  body.ours-tabbed :is(header,#head) .wordmark{font-size:28px!important;line-height:34px!important;font-weight:700!important;letter-spacing:-.02em!important}
  body.ours-tabbed :is(header,#head) .wordmark.pg-title::after{opacity:.35;border-width:0 .06em .06em 0}
  body.hig-scrolled :is(header,#head){box-shadow:0 .5px 0 var(--sep)!important}
  /* Schwebende Glas-Leiste unten (iOS 26) */
  :root:root:root,body.ours-tabbed{--tab-h:64px;--tab-gap:max(10px,env(safe-area-inset-bottom,0px));--tab-total:calc(var(--tab-h) + var(--tab-gap) + 8px)}
  .ours-tabs{left:16px!important;right:16px!important;bottom:var(--tab-gap)!important;height:var(--tab-h)!important;max-width:440px!important;margin:0 auto!important;padding:4px!important;
    border-radius:999px!important;border:.5px solid var(--glass-line)!important;background:var(--glass)!important;box-shadow:var(--glass-shadow)!important;
    -webkit-backdrop-filter:blur(24px) saturate(180%)!important;backdrop-filter:blur(24px) saturate(180%)!important;view-transition-name:ours-tabs}
  .ours-native .ours-tabs{background:rgba(255,255,255,.94)!important}
  .ours-tab{border-radius:999px!important;color:#1c1c1e!important;gap:2px!important;padding:0!important;transition:background-color .25s,color .25s}
  .ours-tab>svg,.ours-tab .tab-av svg{width:25px!important;height:25px!important}
  .ours-tab>span:not(.cb):not(.tab-av){font-size:10px!important;font-weight:600!important;letter-spacing:0!important}
  .ours-tab[aria-current="page"],.ours-tab[aria-expanded="true"],.tab-me[data-open]{color:var(--tint)!important;background:rgba(118,118,128,.13)!important}
  .ours-tabs .pf-btn .ours-av{background:var(--tint)!important;color:#fff!important}
  .ours-tab .cb{box-shadow:0 0 0 2px #fff!important}
  .ours-tabs{grid-template-columns:repeat(2,minmax(0,1fr)) 60px repeat(3,minmax(0,1fr))!important}
  .ours-tabs .ours-plus,.ours-tabs .ours-plus[aria-expanded="true"]{background:none!important}
  .ours-plus .plus-c{width:48px;height:48px;border-radius:50%;display:grid;place-items:center;background:var(--tint,#2f72c4);color:#fff;box-shadow:0 6px 16px -6px color-mix(in srgb,var(--tint,#2f72c4) 70%,transparent);transition:transform .3s var(--hig-spring,ease)}
  .ours-plus .plus-c svg{width:24px;height:24px}
  .ours-plus[aria-expanded="true"] .plus-c{transform:rotate(45deg)}
  .ours-plus:active .plus-c{transform:scale(.92)}
  /* Leiste schrumpft beim Runterscrollen (iOS 26): links nur die aktuelle Seite, rechts das „+“; Hochscrollen oder Antippen klappt sie auf */
  .ours-tabs{transition:background-color .3s,border-color .3s,box-shadow .3s,-webkit-backdrop-filter .3s,backdrop-filter .3s}
  .ours-tabs .ours-tab{transition:opacity .22s,transform .38s var(--hig-spring,cubic-bezier(.3,1.3,.5,1)),background-color .25s,color .25s}
  body.tabs-min .ours-tabs{background:transparent!important;border-color:transparent!important;box-shadow:none!important;-webkit-backdrop-filter:none!important;backdrop-filter:none!important;pointer-events:none}
  body.tabs-min .ours-tabs .ours-tab{opacity:0;transform:scale(.5);pointer-events:none}
  body.tabs-min .ours-tabs :is(.tab-mini,.ours-plus){opacity:1;transform:none;pointer-events:auto;position:absolute;bottom:0;width:var(--tab-h);height:var(--tab-h)}
  body.tabs-min .ours-tabs .tab-mini{left:0;border-radius:50%!important;color:var(--tint)!important;background:var(--glass)!important;border:.5px solid var(--glass-line);box-shadow:var(--glass-shadow);
    -webkit-backdrop-filter:blur(24px) saturate(180%);backdrop-filter:blur(24px) saturate(180%);animation:tabMiniIn .38s var(--hig-spring,cubic-bezier(.3,1.3,.5,1))}
  body.tabs-min .ours-tabs .tab-mini>span:not(.cb):not(.tab-av){display:none}
  body.tabs-min .ours-tabs .ours-plus{right:0;animation:tabMiniIn .38s var(--hig-spring,cubic-bezier(.3,1.3,.5,1))}
  body.tabs-min .ours-tabs .tab-mini{background:#fff!important;opacity:1!important}
  /* Seiten mit eigenem Hauptknopf: der rutscht in die Ecke, das „+“ der Leiste macht Platz */
  body.ours-tabbed :is(.fab,.g-fab,.sp-fab,.fab-menu){transition:bottom .38s var(--hig-spring,cubic-bezier(.3,1.3,.5,1)),opacity .2s,transform .2s}
  body.tabs-min:has(:is(.fab,.g-fab,.sp-fab):not([hidden])) .ours-tabs .ours-plus{opacity:0!important;pointer-events:none!important}
  body.tabs-min.ours-tabbed :is(.fab,.g-fab,.sp-fab){bottom:calc(var(--tab-gap) + (var(--tab-h) - 56px)/2)!important}
  body.tabs-min.ours-tabbed .fab-menu{bottom:calc(var(--tab-gap) + 72px)!important}
  /* Seiten-eigene Leiste: 4 Reiter, in der Mitte „Seiten“ */
  .ours-tabs.page-tabs{grid-template-columns:repeat(2,minmax(0,1fr)) 60px repeat(2,minmax(0,1fr))!important}
  .ours-tabs .pg-center[aria-expanded="true"] .plus-c{transform:scale(.92)}
  .ours-tabs .pg-center .plus-c svg{width:22px;height:22px}
  .pg-quick{margin-bottom:6px}
  .pg-quick .pg-ic svg{width:24px;height:24px;color:#fff}
  @keyframes tabMiniIn{from{transform:scale(.7);opacity:.4}to{transform:none;opacity:1}}
  .ours-sheet{bottom:calc(var(--tab-total) + 4px)!important;left:max(16px,env(safe-area-inset-left,0px))!important;right:max(16px,env(safe-area-inset-right,0px))!important;max-width:440px!important;
    max-height:calc(100dvh - var(--tab-total) - 80px)!important;border-radius:28px!important;background:rgba(255,255,255,.92)!important;-webkit-backdrop-filter:blur(30px) saturate(180%);backdrop-filter:blur(30px) saturate(180%);
    box-shadow:0 0 0 100vmax rgba(0,0,0,.18),var(--glass-shadow)!important}
  /* Inhalt läuft unter der Leiste durch und endet darüber */
  body.ours-tabbed .wrap{height:100dvh!important;max-height:100dvh!important}
  body.ours-tabbed .wrap :is(.scroll,main.scroll,.rscroll,.msgs){padding-bottom:calc(var(--tab-total) + 84px)!important;scroll-padding-bottom:calc(var(--tab-total) + 20px)}
  /* Kalender: Wochen füllen genau den sichtbaren Bereich über der Leiste */
  :root[data-hig-page="kalender"] .wrap{height:calc(100dvh - var(--tab-total))!important;max-height:calc(100dvh - var(--tab-total))!important}
  :root[data-hig-page="kalender"] body.ours-tabbed .wrap .scroll{padding-bottom:12px!important}
  :root[data-hig-page="kalender"] body.ours-tabbed :is(.fab,.todaypill){bottom:12px!important}
  body.ours-tabbed .foot-count{display:none!important}
  body.ours-tabbed .wrap>.status{position:fixed!important;left:50%;translate:-50% 0;bottom:calc(var(--tab-total) + 76px);z-index:46;max-width:min(88vw,420px);width:max-content;margin:0!important;
    padding:9px 16px!important;border-radius:999px;background:rgba(28,28,30,.88);color:#fff!important;font-size:14px!important;font-weight:500;text-align:center;pointer-events:none;
    -webkit-backdrop-filter:blur(20px);backdrop-filter:blur(20px);box-shadow:var(--glass-shadow)}
  body.ours-tabbed .wrap>.status:empty{display:none!important}
  body.ours-tabbed .toast{bottom:calc(var(--tab-total) + 76px)!important}
  /* runder Hauptknopf über der Leiste (Glas, getönt) */
  body.ours-tabbed :is(.fab,.g-fab,.sp-fab){bottom:calc(var(--tab-total) + 12px)!important;translate:none!important;right:max(20px,env(safe-area-inset-right,0px))!important;
    width:56px!important;height:56px!important;border-radius:50%!important;border:0!important;background:var(--tint)!important;color:#fff!important;
    box-shadow:inset 0 1px 0 rgba(255,255,255,.35),0 8px 22px -6px color-mix(in srgb,var(--tint) 70%,transparent),0 2px 6px rgba(0,0,0,.12)!important}
  body.ours-tabbed .fab.fab-mid{right:calc(max(20px,env(safe-area-inset-right,0px)) + 68px)!important;background:var(--glass)!important;color:var(--tint)!important;
    -webkit-backdrop-filter:blur(20px) saturate(180%);backdrop-filter:blur(20px) saturate(180%);box-shadow:var(--glass-shadow)!important;border:.5px solid var(--glass-line)!important}
  body.ours-tabbed :is(.todaypill,.rest-bar,.sp-card){bottom:calc(var(--tab-total) + 12px)!important;translate:none!important}
  body.ours-tabbed .fab-menu{bottom:calc(var(--tab-total) + 80px)!important;translate:none!important}
  .fab-opt{background:var(--glass)!important;color:var(--ink)!important;border:.5px solid var(--glass-line)!important;border-radius:999px!important;box-shadow:var(--glass-shadow)!important;
    -webkit-backdrop-filter:blur(24px) saturate(180%);backdrop-filter:blur(24px) saturate(180%);font-weight:500!important}
  /* geöffnetes Schnellmenü: Hintergrund abdunkeln und unscharf wie bei iOS-Kontextmenüs */
  .fab-menu.open::before{content:"";position:fixed;inset:0;z-index:-1;background:rgba(242,242,247,.55);-webkit-backdrop-filter:blur(10px);backdrop-filter:blur(10px);pointer-events:auto;animation:hig-fadein .2s ease-out}
  body:has(.fab-menu.open) :is(.fab,.g-fab){z-index:8!important}
  /* Einstellungen und Anmeldung: heller Kopf mit großem Titel */
  .auth-head{background:#ffffff!important;color:var(--ink)!important;padding:20px 22px 6px!important}
  .auth-head::after{display:none!important}
  .auth-head h2{font-size:28px!important;font-weight:700!important}
  .auth-head p{color:var(--muted)!important;opacity:1!important}
  .auth-card{border:0!important;box-shadow:0 20px 50px -18px rgba(0,0,0,.35)!important}
  .auth-sec{color:var(--muted)!important;font-size:13px!important;font-weight:400!important;letter-spacing:0!important;text-transform:uppercase}
  #stOut{color:var(--red)!important}
  /* Einstellungen wie in den iPhone-Einstellungen: Blatt von unten, gruppierte weiße Zeilen, „Fertig“ oben rechts */
  @media (max-width:600px){.auth-screen.dim{place-items:end center!important;padding:max(40px,env(safe-area-inset-top,0px)) 0 0!important}
    .auth-screen.dim .auth-card{width:100%!important;max-width:none!important;max-height:100%!important;border-radius:26px 26px 0 0!important;animation:hig-rise .5s var(--hig-spring) backwards!important}
    .auth-screen.dim .auth-card::before{content:"";display:block;flex:none;width:36px;height:5px;border-radius:3px;background:#c7c7cc;margin:7px auto -7px;position:relative;z-index:1}}
  .auth-screen.dim .auth-card{background:#f2f2f7!important;overflow-y:auto;display:flex;flex-direction:column;max-height:calc(100dvh - 32px)}
  .auth-screen.dim .auth-head{flex:none}
  .auth-screen.dim .auth-head{background:#f2f2f7!important;display:flex;align-items:center;justify-content:space-between;gap:10px;padding:18px 18px 6px!important}
  .auth-screen.dim .auth-body{padding:4px 16px calc(24px + env(safe-area-inset-bottom,0px))!important;gap:0!important}
  .auth-done{flex:none;border:0;border-radius:999px;background:rgba(118,118,128,.14);color:var(--tint);font:inherit;font-weight:600;font-size:15px;padding:8px 16px}
  .pp-col{padding:12px 14px 14px}
  .pp-lbl{display:block;font-size:16px;color:var(--ink);margin-bottom:10px}
  .pp-sw{display:grid;grid-template-columns:repeat(8,1fr);gap:10px 6px;justify-items:center}
  .pp-c{position:relative;width:34px;height:34px;border-radius:50%;border:0;padding:0;background:none;display:grid;place-items:center;cursor:pointer;box-shadow:0 0 0 2px transparent;transition:box-shadow .2s}
  .pp-c span{width:28px;height:28px;border-radius:50%;display:block}
  .pp-c[aria-pressed="true"]{box-shadow:0 0 0 2px var(--tint)}
  .pp-def span{position:relative;overflow:hidden}
  .pp-def span::after{content:"A";position:absolute;inset:0;display:grid;place-items:center;color:#fff;font-size:13px;font-weight:700}
  .pp-own span{background:conic-gradient(#ff3b30,#ff9500,#ffcc00,#34c759,#00c7be,#007aff,#5856d6,#af52de,#ff2d55,#ff3b30)}
  .pp-own input{position:absolute;inset:0;width:100%;height:100%;opacity:0;cursor:pointer;border:0;padding:0}
  .st-grp{background:#fff;border-radius:16px;overflow:hidden;margin:0 0 4px}
  .st-grp>*{border:0!important;border-radius:0!important;background:transparent!important;box-shadow:none!important;margin:0!important;position:relative}
  .st-grp>*+*::before{content:"";position:absolute;left:16px;right:0;top:0;border-top:.5px solid #d1d1d6}
  .st-grp .auth-sw{padding:11px 14px!important;min-height:52px}
  .st-row{display:flex;align-items:center;gap:12px;width:100%;min-height:50px;padding:10px 14px;font:inherit;font-size:16px;text-align:left;color:var(--ink);border:0;background:none;cursor:pointer}
  .st-t{flex:1;min-width:0;display:flex;flex-direction:column;gap:1px}
  .st-t small{font-size:13px;color:var(--muted)}
  .st-me .st-t b{font-size:19px;font-weight:600}
  .st-me .ours-av{flex:none}
  .st-ic,.auth-sw>.st-ic{flex:none!important;width:30px!important;height:30px;border-radius:8px;display:grid!important;place-items:center;color:#fff;margin-right:2px}
  .st-ic svg{width:18px;height:18px}
  .chev{font-style:normal;color:#c4c4c7;font-size:22px;line-height:1}
  .st-out{justify-content:center;color:var(--red)!important;font-weight:600}
  .auth-screen.dim .auth-sec{margin:20px 16px 6px!important}
  .st-foot{margin:14px 16px!important;font-size:13px!important;color:var(--muted)!important}
  .auth-screen.dim .auth-msg{margin:10px 0!important}
  /* Freunde wie in iOS */
  .fr-share{background:#fff;border-radius:20px;padding:20px 18px 16px;margin:4px 0 6px;display:flex;flex-direction:column;align-items:center;text-align:center;gap:6px}
  .fr-share .fr-ic{width:56px;height:56px;border-radius:50%;background:color-mix(in srgb,var(--tint) 14%,#fff);color:var(--tint);display:grid;place-items:center;margin-bottom:4px}
  .fr-share .fr-ic svg{width:28px;height:28px}
  .fr-share b{font-size:18px;font-weight:700}
  .fr-share p{margin:0;color:var(--muted);font-size:14px;line-height:1.4;max-width:300px}
  .fr-code2{margin:8px 0 4px;border:0;background:rgba(118,118,128,.12);border-radius:14px;padding:10px 18px;font:600 22px ui-monospace,SFMono-Regular,Menlo,monospace;letter-spacing:.18em;color:var(--ink);cursor:pointer}
  .fr-acts{display:flex;gap:8px;width:100%;margin-top:6px}
  .fr-b{flex:1;border:0;border-radius:999px;background:rgba(118,118,128,.12);color:var(--tint);font:inherit;font-weight:600;font-size:15px;padding:11px 12px;cursor:pointer}
  .fr-b.fill{background:var(--tint);color:#fff}
  .fr-b.sm{flex:none;padding:7px 14px;font-size:14px}
  .fr-add{display:flex;align-items:center;gap:8px;padding:6px 6px 6px 14px}
  .fr-add input{flex:1;min-width:0;border:0!important;background:none!important;box-shadow:none!important;padding:10px 0!important;font:inherit;font-size:16px!important;outline:none;letter-spacing:.04em}
  .fr-add button{flex:none;border:0;background:none;color:var(--tint);font:inherit;font-weight:600;font-size:16px;padding:8px 10px;cursor:pointer}
  .fr-row{display:flex;align-items:center;gap:12px;padding:10px 12px 10px 14px;min-height:64px}
  .fr-row .st-t b{font-size:16px;font-weight:600}
  .fr-x{flex:none;width:32px;height:32px;border-radius:50%;border:0;background:rgba(118,118,128,.14);color:var(--muted);display:grid;place-items:center;cursor:pointer}
  .fr-x svg{width:14px;height:14px}
  .fr-rm{flex:none;border:0;background:none;color:var(--muted);font:inherit;font-weight:700;font-size:15px;padding:6px 8px;border-radius:999px;cursor:pointer;letter-spacing:.06em}
  .fr-rm.sure{background:var(--red);color:#fff;letter-spacing:0;font-weight:600;font-size:14px;padding:7px 14px}
  .fr-empty{display:flex;flex-direction:column;align-items:center;gap:4px;padding:22px 16px;text-align:center;color:var(--muted);font-size:14px}
  .fr-empty b{color:var(--ink);font-size:16px}
  .st-grp .fr-row+.fr-row::before{left:70px!important}
  .fr-add>*::before,.fr-add>*::after{display:none!important}
  .st-grp+.fr-share{margin-top:24px}
  .fr-add input{border-top:0!important}
  /* Profil eines Freundes */
  .fp-card .auth-head{padding-top:14px!important}
  .fp-back{display:inline-flex;align-items:center;gap:2px;border:0;background:none;color:var(--tint);font:inherit;font-size:17px;padding:6px 6px 6px 0;cursor:pointer}
  .fp-back svg{width:22px;height:22px;margin-left:-4px}
  .fp-hero{display:flex;flex-direction:column;align-items:center;text-align:center;padding:0 8px 6px}
  .fp-hero .ours-av{box-shadow:0 6px 22px rgba(0,0,0,.12);font-size:40px!important}
  .fp-hero h3{margin:12px 0 2px;font-size:26px;font-weight:700;letter-spacing:-.02em}
  .fp-bio{margin:4px 0 0;font-size:15px;line-height:1.4;color:var(--ink);max-width:320px}
  .fp-bio.muted{color:var(--muted)}
  .fp-hero small{margin-top:6px;color:var(--muted);font-size:13px}
  .fp-acts{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px;margin:14px 0 4px}
  .fp-act{display:flex;flex-direction:column;align-items:center;gap:4px;border:0;background:#fff;border-radius:14px;padding:10px 4px 8px;color:var(--tint);font:inherit;font-size:12px;font-weight:500;text-decoration:none;cursor:pointer}
  .fp-act svg{width:22px;height:22px}
  .fp-act:disabled{color:#c4c4c7;cursor:default}
  .fp-stats{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));margin:12px 0 4px!important;padding:12px 4px}
  .fp-stats>div{display:flex;flex-direction:column;align-items:center;gap:1px;text-align:center}
  .fp-stats>div+div::before{top:6px!important;bottom:6px;left:0!important;right:auto!important;border-top:0!important;border-left:.5px solid #d1d1d6}
  .fp-stats b{font-size:20px;font-weight:700;font-variant-numeric:tabular-nums}
  .fp-stats span{font-size:12px;color:var(--muted)}
  .fp-sec{display:flex;align-items:center;gap:7px}
  .fp-dot{flex:none;width:20px;height:20px;border-radius:6px;display:inline-grid;place-items:center;font-size:11px;line-height:1}
  .fp-foot{margin:6px 16px 0;font-size:13px;color:var(--muted);line-height:1.35}
  .fp-row{text-decoration:none;min-height:56px}
  .fp-row .st-t b{font-weight:500;font-size:16px}
  .fp-empty{margin:0;padding:14px 16px;color:var(--muted);font-size:15px}
  .fp-rez{display:flex;gap:10px;overflow-x:auto;scroll-snap-type:x mandatory;margin:0 -18px;padding:0 18px 4px;scroll-padding-inline:18px;scrollbar-width:none}
  .fp-rez::-webkit-scrollbar{display:none}
  .fp-rc{flex:none;width:132px;scroll-snap-align:start;border:0;background:#fff;border-radius:16px;padding:0 0 10px;overflow:hidden;text-align:left;font:inherit;color:var(--ink);cursor:pointer}
  .fp-rc b{display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;font-size:14px;font-weight:600;line-height:1.25;margin:8px 10px 0}
  .fp-img{display:grid;place-items:center;width:100%;aspect-ratio:1;background:color-mix(in srgb,#d98e30 12%,#fff);font-size:34px;overflow:hidden}
  .fp-img img{width:100%;height:100%;object-fit:cover;display:block}
  .fp-all .fp-img{background:rgba(118,118,128,.1);color:var(--tint);font-size:40px;font-weight:300}
  .fp-gym{padding:14px 14px 12px}
  .fp-tiles{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:8px}
  .fp-tiles>div{display:flex;flex-direction:column;background:rgba(118,118,128,.08);border-radius:12px;padding:10px 10px 8px}
  .fp-tiles b{font-size:22px;font-weight:700;color:#5a5bb8;font-variant-numeric:tabular-nums}
  .fp-tiles span{font-size:12px;color:var(--muted)}
  .fp-bars{display:grid;grid-template-columns:repeat(8,minmax(0,1fr));gap:6px;align-items:end;height:74px;margin-top:14px}
  .fp-bars span{display:flex;flex-direction:column;justify-content:flex-end;align-items:center;height:100%}
  .fp-bars i{display:block;width:100%;max-width:22px;border-radius:5px;background:#5a5bb8}
  .fp-bars i.z{background:rgba(118,118,128,.18)}
  .fp-bars em{font-style:normal;font-size:10px;color:var(--muted);height:13px;margin-top:3px}
  .fp-danger{margin-top:22px!important}
  .fp-danger .st-row{justify-content:center;color:var(--red);font-weight:500}
  .fp-load{display:flex;align-items:center;justify-content:center;gap:10px;padding:34px 0;color:var(--muted);font-size:15px}
  .fp-spin{width:18px;height:18px;border-radius:50%;border:2.2px solid rgba(118,118,128,.25);border-top-color:var(--muted);animation:fp-r .8s linear infinite}
  @keyframes fp-r{to{transform:rotate(360deg)}}
  .fp-as{position:fixed;inset:0;z-index:2147483000;background:rgba(0,0,0,.28);display:flex;align-items:flex-end;justify-content:center;padding:0 8px calc(8px + env(safe-area-inset-bottom,0px));animation:hig-fade .2s ease-out}
  .fp-as-in{width:100%;max-width:440px;display:flex;flex-direction:column;gap:8px;animation:fp-up .32s cubic-bezier(.2,.9,.25,1)}
  .fp-as.out{opacity:0;transition:opacity .2s}
  @keyframes fp-up{from{transform:translateY(110%)}}
  .fp-as-g{background:rgba(255,255,255,.94);-webkit-backdrop-filter:blur(20px);backdrop-filter:blur(20px);border-radius:14px;overflow:hidden}
  .fp-as-g p{margin:0;padding:13px 16px;text-align:center;font-size:13px;color:var(--muted);line-height:1.35;border-bottom:.5px solid #d1d1d6}
  .fp-as-g button,.fp-as-c{display:flex;align-items:center;justify-content:center;gap:8px;width:100%;min-height:57px;border:0;background:none;font:inherit;font-size:19px;color:var(--tint);cursor:pointer}
  .fp-as-g button+button{border-top:.5px solid #d1d1d6}
  .fp-as-g button.red{color:var(--red)}
  .fp-as-g button:disabled{color:#a1a1a6}
  .fp-as-c{background:#fff;border-radius:14px;font-weight:600}
  .fp-toast{position:fixed;left:50%;top:calc(14px + env(safe-area-inset-top,0px));transform:translateX(-50%);z-index:2147483001;background:rgba(30,30,32,.9);color:#fff;font-size:14px;font-weight:500;padding:10px 16px;border-radius:999px;animation:fp-dn .3s ease-out;transition:opacity .3s}
  .fp-toast.out{opacity:0}
  @keyframes fp-dn{from{transform:translate(-50%,-30px);opacity:0}}
  .fp-zoom{position:fixed;inset:0;z-index:2147483000;background:rgba(0,0,0,.85);display:grid;place-items:center;padding:24px}
  .fp-zoom img{max-width:100%;max-height:80dvh;border-radius:50%;aspect-ratio:1;object-fit:cover}
  .fr-row.st-row{width:100%}
  .pf-c{flex-direction:column!important;align-items:center!important;text-align:center;gap:10px!important;margin:4px 0 14px}
  .pf-c>div{display:flex;flex-direction:column;align-items:center;gap:4px}
  .pf-c .ours-av{width:104px!important;height:104px!important;font-size:42px!important}
  .pf-note{margin:6px 4px 18px!important;text-align:center}
  .pf-prev{margin-top:0!important}
  .pf-prev .st-row b{font-weight:400;color:var(--ink)}
  /* Knöpfe: Kapseln wie in iOS */
  .btn{border:0!important;border-radius:999px!important;background:var(--fill)!important;color:var(--tint)!important;font-weight:600!important;box-shadow:none!important}
  .btn.primary,.btn.big.primary,.auth-btn:not(.alt):not(.auth-google){background:var(--tint)!important;color:#fff!important;border:0!important;border-radius:999px!important;box-shadow:none!important}
  .auth-btn.alt{background:var(--fill)!important;color:var(--tint)!important;border:0!important;border-radius:999px!important}
  .btn.ghost,.ghost,.linkish,.auth-link{background:none!important;border:0!important;color:var(--tint)!important;box-shadow:none!important}
  .btn:disabled,.btn[disabled]{opacity:.4!important}
  .del,.danger,.btn.danger{color:var(--red)!important}
  /* Segmente wie das iOS-Segmented-Control */
  :is(.seg,.toggle,.tabs:not(nav)){background:var(--fill)!important;border:0!important;border-radius:999px!important;padding:2px!important;box-shadow:none!important;gap:0!important}
  :is(.seg,.toggle,.tabs:not(nav))>button{background:none!important;color:var(--ink)!important;border:0!important;border-radius:999px!important;box-shadow:none!important;font-weight:500!important;
    font-size:14px!important;min-height:30px;transition:background-color .2s,box-shadow .2s}
  :is(.seg,.toggle,.tabs:not(nav))>button:is([aria-pressed="true"],[aria-selected="true"]){background:#ffffff!important;color:var(--ink)!important;font-weight:600!important;
    box-shadow:0 3px 8px rgba(0,0,0,.12),0 3px 1px rgba(0,0,0,.04),0 0 0 .5px rgba(0,0,0,.04)!important}
  :is(.seg,.toggle,.tabs:not(nav))>button::after{display:none!important}
  /* Auswahl-Chips */
  .chip,.fl,.fchip{border:0!important;border-radius:999px!important;background:var(--fill)!important;color:var(--ink)!important;box-shadow:none!important;font-weight:500!important}
  .chip[aria-pressed="true"],.fl[aria-pressed="true"]{background:var(--tint)!important;color:#fff!important}
  .chip.sug{background:var(--accent-soft)!important;color:var(--tint)!important}
  /* Eingabefelder */
  :is(input:not([type=checkbox]):not([type=radio]):not([type=range]):not([type=file]):not([type=color]),textarea,select):not(.cell):not(.inp):not(.r):not(:is(.igrp,.list,.dt,.auth-screen,.composer,.search,.ebar,.efield,.egrp,.ehead,.tx-search,.ask-f,.amount,.tx-l,.tx-note,.srch,label:has(>svg)) *):not(.pill):not(.pop):not(.etitle){
    background:var(--fill)!important;border:0!important;border-radius:12px!important;box-shadow:none!important;color:var(--ink)!important}
  :is(input,textarea,select):focus-visible{outline:none!important;box-shadow:0 0 0 3px color-mix(in srgb,var(--tint) 30%,transparent)!important}
  /* Feld in einem Rahmen mit eigenem Hintergrund (Suche, Fragefeld, Betrag): Feld selbst ohne zweites Kästchen */
  :is(.tx-search,.ask-f,.amount,.tx-l,.tx-note,.srch,label:has(>svg)) :is(input,textarea){background:transparent!important;border:0!important;box-shadow:none!important;border-radius:0!important;padding-left:0!important;padding-right:0!important;-webkit-appearance:none;appearance:none}
  :is(.tx-search,.ask-f,.amount,.srch,label:has(>svg)):focus-within{box-shadow:0 0 0 3px color-mix(in srgb,var(--tint) 30%,transparent)}
  /* Karten: weiß, ohne Rahmen, größere Rundung */
  :is(.card,.chart-card,.sec,.pg-card,.me-card,.hero,.empty,.list,.igrp,.box):not(button){border-color:transparent!important}
  /* Bögen kommen von unten, mit Griff (iOS-Sheet) */
  .modal{z-index:55!important;background:rgba(0,0,0,.25)!important;-webkit-backdrop-filter:none!important;backdrop-filter:none!important}
  .lightbox,.frx{z-index:56!important}
  @media (max-width:600px){
    .modal:not(.auth-screen){place-items:end center!important;align-items:end!important;justify-content:center!important;padding:max(48px,env(safe-area-inset-top,0px)) 0 0!important}
    .modal:not(.auth-screen)>:is(.sheet,form.sheet,[role=dialog]){width:100%!important;max-width:none!important;max-height:100%!important;border-radius:26px 26px 0 0!important;border:0!important;
      padding-bottom:calc(22px + env(safe-area-inset-bottom,0px))!important;box-shadow:0 -6px 30px rgba(0,0,0,.12)!important;position:relative;animation:hig-rise .5s var(--hig-spring) backwards!important}
    .modal:not(.auth-screen)>:is(.sheet,form.sheet):not(.ios)::before{content:"";position:sticky;top:0;display:block;width:36px;height:5px;border-radius:3px;background:#c7c7cc;margin:-12px auto 6px;flex:none}
  }
  .sheet:not(.ios),.auth-card{background:#ffffff!important}
  .sheet-actions{gap:10px!important}
  /* Drücken wie in iOS: Knöpfe leicht kleiner und gedimmt, Zeilen grau hinterlegt */
  .hig-down{scale:.96!important;opacity:.75;transition:scale .12s var(--hig-spring),opacity .12s,filter .12s!important}
  .hig-down.hig-wide{scale:.98!important;opacity:1}
  .hig-down.hig-row{scale:1!important;opacity:1;filter:brightness(.92)}
  .ours-tab.hig-down{scale:.92!important;opacity:1}
  .hig-up{transition:scale .5s var(--hig-bounce),opacity .3s ease-out,filter .3s ease-out!important}
  /* Seitenwechsel: wie Tabs in iOS, ruhig überblenden, Leiste bleibt stehen */
  header.brand{view-transition-name:none!important}
  ::view-transition-old(root){animation:.16s ease-out both hig-fadeout!important}
  ::view-transition-new(root){animation:.24s ease-out both hig-fadein!important}
  ::view-transition-group(ours-tabs){animation:none!important}
  @keyframes hig-fadeout{to{opacity:0}}
  @keyframes hig-fadein{from{opacity:0}}
`;
  // nach dem Einhängen Größen neu berechnen lassen (z. B. Kalenderwochen, die die Höhe ausfüllen)
  const attach=()=>document.head.appendChild(apple); attach(); addEventListener("DOMContentLoaded",attach);
  window.OursDesign={attach};
  // Tipp auf den abgedunkelten Hintergrund eines Schnellmenüs schließt es
  document.addEventListener("click",e=>{ const m=e.target; if(!m||!m.classList||!m.classList.contains("fab-menu")||!m.classList.contains("open")) return;
    e.stopPropagation(); e.preventDefault(); const f=m.parentElement&&m.parentElement.querySelector(".g-fab,.fab:not(.fab-mid):not(.sp-fab)"); if(f) f.click(); },true);
  // beim Scrollen eine feine Linie unter dem Titel (wie in iOS)
  document.addEventListener("scroll",e=>{ const t=e.target; if(!t||!t.classList||!t.classList.contains("scroll")) return; document.body.classList.toggle("hig-scrolled",t.scrollTop>6); },{capture:true,passive:true});
  // Statusleiste in der Farbe des (jetzt schlichten) Kopfes
  const tint=()=>{ let m=document.querySelector('meta[name="theme-color"]'); if(!m){ m=document.createElement("meta"); m.name="theme-color"; document.head.appendChild(m); }
    const c=getComputedStyle(root).getPropertyValue("--bg").trim()||getComputedStyle(root).getPropertyValue("--band").trim(); if(c) m.content=c; };
  tint(); document.addEventListener("ours-theme",()=>setTimeout(tint,0));
  // Haptik: iPhone (iOS 18+) über einen versteckten Schalter, Android über vibrate
  let hl=null, busy=false;
  function haptic(){ if(busy) return; busy=true; try{
    if(navigator.vibrate&&!/iPhone|iPad|iPod/.test(navigator.userAgent)) navigator.vibrate(8);
    else { if(!hl){ hl=document.createElement("label"); hl.setAttribute("aria-hidden","true"); hl.style.cssText="position:fixed;left:-200px;top:0;width:1px;height:1px;overflow:hidden;opacity:0;pointer-events:none";
      const i=document.createElement("input"); i.type="checkbox"; i.setAttribute("switch",""); i.tabIndex=-1; hl.appendChild(i); document.body.appendChild(hl); }
      const a=document.activeElement; if(a&&/INPUT|TEXTAREA|SELECT/.test(a.tagName)&&a!==hl.firstChild){ busy=false; return; }   // beim Tippen in ein Feld keine Haptik
      hl.click(); if(a&&a!==document.activeElement&&a.focus) try{ a.focus({preventScroll:true}); }catch(e){} }
  }catch(e){} busy=false; }
  window.OursHaptic=haptic;
  // Blätter von unten wie in iOS nach unten wegziehen (Einstellungen, Profil, Freunde und alle .modal-Fenster)
  (()=>{
    const CARD='.auth-screen.dim>.auth-card,.modal:not([hidden])>*,.frx:not([hidden])>.frx-card';
    let d=null;
    const scroller=(el,card)=>{ for(let n=el;n&&n!==card.parentNode;n=n.parentNode){ if(n.nodeType!==1) continue; const cs=getComputedStyle(n);
      if(/(auto|scroll)/.test(cs.overflowY)&&n.scrollHeight>n.clientHeight+1) return n; if(n===card) break; } return null; };
    // Elemente neben dem Blatt, die beim Runterziehen mitwandern sollen (z. B. eine Figur über dem Rand): [data-follow]
    const follow=(ov,y,tr)=>ov&&ov.querySelectorAll(":scope>[data-follow]").forEach(f=>{ f.style.transition=tr||""; f.style.translate=y==null?"":`0 ${y}px`; });
    function dismiss(card){
      const ov=card.parentNode;
      // 1. Klick auf den Hintergrund (so schließen die meisten Fenster)  2. Schließen-Knopf  3. einfach verstecken
      ov.dispatchEvent(new MouseEvent("click",{bubbles:true,cancelable:true}));
      setTimeout(()=>{ if(ov.isConnected&&!ov.hidden&&getComputedStyle(ov).display!=="none"){
          const b=card.querySelector('#fpDone,#stDone,#frDone,.auth-done,[aria-label="Schließen"],[id$="Close"],[id$="close"],.x,.close');
          if(b) b.click(); else ov.hidden=true; }
        card.style.transform=""; card.style.transition=""; follow(ov,null); },40);
    }
    document.addEventListener("touchstart",e=>{
      d=null; if(e.touches.length!==1) return;
      const card=e.target.closest(CARD); if(!card) return;
      if(card.parentNode.classList.contains("auth-screen")&&!card.parentNode.classList.contains("dim")) return;
      const r=card.getBoundingClientRect(); if(r.bottom<innerHeight-4) return;   // nur echte Blätter von unten
      if(e.target.closest('input[type=range],textarea,.fp-rez,[data-nodrag]')) return;
      const sc=scroller(e.target,card);
      const t=e.touches[0]; d={card,sc,y:t.clientY,x:t.clientX,at:Date.now(),on:false,dy:0,ty:t.clientY,tt:Date.now(),v:0};
    },{capture:true,passive:true});
    document.addEventListener("touchmove",e=>{
      if(!d) return; const t=e.touches[0], dy=t.clientY-d.y, dx=t.clientX-d.x;
      if(!d.on){
        if(Math.abs(dy)<8&&Math.abs(dx)<8) return;
        if(dy<=0||Math.abs(dx)>Math.abs(dy)||(d.sc&&d.sc.scrollTop>0)){ d=null; return; }
        d.on=true; d.y=t.clientY; d.card.style.transition="none"; if(document.activeElement&&document.activeElement.blur) document.activeElement.blur();
      }
      e.preventDefault();
      const y=Math.max(0,t.clientY-d.y); d.dy=y; const now=Date.now(); d.v=(t.clientY-d.ty)/Math.max(1,now-d.tt); d.ty=t.clientY; d.tt=now;
      d.card.style.transform=`translateY(${y}px)`; follow(d.card.parentNode,y,"none");
      const ov=d.card.parentNode; ov.style.transition="none"; ov.style.setProperty("background-color",`rgba(0,0,0,${(.25*Math.max(0,1-y/(innerHeight*.9))).toFixed(3)})`,"important");
    },{capture:true,passive:false});
    const end=()=>{
      if(!d) return; const x=d; d=null; if(!x.on) return;
      const card=x.card, ov=card.parentNode, h=card.offsetHeight;
      const close=x.dy>Math.min(140,h*.3)||(x.v>.6&&x.dy>30);
      card.style.transition="transform .32s cubic-bezier(.2,.9,.25,1)"; ov.style.transition="background-color .32s";
      if(close){ card.style.transform=`translateY(${h+40}px)`; follow(ov,h+40,"translate .32s cubic-bezier(.2,.9,.25,1)"); ov.style.setProperty("background-color","rgba(0,0,0,0)","important");
        setTimeout(()=>{ dismiss(card); ov.style.removeProperty("background-color"); ov.style.transition=""; },260); }
      else { card.style.transform=""; follow(ov,0,"translate .32s cubic-bezier(.2,.9,.25,1)"); ov.style.removeProperty("background-color"); setTimeout(()=>{ card.style.transition=""; ov.style.transition=""; follow(ov,null); },340); }
    };
    document.addEventListener("touchend",end,{capture:true,passive:true});
    document.addEventListener("touchcancel",end,{capture:true,passive:true});
  })();
  // iPhone-App (WKWebView): nach dem Schließen der Tastatur die Ansicht zurücksetzen, damit Tippen wieder genau trifft
  // iPhone-App: Rückkehr von der Bank (ours://bank?code=…&state=…) → Budget-Seite in der App weitermachen lassen
  if(window.Capacitor){ try{ const AppP=Capacitor.Plugins&&Capacitor.Plugins.App; if(AppP&&AppP.addListener) AppP.addListener("appUrlOpen",ev=>{ const u=String(ev&&ev.url||"");
      if(/^ours:\/\/bank/i.test(u)){ const q=u.split("?")[1]||""; location.href="budget.html"+(q?"?"+q:""); } }); }catch(e){} }
  if(window.Capacitor){ root.classList.add("ours-native");
    // Eingabefelder per Tipp sicher fokussieren (WKWebView verliert sonst nach der Tastatur manchmal den Fokus-Tipp)
    const FIELD='input:not([type=checkbox]):not([type=radio]):not([type=button]):not([type=submit]):not([type=range]):not([type=file]),textarea,select';
    // Tipp auf ein Textfeld: iOS-Verarbeitung abfangen und selbst fokussieren (öffnet die Tastatur zuverlässig)
    const TEXTY=el=>el.tagName==="TEXTAREA"||(el.tagName==="INPUT"&&!/^(date|time|datetime-local|month|week|color)$/.test(el.type));
    let tStart=null;
    document.addEventListener("touchstart",e=>{ const t=e.touches[0]; tStart=t?{x:t.clientX,y:t.clientY,at:Date.now()}:null; },{capture:true,passive:true});
    document.addEventListener("touchend",e=>{ let el=e.target.closest(FIELD); if(!el){ const lb=e.target.closest("label"); el=lb&&lb.querySelector(FIELD); }
      if(!el||el.disabled||el.readOnly||document.activeElement===el||!TEXTY(el)) return;
      const t=e.changedTouches[0]; if(tStart&&t&&(Math.abs(t.clientX-tStart.x)>10||Math.abs(t.clientY-tStart.y)>10)) return;   // war ein Wischen
      e.preventDefault(); el.focus(); try{ const n=el.value.length; if(el.setSelectionRange&&el.type!=="email"&&el.type!=="number") el.setSelectionRange(n,n); }catch(err){} },{capture:true,passive:false});
    document.addEventListener("focusout",()=>setTimeout(()=>{ const a=document.activeElement; if(!a||!/INPUT|TEXTAREA|SELECT/.test(a.tagName)) window.scrollTo(0,0); },60));
    if(window.visualViewport) visualViewport.addEventListener("resize",()=>{ if(visualViewport.height>=innerHeight*.9) window.scrollTo(0,0); }); }
  // abgebrochene Seitenübergänge (z. B. beim Zurückwischen) still schlucken
  ["pagereveal","pageswap"].forEach(t=>addEventListener(t,e=>{ const v=e.viewTransition; if(v){ v.ready.catch(()=>{}); v.finished.catch(()=>{}); if(v.updateCallbackDone) v.updateCallbackDone.catch(()=>{}); } }));
  // Drück-Gefühl
  const SEL='button,a[href],[role=button],[role=checkbox],[role=switch],[role=tab],summary,label.auth-sw,.tile,.chip';
  let pressed=null, t0=0;
  const release=()=>{ const el=pressed; if(!el) return; pressed=null; const wait=Math.max(0,90-(Date.now()-t0));
    setTimeout(()=>{ el.classList.remove("hig-down"); el.classList.add("hig-up"); setTimeout(()=>el.classList.remove("hig-up","hig-wide","hig-row"),560); },wait); };
  document.addEventListener("pointerdown",e=>{ if(e.button>0) return; const el=e.target.closest(SEL); if(!el||el.disabled||el.getAttribute("aria-disabled")==="true"||el===hl||el.closest(".hig-off")) return;
    const r=el.getBoundingClientRect(), wide=r.width>window.innerWidth*.7, rad=parseFloat(getComputedStyle(el).borderTopLeftRadius)||0;
    pressed=el; t0=Date.now(); el.classList.remove("hig-up"); el.classList.toggle("hig-wide",wide&&rad>=12); el.classList.toggle("hig-row",wide&&rad<12); el.classList.add("hig-down"); },{passive:true});
  ["pointerup","pointercancel","dragstart"].forEach(t=>document.addEventListener(t,release,{passive:true}));
  document.addEventListener("scroll",release,{passive:true,capture:true});
  // Haptik bei Auswahl und Umschaltern
  document.addEventListener("change",e=>{ const t=e.target; if(t&&t!==(hl&&hl.firstChild)&&(t.type==="checkbox"||t.type==="radio")) haptic(); },true);
  document.addEventListener("click",e=>{ if(busy) return; const el=e.target.closest('[role=checkbox],[role=tab],button[aria-pressed],[aria-checked],.ck'); if(el&&!el.closest("label")&&!/INPUT|TEXTAREA|SELECT/.test(e.target.tagName)) haptic(); },true);
})();
/* ---------- Eigenständige App (z. B. Finanzen als eigene Webseite): window.OURS_STANDALONE={name} ---------- */
(function(){ if(!window.OURS_STANDALONE) return; document.documentElement.classList.add("ours-sa");
  const st=document.createElement("style"); st.textContent=`html.ours-sa :is(.pg-center,#pgBtn,#pgMenu,#newMenu){display:none!important}html.ours-sa .ours-tabs.page-tabs{grid-template-columns:repeat(4,minmax(0,1fr))!important}html.ours-sa header .wordmark.pg-title::after{display:none!important}html.ours-sa header .wordmark.pg-title{pointer-events:none!important;cursor:default}`;
  (document.head||document.documentElement).appendChild(st); })();
/* ---------- Aussehen je Seite: Dunkelmodus und eigene Akzentfarbe ----------
   localStorage "ours.look.<seite>" = {dark, tint}; synchronisiert über users/<uid>/settings/look/<seite>. */
(function(){
  const root=document.documentElement, pg=root.dataset.higPage||"index", KEY="ours.look."+pg;
  let look={}; try{ look=JSON.parse(localStorage.getItem(KEY)||"{}")||{}; }catch(e){}
  const css=document.createElement("style"); css.id="ours-look";
  css.textContent=`
  :root:root:root:root[data-pgdark]{--page:#000;--bg:#000;--surface:#1c1c1e;--surface2:#2c2c2e;--cell:#1c1c1e;--grouped:#000;--ink:#fff;--muted:#98989f;--line:#38383a;--frame-line:#2c2c2e;--sep:#38383a;
    --fill:rgba(120,120,128,.32);--fill2:rgba(120,120,128,.24);--btn:rgba(120,120,128,.32);--theirs:#2c2c2e;--shadow:rgba(0,0,0,.5);--accent-soft:color-mix(in srgb,var(--tint) 26%,#1c1c1e);
    --glass:rgba(30,30,32,.72);--glass-line:rgba(255,255,255,.1);color-scheme:dark}
  html[data-pgdark],html[data-pgdark] body{background:#000!important;color:#fff}
  html[data-pgdark] :is(input,textarea,select){color-scheme:dark;color:#fff}
  html[data-pgdark] .st-grp>*+*::before{border-top-color:#38383a}`;
  const dyn=document.createElement("style"); dyn.id="ours-look-dyn";
  const put=()=>{ document.head.appendChild(css); document.head.appendChild(dyn); };
  // feste helle Farben der Seiten-Styles für den Dunkelmodus umdrehen
  const rgb=s=>{ s=s.trim().toLowerCase(); if(s==="white") return [255,255,255,1]; if(s==="black") return [0,0,0,1];
    let m=s.match(/^#([0-9a-f]{3,8})$/); if(m){ let h=m[1]; if(h.length<6) h=h.split("").map(c=>c+c).join(""); return [0,2,4].map(i=>parseInt(h.slice(i,i+2),16)).concat(h.length===8?parseInt(h.slice(6,8),16)/255:1); }
    m=s.match(/^rgba?\(\s*([\d.]+)[ ,]+([\d.]+)[ ,]+([\d.]+)(?:\s*[,/]\s*([\d.]+%?))?\s*\)$/); if(m) return [+m[1],+m[2],+m[3],m[4]==null?1:/%$/.test(m[4])?parseFloat(m[4])/100:+m[4]]; return null; };
  const lum=c=>(c[0]*.299+c[1]*.587+c[2]*.114)/255;
  const split=sel=>{ const out=[]; let d=0,cur=""; for(const ch of sel){ if(ch==="("||ch==="[") d++; if(ch===")"||ch==="]") d--; if(ch===","&&!d){ out.push(cur); cur=""; } else cur+=ch; } out.push(cur); return out.map(x=>x.trim()).filter(Boolean); };
  const pre=sel=>split(sel).map(p=>/^(:root|html)\b/.test(p)?p.replace(/^(:root|html)/,"$1[data-pgdark]"):"html[data-pgdark] "+p).join(",");
  let built=false;
  function build(){
    if(built||!root.hasAttribute("data-pgdark")) return; built=true; const out=[];
    const walk=rs=>{ for(const r of rs){
      if(r.cssRules&&!r.selectorText){ if(!r.media||matchMedia(r.media.mediaText).matches) walk(r.cssRules); continue; }
      if(!r.selectorText||!r.style) continue; const st=r.style, decl=[];
      const bgRaw=st.getPropertyValue("background-color")||((st.getPropertyValue("background")||"").match(/^(#[0-9a-f]{3,8}|white|rgba?\([^)]*\))$/i)||[])[0]||"";
      const bg=bgRaw&&!/var\(/.test(bgRaw)&&rgb(bgRaw);
      if(bg&&bg[3]>.3&&lum(bg)>.82){ const solid=bg[3]>.95; decl.push(`background-color:${lum(bg)>.97?(solid?"#1c1c1e":`rgba(30,30,32,${bg[3]})`):"#2c2c2e"}!important`); }
      const col=st.getPropertyValue("color"), c=col&&!/var\(/.test(col)&&rgb(col);
      if(c&&c[3]>.5&&lum(c)<.25&&Math.max(...c.slice(0,3))-Math.min(...c.slice(0,3))<40) decl.push("color:#fff!important");
      for(const p of ["border-color","border-top-color","border-bottom-color"]){ const b=st.getPropertyValue(p), bc=b&&!/var\(/.test(b)&&rgb(b); if(bc&&lum(bc)>.8) decl.push(p+":#38383a!important"); }
      if(decl.length&&!/^(html\[data-pgdark\]|:root:root:root:root)/.test(r.selectorText)) try{ out.push(`${pre(r.selectorText)}{${decl.join(";")}}`); }catch(e){} } };
    for(const ss of document.styleSheets){ if(ss.ownerNode===css||ss.ownerNode===dyn) continue; try{ walk(ss.cssRules); }catch(e){} }
    dyn.textContent=out.join("\n");
  }
  function apply(){
    root.toggleAttribute("data-pgdark",!!look.dark);
    root.style.removeProperty("--tint"); let t=look.tint||"";
    if(look.dark){ const base=rgb(t||getComputedStyle(root).getPropertyValue("--tint"));   // dunkle Akzente auf Schwarz aufhellen
      if(base&&lum(base)<.42){ const k=(.42-lum(base))/(1-lum(base))+.12; t="#"+base.slice(0,3).map(v=>Math.round(v+(255-v)*Math.min(.6,k)).toString(16).padStart(2,"0")).join(""); } }
    if(t) root.style.setProperty("--tint",t);
    const m=document.querySelector('meta[name="theme-color"]'); if(m) m.content=look.dark?"#000000":"#f2f2f7";
    if(look.dark){ if(document.readyState==="loading") addEventListener("DOMContentLoaded",()=>setTimeout(build,0),{once:true}); else build(); }
  }
  put(); addEventListener("DOMContentLoaded",put); apply();
  window.OursLook={page:pg,get:()=>({...look}),set(v,save){ look={...look,...v}; Object.keys(look).forEach(k=>{ if(look[k]==null||look[k]===false||look[k]==="") delete look[k]; });
    try{ localStorage.setItem(KEY,JSON.stringify(look)); }catch(e){} apply(); document.dispatchEvent(new CustomEvent("ours-look",{detail:look})); if(save!==false&&window.OursLook._save) window.OursLook._save(pg,look); },
    _load(all){ const v=(all||{})[pg]||{}; if(JSON.stringify(v)!==JSON.stringify(look)){ look={}; this.set(v,false); } }};
})();
/* ---------- Mitteilungen aufs Handy (Web Push über den Helfer in Cloudflare) ----------
   Auf dem iPhone nur, wenn Ours vom Home-Bildschirm geöffnet wird (ab iOS 16.4). */
/* ---------- Bank aktualisieren (Enable Banking über den Helfer) – auf jeder Seite beim Öffnen der App ----------
   OursBank.sync({manual, fin}) holt Kontostände und Umsätze aller eigenen Bankverbindungen und schreibt sie nach users/<uid>/fin.
   Die Budget-Seite gibt ihr geladenes fin mit; andere Seiten laden nur Konten und Verbindungen.
   Mit dir als Nutzer (Seite offen) gilt die Grenze von 4 Hintergrund-Abrufen pro Tag nicht. Sagt die Bank „zu viele Abrufe“, wird 15 Minuten gewartet. */
window.OursBank=(function(){
  const W="https://oursapp.niklasbergnerbus.workers.dev", WAIT=15*60e3;
  const ls=(k,v)=>{ try{ if(v===undefined) return localStorage.getItem(k); localStorage.setItem(k,v); }catch(e){ return null; } };
  let busy=false; const subs=[], busyAccs=new Set();   // busyAccs: Konten, die gerade abgerufen werden
  const emit=()=>subs.forEach(f=>{ try{ f(busy); }catch(e){} });
  const key=s=>String(s).replace(/[.#$\[\]\/\s]/g,"_");
  const hashTx=t=>{ const s=[t.date,t.amount,t.name,t.text].join("|"); let h=0; for(let i=0;i<s.length;i++) h=(h*31+s.charCodeAt(i))|0; return "h"+(h>>>0).toString(36); };
  const iso=d=>d.toISOString().slice(0,10);
  async function call(body){ const u=firebase.auth().currentUser; const token=await u.getIdToken();
    const r=await fetch(W,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({...body,token})}); const d=await r.json().catch(()=>({}));
    if(!r.ok){ const e=new Error(d.error||"Der Helfer hat nicht geantwortet."); e.status=r.status; throw e; } return d; }
  const lastTry=()=>+ls("bank.lastTry")||0, waitUntil=()=>+ls("bank.waitUntil")||0;
  async function sync(o={}){
    const u=window.firebase&&firebase.auth&&firebase.auth().currentUser; if(!u||busy) return {skipped:true};
    if(!o.manual&&Date.now()<waitUntil()) return {skipped:"wait"};
    if(!navigator.onLine) return {skipped:"offline"};
    const db=firebase.database(), ref=p=>db.ref(`users/${u.uid}/fin${p?"/"+p:""}`);
    let accounts, eb, tx=o.fin?o.fin.tx:null;
    if(o.fin){ accounts=o.fin.accounts||{}; eb=o.fin.eb||{}; }
    else { [accounts,eb]=await Promise.all([ref("accounts").once("value").then(s=>s.val()||{}),ref("eb").once("value").then(s=>s.val()||{})]); }
    const sess=Object.entries(eb||{}); if(!sess.length) return {skipped:"none"};
    busy=true; ls("bank.lastTry",String(Date.now())); emit();
    let nNew=0, got=0, newest="", pend=0, limited=false; const errs=[];
    try{
      for(const [sk,s] of sess){
        const accs=Object.entries(accounts).filter(([,a])=>a&&a.session===sk); if(!accs.length) continue;
        const last=Math.min(...accs.map(([,a])=>a.syncAt||0)), from=iso(new Date(last?last-7*864e5:Date.now()-365*864e5));
        accs.forEach(([aid])=>busyAccs.add(aid)); emit();
        try{
          const d=await call({mode:"fin-sync",session:s.session,ticket:s.ticket,accounts:accs.map(([,a])=>a.ebUid),from});
          if(d.validUntil&&d.validUntil!==s.validUntil){ s.validUntil=d.validUntil; ref(`eb/${sk}/validUntil`).set(d.validUntil).catch(()=>{}); }
          for(const r of d.accounts||[]){
            const ent=accs.find(([,a])=>a.ebUid===r.uid); if(!ent) continue; const [aid,a]=ent;
            if(r.error){ errs.push(`${a.name}: ${r.error}`); if(/keine weiteren Abrufe|429|too many/i.test(r.error)) limited=true; continue; }
            const upd={}, seen=new Set(); if(r.balance!=null){ a.balance=r.balance; upd[`accounts/${aid}/balance`]=r.balance; } a.syncAt=Date.now(); upd[`accounts/${aid}/syncAt`]=a.syncAt;
            (r.tx||[]).forEach(t=>{ got++; if(t.date&&t.date>newest) newest=t.date; if(t.pending) pend++; if(!t.date) return;
              const id=key(aid+"_"+(t.id||hashTx(t))).slice(0,120), base={acc:aid,date:t.date,amount:t.amount,name:t.name||"",text:t.text||"",pending:t.pending||null,src:"eb"};
              if(tx){ if(!tx[id]) nNew++; tx[id]={...(tx[id]||{}),...base}; }
              Object.entries(base).forEach(([k,v])=>upd[`tx/${id}/${k}`]=v); seen.add(id); });
            // vorgemerkte Umsätze, die die Bank nicht mehr meldet (gebucht oder storniert), entfernen
            if(r.pend){ const list=tx||((await ref("tx").orderByChild("acc").equalTo(aid).once("value").catch(()=>null))||{val:()=>({})}).val()||{};
              Object.entries(list).forEach(([id,t])=>{ if(t&&t.acc===aid&&t.pending&&t.src==="eb"&&t.date>=from&&!seen.has(id)){ if(tx) delete tx[id]; upd[`tx/${id}`]=null; } }); }
            await ref().update(upd).catch(()=>{});
          }
        }catch(e){ errs.push(e.message); if(e.status===429||/keine weiteren Abrufe/i.test(e.message)) limited=true; }
        accs.forEach(([aid])=>busyAccs.delete(aid)); emit();
      }
      if(limited) ls("bank.waitUntil",String(Date.now()+WAIT));
      ref("meta/lastSync").set({at:Date.now(),got,newest:newest||null,pend}).catch(()=>{});
    } finally { busy=false; busyAccs.clear(); emit(); }
    return {nNew,got,newest,pend,errs,limited};
  }
  // beim Öffnen der App und beim Zurückkehren: höchstens einmal pro Minute (die Budget-Seite steuert sich selbst)
  function auto(){ if(document.hidden||Date.now()-lastTry()<10*60e3) return; sync().catch(()=>{}); }
  return {sync, auto, lastTry, busyAccs, on:f=>subs.push(f), get busy(){ return busy; }, waitUntil};
})();
window.OursPush=(function(){
  const W="https://oursapp.niklasbergnerbus.workers.dev", CATS=[["ev","Termine","Nur bei Terminen, für die du im Kalender einen Hinweis eingestellt hast"],["gym","Training","Nur wenn du im Gym-Plan einen Hinweis eingestellt hast"],["chore","Haushalt","Wenn eine Aufgabe für dich fällig ist"],["trip","Reisen","Packliste, Abreise und Tagesplan"],["partner","Änderungen von anderen","Wenn jemand einen Termin oder eine Reise einträgt"]],
    ALL=["ev","gym","chore","trip","partner","pay","cancel","tx","budget"], DEF={tx:false};   // Budget-Mitteilungen stellst du auf der Budget-Seite ein
  const u8=s=>Uint8Array.from(atob(s.replace(/-/g,"+").replace(/_/g,"/")+"===".slice((s.length+3)%4)),c=>c.charCodeAt(0));
  const ls=(k,v)=>{ try{ if(v===undefined) return localStorage.getItem(k); if(v===null) localStorage.removeItem(k); else localStorage.setItem(k,v); }catch(e){ return null; } };
  const supported=()=>"serviceWorker" in navigator&&"PushManager" in window&&"Notification" in window;
  const standaloneNeeded=()=>/iPhone|iPad|iPod/.test(navigator.userAgent)&&!(navigator.standalone||matchMedia("(display-mode: standalone)").matches);
  async function call(body){ const u=window.firebase&&firebase.auth&&firebase.auth().currentUser; const token=u?await u.getIdToken():null;
    const r=await fetch(W,{method:"POST",headers:{"Content-Type":"application/json"},body:JSON.stringify({...body,token})}); const d=await r.json().catch(()=>({}));
    if(!r.ok) throw new Error(d.error||"Der Helfer antwortet nicht."); return d; }
  const reg=()=>Promise.race([navigator.serviceWorker.ready,new Promise((_,rej)=>setTimeout(()=>rej(new Error("Der Hintergrunddienst läuft noch nicht. Lade die Seite einmal neu.")),6000))]);
  let cats={}; const catsOut=()=>Object.fromEntries(ALL.map(k=>[k,k in cats?cats[k]!==false:DEF[k]!==false]));
  async function state(){ if(!supported()) return standaloneNeeded()?"homescreen":"na"; if(Notification.permission==="denied") return "denied";
    try{ const r=await reg(), s=await r.pushManager.getSubscription(); return s&&ls("ours.push")==="1"?"on":"off"; }catch(e){ return "off"; } }
  async function enable(){
    if(!supported()) throw new Error(standaloneNeeded()?"Öffne Ours vom Home-Bildschirm, dann geht es.":"Dieser Browser kann keine Mitteilungen.");
    const p=await Notification.requestPermission(); if(p!=="granted") throw new Error("Mitteilungen wurden nicht erlaubt. Du kannst sie in den iPhone-Einstellungen bei Ours einschalten.");
    let key; try{ key=(await call({mode:"push-key"})).key; }catch(e){ throw new Error(/Link|Video|TikTok/.test(e.message||"")?"Der Cloudflare-Worker hat noch den alten Code. Füg den neuen Code aus cloudflare-worker.txt ein und drück auf Deploy.":e.message); }
    if(!key) throw new Error("Der Cloudflare-Worker hat noch den alten Code. Füg den neuen Code aus cloudflare-worker.txt ein und drück auf Deploy.");
    const r=await reg();
    let s=await r.pushManager.getSubscription(); if(!s) s=await r.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:u8(key)});
    await call({mode:"push-sub",sub:s.toJSON(),cats:catsOut()}); ls("ours.push","1"); Object.keys(localStorage).filter(k=>k.startsWith("ours.pplan.")).forEach(k=>ls(k,null));
    document.dispatchEvent(new CustomEvent("ours-push",{detail:{on:true}}));
  }
  async function disable(){ try{ const r=await reg(), s=await r.pushManager.getSubscription(); if(s){ await call({mode:"push-sub",off:true,sub:s.toJSON()}).catch(()=>{}); await s.unsubscribe(); } }finally{ ls("ours.push",null); } }
  // Erinnerungen der nächsten Tage an den Helfer geben (nur wenn sich etwas geändert hat)
  async function plan(kind,items){ if(ls("ours.push")!=="1") return; items=(items||[]).filter(x=>x&&x.at>Date.now()).sort((a,b)=>a.at-b.at).slice(0,80);
    const h=JSON.stringify(items); if(ls("ours.pplan."+kind)===h) return; try{ await call({mode:"push-plan",kind,items}); ls("ours.pplan."+kind,h); }catch(e){} }
  // Budget-Stand an den Helfer (er meldet 80 % / 100 % nur einmal je Zeitraum)
  async function budget(state){ if(ls("ours.push")!=="1") return; const h=JSON.stringify(state); if(ls("ours.pbud")===h) return; try{ await call({mode:"push-budget",...state}); ls("ours.pbud",h); }catch(e){} }
  function notify(sid,title,body,url){ if(!sid) return; call({mode:"push-notify",sid,title,body,url}).catch(()=>{}); }
  async function setCat(k,on,db,uid){ cats[k]=on; if(db&&uid) await db.ref(`users/${uid}/settings/push/${k}`).set(on); if(ls("ours.push")==="1") await call({mode:"push-sub",cats:catsOut()}).catch(()=>{}); }
  return {CATS,supported,state,enable,disable,plan,budget,notify,setCat,test:()=>call({mode:"push-test"}),get cats(){ return catsOut(); },_load(v){ cats=v||{}; }};
})();
/* ---------- Offline: Seiten über den Service Worker, Daten über einen Zwischenspeicher ----------
   Gelesene Daten (on/once "value") werden im localStorage gemerkt und ohne Netz von dort geliefert.
   Schreibvorgänge kommen in eine Warteschlange und werden nachgereicht, sobald wieder Netz da ist. */
(function(){
  try{ if("serviceWorker" in navigator && !/claude|anthropic|usercontent/.test(location.hostname) && /^https?:$/.test(location.protocol)) addEventListener("load",()=>navigator.serviceWorker.register("sw.js").catch(()=>{})); }catch(e){}
  const F=window.firebase; if(!F||!F.database||!F.database.Query||!F.database.Reference) return;
  const Q=F.database.Query.prototype, R=F.database.Reference.prototype;
  const oOn=Q.on, oOff=Q.off, oOnce=Q.once, oSet=R.set, oUpdate=R.update, oRemove=R.remove;
  const PRE="ofl:c:", OUT="ofl:outbox", t0=Date.now(), PAGE=t0.toString(36)+Math.random().toString(36).slice(2,6);
  let conn=null, watching=false;
  const pathOf=ref=>{ try{ return decodeURIComponent(String(ref.toString()).replace(/^[a-z]+:\/\/[^/]+\/?/i,"")).replace(/\/+$/,""); }catch(e){ return null; } };
  const plain=q=>{ try{ return !q.ref||q.isEqual(q.ref); }catch(e){ return false; } };   // keine sortierten/gefilterten Abfragen
  const okPath=p=>p!=null&&p!==""&&!p.startsWith(".info");
  const lsGet=k=>{ try{ const v=localStorage.getItem(k); return v==null?undefined:JSON.parse(v); }catch(e){ return undefined; } };
  const lsSet=(k,v)=>{ try{ const s=JSON.stringify(v===undefined?null:v); if(s.length>1500000) return; localStorage.setItem(k,s); }catch(e){} };
  const watch=()=>{ if(watching) return; try{ if(!F.apps||!F.apps.length) return; watching=true;
    oOn.call(F.database().ref(".info/connected"),"value",s=>{ conn=s.val()===true; if(conn) setTimeout(replay,500); }); }catch(e){ watching=false; } };
  const offline=()=>conn!==true&&(navigator.onLine===false||Date.now()-t0>3500);
  const wait=()=>conn===true?null:navigator.onLine===false?0:Math.max(0,3500-(Date.now()-t0));
  function snap(v,ref){ const val=v===undefined?null:v;
    return {key:ref&&ref.key,ref,val:()=>val==null?null:JSON.parse(JSON.stringify(val)),exportVal(){ return this.val(); },toJSON:()=>val,exists:()=>val!=null,
      child:k=>snap(val&&typeof val==="object"?val[k]:null,ref&&ref.child(k)),hasChild:k=>!!(val&&typeof val==="object"&&val[k]!=null),
      hasChildren:()=>!!(val&&typeof val==="object"&&Object.keys(val).length),numChildren:()=>val&&typeof val==="object"?Object.keys(val).length:0,
      forEach(fn){ if(!val||typeof val!=="object") return false; for(const k of Object.keys(val)) if(fn(snap(val[k],ref&&ref.child(k)))===true) return true; return false; }};
  }
  const cbMap=new WeakMap();
  const BOOT=/^(users\/[^/]+\/(profile|spaces(\/[^/]+)?|friendCode|settings)|pub\/[^/]+|spaces\/[^/]+\/meta)$/;
  Q.on=function(ev,cb,...rest){
    watch(); const p=pathOf(this);
    if(ev!=="value"||typeof cb!=="function"||!okPath(p)||!plain(this)) return oOn.call(this,ev,cb,...rest);
    let real=false; const ref=this.ref||this;
    const w=function(s){ real=true; if(conn===true) lsSet(PRE+p,s.val()); return cb.apply(this,arguments); };
    cbMap.set(cb,w); oOn.call(this,ev,w,...rest);
    const c=lsGet(PRE+p);
    if(c!==undefined) setTimeout(()=>{ if(!real) try{ cb(snap(c,ref)); }catch(e){ console.error(e); } },0);   // sofort aus dem Speicher
    return cb;
  };
  Q.off=function(ev,cb,...rest){ return oOff.call(this,ev,cb&&cbMap.get(cb)||cb,...rest); };
  Q.once=function(ev,...rest){
    watch(); const p=pathOf(this);
    if(ev!=="value"||rest.some(x=>typeof x==="function")||!okPath(p)||!plain(this)) return oOnce.call(this,ev,...rest);
    const pr=oOnce.call(this,ev,...rest).then(s=>{ if(conn===true) lsSet(PRE+p,s.val()); return s; }), ref=this.ref||this;
    const c=lsGet(PRE+p), ms=wait();
    if(c===undefined) return pr;
    // Startdaten (Profil, Bereich, Einstellungen) sofort aus dem Speicher – frische Werte kommen im Hintergrund
    if(BOOT.test(p)){ pr.catch(()=>{}); return Promise.resolve(snap(c,ref)); }
    if(ms==null) return pr;
    return Promise.race([pr,new Promise(res=>setTimeout(()=>res(snap(c,ref)),ms))]);
  };
  // Schreiben: Warteschlange + gemerkte Daten sofort anpassen
  const getIn=(o,ks)=>{ for(const k of ks){ if(o==null||typeof o!=="object") return undefined; o=o[k]; } return o; };
  function setIn(o,ks,v){ if(!ks.length) return v; o=o&&typeof o==="object"?o:{}; const k=ks[0], r=setIn(o[k],ks.slice(1),v); if(r==null) delete o[k]; else o[k]=r; return o; }
  function patchCache(path,val){
    try{ for(let i=0;i<localStorage.length;i++){ const key=localStorage.key(i); if(!key||!key.startsWith(PRE)) continue; const cp=key.slice(PRE.length);
      if(path===cp) lsSet(key,val);
      else if(path.startsWith(cp+"/")) lsSet(key,setIn(lsGet(key),path.slice(cp.length+1).split("/"),val));
      else if(cp.startsWith(path+"/")) lsSet(key,getIn(val,cp.slice(path.length+1).split("/"))??null); } }catch(e){}
  }
  const outbox=()=>lsGet(OUT)||[];
  function track(type,path,data,promise){
    if(!okPath(path)) return promise;
    const id=Date.now().toString(36)+Math.random().toString(36).slice(2,6); let ok=true;
    try{ const ob=outbox(); ob.push({id,type,path,data:data===undefined?null:data,page:PAGE}); if(JSON.stringify(ob).length<1500000) lsSet(OUT,ob); else ok=false; }catch(e){ ok=false; }
    if(type==="update"&&data&&typeof data==="object") Object.keys(data).forEach(k=>patchCache(path+"/"+k,data[k])); else patchCache(path,type==="remove"?null:data);
    if(ok) Promise.resolve(promise).then(()=>{ lsSet(OUT,outbox().filter(o=>o.id!==id)); },()=>{});
    return promise;
  }
  R.set=function(v,...rest){ watch(); return track("set",pathOf(this),v,oSet.call(this,v,...rest)); };
  R.update=function(v,...rest){ watch(); return track("update",pathOf(this),v,oUpdate.call(this,v,...rest)); };
  R.remove=function(...rest){ watch(); return track("remove",pathOf(this),null,oRemove.call(this,...rest)); };
  let replaying=false;
  function replay(){
    if(replaying) return; const ob=outbox().filter(o=>o.page!==PAGE); if(!ob.length) return;
    try{ if(!F.auth||!F.auth().currentUser){ setTimeout(replay,2000); return; } }catch(e){ return; }
    replaying=true; const db=F.database();
    (async()=>{ for(const o of ob){ const r=db.ref(o.path);
      try{ await (o.type==="set"?oSet.call(r,o.data):o.type==="update"?oUpdate.call(r,o.data):oRemove.call(r)); }catch(e){ if(!/permission/i.test(String(e&&(e.code||e.message)))) continue; }
      lsSet(OUT,outbox().filter(x=>x.id!==o.id)); } replaying=false; })();
  }
  addEventListener("online",()=>setTimeout(replay,1500));
  window.OursOffline={get connected(){ return conn; },pending:()=>outbox().length,replay};
})();
(function(){
  // Zukunftsprojekte: stehen im Menü, sind aber noch nicht anklickbar
  const SOON = [];
  // Raster im Tab „Seiten“
  const GRID = [
    {type:"recipes",file:"rezepte.html",label:"Rezepte",color:"#d98e30",ic:"🍝"},
    {type:"chores",file:"haushalt.html",label:"Haushalt",color:"#9a60bd",ic:"🧹"},
    {type:"budget",file:"budget.html",label:"Finanzen",color:"#7d1426",ic:"💶"},
    {type:"gym",file:"gym.html",label:"Gym",color:"#5a5bb8",ic:"🏋️"},
    {type:"calendar",file:"kalender.html",label:"Kalender",color:"#cf4b42",ic:"📅"},
    {type:"trips",file:"reise.html",label:"Reisen",color:"#25a199",ic:"✈️"},
  ];
  // Bogen „Neu“ hinter dem „+“ in der Leiste: Direkt-Links, die auf der Zielseite gleich das Anlegen öffnen
  const NEW = [
    {label:"Termin",href:"kalender.html?neu=1",color:"#cf4b42",ic:"📅"},
    {label:"Aufgabe",href:"haushalt.html?neu=1",color:"#9a60bd",ic:"🧹"},
    {label:"Rezept",href:"rezepte.html?neu=1",color:"#d98e30",ic:"🍝"},
    {label:"Training",href:"gym.html?neu=1",color:"#5a5bb8",ic:"🏋️"},
    {label:"Ausgabe",href:"budget.html?neu=1",color:"#7d1426",ic:"💶"},
    {label:"Reise",href:"reise.html?neu=1",color:"#25a199",ic:"✈️"},
  ];
  // Symbole der Leiste unten: Umriss, aktiv ausgefüllt
  const svg=(b,on)=>`<svg viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" stroke-width="${on?2:1.8}" stroke-linecap="round" stroke-linejoin="round">${b}</svg>`;
  const TAB_IC = {
    home:on=>svg(`<path d="M4 10.4 12 4l8 6.4V19a1.5 1.5 0 0 1-1.5 1.5H15v-5.2a.8.8 0 0 0-.8-.8H9.8a.8.8 0 0 0-.8.8v5.2H5.5A1.5 1.5 0 0 1 4 19z"${on?' fill="currentColor"':""}/>`,on),
    calendar:on=>svg(`<rect x="3.5" y="5" width="17" height="15.5" rx="3.2"/>${on?'<path d="M3.5 8.2A3.2 3.2 0 0 1 6.7 5h10.6a3.2 3.2 0 0 1 3.2 3.2V10h-17z" fill="currentColor"/>':'<path d="M3.5 10h17"/>'}<path d="M8 3v4M16 3v4"/>${on?'<circle cx="12" cy="15.2" r="1.4" fill="currentColor" stroke="none"/>':""}`,on),
    all:on=>svg(["4,4","13.5,4","4,13.5","13.5,13.5"].map(xy=>{ const [x,y]=xy.split(","); return `<rect x="${x}" y="${y}" width="6.5" height="6.5" rx="1.9"${on?' fill="currentColor"':""}/>`; }).join(""),on),
    chat:on=>svg(`<path d="M12 3.8c4.7 0 8.3 3.3 8.3 7.5s-3.6 7.5-8.3 7.5c-1 0-2-.15-2.9-.45L4.6 19.6l1.2-3.6a7.1 7.1 0 0 1-2.1-4.7c0-4.2 3.6-7.5 8.3-7.5z"${on?' fill="currentColor"':""}/>`,on),
    me:svg(`<circle cx="12" cy="8.5" r="3.6"/><path d="M5 20c.8-3.8 3.6-6 7-6s6.2 2.2 7 6"/>`,false),
    overview:on=>svg(`<rect x="3.5" y="6" width="17" height="13" rx="3"${on?' fill="currentColor"':""}/><path d="M3.5 10h17"${on?' stroke="#fff"':""}/><path d="M15.5 14.5h2"${on?' stroke="#fff"':""}/>`,on),
    contracts:on=>svg(`<path d="M7 3.5h7l4 4V19a1.5 1.5 0 0 1-1.5 1.5h-9A1.5 1.5 0 0 1 6 19V5a1.5 1.5 0 0 1 1-1.5z"${on?' fill="currentColor"':""}/><path d="M9 11h6M9 14.5h6M9 18h3.5"${on?' stroke="#fff"':""}/>`,on),
    budgets:on=>svg(`<circle cx="12" cy="12" r="8.2"/><path d="M12 3.8V12h8.2A8.2 8.2 0 0 0 12 3.8z"${on?' fill="currentColor"':""}/>`,on),
    analysis:on=>svg(`<path d="M4 20h16"/><rect x="5.5" y="11" width="3.2" height="6.5" rx="1"${on?' fill="currentColor"':""}/><rect x="10.4" y="6.5" width="3.2" height="11" rx="1"${on?' fill="currentColor"':""}/><rect x="15.3" y="9" width="3.2" height="8.5" rx="1"${on?' fill="currentColor"':""}/>`,on),
    dumbbell:on=>svg(`<rect x="2.8" y="9" width="3" height="6" rx="1"${on?' fill="currentColor"':""}/><rect x="5.8" y="6.8" width="3.2" height="10.4" rx="1.2"${on?' fill="currentColor"':""}/><rect x="15" y="6.8" width="3.2" height="10.4" rx="1.2"${on?' fill="currentColor"':""}/><rect x="18.2" y="9" width="3" height="6" rx="1"${on?' fill="currentColor"':""}/><path d="M9 12h6"/>`,on),
    food:on=>svg(`<path d="M7 3.5v7.2a2 2 0 0 0 2 2h0V20.5M11 3.5v7.2a2 2 0 0 1-2 2M9 3.5v5"/><path d="M16.5 20.5V13.2c-1.8-.4-2.8-2-2.8-4.4 0-2.9 1.2-5.3 2.8-5.3v17z"${on?' fill="currentColor"':""}/>`,on),
    stats:on=>svg(`<path d="M4 20h16"/><path d="M5 15.5l4.2-4.4 3.3 3 6.5-7"${on?' stroke-width="2.4"':""}/><path d="M15.5 7h3.5v3.5"${on?' stroke-width="2.4"':""}/>`,on),
    feed:on=>svg(`<rect x="4" y="3.5" width="16" height="17" rx="3.4"${on?' fill="currentColor"':""}/><path d="M8 8.5h8M8 12h8M8 15.5h5"${on?' stroke="#fff"':""}/>`,on),
  };
  const PAGES = [
    {type:"home",    file:"home.html",     label:"Home",  color:"#2f72c4", noSpace:true, menu:true},
    {type:"recipes", file:"rezepte.html",  label:"Rezepte",   color:"#d98e30", noun:"Rezeptsammlung",
     empty:"Noch keine Rezeptsammlung", hint:"Leg eine Sammlung an und lad Freunde oder Familie ein. Nur eingeladene Personen sehen sie.",
     keys:["recipes","people","swipe"]},
    {type:"chores",  file:"haushalt.html", label:"Haushalt",  color:"#9a60bd", noun:"Haushalt",
     empty:"Noch kein Haushalt", hint:"Leg einen Haushalt an und lad deine Mitbewohner ein.",
     keys:["chores","choreLog","members","rooms","people"]},
    {type:"budget",  file:"budget.html",   label:"Finanzen",  color:"#7d1426", noun:"Budget",
     empty:"Noch keine Finanzen", hint:"Deine Finanzen sind privat. Später kannst du jemanden dazuholen, zum Beispiel deine Freundin oder deinen Freund.",
     keys:null},
    {type:"gym",     file:"gym.html",      label:"Gym", color:"#5a5bb8", noun:"Trainingsplan",
     empty:"Noch kein Trainingsplan", hint:"Leg deinen Plan an: Übungen nach Muskelgruppen und ein Wochenplan. Später kannst du deinen Trainingspartner dazuholen.",
     keys:[]},
    {type:"calendar",file:"kalender.html", label:"Kalender", color:"#cf4b42", noun:"Kalender",
     empty:"Noch kein Kalender", hint:"Leg einen Kalender an und lad deine Freundin oder deinen Freund ein. Ihr seht und bearbeitet dieselben Termine. Gym und Finanzen kommen automatisch dazu – die siehst nur du.",
     keys:["events"]},
    {type:"trips",   file:"reise.html",    label:"Reisen", color:"#25a199", noun:"Reiseplanung",
     empty:"Noch keine Reiseplanung", hint:"Leg eine Reiseplanung an und lad deine Freundin oder deinen Freund ein. Ihr plant zusammen: Packliste, Ablauf, Buchungen und Kosten.",
     keys:["trips"]},
    {type:"feed",    file:"feed.html",     label:"Feed",  color:"#2f72c4", noSpace:true},
  ];
  const CSS = `
  .auth-screen{position:fixed;inset:0;z-index:60;display:grid;place-items:center;overflow-y:auto;background:var(--page);
    padding:max(16px,env(safe-area-inset-top,0px)) max(16px,env(safe-area-inset-right,0px)) max(16px,env(safe-area-inset-bottom,0px)) max(16px,env(safe-area-inset-left,0px))}
  .auth-screen.dim{background:rgba(10,12,14,.55)}
  .auth-card{width:100%;max-width:390px;background:var(--bg);color:var(--ink);border:1px solid var(--frame-line,var(--line));border-radius:24px;overflow:hidden;
    box-shadow:0 18px 40px -18px var(--shadow,rgba(0,0,0,.4))}
  .auth-head{background:var(--band);color:var(--on-band);padding:18px 22px 22px;position:relative}
  .auth-head::after{content:"";position:absolute;left:0;right:0;bottom:-1px;height:14px;background:var(--bg);border-radius:14px 14px 0 0}
  .auth-head h2{margin:0;font-family:var(--display);font-weight:400;font-size:1.8rem;line-height:1.1}
  .auth-head p{margin:4px 0 0;font-size:.88rem;opacity:.8}
  .auth-body{padding:10px 22px 22px;display:flex;flex-direction:column;gap:12px}
  .auth-tabs{display:flex;background:var(--surface);border:1px solid var(--line);border-radius:10px;padding:2px}
  .auth-tabs button{flex:1;border:0;background:none;border-radius:8px;padding:7px 10px;font:inherit;font-size:.9rem;font-weight:600;color:var(--muted);cursor:pointer}
  .auth-tabs button[aria-pressed="true"]{background:var(--band);color:var(--on-band)}
  .auth-body label{display:flex;flex-direction:column;gap:5px;font-size:.72rem;letter-spacing:.08em;text-transform:uppercase;color:var(--muted);font-weight:600}
  .auth-body input[type=email],.auth-body input[type=password],.auth-body input[type=text]{font:inherit;font-size:1rem;text-transform:none;letter-spacing:0;padding:11px 12px;
    border:1.5px solid var(--line);border-radius:10px;background:var(--surface);color:var(--ink);min-width:0}
  .auth-body input:focus{outline:none;border-color:var(--accent)}
  .auth-btn{border:0;border-radius:10px;padding:12px 16px;font:inherit;font-weight:700;cursor:pointer;background:var(--band);color:var(--on-band)}
  .auth-btn.alt{background:var(--surface);color:var(--ink);border:1px solid var(--line)}
  .auth-btn:disabled{opacity:.6;cursor:progress}
  .auth-or{display:flex;align-items:center;gap:10px;color:var(--muted);font-size:.8rem;margin:2px 0}
  .auth-or::before,.auth-or::after{content:"";flex:1;height:1px;background:var(--line)}
  .auth-google{display:flex;align-items:center;justify-content:center;gap:10px}
  .auth-link{align-self:center;background:none;border:0;padding:4px;font:inherit;font-size:.85rem;color:var(--muted);text-decoration:underline;cursor:pointer}
  .auth-link.danger{color:#c0533f}
  .auth-msg{margin:0;font-size:.88rem;color:var(--ink);background:var(--surface);border:1px solid var(--line);border-radius:10px;padding:9px 11px}
  .auth-msg.err{border-color:#c0533f;color:#c0533f}
  .auth-note{margin:0;font-size:.88rem;color:var(--muted)}
  .auth-check{flex-direction:row!important;align-items:center;gap:8px!important;text-transform:none!important;letter-spacing:0!important;font-size:.9rem!important;color:var(--ink)!important;font-weight:500!important}
  .auth-check input{accent-color:var(--band);width:18px;height:18px}
  .auth-copy{display:flex;gap:6px}
  .auth-copy input{flex:1;font-size:.82rem!important;padding:9px 10px!important}
  .auth-people{list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:6px}
  .auth-people li{display:flex;align-items:center;gap:10px;background:var(--surface);border:1px solid var(--line);border-radius:12px;padding:8px 10px}
  .auth-people .av{width:30px;height:30px;border-radius:50%;display:grid;place-items:center;font-weight:700;font-size:.85rem;background:var(--band);color:var(--on-band);flex:none}
  .auth-people .nm{flex:1;min-width:0;display:flex;flex-direction:column}
  .auth-people .nm b{font-weight:600;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .auth-people .nm small{font-size:.75rem;color:var(--muted);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .auth-people .rm{border:1px solid var(--line);background:none;color:var(--muted);border-radius:999px;padding:3px 10px;font:inherit;font-size:.8rem;cursor:pointer}
  .auth-people .rm.sure{color:#c0533f;border-color:#c0533f;font-weight:600}
  .auth-sw{display:flex!important;flex-direction:row!important;align-items:center;gap:12px!important;text-transform:none!important;letter-spacing:0!important;color:var(--ink)!important;
    background:var(--surface);border:1px solid var(--line);border-radius:12px;padding:10px 12px;cursor:pointer}
  .auth-sw span{flex:1;display:flex;flex-direction:column;gap:2px;font-size:.92rem;font-weight:600}
  .auth-sw small{font-size:.78rem;font-weight:400;color:var(--muted);line-height:1.35}
  .auth-sw input{position:absolute;opacity:0;width:1px;height:1px}
  .auth-sw i{flex:none;position:relative;width:42px;height:25px;border-radius:999px;background:var(--line);transition:background .2s}
  .auth-sw i::after{content:"";position:absolute;top:3px;left:3px;width:19px;height:19px;border-radius:50%;background:#fff;box-shadow:0 1px 3px rgba(0,0,0,.25);transition:transform .2s}
  .auth-sw input:checked+i{background:var(--band)}
  .auth-sw input:checked+i::after{transform:translateX(17px)}
  .auth-sw input:focus-visible+i{outline:2px solid var(--accent);outline-offset:2px}
  .auth-sw.row{cursor:default}
  .auth-mini{flex:none;border:0;border-radius:999px;padding:8px 14px;font:inherit;font-size:.85rem;font-weight:700;cursor:pointer;background:var(--band);color:var(--on-band)}
  .auth-mini.alt{background:none;border:1px solid var(--line);color:var(--ink)}
  .auth-mini:disabled{opacity:.5;cursor:default}
  .auth-sw .sel{user-select:all;word-break:break-all;font-family:ui-monospace,monospace;font-size:.72rem;color:var(--ink)}
  .auth-theme{display:grid;grid-template-columns:repeat(3,1fr);gap:4px;background:var(--surface);border:1px solid var(--line);border-radius:12px;padding:3px}
  .auth-theme button{border:0;background:none;border-radius:9px;padding:8px 4px;font:inherit;font-size:.86rem;font-weight:600;color:var(--muted);cursor:pointer}
  .auth-theme button[aria-pressed="true"]{background:var(--band);color:var(--on-band)}
  .auth-sec{font-size:.72rem;letter-spacing:.08em;text-transform:uppercase;color:var(--muted);font-weight:600;margin:4px 0 -4px}

  /* Profilbilder */
  .ours-av{flex:none;display:inline-grid;place-items:center;border-radius:50%;overflow:hidden;background:var(--band);color:var(--on-band);font-weight:700;line-height:1}
  .ours-av img{width:100%;height:100%;object-fit:cover;display:block}
  .pf-btn{padding:0;overflow:visible}
  #pfInit{position:absolute;inset:0;display:block;border-radius:50%;overflow:hidden}
  .pf-btn .ours-av{width:100%!important;height:100%!important;font-size:1rem!important;background:none;color:inherit;display:grid}
  .pf-photo{display:flex;align-items:center;gap:14px}
  .pf-photo .ours-av{width:72px;height:72px;font-size:1.6rem}
  .pf-photo div{display:flex;flex-direction:column;align-items:flex-start;gap:4px}
  .auth-card textarea{font:inherit;font-size:1rem;padding:10px 12px;border:1.5px solid var(--line);border-radius:10px;background:var(--surface,#fff);color:var(--ink);resize:vertical;min-height:64px;width:100%;box-sizing:border-box}

  /* Profil-Knopf und Menü */
  header{padding-right:64px!important}
  .pf-btn{position:absolute;top:14px;right:16px;z-index:31;width:40px;height:40px;border-radius:50%;cursor:pointer;
    border:1.5px solid color-mix(in srgb,var(--on-band) 40%,transparent);background:color-mix(in srgb,var(--on-band) 16%,transparent);
    color:var(--on-band);font:inherit;font-weight:700;font-size:1rem;display:grid;place-items:center}
  .pf-btn:focus-visible{outline:2px solid var(--on-band);outline-offset:2px}
  .pf-menu{position:absolute;top:60px;right:12px;z-index:32;min-width:230px;display:flex;flex-direction:column;gap:2px;padding:6px;
    background:var(--surface);color:var(--ink);border:1px solid var(--line);border-radius:14px;box-shadow:0 18px 36px -14px rgba(0,0,0,.4)}
  .pf-menu a,.pf-menu button{display:flex;align-items:center;gap:10px;width:100%;text-align:left;padding:10px 12px;border:0;border-radius:10px;background:none;
    color:inherit;font:inherit;font-weight:500;text-decoration:none;cursor:pointer}
  .pf-menu a:hover,.pf-menu button:hover{background:var(--accent-soft)}
  .pf-menu a[aria-current="page"]{background:var(--accent-soft);font-weight:600}
  .pf-menu .pg-soon{display:flex;align-items:center;gap:10px;padding:10px 12px;border-radius:10px;color:var(--muted);cursor:default;user-select:none}
  .pf-menu .pg-soon .dot{opacity:.45}
  .pf-menu .pg-soon small{margin-left:auto;font-size:.68rem;font-weight:700;letter-spacing:.04em;text-transform:uppercase;border:1px solid var(--line);border-radius:999px;padding:1px 7px}
  .pf-menu .dot{width:10px;height:10px;border-radius:50%;flex:none;box-shadow:0 0 0 1px rgba(128,128,128,.4) inset}
  .pf-menu svg{width:17px;height:17px;flex:none;opacity:.75}
  .pf-sep{height:1px;background:var(--line);margin:4px 6px}
  .pf-who{padding:6px 12px 4px;display:flex;flex-direction:column}
  .pf-who b{font-weight:600}
  .pf-who small{font-size:.75rem;color:var(--muted);overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .pf-menu button:disabled{opacity:.45;cursor:not-allowed}

  /* Freunde */
  .pf-badge{margin-left:auto;min-width:20px;height:20px;border-radius:10px;padding:0 6px;background:#d9534f;color:#fff;font-size:.72rem;font-weight:700;display:inline-grid;place-items:center}
  .pf-dot{position:absolute;top:-1px;right:-1px;width:12px;height:12px;border-radius:50%;background:#d9534f;border:2px solid var(--band)}
  .ours-mark{display:none!important}
  /* Logo: Hintergrund passt sich der Seitenfarbe an (etwas dunkler als der Kopf) */
  .ours-logo{position:absolute;left:16px;top:calc(50% - 27px + env(safe-area-inset-top,0px) / 2);z-index:31;width:40px;height:40px;border-radius:11px;overflow:hidden;padding:0;border:0;cursor:pointer;
    background:var(--logo-bg,color-mix(in srgb,var(--band) 62%,#000));
    box-shadow:0 0 0 1.5px color-mix(in srgb,var(--on-band) 26%,transparent),0 4px 10px -4px rgba(0,0,0,.4);display:block}
  .ours-logo img{width:100%;height:100%;display:block}
  .ours-logo:focus-visible{outline:2px solid var(--on-band);outline-offset:2px}
  .pf-menu.pg-menu{left:50%;right:auto;transform:translateX(-50%)}
  /* Überschrift im Kopf öffnet die Seitenliste */
  header .wordmark.pg-title{pointer-events:auto!important;cursor:pointer;-webkit-tap-highlight-color:transparent;border-radius:12px;outline-offset:4px}
  header .wordmark.pg-title::after{content:"";display:inline-block;width:.28em;height:.28em;border-right:.07em solid currentColor;border-bottom:.07em solid currentColor;transform:translateY(-.3em) rotate(45deg);margin-left:.32em;opacity:.55;transition:transform .2s}
  header .wordmark.pg-title[aria-expanded="true"]::after{transform:translateY(-.05em) rotate(225deg)}
  /* Chat-Knopf unten links, in der Farbe der Seite */
  .ours-chat{position:absolute;left:var(--chat-x,16px);bottom:calc(max(12px,env(safe-area-inset-bottom,0px)) + 22px);z-index:6;width:56px;height:56px;border-radius:50%;
    background:var(--logo-bg,var(--band));color:var(--on-band);display:grid;place-items:center;text-decoration:none;box-shadow:0 6px 16px -8px var(--shadow,rgba(0,0,0,.5)),0 0 0 1px color-mix(in srgb,var(--on-band) 14%,transparent)}
  .ours-chat svg{width:26px;height:26px}
  .ours-chat:active{transform:scale(.94)}
  .ours-chat .cb{position:absolute;top:-2px;right:-2px;min-width:20px;height:20px;border-radius:999px;background:#e8a33d;color:#2b1e21;font-size:.72rem;font-weight:700;display:grid;place-items:center;padding:0 5px;border:2px solid var(--bg)}
  .ours-chat .cb[hidden]{display:none}
  body.has-chat .scroll{padding-bottom:84px!important}
  .pf-menu.pg-menu .pf-who{flex-direction:row;align-items:center;justify-content:flex-start;gap:10px;text-align:left;padding:8px 10px 6px}
  .pf-menu.pg-menu .pf-logo{margin:0;background:var(--logo-bg,color-mix(in srgb,var(--band) 62%,#000))}
  .pf-menu.pg-menu .pf-brand{margin:0}
  header{padding-left:64px!important}
  .pf-menu .pf-logo{width:34px;height:34px;border-radius:9px;margin:0 auto 4px;display:block}
  #pfBig{display:flex;justify-content:center;margin-bottom:4px}
  .pf-brand{font-family:var(--display);font-size:1.15rem;line-height:1;letter-spacing:.02em;color:var(--accent);margin-bottom:4px}
  .fr-code{font-family:ui-monospace,Menlo,Consolas,monospace;font-size:1.5rem;font-weight:700;letter-spacing:.18em;text-align:center;padding:10px;border-radius:12px;
    background:var(--surface);border:1.5px dashed var(--line);color:var(--ink)}
  .auth-people .rm.yes{background:var(--band);color:var(--on-band);border-color:var(--band);font-weight:600}
  .auth-people .rm.done{opacity:.6;cursor:default}

  /* Seite ohne Bereich */
  .auth-setup{position:absolute;left:0;right:0;bottom:0;z-index:20;background:var(--bg);overflow-y:auto;padding:18px 22px 22px;display:flex;flex-direction:column;align-items:stretch}
  .auth-setup .box{margin:auto 0;display:flex;flex-direction:column;gap:12px;max-width:420px;align-self:center;width:100%;color:var(--ink)}
  .auth-setup h3{margin:0;font-family:var(--display);font-weight:400;font-size:1.6rem;line-height:1.15}

  /* ---------- Leiste unten wie bei Instagram/YouTube ---------- */
  body.ours-tabbed{--tab-h:calc(50px + env(safe-area-inset-bottom,0px))}
  .ours-tabs{position:fixed;left:0;right:0;bottom:0;z-index:45;height:var(--tab-h);box-sizing:border-box;display:grid;grid-template-columns:repeat(2,minmax(0,1fr)) 60px repeat(3,minmax(0,1fr));max-width:720px;margin:0 auto;
    padding:0 max(4px,env(safe-area-inset-right,0px)) env(safe-area-inset-bottom,0px) max(4px,env(safe-area-inset-left,0px));
    background:color-mix(in srgb,var(--bg) 84%,transparent);-webkit-backdrop-filter:saturate(180%) blur(20px);backdrop-filter:saturate(180%) blur(20px);
    border-top:.5px solid var(--sep,var(--line))}
  .ours-native .ours-tabs{background:var(--bg)}
  .ours-tab{position:relative;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:1px;min-width:0;border:0;background:none;padding:2px 0 0;margin:0;
    font:inherit;color:var(--muted);text-decoration:none;cursor:pointer;-webkit-user-select:none;user-select:none;-webkit-touch-callout:none}
  .ours-tab>svg,.ours-tab .tab-av svg{width:26px;height:26px;display:block}
  .ours-tab>span:not(.cb):not(.tab-av){font-size:.64rem;font-weight:600;letter-spacing:.01em;line-height:1.2}
  .ours-tab[aria-current="page"],.ours-tab[aria-expanded="true"],.tab-me[data-open]{color:var(--ink)}
  .ours-tab .cb{position:absolute;top:3px;left:calc(50% + 5px);min-width:17px;height:17px;padding:0 5px;box-sizing:border-box;border-radius:999px;background:var(--red,#cf4b42);color:#fff;
    font-size:.66rem;font-weight:700;display:grid;place-items:center;box-shadow:0 0 0 2px var(--bg)}
  .ours-tab .cb[hidden]{display:none}
  .ours-tabs .pf-btn{position:relative;top:auto;right:auto;z-index:auto;width:27px;height:27px;border:0;background:none;color:inherit;box-shadow:0 0 0 1.5px transparent;transition:box-shadow .2s}
  .ours-tabs .pf-btn .ours-av{background:var(--band);color:var(--on-band)}
  .tab-me[data-open] .pf-btn{box-shadow:0 0 0 1.5px var(--bg),0 0 0 3px var(--ink)}
  .ours-tabs .pf-dot{top:-2px;right:-3px;width:11px;height:11px;background:var(--red,#cf4b42);border:2px solid var(--bg)}
  .ours-tabs .pf-btn:focus-visible{outline:2px solid var(--accent);outline-offset:3px}
  /* Bögen über der Leiste: Seiten und Profil */
  .ours-sheet{position:fixed!important;top:auto!important;left:max(8px,env(safe-area-inset-left,0px))!important;right:max(8px,env(safe-area-inset-right,0px))!important;transform:none!important;
    bottom:calc(var(--tab-h) + 8px)!important;z-index:44!important;max-width:480px;min-width:0!important;margin:0 auto;box-sizing:border-box;max-height:calc(100dvh - var(--tab-h) - 90px);overflow-y:auto;
    background:var(--surface)!important;color:var(--ink);border:0!important;border-radius:22px!important;padding:10px!important;
    box-shadow:0 0 0 100vmax rgba(0,0,0,.3),0 18px 40px -16px rgba(0,0,0,.5)!important;animation:ours-pop .42s var(--hig-spring) backwards}
  .ours-sheet[hidden]{display:none!important}
  @keyframes ours-pop{from{opacity:0;translate:0 18px;scale:.98}}
  .sheet-t{margin:6px 10px 12px;font-family:var(--display);font-weight:700;font-size:1.05rem;letter-spacing:-.01em}
  .pg-grid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:14px 4px;padding:0 2px 8px}
  .pg-tile{position:relative;display:flex;flex-direction:column;align-items:center;gap:6px;min-width:0;text-decoration:none;color:var(--ink);padding:2px 0}
  .pg-ic{width:58px;height:58px;border-radius:16px;display:grid;place-items:center;font-size:1.65rem;background:var(--c);
    box-shadow:inset 0 0 0 .5px rgba(255,255,255,.2),0 6px 14px -8px rgba(0,0,0,.55)}
  .pg-tile b{font-size:.74rem;font-weight:600;max-width:100%;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
  .pg-tile[aria-current="page"] .pg-ic{box-shadow:0 0 0 2.5px var(--surface),0 0 0 5px var(--ink)}
  .pg-tile.soon{opacity:.55;cursor:default}
  .pg-tile small{position:absolute;top:-4px;right:calc(50% - 36px);font-size:.56rem;font-weight:800;letter-spacing:.04em;text-transform:uppercase;background:var(--ink);color:var(--surface);border-radius:999px;padding:2px 6px}
  .pf-menu.ours-sheet{display:flex;flex-direction:column}
  .pf-menu.ours-sheet a,.pf-menu.ours-sheet button{padding:12px}
  .pf-menu.ours-sheet .pf-who{flex-direction:row;align-items:center;gap:12px;padding:6px 10px 8px}
  .pf-menu.ours-sheet #pfBig{margin:0}
  .pf-menu.ours-sheet .pf-who b{font-size:1.05rem}
  .pf-menu.ours-sheet .pf-who>span+b{margin-top:0}
  /* Inhalt endet über der Leiste */
  body.ours-tabbed .wrap{height:calc(100dvh - var(--tab-h))!important;max-height:calc(100dvh - var(--tab-h))!important;min-height:0!important}
  body.ours-tabbed #chatBtn,body.ours-tabbed .ours-logo{display:none!important}
  /* schwebende Knöpfe: der Abstand zum unteren Rand übernimmt jetzt die Leiste */
  :root:not([data-hig-page="rezepte"]) body.ours-tabbed :is(.fab,.g-fab,.fab-menu,.todaypill,.rest-bar,.sp-card){translate:0 calc(max(12px,env(safe-area-inset-bottom,0px)) - 6px)}
  body.ours-tabbed .toast{bottom:calc(var(--tab-h) + 14px)!important}
  /* Kopf schlicht wie bei Instagram: Seitenfarbe raus, Titel groß und links */
  body.ours-tabbed :is(header,#head){background:var(--bg)!important;color:var(--ink)!important;--on-band:var(--ink);--on-band-muted:var(--muted);box-shadow:none!important;
    padding:calc(6px + env(safe-area-inset-top,0px)) var(--hdr-x,16px) 4px!important;display:flex!important;flex-direction:column!important;align-items:flex-start!important;justify-content:flex-end!important;text-align:left!important;min-height:0!important}
  body.ours-tabbed :is(header,#head)::after,body.ours-tabbed :is(header,#head)::before{display:none!important}
  body.ours-tabbed :is(header,#head) .wordmark{font-family:var(--display)!important;font-size:1.9rem!important;font-weight:800!important;letter-spacing:-.03em!important;line-height:1.2!important;
    color:var(--ink)!important;text-shadow:none!important;margin:0!important;opacity:1!important;pointer-events:auto!important}
  body.ours-tabbed :is(header,#head) .wordmark.pg-title::after{width:.24em;height:.24em;margin-left:.3em;opacity:.45}
  `;
  const IC = {
    people:'<svg viewBox="0 0 24 24"><circle cx="9" cy="8" r="3.2" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M3.5 19c.6-3.2 2.8-5 5.5-5s4.9 1.8 5.5 5M16.5 6.2a2.8 2.8 0 0 1 0 5.4M17 14.3c2 .5 3.2 2 3.5 4.7" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>',
    user:'<svg viewBox="0 0 24 24"><circle cx="12" cy="8" r="3.6" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M5 20c.8-3.8 3.6-6 7-6s6.2 2.2 7 6" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>',
    gear:'<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="3" fill="none" stroke="currentColor" stroke-width="1.8"/><path d="M12 3v2.5M12 18.5V21M3 12h2.5M18.5 12H21M5.6 5.6l1.8 1.8M16.6 16.6l1.8 1.8M5.6 18.4l1.8-1.8M16.6 7.4l1.8-1.8" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/></svg>',
    heart:'<svg viewBox="0 0 24 24"><path d="M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/></svg>',
    chat:'<svg viewBox="0 0 24 24"><path d="M4 5.5A2.5 2.5 0 0 1 6.5 3h11A2.5 2.5 0 0 1 20 5.5v8a2.5 2.5 0 0 1-2.5 2.5H10l-4.5 4v-4h0A1.5 1.5 0 0 1 4 14.5z" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/></svg>',
    out:'<svg viewBox="0 0 24 24"><path d="M14 4h4a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2h-4M10 16l4-4-4-4M14 12H4" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>',
  };
  const ERR = {
    "auth/invalid-email":"Die E-Mail-Adresse sieht nicht richtig aus.",
    "auth/user-not-found":"E-Mail oder Passwort stimmt nicht.",
    "auth/wrong-password":"E-Mail oder Passwort stimmt nicht.",
    "auth/invalid-credential":"E-Mail oder Passwort stimmt nicht.",
    "auth/invalid-login-credentials":"E-Mail oder Passwort stimmt nicht.",
    "auth/email-already-in-use":"Mit dieser E-Mail gibt es schon ein Konto. Melde dich an.",
    "auth/weak-password":"Das Passwort ist zu kurz.",
    "auth/too-many-requests":"Zu viele Versuche. Warte ein paar Minuten und versuch es dann noch einmal.",
    "auth/network-request-failed":"Keine Verbindung. Prüf dein Internet.",
    "auth/operation-not-allowed":"Diese Anmeldeart ist in Firebase noch nicht eingeschaltet.",
    "auth/unauthorized-domain":"Diese Seite ist in Firebase noch nicht als erlaubte Domain eingetragen (Authentication → Einstellungen → Autorisierte Domains).",
    "auth/account-exists-with-different-credential":"Mit dieser E-Mail gibt es schon ein Konto mit Passwort. Melde dich mit E-Mail und Passwort an.",
    "auth/popup-blocked":"Das Anmeldefenster wurde blockiert. Erlaube Pop-ups für diese Seite und versuch es noch einmal.",
  };
  const errText = e => ERR[e && e.code] || "Das hat nicht geklappt. Versuch es noch einmal.";
  const rand = n => { const a="ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789";
    return [...crypto.getRandomValues(new Uint8Array(n))].map(x=>a[x%a.length]).join(""); };
  const esc = t => String(t??"").replace(/[&<>"]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;"}[c]));
  const parseJoin = () => { const m=location.hash.match(/^#join-([A-Za-z0-9]{12,40})-([A-Za-z0-9]{12,40})$/); return m?{sid:m[1],code:m[2]}:null; };
  const clearHash = () => history.replaceState(history.state,"",location.pathname);
  const initial = n => (String(n||"?").trim()[0]||"?").toUpperCase();
  // Öffentliches Profil (Name, Bild, Über mich) unter pub/<uid>; Bilder werden nachgeladen und überall ausgetauscht
  const pubCache = new Map(), pubWait = new Set();
  let pubDb = null;
  function loadPub(uid){
    if(!uid || !pubDb || pubCache.has(uid) || pubWait.has(uid)) return;
    pubWait.add(uid);
    pubDb.ref("pub/"+uid).once("value").then(s=>{ pubCache.set(uid,s.val()||{}); paintAv(uid); document.dispatchEvent(new CustomEvent("ours-pub",{detail:uid})); })
      .catch(()=>pubCache.set(uid,{})).finally(()=>pubWait.delete(uid));
  }
  const okPhoto = p => typeof p==="string" && /^data:image\/(jpeg|png|webp);base64,/.test(p);
  function avInner(uid,name){ const p=pubCache.get(uid), ph=p&&okPhoto(p.photo)?p.photo:null;
    return ph?`<img src="${ph}" alt="">`:esc(initial((p&&p.name)||name)); }
  function avatar(uid,name,size,extra){ loadPub(uid); const z=size||32;
    return `<span class="ours-av${extra?" "+extra:""}" data-av="${esc(uid||"")}" data-avname="${esc(name||"")}" style="width:${z}px;height:${z}px;font-size:${Math.round(z*.42)}px">${avInner(uid,name)}</span>`; }
  function paintAv(uid){ document.querySelectorAll(`[data-av="${uid}"]`).forEach(el=>{ el.innerHTML=avInner(uid,el.dataset.avname); }); }
  const GOOGLE = '<svg viewBox="0 0 48 48" aria-hidden="true" width="18" height="18"><path fill="#EA4335" d="M24 9.5c3.5 0 6.6 1.2 9 3.5l6.7-6.7C35.6 2.4 30.2 0 24 0 14.6 0 6.6 5.4 2.7 13.3l7.8 6C12.4 13.7 17.7 9.5 24 9.5z"/><path fill="#4285F4" d="M46.5 24.5c0-1.6-.1-3.1-.4-4.5H24v9h12.7c-.6 3-2.3 5.5-4.8 7.2l7.6 5.9c4.4-4.1 7-10.1 7-17.6z"/><path fill="#FBBC05" d="M10.5 28.7c-.5-1.4-.8-3-.8-4.7s.3-3.2.8-4.7l-7.8-6C1 16.6 0 20.2 0 24s1 7.4 2.7 10.7l7.8-6z"/><path fill="#34A853" d="M24 48c6.5 0 11.9-2.1 15.9-5.8l-7.6-5.9c-2.1 1.4-4.9 2.3-8.3 2.3-6.3 0-11.6-4.2-13.5-9.9l-7.8 6C6.6 42.6 14.6 48 24 48z"/></svg>';

  // Versionsprüfung: Hat der Browser eine alte Seite aus dem Zwischenspeicher geholt, einmal neu laden
  const APP_VERSION="2026-12-16-215631";
  function checkVersion(){
    try{ fetch("version.json?t="+Date.now(),{cache:"no-store"}).then(r=>r.ok?r.json():null).then(v=>{
      if(!v || !v.v || v.v===APP_VERSION) return;
      const k="ours.reload."+v.v; try{ if(sessionStorage.getItem(k)) return; sessionStorage.setItem(k,"1"); }catch(e){}
      (async()=>{ try{ if(window.caches){ const c=await caches.open(window.OURS_STANDALONE?(window.OURS_STANDALONE.cache||"fin-v1"):"ours-v14"), here=location.pathname.split("/").pop()||"index.html";
          await Promise.all((window.OURS_STANDALONE?[location.pathname.split("/").pop()||"index.html"]:["home.html","rezepte.html","haushalt.html","budget.html","gym.html","kalender.html","reise.html","feed.html"]).map(f=>
            fetch(f+"?v="+v.v,{cache:"no-store"}).then(r=>{ if(r.ok) return c.put(new URL(f,location.href).href,r); }).catch(()=>{}))); } }catch(e){}
        location.reload(); })();
    }).catch(()=>{}); }catch(e){}
  }
  checkVersion();
  addEventListener("pageshow",e=>{ if(e.persisted) checkVersion(); });
  // Was beim Zusammenlegen und Austreten mitgenommen wird
  const DATA = {
    dates:   {keys:["ideas"], word:["Idee","Ideen"]},
    recipes: {keys:["recipes"], word:["Rezept","Rezepte"]},
    chores:  {keys:["chores","rooms","choreLog"], word:["Aufgabe","Aufgaben"]},
    budget:  {keys:["recurring","expenses","cats"], word:["Eintrag","Einträge"]},
    gym:     {keys:["exercises","templates","workouts","sessions","bw","week","log"], word:["Übung","Übungen"]},
    calendar:{keys:["events"], word:["Termin","Termine"]},
    trips:   {keys:["trips"], word:["Reise","Reisen"]},
  };
  function newToggle(open){ const m=document.getElementById("newMenu"), b=document.getElementById("newAllBtn"); if(!m) return; m.hidden=!open; if(b) b.setAttribute("aria-expanded",open); }
  function pgToggle(open){ const m=document.getElementById("pgMenu"); if(!m) return; m.hidden=!open;
    ["pgBtn"].map(id=>document.getElementById(id)).concat([document.querySelector("header .wordmark.pg-title")]).forEach(b=>b&&b.setAttribute("aria-expanded",open)); }
  // Schalter in den Einstellungen, getrennt pro Seite (standardmäßig aus):
  // Rezepte → Kalorien & Nährwerte, Gym → Essen-Tagebuch
  const KC_KEY={recipes:"kcalRecipes",gym:"kcalGym"}, kcalOn={recipes:false,gym:false};
  try{ Object.keys(KC_KEY).forEach(t=>kcalOn[t]=localStorage.getItem("ours.kcal."+t)==="1"); }catch(e){}
  function applyKcal(t,on){ on=!!on; if(on===kcalOn[t]) return; kcalOn[t]=on; try{ localStorage.setItem("ours.kcal."+t,on?"1":"0"); }catch(e){}
    document.dispatchEvent(new CustomEvent("ours-kcal",{detail:{type:t,on}})); }
  window.Auth = {
    kcalFor(t){ return !!kcalOn[t]; },
    setKcal(t,on){ applyKcal(t,on); try{ const u=firebase.auth().currentUser; if(u&&KC_KEY[t]) firebase.database().ref(`users/${u.uid}/settings/${KC_KEY[t]}`).set(!!on).catch(()=>{}); }catch(e){} },
    pageSettings:[],   // weitere Schalter, die eine Seite in den Einstellungen zeigen will
    avatar, pub:uid=>{ loadPub(uid); return pubCache.get(uid)||null; },
    refreshPub(uid){ pubCache.delete(uid); loadPub(uid); },
    editProfile(){ if(window.Auth._profileView) window.Auth._profileView(); },
    openFriend(uid){ if(window.Auth._friendProfile) window.Auth._friendProfile(uid); },
    start(config, type, cb){
    const PAGE = PAGES.find(p=>p.type===type);
    const st=document.createElement("style"); st.textContent=CSS; document.head.appendChild(st); if(window.OursDesign) OursDesign.attach();
    // Name der App oben in jeder Seite
    const hd=document.querySelector("header");
    if(hd && !document.getElementById("oursTabs")){
      // Navigation unten: Home · Feed · Neu · Seiten · Du
      document.body.classList.add("ours-tabbed");
      const tabOn=type==="home"?"home":type==="feed"?"feed":type==="chat"?"chat":"all";
      const cur=t=>t===tabOn?' aria-current="page"':"";
      // Seiten können eigene Reiter haben (window.OursTabs = {items:[{id,label,ic}], current}); in der Mitte immer „Seiten“
      const PT=window.OursTabs&&Array.isArray(window.OursTabs.items)&&window.OursTabs.items.length?window.OursTabs:null;
      const ptab=(it,on)=>`<button type="button" class="ours-tab" data-ptab="${it.id}"${on?' aria-current="page"':""}>${(TAB_IC[it.ic]||TAB_IC.all)(on)}<span>${esc(it.label)}</span></button>`;
      const pgCenter=`<button type="button" class="ours-tab ours-plus pg-center" id="pgBtn" data-tab="all" aria-haspopup="true" aria-expanded="false" aria-controls="pgMenu" aria-label="Seiten"><span class="plus-c" aria-hidden="true">${TAB_IC.all(true)}</span></button>`;
      if(PT){ const cu=PT.current||PT.items[0].id, its=PT.items.slice(0,4);
        document.body.insertAdjacentHTML("beforeend",`<nav class="ours-tabs page-tabs" id="oursTabs" aria-label="Navigation">${its.slice(0,2).map(it=>ptab(it,it.id===cu)).join("")}${window.OURS_STANDALONE?pgCenter.replace('id="pgBtn"','id="pgBtn" hidden'):pgCenter}${its.slice(2).map(it=>ptab(it,it.id===cu)).join("")}</nav>`); }
      else document.body.insertAdjacentHTML("beforeend",`<nav class="ours-tabs" id="oursTabs" aria-label="Navigation">
          <a href="home.html" class="ours-tab" data-tab="home"${cur("home")}>${TAB_IC.home(tabOn==="home")}<span>Home</span></a>
          <a href="feed.html" class="ours-tab" data-tab="feed"${cur("feed")}>${TAB_IC.feed(tabOn==="feed")}<span>Feed</span></a>
          <button type="button" class="ours-tab ours-plus" id="newAllBtn" data-tab="new" aria-haspopup="true" aria-expanded="false" aria-controls="newMenu" aria-label="Neu erstellen"><span class="plus-c" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg></span></button>
          <button type="button" class="ours-tab" id="pgBtn" data-tab="all"${cur("all")} aria-haspopup="true" aria-expanded="false" aria-controls="pgMenu">${TAB_IC.all(tabOn==="all")}<span>Seiten</span></button>
          <div class="ours-tab tab-me" id="tabMe" data-tab="me"><span class="tab-av" aria-hidden="true">${TAB_IC.me}</span><span>Du</span></div>
        </nav>`);
      document.body.insertAdjacentHTML("beforeend",`        <nav class="ours-sheet pg-menu" id="newMenu" hidden aria-label="Neu erstellen">
          <p class="sheet-t">Neu</p>
          <div class="pg-grid">${NEW.map(n=>`<a href="${n.href}" class="pg-tile" style="--c:${n.color}"><span class="pg-ic" aria-hidden="true">${n.ic}</span><b>${n.label}</b></a>`).join("")}</div>
        </nav>
        <nav class="ours-sheet pg-menu" id="pgMenu" hidden aria-label="Alle Seiten">
          ${PT?`<div class="pg-grid pg-quick">${[["home.html","Home","home","#2f72c4"],["feed.html","Feed","feed","#c25a86"]].map(([h,l,ic,c])=>`<a href="${h}" class="pg-tile" style="--c:${c}"><span class="pg-ic" aria-hidden="true">${TAB_IC[ic](false)}</span><b>${l}</b></a>`).join("")}</div>`:""}
          <p class="sheet-t">Alle Seiten</p>
          <div class="pg-grid">
          ${GRID.map(p=>`<a href="${p.file}" class="pg-tile" data-page="${p.type}" style="--c:${p.color}"${p.type===type?' aria-current="page"':""}><span class="pg-ic" aria-hidden="true">${p.ic}</span><b>${p.label}</b></a>`).join("")}
          ${SOON.map(p=>`<span class="pg-tile soon" aria-disabled="true" title="Kommt bald" style="--c:${p.color}"><span class="pg-ic" aria-hidden="true">${p.ic||"✨"}</span><b>${p.label}</b><small>bald</small></span>`).join("")}
          </div>
        </nav>`);
      const pgBtn=document.getElementById("pgBtn"), pgMenu=document.getElementById("pgMenu");
      pgBtn.addEventListener("click",e=>{ e.stopPropagation(); if(window.Auth._closePf) window.Auth._closePf(); newToggle(false); pgToggle(pgMenu.hidden); });
      // „+“: alles neu anlegen, egal auf welcher Seite
      const newBtn=document.getElementById("newAllBtn"), newMenu=document.getElementById("newMenu");
      if(newBtn) newBtn.addEventListener("click",e=>{ e.stopPropagation(); if(window.Auth._closePf) window.Auth._closePf(); pgToggle(false); newToggle(newMenu.hidden); });
      document.addEventListener("click",e=>{ if(!newMenu.hidden && !newMenu.contains(e.target)) newToggle(false); });
      document.addEventListener("keydown",e=>{ if(e.key==="Escape") newToggle(false); });
      newMenu.addEventListener("click",e=>{ if(e.target.closest("a")) newToggle(false); });
      const wm=hd.querySelector(".wordmark");
      if(wm){ wm.classList.add("pg-title"); wm.setAttribute("role","button"); wm.setAttribute("tabindex","0"); wm.removeAttribute("aria-hidden"); wm.setAttribute("aria-haspopup","true"); wm.setAttribute("aria-expanded","false"); wm.setAttribute("aria-controls","pgMenu"); wm.setAttribute("aria-label",(PAGE?PAGE.label:"Seite")+" – Seiten anzeigen");
        const tgl=e=>{ e.preventDefault(); e.stopPropagation(); if(window.Auth._closePf) window.Auth._closePf(); pgToggle(pgMenu.hidden); };
        wm.addEventListener("click",tgl); wm.addEventListener("keydown",e=>{ if(e.key==="Enter"||e.key===" ") tgl(e); }); }
      document.addEventListener("click",e=>{ if(!pgMenu.hidden && !pgMenu.contains(e.target)) pgToggle(false); });
      document.addEventListener("keydown",e=>{ if(e.key==="Escape") pgToggle(false); });
      pgMenu.addEventListener("click",e=>{ if(e.target.closest("a")) pgToggle(false); });
      // Titel im Kopf bündig mit dem Inhalt
      const wrap=document.querySelector(".wrap");
      const placeHead=()=>{ const px=wrap?parseFloat(getComputedStyle(wrap).paddingLeft)||0:0; hd.style.setProperty("--hdr-x",Math.max(16,px)+"px"); };
      placeHead(); addEventListener("resize",placeHead);
      document.getElementById("oursTabs").addEventListener("click",e=>{ if(e.target.closest(".ours-tab")&&window.OursHaptic) OursHaptic(); });
      // eigene Reiter der Seite: umschalten und der Seite Bescheid geben (Ereignis „ours-tab“, detail = id)
      if(PT){ const nav=document.getElementById("oursTabs");
        window.Auth.setTab=id=>{ nav.querySelectorAll("[data-ptab]").forEach(b=>{ const on=b.dataset.ptab===id, it=PT.items.find(x=>x.id===b.dataset.ptab);
          if(on) b.setAttribute("aria-current","page"); else b.removeAttribute("aria-current"); b.querySelector("svg").outerHTML=(TAB_IC[it.ic]||TAB_IC.all)(on); b.classList.toggle("tab-mini",on); }); };
        nav.addEventListener("click",e=>{ const b=e.target.closest("[data-ptab]"); if(!b||document.body.classList.contains("tabs-min")) return; pgToggle(false);
          window.Auth.setTab(b.dataset.ptab); dispatchEvent(new CustomEvent("ours-tab",{detail:b.dataset.ptab})); }); }
      // Leiste schrumpft beim Runterscrollen, kommt beim Hochscrollen, oben am Anfang oder beim Antippen zurück
      (()=>{ const tabs=document.getElementById("oursTabs"), mini=tabs.querySelector('.ours-tab[aria-current="page"]')||pgBtn; mini.classList.add("tab-mini");
        const pos=new WeakMap(); let acc=0;
        const setMin=m=>{ const b=document.body; if(b.classList.contains("tabs-min")===m) return;
          if(m&&(!pgMenu.hidden||!newMenu.hidden||document.querySelector(".tab-me[data-open]"))) return; b.classList.toggle("tabs-min",m); };
        document.addEventListener("scroll",e=>{ const el=e.target===document?document.scrollingElement:e.target; if(!el||!el.closest||el.closest(".ours-sheet,.modal,.sheet,dialog,.auth-screen")) return;
          if(el.scrollHeight-el.clientHeight<120) return;   // kaum Inhalt zum Scrollen
          const y=el.scrollTop, prev=pos.has(el)?pos.get(el):y, d=y-prev, max=el.scrollHeight-el.clientHeight; pos.set(el,y);
          if(y<10){ acc=0; return setMin(false); }
          // Zurückfedern am unteren Ende (über das Ende hinaus gezogen) zählt nicht als Hochscrollen
          if(d<0&&prev>=max-2){ acc=0; return; }
          if(d&&(d>0)!==(acc>0)) acc=0; acc+=d;
          if(acc>28) setMin(true); else if(acc<-28) setMin(false); },{capture:true,passive:true});
        tabs.addEventListener("click",e=>{ if(document.body.classList.contains("tabs-min")&&e.target.closest(".tab-mini")){ e.preventDefault(); e.stopPropagation(); setMin(false); if(window.OursHaptic) OursHaptic(); } },true);
        addEventListener("pageshow",()=>setMin(false)); })();
      // Zurück-Geste: Seite kommt aus dem Zwischenspeicher, Menüs dann zu
      addEventListener("pageshow",()=>{ pgToggle(false); newToggle(false); if(window.Auth._closePf) window.Auth._closePf(); });
    }
    let auth, db;
    try{ if(!firebase.apps.length) firebase.initializeApp(config); auth=firebase.auth(); db=firebase.database(); }
    catch(e){ cb(null); return; }
    let user=null, profile={}, sid=null, started=false, setupEl=null;
    const pubSet=v=>{ pubCache.set(user.uid,{...(pubCache.get(user.uid)||{}),...v}); paintAv(user.uid); document.dispatchEvent(new CustomEvent("ours-pub",{detail:user.uid})); };

    /* ---------- Fenster (Anmelden und Pop-ups) ---------- */
    let screen=null;
    let bootT=null;
    function show(title,sub,html,dim){ if(bootT){ clearTimeout(bootT); bootT=null; }
      if(!screen){ screen=document.createElement("div"); screen.className="auth-screen"; document.body.appendChild(screen);
        screen.addEventListener("click",e=>{ if(e.target===screen && screen.classList.contains("dim")){ friendsOpen=false; frConfirm=null; fpUid=null; hide(); } }); }
      screen.classList.toggle("dim",!!dim);
      screen.innerHTML=`<div class="auth-card" role="dialog" aria-modal="true" aria-label="${esc(title)}"><div class="auth-head"><h2>${esc(title)}</h2>${sub?`<p>${esc(sub)}</p>`:""}</div><div class="auth-body">${html}</div></div>`;
      screen.hidden=false; return screen;
    }
    function hide(){ if(bootT){ clearTimeout(bootT); bootT=null; } if(screen) screen.hidden=true; }
    const $a = s => screen.querySelector(s);
    function msg(t,err,root){ const m=(root||screen).querySelector("#authMsg"); if(!m) return; m.textContent=t||""; m.hidden=!t; m.classList.toggle("err",!!err); }
    document.addEventListener("keydown",e=>{ if(e.key==="Escape" && screen && !screen.hidden && screen.classList.contains("dim")) hide(); });

    /* ---------- Anmelden / Konto erstellen ---------- */
    function loginView(mode){
      const reg=mode==="register", join=parseJoin();
      show("Ours",
        join?`Du wurdest zu ${PAGE.label} eingeladen. Melde dich an oder erstell ein Konto.`:/^#friend-/.test(location.hash)?"Du wurdest als Freund eingeladen. Melde dich an oder erstell ein Konto.":reg?"Neues Konto erstellen.":"Bitte melde dich an.",
        `<div class="auth-tabs" role="group"><button type="button" data-mode="login" aria-pressed="${!reg}">Anmelden</button><button type="button" data-mode="register" aria-pressed="${reg}">Konto erstellen</button></div>
        <form id="authForm" style="display:flex;flex-direction:column;gap:12px" novalidate>
          ${reg?`<label>Dein Name<input type="text" id="authName" autocomplete="given-name" maxlength="30" placeholder="So sehen dich die anderen"></label>`:""}
          <label>E-Mail<input type="email" id="authMail" autocomplete="email"></label>
          <label>Passwort<input type="password" id="authPw" autocomplete="${reg?"new-password":"current-password"}"></label>
          ${reg?`<label>Passwort wiederholen<input type="password" id="authPw2" autocomplete="new-password"></label>
            <p class="auth-note">Mindestens 10 Zeichen. Am besten ein Passwort, das du nirgends sonst benutzt.</p>`:""}
          <p class="auth-msg" id="authMsg" hidden></p>
          <button class="auth-btn" type="submit" id="authGo">${reg?"Konto erstellen":"Anmelden"}</button>
        </form>
        ${reg?"":`<button class="auth-link" type="button" id="authForgot">Passwort vergessen?</button>`}
        <div class="auth-or"><span>oder</span></div>
        <button class="auth-btn alt auth-google" type="button" id="authGoogle">${GOOGLE}Mit Google ${reg?"registrieren":"anmelden"}</button>`);
      screen.querySelectorAll("[data-mode]").forEach(b=>b.onclick=()=>loginView(b.dataset.mode));
      // in der iPhone-App nicht automatisch fokussieren (sonst verrutschen die Felder unter der Tastatur)
      if(!window.Capacitor) (reg?$a("#authName"):$a("#authMail")).focus();
      // Eingabetaste springt zum nächsten Feld
      const flds=[...screen.querySelectorAll("#authForm input")]; flds.forEach((el,i)=>{ el.setAttribute("enterkeyhint",i<flds.length-1?"next":"go");
        el.addEventListener("keydown",ev=>{ if(ev.key==="Enter"&&i<flds.length-1){ ev.preventDefault(); flds[i+1].focus(); } }); });
      $a("#authForm").onsubmit=async e=>{
        e.preventDefault();
        const mail=$a("#authMail").value.trim(), pw=$a("#authPw").value;
        if(!mail || !pw) return msg("Gib E-Mail und Passwort ein.",true);
        if(reg){
          if(pw.length<10) return msg("Das Passwort braucht mindestens 10 Zeichen.",true);
          if(pw!==$a("#authPw2").value) return msg("Die beiden Passwörter sind nicht gleich.",true);
          try{ sessionStorage.setItem("auth.newName",$a("#authName").value.trim().slice(0,30)); }catch(err){}
        }
        $a("#authGo").disabled=true; msg("");
        try{ reg ? await auth.createUserWithEmailAndPassword(mail,pw) : await auth.signInWithEmailAndPassword(mail,pw); }
        catch(err){ msg(errText(err),true); $a("#authGo").disabled=false; }
      };
      $a("#authGoogle").onclick=async()=>{
        msg(""); const prov=new firebase.auth.GoogleAuthProvider(); prov.setCustomParameters({prompt:"select_account"});
        try{ await auth.signInWithPopup(prov); }
        catch(err){
          if(err && (err.code==="auth/popup-closed-by-user"||err.code==="auth/cancelled-popup-request")) return;
          if(err && err.code==="auth/popup-blocked"){ try{ await auth.signInWithRedirect(prov); return; }catch(e){} }
          msg(errText(err),true);
        }
      };
      const f=$a("#authForgot");
      if(f) f.onclick=async()=>{
        const mail=$a("#authMail").value.trim();
        if(!mail) return msg("Trag oben deine E-Mail ein, dann schicken wir dir einen Link zum Zurücksetzen.",true);
        try{ await auth.sendPasswordResetEmail(mail); msg("Wenn es ein Konto mit dieser E-Mail gibt, ist eine Mail zum Zurücksetzen unterwegs. Schau auch im Spam nach."); }
        catch(err){ msg(errText(err),true); }
      };
    }

    /* ---------- Profil-Knopf mit Menü ---------- */
    function installMenu(){
      const head=document.querySelector("header"); if(!head || document.getElementById("pfBtn")) { updateMenu(); return; }
      head.insertAdjacentHTML("beforeend",`<button class="pf-btn" type="button" id="pfBtn" aria-haspopup="true" aria-expanded="false" aria-controls="pfMenu" aria-label="Profil und Seiten"><span id="pfInit"></span><span class="pf-dot" id="pfDot" hidden></span></button>
        <nav class="pf-menu" id="pfMenu" hidden aria-label="Profil und Seiten">
          <div class="pf-who"><span id="pfBig"></span><b id="pfName"></b><small id="pfMail"></small></div>
          <div class="pf-sep"></div>
          <button type="button" data-pf="people">${IC.people}Personen bei ${esc(PAGE.label)}</button>
          <button type="button" data-pf="friends">${IC.heart}Freunde<span class="pf-badge" id="pfFriendBadge" hidden></span></button>
          <button type="button" data-pf="profile">${IC.user}Mein Profil</button>
          <button type="button" data-pf="settings">${IC.gear}Einstellungen</button>
          <button type="button" data-pf="logout">${IC.out}Abmelden</button>
        </nav>`);
      const btn=document.getElementById("pfBtn"), menu=document.getElementById("pfMenu");
      // mit Leiste unten: Profilbild sitzt im Tab „Du“, das Menü kommt als Bogen von unten
      const me=document.getElementById("tabMe");
      if(me){ const av=me.querySelector(".tab-av"); av.replaceWith(btn); menu.classList.add("ours-sheet"); document.body.appendChild(menu);
        me.addEventListener("click",e=>{ if(e.target.closest("#pfBtn")) return; e.stopPropagation(); btn.click(); }); }
      const toggle=open=>{ menu.hidden=!open; btn.setAttribute("aria-expanded",open); if(me) me.toggleAttribute("data-open",!!open); };
      btn.onclick=e=>{ e.stopPropagation(); pgToggle(false); toggle(false); pageProfile(); };
      window.Auth._closePf=()=>toggle(false);
      document.addEventListener("click",e=>{ if(!menu.hidden && !menu.contains(e.target)) toggle(false); });
      document.addEventListener("keydown",e=>{ if(e.key==="Escape") toggle(false); });
      menu.querySelectorAll("[data-pf]").forEach(b=>b.onclick=()=>{ toggle(false);
        ({people:peopleView,friends:()=>friendsView(),profile:()=>window.Auth.profileHandler?window.Auth.profileHandler(user.uid):profileView(),settings:settingsView,logout:()=>auth.signOut()})[b.dataset.pf](); });
      updateMenu();
    }
    function updateMenu(){
      const name=profile.name||user.email.split("@")[0];
      const b=document.getElementById("pfBtn"); if(!b) return;
      document.getElementById("pfInit").innerHTML=avatar(user.uid,name,document.getElementById("tabMe")?26:37); updateFriendBadge();
      const big=document.getElementById("pfBig"); if(big) big.innerHTML=avatar(user.uid,name,48);
      document.getElementById("pfName").textContent=name;
      document.getElementById("pfMail").textContent=user.email;
      const pp=document.querySelector('[data-pf="people"]'); pp.disabled=!sid; pp.hidden=!!PAGE.noSpace;
    }


    /* ---------- Seitenprofil: Profil, Aussehen der Seite, Allgemein ---------- */
    const LOOK_COLORS=["#cf4b42","#d04d66","#e0703a","#d98e30","#d9b12a","#3e9e60","#25a199","#2fa7c7","#2f72c4","#5a5bb8","#9a60bd","#7d1426","#8a6d4e","#636366"];
    function pageProfile(){
      const lk=OursLook.get(), PL=PAGE.label||"Diese Seite", def=getComputedStyle(document.documentElement).getPropertyValue("--tint").trim();
      const tint=(lk.tint||"").toLowerCase(), own=tint&&!LOOK_COLORS.includes(tint);
      const row=(id,svg,c,t)=>`<button type="button" class="st-row" id="${id}"><span class="st-ic" style="background:${c}">${svg}</span><span class="st-t">${t}</span><i class="chev">›</i></button>`;
      show(PL,"",`<div class="st-grp"><button type="button" class="st-row st-me" id="ppMe">${avatar(user.uid,profile.name||user.email,52)}<span class="st-t"><b>${esc(profile.name||"Ich")}</b><small>${esc(user.email)}</small></span><i class="chev">›</i></button></div>
        <p class="auth-sec">${esc(PL)}</p>
        <div class="st-grp">
          <label class="auth-sw" for="ppDark"><span class="st-ic" style="background:#48484a"><svg viewBox="0 0 24 24"><path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z" fill="currentColor"/></svg></span><span>Dunkelmodus</span><input type="checkbox" id="ppDark" role="switch"${lk.dark?" checked":""}><i aria-hidden="true"></i></label>
          <div class="pp-col"><span class="pp-lbl">Akzentfarbe</span>
            <div class="pp-sw"><button type="button" class="pp-c pp-def" data-tint=""${!tint?' aria-pressed="true"':""} aria-label="Standard"><span style="background:${PAGE.color||def}"></span></button>
            ${LOOK_COLORS.map(c=>`<button type="button" class="pp-c" data-tint="${c}"${tint===c?' aria-pressed="true"':""} aria-label="Farbe ${c}"><span style="background:${c}"></span></button>`).join("")}
            <label class="pp-c pp-own"${own?' aria-pressed="true"':""} aria-label="Eigene Farbe"><span${own?` style="background:${tint}"`:""}></span><input type="color" id="ppOwn" value="${own?tint:"#ff2d55"}"></label></div></div>
          ${sid&&!PAGE.noSpace?row("ppPeople",IC.people,"#3f9a5e","Personen"):""}
          ${(window.Auth.pageSettings||[]).length||KC_KEY[type]?row("ppPageSet",IC.gear,"#8e8e93","Weitere Einstellungen"):""}
        </div>
        <p class="auth-sec">Allgemein</p>
        <div class="st-grp">${window.OURS_STANDALONE?"":row("ppFr",IC.heart,"#d04d66","Freunde")}${row("ppSet",IC.gear,"#8e8e93","Einstellungen")}</div>
        <div class="st-grp"><button type="button" class="st-row st-out" id="ppOut">Abmelden</button></div>`,true);
      { const hd=screen.querySelector(".auth-head"); if(hd&&!hd.querySelector(".auth-done")){ hd.insertAdjacentHTML("beforeend",'<button type="button" class="auth-done" id="ppDone">Fertig</button>'); hd.querySelector("#ppDone").onclick=hide; } }
      $a("#ppMe").onclick=()=>window.Auth.profileHandler?(hide(),window.Auth.profileHandler(user.uid)):profileView();
      $a("#ppDark").onchange=e=>OursLook.set({dark:e.target.checked});
      const mark=t=>screen.querySelectorAll(".pp-c").forEach(b=>b.setAttribute("aria-pressed",b.classList.contains("pp-own")?String(!!t&&!LOOK_COLORS.includes(t)):String((b.dataset.tint||"")===(t||""))));
      screen.querySelectorAll("button.pp-c").forEach(b=>b.onclick=()=>{ OursLook.set({tint:b.dataset.tint}); mark(b.dataset.tint); if(window.OursHaptic) OursHaptic(); });
      const ow=$a("#ppOwn"); ow.oninput=ow.onchange=()=>{ const v=ow.value.toLowerCase(); OursLook.set({tint:v}); ow.previousElementSibling.style.background=v; mark(v); };
      const pe=$a("#ppPeople"); if(pe) pe.onclick=()=>peopleView();
      const ps=$a("#ppPageSet"); if(ps) ps.onclick=()=>settingsView();
      if($a("#ppFr")) $a("#ppFr").onclick=()=>friendsView();
      $a("#ppSet").onclick=()=>settingsView();
      $a("#ppOut").onclick=()=>auth.signOut();
    }
    window.Auth.pageProfile=()=>pageProfile();
    /* ---------- Profil, Einstellungen ---------- */
    function profileView(){
      const pb=pubCache.get(user.uid)||{}; let photo=okPhoto(pb.photo)?pb.photo:null;
      show("Mein Profil","",`
        <div class="pf-photo pf-c"><span class="ours-av" id="pfPrev">${photo?`<img src="${photo}" alt="">`:esc(initial(profile.name))}</span>
          <div><button class="auth-btn alt" type="button" id="pfPick">${photo?"Bild ändern":"Profilbild wählen"}</button>
          <button class="auth-link" type="button" id="pfDrop"${photo?"":" hidden"}>Bild entfernen</button></div></div>
        <input type="file" id="pfFile" accept="image/*" hidden>
        <label>Dein Name<input type="text" id="pfIn" maxlength="30" value="${esc(profile.name||"")}"></label>
        <label>Über mich <small>(optional)</small><textarea id="pfBio" maxlength="140" placeholder="z.B. Koche am liebsten Asiatisch, backe sonntags">${esc(pb.bio||"")}</textarea></label>
        <p class="auth-msg" id="authMsg" hidden></p>
        <button class="auth-btn" type="button" id="pfSave">Speichern</button>
        <button class="auth-link" type="button" id="pfClose" hidden>Abbrechen</button>
        <p class="fp-foot pf-note">Name, Bild und „Über mich“ sehen deine Freunde.</p>
        <div class="st-grp pf-prev"><button class="st-row" type="button" id="pfPreview"><span class="st-t"><b>So sehen dich deine Freunde</b></span><i class="chev">›</i></button></div>`,true);
      $a("#pfClose").onclick=hide;
      { const hd=screen.querySelector(".auth-head"); if(hd&&!hd.querySelector(".auth-done")){ hd.insertAdjacentHTML("beforeend",'<button type="button" class="auth-done" id="pfDone">Fertig</button>'); hd.querySelector("#pfDone").onclick=hide; } }
      $a("#pfPreview").onclick=()=>friendProfile(user.uid,"profile");
      $a("#pfPick").onclick=()=>$a("#pfFile").click();
      $a("#pfDrop").onclick=()=>{ photo=null; $a("#pfPrev").textContent=initial($a("#pfIn").value||profile.name); $a("#pfDrop").hidden=true; $a("#pfPick").textContent="Profilbild wählen"; };
      $a("#pfFile").onchange=async e=>{
        const f=e.target.files[0]; e.target.value=""; if(!f) return;
        try{ // quadratisch zuschneiden, klein halten
          const bmp=await createImageBitmap(f), m=Math.min(bmp.width,bmp.height), c=document.createElement("canvas"); c.width=c.height=256;
          c.getContext("2d").drawImage(bmp,(bmp.width-m)/2,(bmp.height-m)/2,m,m,0,0,256,256);
          photo=c.toDataURL("image/jpeg",.82); $a("#pfPrev").innerHTML=`<img src="${photo}" alt="">`; $a("#pfDrop").hidden=false; $a("#pfPick").textContent="Bild ändern";
        }catch(err){ msg("Das Bild konnte nicht gelesen werden. Nimm ein JPG oder PNG.",true); }
      };
      $a("#pfSave").onclick=async()=>{
        const name=$a("#pfIn").value.trim().slice(0,30), bio=$a("#pfBio").value.trim().slice(0,140); if(!name) return msg("Gib einen Namen ein.",true);
        $a("#pfSave").disabled=true;
        try{
          await db.ref(`pub/${user.uid}`).set({name,bio:bio||null,photo:photo||null,at:Date.now()});
          pubSet({name,bio:bio||null,photo:photo||null});
          if(name!==profile.name){
            await db.ref(`users/${user.uid}/profile/name`).set(name); profile.name=name;
            const ptr=(await db.ref(`users/${user.uid}/spaces`).once("value")).val()||{};
            for(const s of Object.values(ptr)) await db.ref(`spaces/${s}/profiles/${user.uid}/name`).set(name).catch(()=>{});
          }
          updateMenu(); hide();
        }catch(err){ $a("#pfSave").disabled=false; msg("Speichern hat nicht geklappt. Prüf die Regeln in Firebase.",true); }
      };
    }
    // Direkt-Links für Kurzbefehle und Siri
    function linksView(){
      const base=location.href.replace(/[#?].*$/,"").replace(/[^/]*$/,"");
      const L=[["☀️","Heute","home.html#heute"],["📅","Neuer Termin","kalender.html?neu=1"],["✈️","Aktuelle Reise","reise.html?jetzt=1"],["🧳","Neue Reise","reise.html?neu=1"],["🏋️","Training","gym.html"],["💶","Finanzen","budget.html"],["🧹","Haushalt","haushalt.html"]];
      show("Kurzbefehle & Siri","",`<p class="auth-note">So legst du einen Kurzbefehl an:<br>1. App <b>Kurzbefehle</b> öffnen → <b>+</b><br>2. Aktion <b>„URL öffnen“</b> wählen und einen Link unten einfügen<br>3. Oben einen Namen geben, z. B. „Neuer Termin“<br>Dann reicht „Hey Siri, Neuer Termin“. Über <b>Teilen → Zum Home-Bildschirm</b> oder als Widget hast du ihn mit einem Tipp.</p>
        ${L.map(([e,l,p],i)=>`<div class="auth-sw row"><span>${e} ${l}<small style="word-break:break-all">${esc(base+p)}</small></span><button type="button" class="auth-mini alt" data-copy="${esc(base+p)}">Kopieren</button></div>`).join("")}
        <p class="auth-note">Profi-Tipp: <b>kalender.html?neu=1&amp;titel=Zahnarzt&amp;datum=2026-12-01</b> füllt Titel und Datum schon aus. Mit „Nach Eingabe fragen“ in Kurzbefehle kann Siri dich nach dem Titel fragen.<br>Hinweis: Kurzbefehle öffnen Links in Safari. Dort musst du dich einmal anmelden.</p>
        <p class="auth-msg" id="authMsg" hidden></p>
        <button class="auth-link" type="button" id="lkBack">Zurück</button>`,true);
      $a("#lkBack").onclick=settingsView;
      screen.querySelectorAll("[data-copy]").forEach(b=>b.onclick=async()=>{ try{ await navigator.clipboard.writeText(b.dataset.copy); b.textContent="Kopiert ✓"; }catch(e){ msg("Kopieren ging nicht. Halte den Link gedrückt.",true); } });
    }
    function settingsView(){
      const IC2={user:'<svg viewBox="0 0 24 24"><circle cx="12" cy="8.5" r="3.6" fill="none" stroke="currentColor" stroke-width="2"/><path d="M5 20c.8-3.8 3.6-6 7-6s6.2 2.2 7 6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>',
        key:'<svg viewBox="0 0 24 24"><circle cx="8" cy="12" r="3.5" fill="none" stroke="currentColor" stroke-width="2"/><path d="M11.5 12H20M17 12v3M20 12v2" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>',
        bell:'<svg viewBox="0 0 24 24"><path d="M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 2h-14zM10 20.5a2.2 2.2 0 0 0 4 0" fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round"/></svg>',
        link:'<svg viewBox="0 0 24 24"><path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1.2 1.2M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1.2-1.2" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>',
        gear:'<svg viewBox="0 0 24 24"><circle cx="12" cy="12" r="3" fill="none" stroke="currentColor" stroke-width="2"/><path d="M12 3v2.5M12 18.5V21M3 12h2.5M18.5 12H21M5.6 5.6l1.8 1.8M16.6 16.6l1.8 1.8M5.6 18.4l1.8-1.8M16.6 7.4l1.8-1.8" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>'};
      const ic=(svg,c)=>`<span class="st-ic" style="background:${c}">${svg}</span>`;
      // Zusatz-Einstellungen der Seite nach Abschnitt gruppieren
      const groups=[]; (window.Auth.pageSettings||[]).forEach((x,i)=>{ const g=groups.find(g=>g.sec===(x.sec||"Diese Seite"))||(groups.push({sec:x.sec||"Diese Seite",rows:[]}),groups[groups.length-1]);
        g.rows.push(x.button?`<div class="auth-sw row"><span>${esc(x.label)}<small id="stX${i}n">${x.noteHtml?x.noteHtml():esc(x.note())}</small></span><button type="button" class="auth-mini${x.alt&&x.alt()?" alt":""}" id="stX${i}"${x.disabled&&x.disabled()?" disabled":""}>${esc(x.button())}</button></div>`
          :`<label class="auth-sw" for="stX${i}"><span>${esc(x.label)}<small id="stX${i}n">${esc(x.note(x.get()))}</small></span><input type="checkbox" id="stX${i}" role="switch"${x.get()?" checked":""}${x.disabled&&x.disabled()?" disabled":""}><i aria-hidden="true"></i></label>`); });
      show("Einstellungen","",`<div class="st-grp"><button type="button" class="st-row st-me" id="stMe">${avatar(user.uid,profile.name||user.email,52)}<span class="st-t"><b>${esc(profile.name||"Ich")}</b><small>${esc(user.email)}</small></span><i class="chev">›</i></button>
          <button type="button" class="st-row" id="stPw">${ic(IC2.key,"#8e8e93")}<span class="st-t">Passwort ändern</span><i class="chev">›</i></button></div>
        <p class="auth-msg" id="authMsg" hidden></p>
        ${KC_KEY[type]?`<p class="auth-sec">Funktionen</p><div class="st-grp">
        <label class="auth-sw" for="stKcal"><span>${type==="gym"?"Essen-Tagebuch":"Kalorien & Nährwerte"}<small>${type==="gym"?"Zeigt den Reiter „Essen“: Mahlzeiten eintragen, Kalorien und Nährwerte zählen.":"Zeigt kcal und Nährwerte pro Portion bei deinen Rezepten."}</small></span><input type="checkbox" id="stKcal" role="switch"${kcalOn[type]?" checked":""}><i aria-hidden="true"></i></label></div>`:""}
        ${groups.map(g=>`<p class="auth-sec">${esc(g.sec)}</p><div class="st-grp">${g.rows.join("")}</div>`).join("")}
        <p class="auth-sec">Mitteilungen</p>
        <div class="st-grp"><div class="auth-sw row">${ic(IC2.bell,"#cf4b42")}<span>Mitteilungen aufs Handy<small id="psNote">Wird geprüft …</small></span><button type="button" class="auth-mini" id="psBtn" hidden></button></div></div>
        <div id="psCats" hidden><div class="st-grp">${OursPush.CATS.map(([k,l,n])=>`<label class="auth-sw" for="ps_${k}"><span>${l}<small>${n}</small></span><input type="checkbox" id="ps_${k}" data-pcat="${k}" role="switch"${OursPush.cats[k]?" checked":""}><i aria-hidden="true"></i></label>`).join("")}
          <button type="button" class="st-row" id="psTest"><span class="st-t" style="color:var(--tint,var(--accent))">Test-Mitteilung schicken</span></button></div></div>
        <p class="auth-sec">Kurzbefehle &amp; Siri</p>
        <div class="st-grp"><button type="button" class="st-row" id="stLinks">${ic(IC2.link,"#5a5bb8")}<span class="st-t">Direkt-Links<small>Für die Kurzbefehle-App, Siri oder ein Widget</small></span><i class="chev">›</i></button></div>
        <p class="auth-note st-foot">${sid?(type==="gym"?`Das ist dein eigener Trainingsplan. Freunde können ihn ansehen, aber nicht ändern.`:`Du bist in ${type==="chores"||type==="budget"?"einem":"einer"} ${esc(PAGE.noun)}. Wer ${type==="chores"?"ihn":type==="budget"?"es":"sie"} sieht, steht unter „Personen bei ${esc(PAGE.label)}“.`):PAGE.noSpace?"":`Für ${esc(PAGE.label)} gibt es noch keine Liste.`}</p>
        <div class="st-grp"><button type="button" class="st-row st-out" id="stOut">Abmelden</button></div>
        <button class="auth-link" type="button" id="stClose" hidden>Schließen</button>`,true);
      $a("#stClose").onclick=hide;
      { const hd=screen.querySelector(".auth-head"); if(hd&&!hd.querySelector(".auth-done")){ hd.insertAdjacentHTML("beforeend",'<button type="button" class="auth-done" id="stDone">Fertig</button>'); hd.querySelector("#stDone").onclick=hide; } }
      $a("#stMe").onclick=()=>profileView();
      const kc=$a("#stKcal"); if(kc) kc.onchange=()=>{ applyKcal(type,kc.checked); db.ref(`users/${user.uid}/settings/${KC_KEY[type]}`).set(kc.checked).catch(()=>{ msg("Speichern hat nicht geklappt. Prüf die Internetverbindung.",true); }); };
      (window.Auth.pageSettings||[]).forEach((x,i)=>{ const el=$a("#stX"+i); if(!el) return;
        if(x.button){ el.onclick=async()=>{ try{ await x.action(); }catch(err){ msg(err&&err.message||"Das hat nicht geklappt.",true); } if($a("#stX"+i)) settingsView(); }; return; }
        el.onchange=async()=>{ const n=$a("#stX"+i+"n");
        try{ await x.set(el.checked); }catch(err){ msg("Speichern hat nicht geklappt. Prüf die Internetverbindung.",true); } if(n) n.textContent=x.note(x.get()); }; });
      $a("#stOut").onclick=()=>auth.signOut();
      $a("#stLinks").onclick=linksView;
      const paintPush=async()=>{ const st=await OursPush.state(), b=$a("#psBtn"), n=$a("#psNote"), c=$a("#psCats"); if(!b) return;
        n.textContent={on:"Auf diesem Gerät eingeschaltet.",off:"Erinnerungen zu Terminen, Zahlungen, Training, Haushalt und Reisen.",denied:"Blockiert. Erlaube Mitteilungen für Ours in den Einstellungen deines Handys.",homescreen:"Auf dem iPhone: Ours über Teilen → „Zum Home-Bildschirm“ hinzufügen und von dort öffnen. Dann kannst du sie hier einschalten.",na:"Dieser Browser kann keine Mitteilungen."}[st];
        b.hidden=!(st==="on"||st==="off"); b.textContent=st==="on"?"Ausschalten":"Einschalten"; b.classList.toggle("alt",st==="on"); c.hidden=st!=="on"; b.dataset.st=st; };
      paintPush();
      $a("#psBtn").onclick=async()=>{ const b=$a("#psBtn"); b.disabled=true; try{ if(b.dataset.st==="on") await OursPush.disable(); else{ await OursPush.enable(); msg("Mitteilungen sind an. Deine Erinnerungen werden beim nächsten Öffnen der Startseite geplant."); } }catch(err){ msg(err&&err.message||"Das hat nicht geklappt.",true); } b.disabled=false; paintPush(); };
      screen.querySelectorAll("[data-pcat]").forEach(el=>el.onchange=()=>OursPush.setCat(el.dataset.pcat,el.checked,db,user.uid).catch(()=>msg("Speichern hat nicht geklappt.",true)));
      $a("#psTest").onclick=async()=>{ try{ const r=await OursPush.test();
          if(r.sent){ msg(`Gesendet an ${r.sent} ${r.sent===1?"Gerät":"Geräte"}. Sie sollte gleich ankommen. Falls nicht: iPhone-Einstellungen → Mitteilungen → Ours → „Mitteilungen erlauben“ prüfen und Fokus/Nicht stören ausschalten.`); return; }
          const d=(r.info||[]).map(x=>`${x.host}: ${x.status||"keine Verbindung"}${x.text?" – "+x.text:""}`).join(" · ");
          msg(r.version?`Apple hat die Mitteilung nicht angenommen (${d||"kein Gerät gespeichert"}). Schick mir diesen Text.`:"Der Cloudflare-Worker hat noch eine ältere Version. Füg den neuesten Code ein und drück auf Deploy.",true);
        }catch(err){ msg(err.message,true); } };
      screen.querySelectorAll("[data-theme]").forEach(b=>b.onclick=()=>{ if(window.OursTheme) OursTheme.set(b.dataset.theme); screen.querySelectorAll("[data-theme]").forEach(x=>x.setAttribute("aria-pressed",x===b)); });
      $a("#stPw").onclick=async()=>{
        try{ await auth.sendPasswordResetEmail(user.email); msg(`Wir haben dir eine Mail an ${user.email} geschickt. Darüber legst du ein neues Passwort fest.`); }
        catch(err){ msg(errText(err),true); }
      };
    }

    /* ---------- Personen und Einladungen für diese Seite ---------- */
    let rmConfirm=null;
    async function peopleView(){
      if(!sid) return;
      let profiles={}, access={}, meta={}, invites={};
      try{
        [profiles,access,meta,invites]=(await Promise.all(["profiles","access","meta","invites"].map(k=>db.ref(`spaces/${sid}/${k}`).once("value")))).map(s=>s.val()||{});
      }catch(err){ return; }
      const coOwn=id=>meta.owner===id || (meta.owners&&meta.owners[id]);
      const owner=!!coOwn(user.uid), ids=Object.keys(access);
      const list=ids.map(id=>({id,name:(profiles[id]&&profiles[id].name)||"Ohne Namen",mail:profiles[id]&&profiles[id].email||"",own:!!coOwn(id)}))
        .sort((a,b)=>(b.own-a.own)||(a.id===user.uid?-1:b.id===user.uid?1:0));
      const nInv=Object.keys(invites).length;
      show(`Personen bei ${PAGE.label}`,
        PAGE.type==="gym"?"Nur du kannst deinen Gymplan bearbeiten.":PAGE.type==="budget"&&ids.length<=1?"Im Moment siehst nur du deine Finanzen.":`${ids.length} ${ids.length===1?"Person sieht":"Personen sehen"} diese ${PAGE.noun}.`,
        `<ul class="auth-people">${list.map(p=>`<li>${avatar(p.id,p.name,30)}
            <span class="nm"><b>${esc(p.name)}${p.id===user.uid?" (du)":""}</b><small>${p.own?(type==="recipes"&&ids.length>1?"Besitzer":"Hat die Liste angelegt"):esc(p.mail)}</small></span>
            ${owner&&p.id!==user.uid?`<button type="button" class="rm${rmConfirm===p.id?" sure":""}" data-rm="${esc(p.id)}">${rmConfirm===p.id?"Entfernen?":"Entfernen"}</button>`:""}</li>`).join("")}</ul>
        ${type==="gym"?`<p class="auth-note">Dein Gymplan gehört nur dir. Deine Freunde können ihn im Gym unter „Freunde“ ansehen und Workouts kopieren, aber nichts ändern.</p>`:""}
        <div${type==="gym"?" hidden":""}>
        ${(()=>{ const fl=Object.entries(friends).filter(([id])=>!access[id]); return fl.length?`<p class="auth-sec">Freunde einladen</p>
          <ul class="auth-people">${fl.map(([id,f])=>`<li>${avatar(id,f.name,30)}<span class="nm"><b>${esc(f.name||"Freund")}</b><small>bekommt die Einladung unter „Freunde“</small></span>
          <button type="button" class="rm yes" data-fr-inv="${esc(id)}">Einladen</button></li>`).join("")}</ul>`:""; })()}
        <p class="auth-sec">Per Link einladen</p>
        <p class="auth-note">Der Link gilt nur für ${esc(PAGE.label)} und nur für eine Person. Wer ihn öffnet, tritt mit eigenem Konto bei. Deine anderen Seiten sieht die Person nicht.</p>
        <button class="auth-btn" type="button" id="invNew">Einladungslink erstellen</button>
        <div class="auth-copy" id="invBox" hidden><input type="text" id="invLink" readonly aria-label="Einladungslink"><button class="auth-btn" type="button" id="invCopy">Kopieren</button></div>
        </div>
        <p class="auth-msg" id="authMsg" hidden></p>
        ${nInv?`<button class="auth-link" type="button" id="invRevoke">${nInv} offene${nInv===1?"r Link":" Links"} · alle zurückziehen</button>`:""}
        ${ids.length>1&&DATA[type]?`<button class="auth-link danger" type="button" id="leave">Austreten und alles mitnehmen</button>`:""}
        <button class="auth-btn alt" type="button" id="ppClose">Fertig</button>`,true);
      $a("#ppClose").onclick=()=>{ rmConfirm=null; hide(); };
      $a("#invNew").onclick=async()=>{
        const code=rand(20);
        try{
          await db.ref(`spaces/${sid}/invites/${code}`).set({by:user.uid,at:Date.now()});
          const base=location.href.split("#")[0].replace(/[^/]*$/,"");
          $a("#invLink").value=`${base}${PAGE.file}#join-${sid}-${code}`; $a("#invBox").hidden=false; msg("");
        }catch(err){ msg("Der Link konnte nicht erstellt werden.",true); }
      };
      $a("#invCopy").onclick=async()=>{
        try{ await navigator.clipboard.writeText($a("#invLink").value); msg("Kopiert. Jetzt per WhatsApp oder Mail verschicken."); }
        catch(e){ $a("#invLink").select(); msg("Markiert. Jetzt kopieren und verschicken."); }
      };
      screen.querySelectorAll("[data-fr-inv]").forEach(b=>b.onclick=async()=>{
        b.disabled=true; b.textContent="…";
        try{ await inviteFriend(b.dataset.frInv); b.textContent="Eingeladen ✓"; b.classList.remove("yes"); b.classList.add("done"); }
        catch(err){ b.disabled=false; b.textContent="Einladen"; msg("Die Einladung hat nicht geklappt. Prüf die Regeln in Firebase.",true); }
      });
      const rv=$a("#invRevoke"); if(rv) rv.onclick=async()=>{ await db.ref(`spaces/${sid}/invites`).remove().catch(()=>{}); peopleView(); };
      screen.querySelectorAll("[data-rm]").forEach(b=>b.onclick=async()=>{
        const id=b.dataset.rm;
        if(rmConfirm!==id){ rmConfirm=id; peopleView(); return; }
        rmConfirm=null;
        await db.ref(`spaces/${sid}/access/${id}`).remove().catch(()=>{});
        await db.ref(`spaces/${sid}/profiles/${id}`).remove().catch(()=>{});
        peopleView();
      });
      const lv=$a("#leave"); if(lv) lv.onclick=async()=>{
        const w=(DATA[type]||{}).word||["Eintrag","Einträge"];
        if(lv.dataset.sure!=="1"){ lv.dataset.sure="1"; lv.textContent=`Wirklich austreten? Du nimmst alle ${w[1]} als eigene ${PAGE.noun} mit. Neue teilt ihr dann nicht mehr.`; return; }
        lv.textContent=`${w[1]} werden mitgenommen …`; lv.disabled=true;
        const nid=rand(20);
        try{
          await db.ref(`spaces/${nid}/access/${user.uid}`).set("owner");
          await db.ref(`spaces/${nid}/meta`).set({type,owner:user.uid,createdAt:Date.now()});
          await copyData(sid,nid);
          await db.ref(`users/${user.uid}/spaces/${type}`).set(nid);
          if(type==="recipes"){
            const rd=(await db.ref(`spaces/${sid}/readers`).once("value")).val()||{};
            for(const [k,v] of Object.entries(rd)) if(v&&v.by===user.uid) await db.ref(`spaces/${sid}/readers/${k}`).remove().catch(()=>{});
            await db.ref(`spaces/${sid}/share/${user.uid}`).remove().catch(()=>{});
          }
          // die anderen behalten die Liste; wer übrig bleibt, darf sie weiter verwalten
          const acc=(await db.ref(`spaces/${sid}/access`).once("value")).val()||{};
          for(const id of Object.keys(acc)) if(id!==user.uid) await db.ref(`spaces/${sid}/meta/owners/${id}`).set(true).catch(()=>{});
          await db.ref(`spaces/${sid}/meta/owners/${user.uid}`).remove().catch(()=>{});
          await db.ref(`spaces/${sid}/profiles/${user.uid}`).remove().catch(()=>{});
          await db.ref(`spaces/${sid}/access/${user.uid}`).remove().catch(()=>{});
        }catch(err){ lv.disabled=false; lv.textContent="Austreten hat nicht geklappt. Versuch es noch einmal."; return; }
        location.reload();
      };
    }


    /* ---------- Freunde ---------- */
    let friends={}, requestsIn={}, inbox={}, friendCode=null, friendsOpen=false, frConfirm=null;
    const frBadge=()=>Object.keys(requestsIn).length+Object.keys(inbox).length;
    let chatUnread=0;
    function updateFriendBadge(){
      const n=frBadge(), b=document.getElementById("pfFriendBadge"), d=document.getElementById("pfDot"), c=document.getElementById("pfChatBadge");
      if(b){ b.textContent=n; b.hidden=!n; } if(c){ c.textContent=chatUnread; c.hidden=!chatUnread; } if(d) d.hidden=!(n||chatUnread);
      const cb=document.getElementById("oursChatN"); if(cb){ cb.textContent=chatUnread>99?"99+":chatUnread; cb.hidden=!chatUnread; }
    }
    function watchChats(){
      db.ref(`chatIndex/${user.uid}`).on("value",s=>{ const v=s.val()||{}; chatUnread=Object.values(v).reduce((a,x)=>a+(x&&+x.unread>0?+x.unread:0),0);
        updateFriendBadge(); document.dispatchEvent(new CustomEvent("ours-chat",{detail:{unread:chatUnread,index:v}})); },()=>{});
    }
    async function ensureFriendCode(){
      friendCode=(await db.ref(`users/${user.uid}/friendCode`).once("value")).val();
      if(friendCode) return;
      for(let i=0;i<5 && !friendCode;i++){
        const c=rand(8).toUpperCase().replace(/[^A-Z0-9]/g,"X");
        try{ await db.ref(`friendCodes/${c}`).set(user.uid); await db.ref(`users/${user.uid}/friendCode`).set(c); friendCode=c; }catch(e){}
      }
    }
    function watchFriends(){
      db.ref(`friends/${user.uid}`).on("value",s=>{ friends=s.val()||{}; if(friendsOpen) friendsView(); },()=>{});
      db.ref(`requests/${user.uid}`).on("value",s=>{ requestsIn=s.val()||{}; updateFriendBadge(); if(friendsOpen) friendsView(); },()=>{});
      db.ref(`inbox/${user.uid}`).on("value",s=>{ inbox=s.val()||{}; updateFriendBadge(); if(friendsOpen) friendsView(); },()=>{});
    }
    const myName=()=>profile.name||user.email.split("@")[0];
    async function sendRequest(code){
      code=String(code||"").trim().toUpperCase().replace(/^.*#FRIEND-/,"").replace(/[^A-Z0-9]/g,"");
      if(code.length<6) return {err:"Gib einen Freundescode ein. Er hat 8 Zeichen."};
      const uid=(await db.ref(`friendCodes/${code}`).once("value")).val();
      if(!uid) return {err:"Zu diesem Code gibt es niemanden. Prüf die Schreibweise."};
      if(uid===user.uid) return {err:"Das ist dein eigener Code."};
      if(friends[uid]) return {ok:`${friends[uid].name||"Diese Person"} ist schon dein Freund.`};
      if(requestsIn[uid]){ await acceptRequest(uid); return {ok:`Ihr seid jetzt befreundet.`}; }
      await db.ref(`requests/${uid}/${user.uid}`).set({name:myName(),at:Date.now()});
      return {ok:"Freundschaftsanfrage gesendet. Sobald sie angenommen ist, erscheint die Person hier."};
    }
    async function acceptRequest(from){
      const req=requestsIn[from]||{}, now=Date.now();
      await db.ref(`friends/${user.uid}/${from}`).set({name:req.name||"Freund",since:now});
      await db.ref(`friends/${from}/${user.uid}`).set({name:myName(),since:now});
      await db.ref(`requests/${user.uid}/${from}`).remove();
    }
    function friendsView(msgText,isErr){
      friendsOpen=true;
      const base=location.href.split("#")[0].replace(/[^/]*$/,"");
      const link=friendCode?`${base}home.html#friend-${friendCode}`:"";
      const reqs=Object.entries(requestsIn), inv=Object.entries(inbox), fl=Object.entries(friends).sort((a,b)=>(a[1].name||"").localeCompare(b[1].name||""));
      const pageOf=t=>PAGES.find(p=>p.type===(t==="swipe"?"recipes":t))||PAGES[0];
      const since=t=>new Date(t||Date.now()).toLocaleDateString("de-DE",{day:"numeric",month:"short",year:"numeric"});
      const X='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 7l10 10M17 7 7 17" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/></svg>';
      show("Freunde","",`
        ${inv.length?`<p class="auth-sec">Einladungen</p><div class="st-grp">${inv.map(([id,x])=>`<div class="fr-row">${avatar(x.from,x.fromName,44)}
          <span class="st-t"><b>${esc(x.fromName||"Jemand")}</b><small>${x.type==="swipe"?"will mit dir Rezepte swipen":`lädt dich zu ${esc(pageOf(x.type).label)} ein`}</small></span>
          <button type="button" class="fr-b fill sm" data-inv-yes="${esc(id)}">Annehmen</button><button type="button" class="fr-x" data-inv-no="${esc(id)}" aria-label="Ablehnen">${X}</button></div>`).join("")}</div>`:""}
        ${reqs.length?`<p class="auth-sec">Anfragen</p><div class="st-grp">${reqs.map(([id,x])=>`<div class="fr-row">${avatar(id,x.name,44)}
          <span class="st-t"><b>${esc(x.name||"Jemand")}</b><small>möchte mit dir befreundet sein</small></span>
          <button type="button" class="fr-b fill sm" data-req-yes="${esc(id)}">Annehmen</button><button type="button" class="fr-x" data-req-no="${esc(id)}" aria-label="Ablehnen">${X}</button></div>`).join("")}</div>`:""}
        <div class="fr-share"><div class="fr-ic"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="9.5" cy="8.5" r="3.6" fill="none" stroke="currentColor" stroke-width="2"/><path d="M3 20c.7-3.7 3.3-5.8 6.5-5.8 1.6 0 3 .5 4.1 1.4M18 13v6M15 16h6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg></div>
          <b>Freunde einladen</b><p>Teile deinen Code oder Link. Wer ihn eingibt, schickt dir eine Freundschaftsanfrage.</p>
          <button type="button" class="fr-code2" id="frCodeBtn" aria-label="Code kopieren">${esc(friendCode||"…")}</button>
          <div class="fr-acts"><button type="button" class="fr-b fill" id="frShare">Link teilen</button><button type="button" class="fr-b" id="frCopy">Link kopieren</button></div>
          <input type="hidden" id="frLink" value="${esc(link)}"></div>
        <p class="auth-sec">Freund hinzufügen</p>
        <form class="st-grp fr-add" id="frAdd" autocomplete="off"><input type="text" id="frIn" maxlength="40" placeholder="Freundescode eingeben" aria-label="Freundescode" autocapitalize="characters"><button type="submit" id="frAddBtn">Senden</button></form>
        <p class="auth-msg${isErr?" err":""}" id="authMsg"${msgText?"":" hidden"}>${esc(msgText||"")}</p>
        <p class="auth-sec">Deine Freunde${fl.length?` · ${fl.length}`:""}</p>
        ${fl.length?`<div class="st-grp">${fl.map(([id,f])=>`<button type="button" class="fr-row st-row" data-fr-open="${esc(id)}">${avatar(id,(pubCache.get(id)||{}).name||f.name,44)}<span class="st-t"><b>${esc((pubCache.get(id)||{}).name||f.name||"Freund")}</b><small>Freunde seit ${since(f.since)}</small></span><i class="chev">›</i></button>`).join("")}</div>`
          :`<div class="st-grp"><div class="fr-empty"><b>Noch keine Freunde</b><span>Teile oben deinen Link oder gib den Code eines Freundes ein.</span></div></div>`}
        <button type="button" id="frClose" hidden>Fertig</button>`,true);
      $a("#frClose").onclick=()=>{ friendsOpen=false; frConfirm=null; hide(); };
      { const hd=screen.querySelector(".auth-head"); if(hd&&!hd.querySelector(".auth-done")){ hd.insertAdjacentHTML("beforeend",'<button type="button" class="auth-done" id="frDone">Fertig</button>'); hd.querySelector("#frDone").onclick=()=>{ friendsOpen=false; frConfirm=null; hide(); }; } }
      $a("#frShare").onclick=async()=>{ if(navigator.share){ try{ await navigator.share({title:"Ours",text:"Füg mich bei Ours als Freund hinzu – mein Code: "+(friendCode||""),url:link}); return; }catch(e){ if(e&&e.name==="AbortError") return; } } $a("#frCopy").click(); };
      $a("#frCodeBtn").onclick=async()=>{ try{ await navigator.clipboard.writeText(friendCode||""); msg("Code kopiert."); }catch(e){ msg("Dein Code: "+(friendCode||"")); } };
      $a("#frCopy").onclick=async()=>{ try{ await navigator.clipboard.writeText(link); msg("Link kopiert. Schick ihn an deine Freunde."); }catch(e){ msg("Dein Link: "+link); } };
      $a("#frAdd").onsubmit=async e=>{ e.preventDefault(); try{ const r=await sendRequest($a("#frIn").value); friendsView(r.err||r.ok,!!r.err); }catch(err){ friendsView("Das hat nicht geklappt. Prüf die Regeln in Firebase.",true); } };
      screen.querySelectorAll("[data-req-yes]").forEach(b=>b.onclick=async()=>{ try{ await acceptRequest(b.dataset.reqYes); }catch(e){ friendsView("Annehmen hat nicht geklappt.",true); } });
      screen.querySelectorAll("[data-req-no]").forEach(b=>b.onclick=()=>db.ref(`requests/${user.uid}/${b.dataset.reqNo}`).remove().catch(()=>{}));
      screen.querySelectorAll("[data-inv-no]").forEach(b=>b.onclick=()=>db.ref(`inbox/${user.uid}/${b.dataset.invNo}`).remove().catch(()=>{}));
      screen.querySelectorAll("[data-inv-yes]").forEach(b=>b.onclick=async()=>{
        const x=inbox[b.dataset.invYes]; if(!x) return; const p=pageOf(x.type);
        if(x.type==="swipe"){ friendsOpen=false; hide(); const t=`${p.file}#swipe-${x.sid}`; if(p.type===type){ history.replaceState(null,"",t); location.reload(); } else location.href=t; return; }
        await db.ref(`inbox/${user.uid}/${b.dataset.invYes}`).remove().catch(()=>{});
        const target=`${p.file}#join-${x.sid}-${x.code}`;
        if(p.type===type){ history.replaceState(null,"",target); location.reload(); } else location.href=target;
      });
      screen.querySelectorAll("[data-fr-open]").forEach(b=>b.onclick=()=>friendProfile(b.dataset.frOpen,"friends"));
    }
    async function removeFriend(id){
      await db.ref(`friends/${user.uid}/${id}`).remove().catch(()=>{});
      await db.ref(`friends/${id}/${user.uid}`).remove().catch(()=>{});
    }

    /* ---------- Profil eines Freundes (wie eine Kontaktkarte in iOS) ---------- */
    const FP_TYPES=["calendar","trips","recipes","gym","chores"];
    let fpUid=null, fpBack=null, fpData=null, fpSent={};
    const fpIc={
      msg:'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4c4.7 0 8.3 3.2 8.3 7.3s-3.6 7.3-8.3 7.3c-1.1 0-2.1-.2-3-.5L4.5 19.6l1.2-3.5a6.9 6.9 0 0 1-2-4.8C3.7 7.2 7.3 4 12 4z" fill="currentColor"/></svg>',
      inv:'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5v14M5 12h14" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"/></svg>',
      book:'<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 4.5h9.5A2.5 2.5 0 0 1 17 7v13H7.5A2.5 2.5 0 0 1 5 17.5z" fill="currentColor"/><path d="M17 7h1.5A1.5 1.5 0 0 1 20 8.5V20h-3" fill="currentColor" opacity=".55"/></svg>',
      more:'<svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="6" cy="12" r="1.9" fill="currentColor"/><circle cx="12" cy="12" r="1.9" fill="currentColor"/><circle cx="18" cy="12" r="1.9" fill="currentColor"/></svg>'};
    function fpActionSheet(title,opts){
      const o=document.createElement("div"); o.className="fp-as";
      o.innerHTML=`<div class="fp-as-in" role="dialog" aria-label="${esc(title||"Aktionen")}"><div class="fp-as-g">${title?`<p>${esc(title)}</p>`:""}${opts.map((x,i)=>`<button type="button" data-i="${i}"${x.red?' class="red"':""}${x.off?" disabled":""}>${x.html||esc(x.label)}</button>`).join("")}</div><button type="button" class="fp-as-c">Abbrechen</button></div>`;
      o.onclick=e=>{ const b=e.target.closest("[data-i]"); if(b){ if(b.disabled) return; o.classList.add("out"); setTimeout(()=>o.remove(),200); opts[+b.dataset.i].act(); return; }
        if(e.target===o||e.target.closest(".fp-as-c")){ o.classList.add("out"); setTimeout(()=>o.remove(),200); } };
      document.body.appendChild(o);
    }
    async function inviteTo(fid,t,sid){
      const code=rand(20);
      await db.ref(`spaces/${sid}/invites/${code}`).set({by:user.uid,at:Date.now(),for:fid});
      await db.ref(`inbox/${fid}`).push().set({type:t,sid,code,from:user.uid,fromName:myName(),at:Date.now()});
    }
    async function loadFriendProfile(fid){
      const once=p=>db.ref(p).once("value").then(s=>s.val()).catch(()=>null);
      const me=fid===user.uid, todayIso=(()=>{ const d=new Date(); return d.getFullYear()+"-"+String(d.getMonth()+1).padStart(2,"0")+"-"+String(d.getDate()).padStart(2,"0"); })();
      const [pb,shelf,posts,mySp]=await Promise.all([once(`pub/${fid}`),once(`shelf/${fid}`),once(`posts/${fid}`),me?null:once(`users/${user.uid}/spaces`)]);
      if(pb){ pubCache.set(fid,pb); }
      const d={uid:fid,pub:pb||{},posts:Object.values(posts||{}).filter(p=>p&&p.at).length,recipes:null,gym:null,shared:[],invite:[],shelf:shelf||{}};
      const sh=d.shelf, jobs=[];
      if(sh.recipes) jobs.push(once(`spaces/${sh.recipes}/recipes`).then(rs=>{ const list=Object.entries(rs||{}).map(([id,r])=>({id,...r})).filter(r=>r&&typeof r==="object");
        const t=r=>r.at||r.createdAt||r.created||r.added||0;
        d.recipes={sid:sh.recipes,n:list.length,list:list.sort((a,b)=>t(b)-t(a)||String(a.title||"").localeCompare(String(b.title||""))).slice(0,10)}; }));
      if(sh.gym) jobs.push(Promise.all([once(`spaces/${sh.gym}/sessions`),once(`spaces/${sh.gym}/templates`)]).then(([se,tp])=>{
        const endAt=x=>typeof x.end==="number"&&x.end>1e11?x.end:(x.start||0)+(x.dur||0)*1000;
        const list=Object.entries(se||{}).map(([id,x])=>({id,...x})).filter(x=>x.end&&x.by===fid).map(x=>({...x,at:endAt(x)})).sort((a,b)=>b.at-a.at);
        const m0=new Date(); m0.setDate(1); m0.setHours(0,0,0,0);
        const month=list.filter(x=>x.at>=m0.getTime());
        const wk=t=>{ const x=new Date(t); x.setHours(0,0,0,0); x.setDate(x.getDate()-((x.getDay()+6)%7)); return x.getTime(); };
        const weeks={}; list.forEach(x=>{ const w=wk(x.at); weeks[w]=(weeks[w]||0)+1; });
        let w=wk(Date.now()); if(!weeks[w]) w=wk(w-3*864e5); let streak=0; while(weeks[w]){ streak++; w=wk(w-3*864e5); }
        const bars=[]; let b=wk(Date.now()); for(let i=0;i<8;i++){ bars.unshift({w:b,n:weeks[b]||0}); b=wk(b-3*864e5); }
        d.gym={n:month.length,mins:Math.round(month.reduce((a,x)=>a+(+x.dur||0),0)/60),streak,bars,last:list.slice(0,3).map(x=>({title:((tp||{})[x.tpl]||{}).title||"Training",at:x.at,min:Math.round((+x.dur||0)/60)}))}; }));
      if(!me) FP_TYPES.forEach(t=>{ const sid=(mySp||{})[t]; if(!sid) return; jobs.push(once(`spaces/${sid}/access`).then(async acc=>{ if(!acc) return;
        if(!acc[fid]){ d.invite.push({t,sid}); return; }
        let sub="";
        try{
          if(t==="calendar"){ const ev=(await once(`spaces/${sid}/events`))||{}; const nx=Object.values(ev).filter(e=>e&&e.date&&e.date>=todayIso&&e.kind!=="rem").sort((a,b)=>(a.date+(a.start||"")).localeCompare(b.date+(b.start||"")))[0];
            sub=nx?`Nächster Termin: ${nx.title||"Termin"} · ${new Date(nx.date+"T12:00").toLocaleDateString("de-DE",{weekday:"short",day:"numeric",month:"short"})}`:"Gemeinsamer Kalender"; }
          else if(t==="trips"){ const tr=(await once(`spaces/${sid}/trips`))||{}; const nx=Object.values(tr).filter(x=>x&&x.from&&(x.to||x.from)>=todayIso).sort((a,b)=>a.from.localeCompare(b.from))[0];
            if(nx){ const n=Math.round((new Date(nx.from+"T12:00")-new Date(todayIso+"T12:00"))/864e5); sub=`Nächste Reise: ${nx.dest||"Reise"} · ${n<=0?"gerade unterwegs":n===1?"morgen":`in ${n} Tagen`}`; } else sub="Gemeinsame Reisen"; }
          else if(t==="dates"){ const n=Object.keys((await once(`spaces/${sid}/ideas`))||{}).length; sub=`${n} ${n===1?"Idee":"Ideen"} gesammelt`; }
          else if(t==="recipes"){ const n=Object.keys((await once(`spaces/${sid}/recipes`))||{}).length; sub=`${n} ${n===1?"Rezept":"Rezepte"} gemeinsam`; }
          else if(t==="chores"){ const n=Object.keys((await once(`spaces/${sid}/chores`))||{}).length; sub=`${n} ${n===1?"Aufgabe":"Aufgaben"} im Haushalt`; }
          else if(t==="gym") sub="Gemeinsamer Trainingsplan";
        }catch(e){}
        d.shared.push({t,sid,sub}); })); });
      await Promise.all(jobs);
      d.shared.sort((a,b)=>FP_TYPES.indexOf(a.t)-FP_TYPES.indexOf(b.t)); d.invite.sort((a,b)=>FP_TYPES.indexOf(a.t)-FP_TYPES.indexOf(b.t));
      return d;
    }
    function friendProfile(fid,back){
      if(!fid) return;
      if(fpUid!==fid){ fpData=null; fpSent={}; }
      fpUid=fid; fpBack=back||null; friendsOpen=false;
      renderFriendProfile();
      if(!fpData) loadFriendProfile(fid).then(d=>{ if(fpUid!==fid) return; fpData=d; if(screen&&!screen.hidden&&screen.querySelector(".fp")) renderFriendProfile(); }).catch(()=>{});
    }
    function renderFriendProfile(){
      const fid=fpUid, me=fid===user.uid, f=friends[fid]||{}, d=fpData, pb=(d&&d.pub)||pubCache.get(fid)||{};
      const name=me?myName():(pb.name||f.name||"Freund"), first=esc(name.split(" ")[0]);
      const G=t=>GRID.find(g=>g.type===t)||{};
      const isFriend=me||!!friends[fid];
      const dt=t=>new Date(t).toLocaleDateString("de-DE",{weekday:"short",day:"numeric",month:"short"});
      const sec=(t,label,body,foot)=>`<p class="auth-sec fp-sec"><span class="fp-dot" style="background:${G(t).color}">${G(t).ic}</span>${label}</p>${body}${foot?`<p class="fp-foot">${foot}</p>`:""}`;
      let h=`<div class="fp">
        <div class="fp-hero">${avatar(fid,name,104)}<h3>${esc(name)}</h3>
          ${pb.bio?`<p class="fp-bio">${esc(pb.bio)}</p>`:me?`<p class="fp-bio muted">Noch keine Beschreibung. Unter „Mein Profil“ kannst du ein paar Worte über dich schreiben.</p>`:""}
          <small>${me?"So sehen dich deine Freunde":f.since?`Freunde seit ${new Date(f.since).toLocaleDateString("de-DE",{month:"long",year:"numeric"})}`:""}</small></div>`;
      if(!me&&isFriend) h+=`<div class="fp-acts">
          <button type="button" class="fp-act" id="fpInv"${d&&!d.invite.length?" disabled":""}>${fpIc.inv}<span>Einladen</span></button>
          <button type="button" class="fp-act" id="fpRez"${d&&!d.recipes?" disabled":""}>${fpIc.book}<span>Rezepte</span></button>
          <button type="button" class="fp-act" id="fpMore">${fpIc.more}<span>Mehr</span></button></div>`;
      if(!d){ h+=`<div class="fp-load"><span class="fp-spin"></span>Profil wird geladen …</div></div>`; }
      else{
        h+=`<div class="st-grp fp-stats"><div><b>${d.recipes?d.recipes.n:"–"}</b><span>Rezepte</span></div><div><b>${d.gym?d.gym.n:"–"}</b><span>Trainings im ${new Date().toLocaleDateString("de-DE",{month:"short"}).replace(".","")}</span></div><div><b>${d.posts}</b><span>Beiträge</span></div></div>`;
        if(!me&&d.shared.length) h+=`<p class="auth-sec">Gemeinsam</p><div class="st-grp">${d.shared.map(x=>`<a class="st-row fp-row" href="${G(x.t).file}"><span class="st-ic" style="background:${G(x.t).color}">${G(x.t).ic}</span><span class="st-t"><b>${esc(G(x.t).label)}</b><small>${esc(x.sub||"")}</small></span><i class="chev">›</i></a>`).join("")}</div>`;
        // Rezepte
        if(d.recipes&&d.recipes.n) h+=sec("recipes","Rezepte",`<div class="fp-rez">${d.recipes.list.map(r=>`<button type="button" class="fp-rc" data-rez="${esc(r.id)}"><span class="fp-img" data-ph="${esc(/^[\w-]{4,80}$/.test(r.cover||"")?r.cover:"")}">🍝</span><b>${esc(r.title||"Ohne Namen")}</b></button>`).join("")}
            <button type="button" class="fp-rc fp-all" id="fpRezAll"><span class="fp-img">›</span><b>Alle ${d.recipes.n} ansehen</b></button></div>`);
        else h+=sec("recipes","Rezepte",`<div class="st-grp"><p class="fp-empty">${me?"Du teilst deine Rezepte gerade nicht mit Freunden.":`${first} teilt die eigenen Rezepte gerade nicht.`}</p></div>`,me?"Freigeben kannst du sie auf der Seite Rezepte unter „Freunde“.":"");
        // Gym
        if(d.gym){ const g=d.gym, mx=Math.max(1,...g.bars.map(b=>b.n));
          h+=sec("gym","Training",`<div class="st-grp"><div class="fp-gym">
              <div class="fp-tiles"><div><b>${g.n}</b><span>Trainings</span></div><div><b>${g.mins}</b><span>Minuten</span></div><div><b>${g.streak}</b><span>${g.streak===1?"Woche":"Wochen"} in Folge</span></div></div>
              <div class="fp-bars" aria-label="Trainings der letzten 8 Wochen">${g.bars.map((b,i)=>`<span title="${b.n}"><i style="height:${Math.max(6,Math.round(b.n/mx*100))}%"${b.n?"":' class="z"'}></i><em>${i===7?"jetzt":""}</em></span>`).join("")}</div></div>
            ${g.last.map(x=>`<div class="st-row fp-row"><span class="st-t"><b>${esc(x.title)}</b><small>${dt(x.at)}${x.min?` · ${x.min} Min.`:""}</small></span></div>`).join("")||`<p class="fp-empty">Noch kein Training abgeschlossen.</p>`}</div>`,"Diesen Monat und die letzten 8 Wochen.");
        }else h+=sec("gym","Training",`<div class="st-grp"><p class="fp-empty">${me?"Du teilst dein Training gerade nicht mit Freunden.":`${first} teilt das Training gerade nicht.`}</p></div>`,me?"Freigeben kannst du es auf der Seite Gym.":"");
        if(!me&&isFriend) h+=`<div class="st-grp fp-danger"><button type="button" class="st-row" id="fpRemove">Freund entfernen</button></div>`;
        if(!me&&!isFriend) h+=`<p class="fp-foot">Ihr seid nicht mehr befreundet.</p>`;
        h+=`</div>`;
      }
      show(name,"",h,true);
      const hd=screen.querySelector(".auth-head"), close=()=>{ fpUid=null; hide(); };
      if(hd){ const h2=hd.querySelector("h2"); if(h2) h2.outerHTML=fpBack?`<button type="button" class="fp-back" id="fpBack"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 5l-7 7 7 7" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/></svg>${fpBack==="profile"?"Profil":"Freunde"}</button>`:`<span></span>`;
        hd.insertAdjacentHTML("beforeend",'<button type="button" class="auth-done" id="fpDone">Fertig</button>'); }
      $a("#fpDone").onclick=close;
      const bk=$a("#fpBack"); if(bk) bk.onclick=()=>{ const b=fpBack; fpUid=null; b==="profile"?profileView():friendsView(); };
      screen.querySelector(".auth-card").classList.add("fp-card");
      if(!d) return;
      // Titelbilder der Rezepte nachladen
      if(d.recipes) screen.querySelectorAll(".fp-img[data-ph]").forEach(el=>{ const id=el.dataset.ph; if(!id) return;
        db.ref(`spaces/${d.recipes.sid}/photos/${id}`).once("value").then(s=>{ const v=s.val(); if(typeof v==="string"&&v.startsWith("data:image/")){ el.innerHTML=`<img src="${v}" alt="">`; } }).catch(()=>{}); });
      const goRez=hash=>{ if(type==="recipes"&&window.OursRezHash){ hide(); fpUid=null; window.OursRezHash(hash); } else location.href="rezepte.html#"+hash; };
      screen.querySelectorAll("[data-rez]").forEach(b=>b.onclick=()=>goRez(`frr~${fid}~${d.recipes.sid}~${b.dataset.rez}`));
      const all=$a("#fpRezAll"); if(all) all.onclick=()=>goRez(`prof~${fid}`);
      const rz=$a("#fpRez"); if(rz) rz.onclick=()=>{ if(d.recipes) goRez(`prof~${fid}`); };
      const inv=$a("#fpInv"); if(inv) inv.onclick=()=>fpActionSheet(`${name} einladen zu …`,d.invite.map(x=>({html:`<span class="fp-dot" style="background:${G(x.t).color}">${G(x.t).ic}</span>${esc(G(x.t).label)}${fpSent[x.t]?" · gesendet":""}`,off:!!fpSent[x.t],act:async()=>{
        try{ await inviteTo(fid,x.t,x.sid); fpSent[x.t]=1; fpToast(`Einladung zu ${G(x.t).label} gesendet`); }catch(e){ fpToast("Die Einladung hat nicht geklappt."); } }})));
      const rmv=()=>fpActionSheet(`${name} als Freund entfernen? Ihr seht dann keine Rezepte und Trainings mehr voneinander.`,[{label:"Freund entfernen",red:true,act:async()=>{ await removeFriend(fid); fpUid=null; friendsView(); }}]);
      const more=$a("#fpMore"); if(more) more.onclick=()=>fpActionSheet(name,[
        ...(okPhoto(pb.photo)?[{label:"Profilbild ansehen",act:()=>{ const o=document.createElement("div"); o.className="fp-zoom"; o.innerHTML=`<img src="${pb.photo}" alt="Profilbild von ${esc(name)}">`; o.onclick=()=>o.remove(); document.body.appendChild(o); }}]:[]),
        {label:"Freund entfernen",red:true,act:rmv}]);
      const rm=$a("#fpRemove"); if(rm) rm.onclick=rmv;
    }
    function fpToast(t){ const o=document.createElement("div"); o.className="fp-toast"; o.textContent=t; document.body.appendChild(o); setTimeout(()=>o.classList.add("out"),1800); setTimeout(()=>o.remove(),2200); }
    // Freund direkt zu dieser Liste einladen (landet bei ihm unter "Freunde")
    async function inviteFriend(fid){ await inviteTo(fid,type,sid); }

    /* ---------- Seite ohne Bereich: neu anlegen ---------- */
    function setupView(problem){
      hide();
      const wrap=document.querySelector(".wrap"), head=document.querySelector("header");
      if(!setupEl){ setupEl=document.createElement("div"); setupEl.className="auth-setup"; wrap.style.position="relative"; wrap.appendChild(setupEl); }
      setupEl.style.top=(head.offsetTop+head.offsetHeight)+"px";
      const cnt=document.getElementById("count"); if(cnt) cnt.textContent="";
      let oldCode=null; try{ oldCode=localStorage.getItem("dateideen.code"); }catch(e){}
      setupEl.innerHTML=`<div class="box">
        <h3>${esc(PAGE.empty)}</h3>
        ${problem?`<p class="auth-msg err">${esc(problem)}</p>`:""}
        <p class="auth-note">${esc(PAGE.hint)}</p>
        ${oldCode?`<label class="auth-check"><input type="checkbox" id="setMig" checked> Bisherige ${esc(PAGE.label)} von diesem Gerät übernehmen</label>`:""}
        <p class="auth-msg" id="authMsg" hidden></p>
        <button class="auth-btn" type="button" id="setNew">${PAGE.type==="chores"?"Neuen Haushalt anlegen":PAGE.type==="budget"?"Finanzen anlegen":`${esc(PAGE.noun)} anlegen`}</button>
        <p class="auth-note">Hat dich jemand eingeladen? Dann öffne einfach den Einladungslink.</p>
      </div>`;
      setupEl.hidden=false;
      setupEl.querySelector("#setNew").onclick=async()=>{
        const btn=setupEl.querySelector("#setNew"); btn.disabled=true; msg("Wird angelegt …",false,setupEl);
        const id=rand(20);
        try{
          await db.ref(`spaces/${id}/access/${user.uid}`).set("owner");
          await db.ref(`spaces/${id}/meta`).set({type,owner:user.uid,createdAt:Date.now()});
          const mig=setupEl.querySelector("#setMig");
          if(mig && mig.checked && oldCode){ msg("Bisherige Daten werden übernommen …",false,setupEl); await migrate(oldCode,id); }
          await db.ref(`users/${user.uid}/spaces/${type}`).set(id);
          ready(id);
        }catch(err){ msg("Das Anlegen hat nicht geklappt. Prüf die Internetverbindung und die Regeln in Firebase.",true,setupEl); btn.disabled=false; }
      };
    }
    // alte Daten vom geheimen Link übernehmen, nur was zu dieser Seite gehört
    async function migrate(code,id){
      if(type==="budget"){
        const b=(await db.ref(`lists/${code}/budget`).once("value")).val();
        if(b) await db.ref(`spaces/${id}`).update(b);
        return;
      }
      const out={};
      for(const k of PAGE.keys){ const v=(await db.ref(`lists/${code}/${k}`).once("value")).val(); if(v!=null) out[k]=v; }
      const ids=new Set();
      if(out.ideas) Object.values(out.ideas).forEach(i=>(Array.isArray(i.photos)?i.photos:[]).forEach(p=>ids.add(p)));
      if(out.recipes) Object.values(out.recipes).forEach(r=>{ if(r.cover) ids.add(r.cover); });
      if(ids.size){ out.photos={}; for(const p of ids){ const v=(await db.ref(`lists/${code}/photos/${p}`).once("value")).val(); if(v) out.photos[p]=v; } }
      if(Object.keys(out).length) await db.ref(`spaces/${id}`).update(out);
    }

    /* ---------- Einladung annehmen ---------- */
    // wie viele Einträge eine Liste hat (für die Frage beim Beitreten)
    async function countData(id){
      const d=DATA[type]; if(!d) return 0;
      try{ return Object.keys((await db.ref(`spaces/${id}/${d.keys[0]}`).once("value")).val()||{}).length; }catch(e){ return 0; }
    }
    async function join(j,current,mode){
      if(current && current!==j.sid && !mode){
        const n=await countData(current), d=DATA[type], w=d?d.word:["Eintrag","Einträge"];
        if(n>0){
          show(`Einladung zu ${PAGE.label}`,"",`<p class="auth-note">Du hast schon eine eigene ${esc(PAGE.noun)} mit <b>${n} ${n===1?w[0]:w[1]}</b>. Was soll damit passieren?</p>
            <button class="auth-btn" type="button" id="jYes">Mitnehmen und zusammenlegen</button>
            <p class="auth-note">Deine ${w[1]} kommen in die gemeinsame ${esc(PAGE.noun)}. Sie gehört dann euch beiden. Wenn du später austrittst, nimmst du alles mit.</p>
            <button class="auth-btn alt" type="button" id="jDrop">Nicht mitnehmen und löschen</button>
            <p class="auth-note">Du trittst ohne deine ${w[1]} bei. Deine bisherige ${esc(PAGE.noun)} wird gelöscht.</p>
            <button class="auth-link" type="button" id="jNo">Abbrechen, bei meiner bleiben</button>`);
          $a("#jYes").onclick=()=>{ $a("#jYes").disabled=true; $a("#jYes").textContent="Wird zusammengelegt …"; join(j,current,"merge"); };
          $a("#jDrop").onclick=()=>{ const b=$a("#jDrop"); if(b.dataset.sure!=="1"){ b.dataset.sure="1"; b.textContent=`Wirklich löschen? ${n} ${n===1?w[0]:w[1]} gehen verloren.`; return; }
            b.disabled=true; join(j,current,"drop"); };
          $a("#jNo").onclick=()=>{ clearHash(); hide(); open(current); };
          return;
        }
        mode="drop";   // eigene Liste ist leer: einfach wechseln
      }
      try{
        await db.ref(`spaces/${j.sid}/access/${user.uid}`).set(j.code);
        await db.ref(`spaces/${j.sid}/meta/owners/${user.uid}`).set(true).catch(()=>{});   // gehört dann allen gemeinsam
        if(current && current!==j.sid){
          if(mode==="merge") await copyData(current,j.sid);
          // alte Liste aufräumen: löschen, wenn sonst niemand drin war, sonst nur selbst austreten
          try{ const acc=(await db.ref(`spaces/${current}/access`).once("value")).val()||{};
            if(Object.keys(acc).length<=1) await db.ref(`spaces/${current}`).remove();
            else { await db.ref(`spaces/${current}/profiles/${user.uid}`).remove(); await db.ref(`spaces/${current}/meta/owners/${user.uid}`).remove().catch(()=>{}); await db.ref(`spaces/${current}/access/${user.uid}`).remove(); } }catch(e){}
        }
        await db.ref(`users/${user.uid}/spaces/${type}`).set(j.sid);
        await db.ref(`spaces/${j.sid}/invites/${j.code}`).remove().catch(()=>{});   // Link gilt nur einmal
        clearHash(); ready(j.sid);
      }catch(err){ clearHash(); if(current) open(current); else setupView("Der Einladungslink ist ungültig oder wurde zurückgezogen."); }
    }
    let confirm_=false;
    // Alle Daten dieser Seite samt Fotos von einer Liste in eine andere kopieren (Vorhandenes bleibt)
    async function copyData(from,to){
      const d=DATA[type]; if(!d) return;
      const photos=new Set();
      for(const key of d.keys){
        const src=(await db.ref(`spaces/${from}/${key}`).once("value")).val(); if(!src) continue;
        const dst=(await db.ref(`spaces/${to}/${key}`).once("value")).val()||{};
        const out={};
        if(key==="week"){   // Gym-Wochenplan: Übungen je Tag zusammenführen
          const A=Array.isArray(src)?Object.assign({},src):src, B=Array.isArray(dst)?Object.assign({},dst):dst;
          for(const [day,v] of Object.entries(A)){ if(!v) continue; const b=B[day];
            if(!b) out[day]=v; else out[day]={title:b.title||v.title||null,ex:[...new Set([...(b.ex||[]),...(v.ex||[])])]}; }
        }else if(key==="log"){   // abgehakte Übungen je Datum zusammenführen
          for(const [day,v] of Object.entries(src)) out[day]={...(v||{}),...(dst[day]||{})};
        }else if(key==="rooms"||key==="cats"){   // eigene Namen: doppelte weglassen
          const have=new Set(Object.values(dst));
          for(const [k,v] of Object.entries(src)) if(!have.has(v) && !dst[k]) out[k]=v;
        }else{
          for(const [k,v] of Object.entries(src)){ if(dst[k] || !v) continue; out[k]=v;
            if(v.cover && /^[0-9a-f]{32}$/.test(v.cover)) photos.add(v.cover);
            if(Array.isArray(v.photos)) v.photos.forEach(p=>{ if(/^[0-9a-f]{32}$/.test(p)) photos.add(p); }); }
        }
        if(Object.keys(out).length) await db.ref(`spaces/${to}/${key}`).update(out);
      }
      for(const p of photos){ const ph=(await db.ref(`spaces/${from}/photos/${p}`).once("value")).val(); if(ph) await db.ref(`spaces/${to}/photos/${p}`).set(ph); }
    }

    async function open(id){
      try{ await db.ref(`spaces/${id}/meta`).once("value"); ready(id); }
      catch(err){ await db.ref(`users/${user.uid}/spaces/${type}`).remove().catch(()=>{}); setupView("Du hast keinen Zugriff mehr auf diese Liste. Leg eine neue an oder lass dich wieder einladen."); }
    }
    function ready(id){
      sid=id; hide(); if(setupEl) setupEl.hidden=true; updateMenu();
      db.ref(`spaces/${id}/profiles/${user.uid}`).update({name:profile.name||user.email.split("@")[0],email:user.email}).catch(()=>{});
      if(started) return; started=true;
      cb(db.ref("spaces/"+id),{uid:user.uid,sid:id,email:user.email,name:profile.name});
    }

    auth.onAuthStateChanged(async u=>{
      if(!u){ if(user){ location.reload(); return; } loginView(parseJoin()||/^#friend-/.test(location.hash)?"register":"login"); return; }
      user=u;
      if(bootT) clearTimeout(bootT); bootT=setTimeout(()=>{ bootT=null; if(!started) show(PAGE.label,"",`<p class="auth-note">Lädt …</p>`); },1500);
      try{
        pubDb=db;
        profile=(await db.ref(`users/${u.uid}/profile`).once("value")).val()||{};
        if(!profile.name){
          let n=""; try{ n=sessionStorage.getItem("auth.newName")||""; sessionStorage.removeItem("auth.newName"); }catch(e){}
          profile.name=n||u.displayName||u.email.split("@")[0];
          await db.ref(`users/${u.uid}/profile/name`).set(profile.name);
        }
        try{ const pb=(await db.ref(`pub/${u.uid}`).once("value")).val()||{}; pubCache.set(u.uid,pb);
          if(pb.name!==profile.name) await db.ref(`pub/${u.uid}/name`).set(profile.name); pubCache.get(u.uid).name=profile.name; }catch(e){}
        window.Auth._profileView=profileView; window.Auth._friendProfile=uid=>friendProfile(uid,null); window.Auth.me=u.uid;
        installMenu();
        if(type!=="budget"){ setTimeout(()=>OursBank.auto(),1500); document.addEventListener("visibilitychange",()=>{ if(!document.hidden) OursBank.auto(); }); }
        OursLook._save=(p,v)=>db.ref(`users/${u.uid}/settings/look/${p}`).set(Object.keys(v).length?v:null).catch(()=>{});
        db.ref(`users/${u.uid}/settings`).on("value",s=>{ const v=s.val()||{};
          Object.entries(KC_KEY).forEach(([t,k])=>applyKcal(t,typeof v[k]==="boolean"?v[k]:v.kcal===true));
          if(v.theme&&window.OursTheme&&v.theme!==OursTheme.pref) OursTheme.set(v.theme,false); OursLook._load(v.look); OursPush._load(v.push); },()=>{});
        try{ await ensureFriendCode(); watchFriends(); }catch(e){}
        const fr=location.hash.match(/^#friend-([A-Za-z0-9]{6,12})$/);
        if(fr){ clearHash(); setTimeout(async()=>{ let r; try{ r=await sendRequest(fr[1]); }catch(e){ r={err:"Die Anfrage hat nicht geklappt."}; } friendsView(r.err||r.ok,!!r.err); },400); }
        if(PAGE.noSpace){ hide(); updateMenu(); if(!started){ started=true; cb(null,{uid:u.uid,email:u.email,name:profile.name,db}); } return; }
        const current=(await db.ref(`users/${u.uid}/spaces/${type}`).once("value")).val();
        const j=parseJoin();
        if(j){ await join(j,current); return; }
        if(current){ await open(current); return; }
        setupView();
      }catch(err){
        show(PAGE.label,"",`<p class="auth-msg err">Die Daten konnten nicht geladen werden. Prüf die Internetverbindung und die Regeln in Firebase.</p>
          <button class="auth-btn" type="button" onclick="location.reload()">Neu laden</button>
          <button class="auth-link" type="button" id="authOut">Abmelden</button>`);
        $a("#authOut").onclick=()=>auth.signOut();
      }
    });
  }};
})();
