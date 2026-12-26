// Shared simulation core for the TouchScreenDash prototypes (display + settings app).
// Both artifacts ship an identical copy of this file.
// The three looks (Family, Orbit, Console) follow the system widgets of Dashledge (MIT), redrawn here from scratch.
window.TSD = (() => {
  const MONITORS = [
    { id: 'xeneon', name: 'Corsair Xeneon Edge', w: 2560, h: 720, d: 14.5, detected: true },
    { id: 'bar123', name: '12,3″ FHD Bar', w: 1920, h: 720, d: 12.3 },
    { id: 'p156', name: '15,6″ Touch FHD', w: 1920, h: 1080, d: 15.6 },
    { id: 't101', name: '10,1″ Touch', w: 1280, h: 800, d: 10.1 }
  ];
  const NAV_PX = { s: 60, l: 88 };
  const LOOKS = [['family', 'Family'], ['orbit', 'Orbit'], ['console', 'Console']];
  const RATES = [[1, 'Live'], [2, '2 s'], [5, '5 s'], [10, '10 s'], [30, '30 s']];
  const FONTS = ['System', 'Inter', 'Hanken Grotesk'];
  const THEMES = [
    { name: 'Klar', glass: true, mode: 'dark', accent: '#ff9350', tint: 34, blur: 10, lens: 60, radius: 36, font: 'System' },
    { name: 'Getönt', glass: true, mode: 'dark', accent: '#ff9350', tint: 66, blur: 24, lens: 40, radius: 36, font: 'System' },
    { name: 'Hell', glass: true, mode: 'light', accent: '#d9480f', tint: 52, blur: 16, lens: 50, radius: 36, font: 'System' },
    { name: 'Ohne Glas', glass: false, mode: 'dark', accent: '#ff9350', tint: 100, blur: 10, lens: 60, radius: 28, font: 'System' }
  ];
  const ICONS = {
    mic: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>',
    bulb: '<path d="M9 18h6M10 21h4M12 3a6 6 0 0 0-4 10.5c.7.7 1 1.5 1 2.5h6c0-1 .3-1.8 1-2.5A6 6 0 0 0 12 3z"/>',
    cam: '<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>',
    term: '<rect x="3" y="4" width="18" height="16" rx="3"/><path d="M7 9l3 3-3 3M13 15h4"/>',
    play: '<path d="M7 5v14l11-7z" fill="currentColor"/>', pause: '<path d="M8 5v14M16 5v14" stroke-width="4"/>',
    next: '<path d="M5 6v12l8-6zM13 6v12l7-6z" fill="currentColor"/>', prev: '<path d="M19 6v12l-8-6zM11 6v12l-7-6z" fill="currentColor"/>',
    link: '<path d="M10 14a5 5 0 0 0 7 0l3-3a5 5 0 0 0-7-7l-1 1M14 10a5 5 0 0 0-7 0l-3 3a5 5 0 0 0 7 7l1-1"/>',
    home: '<path d="M3 11l9-7 9 7M5 10v10h14V10"/>', lock: '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
    clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    cpu: '<rect x="6" y="6" width="12" height="12" rx="2"/><path d="M9 2v4M15 2v4M9 18v4M15 18v4M2 9h4M2 15h4M18 9h4M18 15h4"/>',
    gpu: '<rect x="2" y="6" width="20" height="12" rx="2"/><circle cx="8.5" cy="12" r="3"/><path d="M15 10h4M15 14h4"/>',
    temp: '<path d="M14 14.5V5a2 2 0 0 0-4 0v9.5a4 4 0 1 0 4 0z"/>',
    ram: '<rect x="3" y="7" width="18" height="10" rx="1"/><path d="M7 17v3M12 17v3M17 17v3M7 10v4M12 10v4M17 10v4"/>',
    net: '<path d="M7 20V5M3 9l4-4 4 4M17 4v15M13 15l4 4 4-4"/>',
    disk: '<path d="M5 5h14l2 9v5H3v-5zM3 14h18M17 17h.01"/>', list: '<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>',
    text: '<path d="M4 6h16M4 12h10M4 18h13"/>', key: '<rect x="4" y="4" width="16" height="16" rx="4"/><circle cx="12" cy="12" r="3"/>',
    sun: '<circle cx="8" cy="8" r="3"/><path d="M8 2v1M2 8h1M4 4l.7.7M12 4l-.7.7"/><path d="M8 19h9a4 4 0 0 0 0-8 5.5 5.5 0 0 0-10.5 1.8A3.2 3.2 0 0 0 8 19z"/>',
    note: '<path d="M9 18V5l11-2v13"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="17.5" cy="16" r="2.5"/>',
    cal: '<rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/>'
  };
  const KEY_ICONS = [['mic', 'Mikrofon'], ['bulb', 'Licht'], ['cam', 'Kamera'], ['term', 'Terminal'], ['play', 'Play'], ['link', 'Link'], ['home', 'Haus'], ['lock', 'Schloss']];
  const ACTIONS = [['url', 'Website öffnen'], ['app', 'App starten'], ['shortcut', 'Kurzbefehl'], ['hotkey', 'Tastenkürzel'], ['shell', 'Shell-Befehl'], ['ha', 'Home Assistant'], ['media', 'Medien'], ['page', 'Seite wechseln']];
  // 'app' falls back to the symbol when the action has no app or its icon is unknown.
  const KEY_SRC = [['app', 'App-Icon'], ['sym', 'Symbol'], ['img', 'Eigenes Bild']];
  const APPS = window.TSD_APPS || [];
  function appIcon(s) {
    const name = s.action === 'shortcut' ? 'Kurzbefehle' : s.action === 'app' ? s.param : '', n = name.trim().replace(/\.app$/i, '').toLowerCase();
    return n ? APPS.find((a) => a.names.some((x) => x.toLowerCase() === n))?.src || '' : '';
  }
  const VOLS = [['Macintosh HD', 2000, 61], ['Archiv', 8000, 68], ['Time Machine', 4000, 44]];
  // looks: the widget offers Family/Orbit/Console. settings: fields the editor renders.
  const CATALOG = {
    cpu: { name: 'CPU', cat: 'sys', desc: 'Auslastung je Kern', size: [4, 5], min: [2, 1], icon: 'cpu', looks: true, settings: [] },
    gpu: { name: 'GPU', cat: 'sys', desc: 'Auslastung mit Verlauf', size: [4, 5], min: [2, 1], icon: 'gpu', looks: true, settings: [] },
    ram: { name: 'Speicher', cat: 'sys', desc: 'Belegung und Swap', size: [4, 5], min: [2, 1], icon: 'ram', looks: true, settings: [] },
    disk: { name: 'Festplatte', cat: 'sys', desc: 'Freier Platz je Volume', size: [3, 5], min: [2, 1], icon: 'disk', looks: true,
      settings: [{ k: 'vol', l: 'Volume', t: 'enum', o: VOLS.map((v) => [v[0], v[0]]), d: VOLS[0][0] }] },
    net: { name: 'Netzwerk', cat: 'sys', desc: 'Download und Upload', size: [3, 5], min: [2, 1], icon: 'net', looks: true, settings: [] },
    temp: { name: 'Temperatur', cat: 'sys', desc: 'Sensoren mit Warnschwelle', size: [3, 3], min: [2, 1], icon: 'temp', looks: true,
      settings: [{ k: 'warn', l: 'Warnschwelle (°C)', t: 'num', min: 40, max: 110, d: 80 }] },
    procs: { name: 'Prozesse', cat: 'sys', desc: 'Größte Verbraucher', size: [4, 4], min: [3, 2], icon: 'list', looks: true, settings: [] },
    clock: { name: 'Uhr', cat: 'day', desc: 'Uhrzeit und Datum', size: [4, 2], min: [2, 1], icon: 'clock', looks: true,
      settings: [{ k: 'date', l: 'Datum anzeigen', t: 'bool', d: true }, { k: 'digital', l: 'Uhrzeit als Text anzeigen', t: 'bool', d: true, look: 'orbit' }, { k: 'seconds', l: 'Sekunden anzeigen', t: 'bool', d: false }] },
    weather: { name: 'Wetter', cat: 'day', desc: '24-Stunden-Verlauf', size: [4, 3], min: [2, 1], icon: 'sun', looks: true,
      settings: [{ k: 'city', l: 'Ort', t: 'text', d: 'Köln' }] },
    cal: { name: 'Kalender', cat: 'day', desc: 'Nächste Termine', size: [5, 3], min: [3, 2], icon: 'cal', settings: [] },
    media: { name: 'Musik', cat: 'day', desc: 'Titel und Steuerung', size: [5, 2], min: [3, 2], icon: 'note', settings: [] },
    text: { name: 'Notiz', cat: 'day', desc: 'Freier Text', size: [4, 2], min: [2, 1], icon: 'text', settings: [{ k: 'text', l: 'Text', t: 'area', d: 'Notiz' }] },
    key: { name: 'Taste', cat: 'act', desc: 'Aktion wie beim Stream Deck', size: [2, 2], min: [1, 1], icon: 'key',
      settings: [{ k: 'label', l: 'Beschriftung', t: 'text', d: 'Taste' }, { k: 'src', l: 'Bildquelle', t: 'enum', o: KEY_SRC, d: 'app' }, { k: 'icon', l: 'Symbol', t: 'enum', o: KEY_ICONS, d: 'term' }, { k: 'img', l: 'Eigenes Bild', t: 'img', d: '' },
        { k: 'action', l: 'Aktion', t: 'enum', o: ACTIONS, d: 'app' }, { k: 'param', l: 'Parameter', t: 'text', d: '' },
        { k: 'toggle', l: 'Umschalter (an/aus)', t: 'bool', d: false }] }
  };
  const CATS = [['all', 'Alle'], ['sys', 'System'], ['day', 'Alltag'], ['act', 'Aktionen']];
  const NAV_KINDS = [['cpu', 'CPU'], ['ram', 'RAM'], ['temp', 'Temperatur'], ['net', 'Netzwerk'], ['clock', 'Uhr']];

  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
  const nf = (v, d = 0) => Number(v).toLocaleString('de-DE', { minimumFractionDigits: d, maximumFractionDigits: d });
  const icon = (name, cls = '') => `<svg class="${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[name] || ICONS.key}</svg>`;
  const uid = () => 'w' + Math.random().toString(36).slice(2, 9);

  // Grid geometry from the physical panel size; the nav bar takes its pixels off the widget area.
  function geo(mon, cellMm, nav) {
    const ppi = Math.hypot(mon.w, mon.h) / mon.d, wmm = mon.w / ppi * 25.4, hmm = mon.h / ppi * 25.4;
    const navPx = NAV_PX[nav] ?? NAV_PX.s, areaH = mon.h - navPx;
    const cols = Math.max(1, Math.round(wmm / cellMm)), rows = Math.max(1, Math.round(hmm * areaH / mon.h / cellMm));
    return { ppi, wmm, hmm, cols, rows, navPx, areaH, cellPx: Math.min(mon.w / cols, areaH / rows) };
  }
  const hit = (a, b) => a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
  const free = (c, items, cols, rows) => c.x >= 0 && c.y >= 0 && c.x + c.w <= cols && c.y + c.h <= rows
    && !items.some((o) => o.id !== c.id && !o.hidden && hit(c, o));
  function spot(w, h, items, cols, rows) {
    for (let y = 0; y + h <= rows; y++) for (let x = 0; x + w <= cols; x++) {
      if (free({ id: '_', x, y, w, h }, items, cols, rows)) return { x, y, w, h };
    }
    return null;
  }
  // Re-places widgets for a new grid; what no longer fits is hidden, never deleted.
  function fit(items, cols, rows) {
    const placed = [];
    for (const it of items) {
      const w = Math.min(it.w, cols), h = Math.min(it.h, rows);
      let c = { ...it, w, h, x: Math.min(it.x, cols - w), y: Math.min(it.y, rows - h), hidden: false };
      if (!free(c, placed, cols, rows)) {
        const s = spot(w, h, placed, cols, rows);
        c = s ? { ...c, x: s.x, y: s.y } : { ...it, hidden: true };
      }
      placed.push(c);
    }
    return placed;
  }

  const settingsFor = (kind, s = {}) => Object.fromEntries(CATALOG[kind].settings.map((f) => [f.k, s[f.k] ?? f.d]));
  function makeItem(kind, x, y, w, h, s = {}, extra = {}) {
    const c = CATALOG[kind];
    return { id: uid(), kind, x, y, w: w ?? c.size[0], h: h ?? c.size[1], title: c.name, look: 'family', rate: 1, accent: null, tint: null, s: settingsFor(kind, s), on: false, ...extra };
  }
  const wall = (id) => ({ type: 'wall', wall: id, c1: '#1b4f9c', c2: '#0a1638', img: null, dim: 0 });
  function defaultProfile() {
    const k = (x, y, label, ic, action, param, toggle = false, on = false) => makeItem('key', x, y, 2, 2, { label, icon: ic, action, param, toggle }, { on });
    const five = (look, list) => { let x = 0; return list.map(([kind, w, accent]) => { const it = makeItem(kind, x, 0, w, 5, {}, { look, accent: accent || null }); x += w; return it; }); };
    return {
      format: 'touchscreendash.profile', version: 2,
      display: { monitor: 'xeneon', cellMm: 20 },
      nav: { size: 's', rotate: 0, widgets: [{ kind: 'cpu', side: 'left' }, { kind: 'ram', side: 'left' }, { kind: 'temp', side: 'right' }, { kind: 'clock', side: 'right' }] },
      theme: { ...THEMES[0] },
      pages: [
        { id: 'p1', name: 'System', bg: wall('welle'), items: five('family', [['cpu', 4], ['gpu', 4], ['ram', 4], ['disk', 3], ['net', 3]]) },
        { id: 'p2', name: 'Umlauf', bg: wall('abend'), items: five('orbit', [['cpu', 4, '#c9f27b'], ['gpu', 4, '#b9adff'], ['ram', 4, '#ff9ec0'], ['disk', 3, '#ffc861'], ['net', 3, '#5fe0d0']]) },
        { id: 'p3', name: 'Telemetrie', bg: wall('graphit'), items: five('console', [['cpu', 4], ['gpu', 4], ['ram', 4], ['procs', 3], ['net', 3]]) },
        { id: 'p4', name: 'Schreibtisch', bg: wall('kueste'), items: [
          makeItem('clock', 0, 0, 4, 2), makeItem('weather', 0, 2, 4, 3), makeItem('media', 4, 0, 5, 2, {}, { on: true }), makeItem('cal', 4, 2, 5, 3),
          k(9, 0, 'Mikro', 'mic', 'hotkey', '⌘⇧M', true), k(11, 0, 'Licht', 'bulb', 'ha', 'light.buero', true, true),
          k(9, 2, 'Terminal', 'term', 'app', 'Terminal'), k(11, 2, 'System', 'home', 'page', 'System'), makeItem('disk', 9, 4, 3, 1),
          makeItem('key', 12, 4, 1, 1, { label: 'Fokus', action: 'shortcut', param: 'Fokus 1 Stunde' }),
          makeItem('procs', 13, 0, 5, 3, {}, { look: 'orbit' }), makeItem('temp', 13, 3, 5, 2, {}, { look: 'console' })] }
      ]
    };
  }

  // Imported profiles are untrusted: validate structure, clamp every number, allow-list every enum.
  const HEX = /^#[0-9a-f]{6}$/i, IMG = /^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/=]+$/, IMG_MAX = 3e6, ICON_MAX = 4e5;
  const num = (v, d, lo, hi) => clamp(Number.isFinite(Number(v ?? d)) ? Number(v ?? d) : d, lo, hi);
  function checkTheme(t) {
    if (!t || !HEX.test(t.accent || '')) throw new Error('Akzentfarbe fehlt oder ist kein #RRGGBB-Wert');
    return { name: String(t.name || 'Import').slice(0, 40), glass: t.glass !== false, mode: t.mode === 'light' ? 'light' : 'dark', accent: t.accent, tint: num(t.tint, 34, 0, 100),
      blur: num(t.blur, 10, 0, 40), lens: num(t.lens, 60, 0, 100), radius: num(t.radius, 36, 0, 60), font: FONTS.includes(t.font) ? t.font : 'System' };
  }
  function checkSettings(kind, s) {
    return Object.fromEntries(CATALOG[kind].settings.map((f) => {
      const v = s?.[f.k];
      if (f.t === 'bool') return [f.k, v === undefined ? f.d : !!v];
      if (f.t === 'num') return [f.k, num(v, f.d, f.min, f.max)];
      if (f.t === 'img') { if (v && (String(v).length > ICON_MAX || !IMG.test(v))) throw new Error('Tastenbild ungültig oder zu groß'); return [f.k, v ? String(v) : '']; }
      if (f.t === 'enum') return [f.k, f.o.some((o) => o[0] === v) ? v : f.d];
      return [f.k, String(v ?? f.d).slice(0, 400)];
    }));
  }
  function checkProfile(j) {
    if (!j || j.format !== 'touchscreendash.profile' || j.version !== 2) throw new Error('Kein TouchScreenDash-Profil der Version 2');
    if (!MONITORS.some((m) => m.id === j.display?.monitor)) throw new Error('Unbekanntes Display „' + String(j.display?.monitor).slice(0, 40) + '“');
    if (!Array.isArray(j.pages) || !j.pages.length || j.pages.length > 20) throw new Error('1 bis 20 Seiten erwartet');
    const nav = j.nav || {}, ids = new Set();
    return {
      format: j.format, version: 2,
      display: { monitor: j.display.monitor, cellMm: num(j.display.cellMm, 20, 14, 30) },
      nav: { size: nav.size === 'l' ? 'l' : 's', rotate: num(nav.rotate, 0, 0, 600),
        widgets: (Array.isArray(nav.widgets) ? nav.widgets : []).filter((w) => NAV_KINDS.some((n) => n[0] === w?.kind)).slice(0, 6).map((w) => ({ kind: w.kind, side: w.side === 'right' ? 'right' : 'left' })) },
      theme: checkTheme(j.theme),
      pages: j.pages.map((p, i) => ({
        id: String(p?.id || 'p' + i).slice(0, 40), name: String(p?.name || 'Seite ' + (i + 1)).slice(0, 40), bg: checkBg(p?.bg),
        items: (Array.isArray(p?.items) ? p.items : []).filter((it) => Object.hasOwn(CATALOG, it?.kind)).slice(0, 80).map((it) => {
          let id = String(it.id || uid()).slice(0, 40); if (ids.has(id)) id = uid(); ids.add(id);
          return { id, kind: it.kind, x: num(it.x | 0, 0, 0, 99), y: num(it.y | 0, 0, 0, 99), w: num(it.w | 0, 1, 1, 99), h: num(it.h | 0, 1, 1, 99),
            title: String(it.title ?? '').slice(0, 60), look: LOOKS.some((l) => l[0] === it.look) ? it.look : 'family', rate: RATES.some((r) => r[0] === it.rate) ? it.rate : 1,
            accent: HEX.test(it.accent || '') ? it.accent : null, tint: it.tint == null ? null : num(it.tint, 34, 0, 100), s: checkSettings(it.kind, it.s), on: !!it.on };
        })
      }))
    };
  }

  // Wallpapers are drawn, so the glass has real structure to refract.
  const WALLS = {
    welle: ['Welle', ['#0a1f5c', '#5cc3f2'], ['#8fe3ff', '#2f86e0', '#1b5ccc', '#113f9e', '#0a2770', '#061748'], [1900, 150, '#e9fbff']],
    abend: ['Abendrot', ['#2a1050', '#ff9a6b'], ['#ffc18a', '#f0657a', '#b83c86', '#7a2a86', '#481c6c', '#240f46'], [620, 250, '#fff0d0']],
    kueste: ['Küste', ['#0f5a73', '#ffe0ad'], ['#c9f0df', '#4fc3b8', '#1f97a5', '#127088', '#0c4c68', '#072f47'], [1500, 190, '#fffbe6']],
    graphit: ['Graphit', ['#16181d', '#5b626e'], ['#7d8592', '#4e5561', '#383e48', '#282d35', '#1a1e24', '#0e1115'], [2100, 170, '#c9d2de']],
    morgen: ['Morgen', ['#b9d8ff', '#fff1f3'], ['#ffffff', '#ffd3dc', '#f5b9d6', '#cfb4ee', '#a9b6f3', '#8fb0ee'], [900, 210, '#ffffff']]
  };
  const wallCache = {};
  function wallURL(id) {
    if (wallCache[id]) return wallCache[id];
    const [, sky, cols, sun] = WALLS[id];
    const waves = cols.map((c, i) => {
      const y = 210 + i * 92, a = 150 - i * 12, s = (i * 430) % 900 - 500, next = cols[Math.min(i + 1, cols.length - 1)];
      const top = `M${s - 700} ${y + a} C${s - 200} ${y - a} ${s + 300} ${y - a * 1.3} ${s + 800} ${y + a * .3} S${s + 1700} ${y + a * 1.5} ${s + 2200} ${y - a * .2} S${s + 3200} ${y - a} ${s + 3900} ${y + a * .6}`;
      return `<linearGradient id="g${i}" x1="0" y1="0" x2=".25" y2="1"><stop stop-color="${c}"/><stop offset=".75" stop-color="${next}"/></linearGradient><path d="${top} V800 H-1300 Z" fill="url(#g${i})"/><path d="${top}" fill="none" stroke="#fff" stroke-opacity="${.5 - i * .06}" stroke-width="3"/>`;
    }).join('');
    const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2560 720" preserveAspectRatio="xMidYMid slice"><linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop stop-color="${sky[0]}"/><stop offset=".6" stop-color="${sky[1]}"/></linearGradient><radialGradient id="h"><stop stop-color="${sun[2]}" stop-opacity=".8"/><stop offset="1" stop-color="${sun[2]}" stop-opacity="0"/></radialGradient><path d="M0 0H2560V720H0z" fill="url(#s)"/><circle cx="${sun[0]}" cy="${sun[1]}" r="420" fill="url(#h)"/><circle cx="${sun[0]}" cy="${sun[1]}" r="86" fill="${sun[2]}"/>${waves}</svg>`;
    return (wallCache[id] = `url('data:image/svg+xml,${encodeURIComponent(svg).replace(/'/g, '%27').replace(/\(/g, '%28').replace(/\)/g, '%29')}')`);
  }
  const BG_TYPES = [['wall', 'Motiv'], ['color', 'Farbe'], ['v', 'Verlauf'], ['image', 'Eigenes Bild']];
  function checkBg(bg) {
    if (!bg || !BG_TYPES.some((t) => t[0] === bg.type)) return wall('welle');
    if (bg.img && (bg.img.length > IMG_MAX || !IMG.test(bg.img))) throw new Error('Hintergrundbild ungültig oder größer als 3 MB');
    return { type: bg.type, wall: Object.hasOwn(WALLS, bg.wall) ? bg.wall : 'welle', c1: HEX.test(bg.c1 || '') ? bg.c1 : '#1b4f9c', c2: HEX.test(bg.c2 || '') ? bg.c2 : '#0a1638', img: bg.img || null, dim: num(bg.dim, 0, 0, 80) };
  }
  // Single quotes only: the value is used inside style="…".
  function bgCSS(bg) {
    const dim = bg.dim ? `linear-gradient(rgba(0,0,0,${bg.dim / 100}),rgba(0,0,0,${bg.dim / 100})),` : '';
    if (bg.type === 'image' && bg.img && IMG.test(bg.img)) return `${dim}url('${bg.img}') center/cover no-repeat`;
    if (bg.type === 'color') return `${dim}linear-gradient(${bg.c1},${bg.c1})`;
    if (bg.type === 'v') return `${dim}linear-gradient(to bottom,${bg.c1},${bg.c2})`;
    return `${dim}${wallURL(bg.wall)} center/cover no-repeat`;
  }

  const themeCls = (t) => t.mode + (t.glass ? '' : ' flat');
  function themeVars(t) {
    const d = t.mode === 'dark';
    return `--a0:${t.accent};--ink:${d ? '#fff' : '#10131c'};--mut:${d ? 'rgba(255,255,255,.78)' : 'rgba(16,19,28,.74)'};--track:${d ? 'rgba(255,255,255,.17)' : 'rgba(16,19,28,.13)'};`
      + `--line:${d ? 'rgba(255,255,255,.2)' : 'rgba(16,19,28,.16)'};--hero:${d ? 'rgba(255,255,255,.88)' : 'rgba(16,19,28,.86)'};--heroInk:${d ? '#12141b' : '#fff'};--ok:${d ? '#8df0a5' : '#0b7a34'};--gl:${t.glass ? (d ? '14,18,34' : '255,255,255') : d ? '27,30,38' : '248,248,250'};--tint:${t.tint / 100};--blur:${t.blur}px;--r:${t.radius}px;`
      + `font-family:${t.font === 'System' ? '' : `'${t.font}',`}-apple-system,BlinkMacSystemFont,'SF Pro Display',Inter,system-ui,sans-serif;`;
  }

  // Liquid Glass edge refraction: a displacement map of a rounded slab, one per size.
  // Only Chromium renders url() inside backdrop-filter; other engines get blur + rim light.
  const LENS = /Chrome\//.test(navigator.userAgent), lenses = new Set();
  function lensURL(w, h, r, amount) {
    const id = `lg-${w}-${h}-${r}-${amount}`;
    if (lenses.has(id)) return `url(#${id})`;
    let host = document.getElementById('tsd-lenses');
    if (!host) { document.body.insertAdjacentHTML('beforeend', '<svg id="tsd-lenses" width="0" height="0" style="position:absolute" aria-hidden="true"></svg>'); host = document.getElementById('tsd-lenses'); }
    const q = 2, cw = Math.ceil(w / q), ch = Math.ceil(h / q), c = document.createElement('canvas'); c.width = cw; c.height = ch;
    const x2 = c.getContext('2d'), im = x2.createImageData(cw, ch), R = Math.min(r, w / 2, h / 2), bezel = Math.min(44, h / 3, w / 3);
    for (let y = 0; y < ch; y++) for (let x = 0; x < cw; x++) {
      const px = x * q + 1 - w / 2, py = y * q + 1 - h / 2, qx = Math.abs(px) - (w / 2 - R), qy = Math.abs(py) - (h / 2 - R);
      const cx = Math.max(qx, 0), cy = Math.max(qy, 0), len = Math.hypot(cx, cy), depth = R - len - Math.min(Math.max(qx, qy), 0);
      let nx = 0, ny = 0;
      if (len > 0) { nx = cx / len; ny = cy / len; } else if (qx > qy) nx = 1; else ny = 1;
      const t = clamp(1 - depth / bezel, 0, 1), k = t * t * t * 127, i = (y * cw + x) * 4;
      im.data[i] = 128 - Math.sign(px) * nx * k; im.data[i + 1] = 128 - Math.sign(py) * ny * k; im.data[i + 2] = 128; im.data[i + 3] = 255;
    }
    x2.putImageData(im, 0, 0);
    host.insertAdjacentHTML('beforeend', `<filter id="${id}" x="0" y="0" width="${w}" height="${h}" filterUnits="userSpaceOnUse" primitiveUnits="userSpaceOnUse" color-interpolation-filters="sRGB"><feImage href="${c.toDataURL()}" x="0" y="0" width="${w}" height="${h}" preserveAspectRatio="none" result="m"/><feDisplacementMap in="SourceGraphic" in2="m" scale="${amount * 3}" xChannelSelector="R" yChannelSelector="G"/></filter>`);
    lenses.add(id);
    return `url(#${id})`;
  }
  function glass(root, theme) {
    if (!LENS || !theme.glass || !theme.lens) return;
    const all = [...root.querySelectorAll('.glass')].map((e) => [e, e.offsetWidth, e.offsetHeight, parseFloat(getComputedStyle(e).borderRadius) || 0]);
    for (const [e, w, h, r] of all) if (w && h) e.style.backdropFilter = `blur(${theme.blur}px) ${lensURL(w, h, Math.round(r), theme.lens)} saturate(1.45)`;
  }

  // Simulated sensor values; the real app gets these from the core's data bus.
  const N = 60;
  function createSim() {
    const walk = (v, lo, hi, s) => clamp(v + (Math.random() - 0.5) * s, lo, hi);
    const wave = (a, b, f) => Array.from({ length: N }, (_, i) => clamp(a + b * Math.sin(i / f) + b * .5 * Math.sin(i / f * 2.7) + Math.random() * b * .4, 1, 97));
    const burst = (lo, hi) => { let v = lo; return Array.from({ length: N }, () => (v = Math.random() < .09 ? hi * (.5 + Math.random() / 2) : Math.max(lo * (.6 + Math.random()), v * .62))); };
    const m = { cpuH: wave(34, 16, 7), gpuH: wave(55, 22, 10), rxH: burst(.9, 8.6), txH: burst(.25, 1.9), wired: 6.8, app: 22.4, comp: 9.4, swap: 1.2, total: 64, temp: 58, gput: 51, ssd: 41, bat: 33, fan: 1240, now: new Date(),
      cores: Array.from({ length: 12 }, (_, c) => wave(c < 8 ? 44 - c * 2 : 16, 16, 5 + c % 4)),
      procs: [['Xcode', 42], ['Safari', 27], ['Docker', 18], ['WindowServer', 11], ['Claude', 8], ['Musik', 4], ['Mail', 2.4], ['Finder', 1.2]] };
    const sync = () => { m.cpu = m.cpuH.at(-1); m.gpu = m.gpuH.at(-1); m.rx = m.rxH.at(-1); m.tx = m.txH.at(-1); m.ram = m.wired + m.app + m.comp; };
    sync();
    const push = (k, v) => { m[k] = [...m[k].slice(1), v]; };
    return { m, tick() {
      push('cpuH', walk(m.cpu, 6, 92, 16)); push('gpuH', walk(m.gpu, 8, 95, 14));
      push('rxH', Math.random() < .09 ? 4 + Math.random() * 5 : Math.max(.3 + Math.random() * .9, m.rx * .62)); push('txH', Math.random() < .08 ? 1 + Math.random() : Math.max(.08 + Math.random() * .3, m.tx * .62));
      m.cores = m.cores.map((h, c) => [...h.slice(1), walk(h.at(-1) * .8 + (c < 8 ? m.cpu * 1.15 : m.cpu * .45) * .2, 2, 98, 18)]);
      m.app = walk(m.app, 18, 30, .5); m.comp = walk(m.comp, 7, 12, .3); m.temp = walk(m.temp, 44, 92, 4); m.gput = walk(m.gput, 38, 88, 3); m.ssd = walk(m.ssd, 36, 48, 1); m.fan = walk(m.fan, 900, 2600, 120);
      m.procs = m.procs.map(([n, v], i) => [n, walk(v, .3, 60 / (i + 1), 3)]); m.now = new Date(); sync();
    } };
  }

  // ---- Drawing helpers: every chart is one or two SVG paths, so a redraw per second stays cheap.
  const svgN = (w, h, inner, cls = 'plot') => `<svg class="${cls}" viewBox="0 0 ${w} ${h}" preserveAspectRatio="none" aria-hidden="true">${inner}</svg>`;
  const rect = (x, y, w, h) => `M${x.toFixed(1)} ${y.toFixed(1)}h${w.toFixed(1)}v${h.toFixed(1)}h${(-w).toFixed(1)}z`;
  const cells = (pct, n = 32, col = 'var(--acc)') => `<div class="cells" style="--n:${n}"><i style="width:${Math.round(clamp(pct, 0, 100) / 100 * n) / n * 100}%;background:${col}"></i></div>`;
  function blocks(vals, rows, max, col = 'var(--acc)') {
    let on = '', off = '';
    vals.forEach((v, i) => { const l = clamp(Math.ceil(v / max * rows), 1, rows); for (let r = 0; r < rows; r++) { const p = rect(i * 10 + 1, (rows - 1 - r) * 10 + 1, 8, 8); if (r < l) on += p; else off += p; } });
    return svgN(vals.length * 10, rows * 10, `<path d="${off}" fill="var(--track)" opacity=".6"/><path d="${on}" fill="${col}"/>`);
  }
  function heat(cores, n = 30) {
    const lv = ['', '', '', '', '', ''];
    cores.forEach((h, r) => h.slice(-n).forEach((v, i) => { lv[Math.min(5, Math.floor(v / 100 * 7))] += rect(i * 10 + .8, r * 10 + .8, 8.4, 8.4); }));
    return svgN(n * 10, cores.length * 10, lv.map((d, i) => `<path d="${d}" fill="${i ? 'var(--acc)' : 'var(--track)'}" opacity="${i ? .2 + i * .16 : .7}"/>`).join(''));
  }
  const TAU = Math.PI * 2, P2 = (a, r) => [(100 + r * Math.sin(a * TAU)).toFixed(1), (100 - r * Math.cos(a * TAU)).toFixed(1)].join(' ');
  const arc = (r, w, from, len, col, cap = 'butt') => len <= 0 ? '' : `<circle cx="100" cy="100" r="${r}" fill="none" stroke="${col}" stroke-width="${w}" stroke-linecap="${cap}" pathLength="100" stroke-dasharray="${len.toFixed(2)} 100" transform="rotate(${(from * 3.6 - 90).toFixed(1)} 100 100)"/>`;
  const rays = (vals, max, r0, len, dir, col, sw = 2.2) => `<path d="${vals.map((v, i) => { const a = (i + 1) / vals.length; return `M${P2(a, r0)}L${P2(a, r0 + dir * (2 + v / max * len))}`; }).join('')}" stroke="${col}" stroke-width="${sw}" stroke-linecap="round"/>`;
  const NOW = '<path d="M100 1V11" stroke="var(--ink)" stroke-width="2"/>';
  const orb = (inner, val, unit = '', sub = '', fs = 30) => `<svg class="orb" viewBox="0 0 200 200" aria-hidden="true">${inner}<text x="100" y="${sub ? 106 : 110}" class="ov" font-size="${fs}">${val}<tspan font-size="${(fs * .46).toFixed(0)}" dx="1">${unit}</tspan></text>${sub ? `<text x="100" y="122" class="os">${sub}</text>` : ''}</svg>`;
  const stats = (list) => `<div class="stats">${list.map(([v, l, c]) => `<div><b${c ? ` style="color:${c}"` : ''}>${v}</b><span>${l}</span></div>`).join('')}</div>`;
  const legend = (list) => `<div class="leg">${list.map(([c, l, v]) => `<div><i style="background:${c}"></i><span>${esc(l)}</span><b>${v}</b></div>`).join('')}</div>`;
  const kv = (list) => `<div class="kv">${list.map(([l, v, c]) => `<div><span${c ? ` style="color:${c}"` : ''}>${esc(l)}</span><b>${v}</b></div>`).join('')}</div>`;
  const hero = (l, v, u, side = '') => `<div class="hero"><span>${esc(l)}</span><div><b>${v}<small>${u}</small></b><em>${side}</em></div></div>`;
  const cap = (a, b = '') => `<div class="cap"><b>${a}</b><span>${b}</span></div>`;
  const foot = (a, b, c) => `<div class="foot"><span>${a}</span><span>${b}</span>${c ? `<span>${c}</span>` : ''}</div>`;
  const big = (v, u) => `<div class="cbig">${v}<small>${u}</small></div>`;
  const M50 = 'color-mix(in srgb,var(--acc) 55%,transparent)', INK = 'var(--ink)', TR = 'var(--track)';
  const peak = (h) => Math.max(...h);
  const speed = (v) => v >= 1 ? [nf(v, 1), 'MB/s'] : [nf(v * 1000), 'KB/s'];
  const hm = (d, s) => d.toLocaleTimeString('de-DE', { hour: '2-digit', minute: '2-digit', second: s ? '2-digit' : undefined });
  // Weather sample: 24 hourly temperatures from now on.
  const WX = [6, 6, 7, 7, 6, 5, 4, 4, 3, 3, 2, 2, 1, 1, 1, 2, 2, 3, 4, 5, 6, 7, 7, 6], RAIN = [10, 20, 45, 60, 70, 55, 30, 20, 10, 5, 5, 5, 0, 0, 0, 5, 10, 10, 5, 5, 0, 0, 5, 10];

  // Each entry: { v, u, sub, pct } for the one-row strip, and one function per look. tall: >= 4 rows, mid: >= 3 rows.
  const DRAW = {
    cpu: (it, m, tall, mid) => ({ v: nf(m.cpu), u: '%', pct: m.cpu,
      family: () => hero('Prozessor', nf(m.cpu), '%', `12 Kerne<br>Spitze ${nf(peak(m.cpuH))} %`) + cells(m.cpu) + (mid ? cap('Kerne', 'letzte 90 s') + heat(tall ? m.cores : m.cores.slice(0, 6)) + (tall ? foot('−90 s', '−45 s', 'jetzt') : '') : ''),
      orbit: () => {
        const seg = m.cores.map((h, i) => arc(62, 9, i * 100 / 12 + .8, 6.7, TR) + arc(62, 9, i * 100 / 12 + .8, 6.7 * h.at(-1) / 100, INK)).join('');
        const top = m.cores.map((h, i) => [h.at(-1), i + 1]).sort((a, b) => b[0] - a[0])[0];
        return [orb(NOW + rays(m.cpuH, 100, 73, 22, 1, 'var(--acc)') + seg, nf(m.cpu), '%', '12 Kerne'), [[nf(peak(m.cpuH)) + ' %', 'Spitze'], [`#${top[1]} · ${nf(top[0])} %`, 'Aktivster Kern']]];
      },
      console: () => big(nf(m.cpu), '% last') + `<p>spitze ${nf(peak(m.cpuH))} % · 12 kerne</p>` + (mid ? `<div class="short">${blocks(m.cpuH.slice(-32), 7, 100)}</div>` : cells(m.cpu)) + (tall ? `<div class="rows">${m.cores.map((h, i) => `<div><span>${String(i + 1).padStart(2, '0')}</span>${cells(h.at(-1), 20)}<b>${nf(h.at(-1))}</b></div>`).join('')}</div>` : '') }),
    gpu: (it, m, tall, mid) => ({ v: nf(m.gpu), u: '%', pct: m.gpu,
      family: () => `<div class="duo"><svg class="ring" viewBox="0 0 200 200" aria-hidden="true">${arc(84, 22, 0, 100, TR)}${arc(84, 22, 0, m.gpu, 'var(--acc)', 'round')}<text x="100" y="115" class="ov" font-size="46">${nf(m.gpu)}<tspan font-size="22">%</tspan></text></svg><div><span>Gerät</span><b>Apple M4 Max</b><span>Spitze</span><b>${nf(peak(m.gpuH))} %</b></div></div>`
        + (mid ? cap('Verlauf', '0–100 % · 90 s') + svgN(600, 100, `<path d="M0 .5H600M0 50H600M0 99.5H600" stroke="var(--line)" vector-effect="non-scaling-stroke"/><path d="${m.gpuH.map((v, i) => `M${i * 10} ${(100 - v).toFixed(1)}h9`).join('')}" stroke="var(--acc)" stroke-width="5" vector-effect="non-scaling-stroke"/>`) + (tall ? foot('−90 s', '−45 s', 'jetzt') : '') : ''),
      orbit: () => {
        const pts = m.gpuH.map((v, i) => P2((i + 1) / N, 36 + v * .52)).join('L'), last = P2(1, 36 + m.gpu * .52).split(' ');
        return [orb(`<circle cx="100" cy="100" r="88" fill="none" stroke="var(--line)" stroke-width="1.5"/><circle cx="100" cy="100" r="62" fill="none" stroke="var(--line)" stroke-dasharray="1 5"/><path d="M${pts}Z" fill="${M50}" stroke="var(--acc)" stroke-width="2" stroke-linejoin="round"/><circle cx="100" cy="100" r="36" fill="rgba(var(--gl),.62)"/>${NOW}<circle cx="${last[0]}" cy="${last[1]}" r="4.5" fill="var(--ink)"/>`, nf(m.gpu), '%', '', 28), [[nf(peak(m.gpuH)) + ' %', 'Spitze'], [nf(Math.min(...m.gpuH)) + ' %', 'Leerlauf']]];
      },
      console: () => big(nf(m.gpu), '% aktiv') + '<p>gerät apple m4 max</p>' + (mid ? blocks(m.gpuH.slice(-32), tall ? 12 : 7, 100) + foot('−48 s', 'jetzt') : cells(m.gpu)) + (tall ? kv([['spitze', nf(peak(m.gpuH)) + ' %'], ['leerlauf', nf(Math.min(...m.gpuH)) + ' %']]) : '') }),
    ram: (it, m, tall, mid) => {
      const parts = [['Reserviert', m.wired, 'var(--acc)'], ['Apps', m.app, INK], ['Komprimiert', m.comp, M50]], free = m.total - m.ram;
      return { v: nf(m.ram, 1), u: 'GB', pct: m.ram / m.total * 100,
        family: () => hero('Belegt', nf(m.ram, 1), 'GB', `von ${m.total} GB`) + `<div class="stack">${parts.map(([, v, c]) => `<i style="width:${v / m.total * 100}%;background:${c}"></i>`).join('')}</div>` + (mid ? legend([...parts, ['Frei', free, TR]].map(([l, v, c]) => [c, l, nf(v, 1) + ' GB'])) : '') + (tall ? `<div class="push"></div>${cap('Swap', nf(m.swap, 1) + ' GB auf Disk')}${cells(4, 32, INK)}` : ''),
        orbit: () => { let at = 0; const seg = [...parts, ['', free, TR]].map(([, v, c]) => { const l = v / m.total * 100, s = arc(74, 22, at + .7, l - 1.4, c); at += l; return s; }).join('');
          return [orb(`<circle cx="100" cy="100" r="93" fill="none" stroke="var(--line)" stroke-width="1.5"/>${arc(93, 4, 0, 5, INK, 'round')}${seg}`, nf(m.ram, 1), 'GB', `von ${m.total} GB`), null, legend([...parts.map(([l, v, c]) => [c, l, nf(v, 1)]), ['var(--mut)', 'Swap (außen)', nf(m.swap, 1)]])]; },
        console: () => { const n = tall ? 112 : 56, one = m.total / n; let s = ''; for (let i = 0; i < n; i++) { const g = i * one; s += g < m.wired ? '<b>W</b>' : g < m.wired + m.app ? '<i>A</i>' : g < m.ram ? '<u>K</u>' : '<s>·</s>'; }
          return big(nf(m.ram, 1), 'GB belegt') + (mid ? `<p>1 zelle = ${nf(one * 1024)} MB</p><div class="map">${s}</div>` : cells(m.ram / m.total * 100)) + (tall ? '<div class="push"></div>' + kv([['W reserviert', nf(m.wired, 1) + ' GB', 'var(--accT)'], ['A apps', nf(m.app, 1) + ' GB', INK], ['K komprimiert', nf(m.comp, 1) + ' GB', 'var(--accT)'], ['swap', nf(m.swap, 1) + ' GB']]) : ''); } };
    },
    disk: (it, m, tall, mid) => {
      const v = VOLS.find((x) => x[0] === it.s.vol) || VOLS[0], list = [v, ...VOLS.filter((x) => x !== v)], fr = (x) => x[1] * (1 - x[2] / 100), sz = (g) => g >= 1000 ? nf(g / 1000, 1) + ' TB' : nf(g) + ' GB', [a, b] = sz(fr(v)).split(' ');
      return { v: a, u: b + ' frei', pct: v[2], label: v[0],
        family: () => hero(v[0], a, b + ' frei') + cells(v[2]) + `<p>${v[2]} % belegt von ${sz(v[1])}</p>` + (mid ? `<div class="slots">${list.map((x, i) => `<div><div${i ? '' : ' class="cur"'}><i style="height:${x[2]}%;background:${i ? M50 : 'var(--acc)'}"></i><b>${x[2]} %</b></div>${tall ? `<span>${esc(x[0])}</span>` : ''}</div>`).join('')}</div>` : ''),
        orbit: () => [orb(list.map((x, i) => arc(88 - i * 19, 14, 0, 100, TR) + arc(88 - i * 19, 14, 0, x[2], i ? `color-mix(in srgb,var(--acc) ${75 - i * 20}%,#fff)` : 'var(--acc)', 'round')).join(''), a, b, 'frei', 22), null, legend(list.map((x, i) => [i ? `color-mix(in srgb,var(--acc) ${75 - i * 20}%,#fff)` : 'var(--acc)', x[0], x[2] + ' %']))],
        console: () => big(a, b + ' frei') + (mid ? list.map((x) => `<div class="vol"><div><span>${esc(x[0].toLowerCase())}</span><b>${sz(fr(x))}</b><b>${x[2]} %</b></div>${cells(x[2], 28)}</div>`).join('') : cells(v[2])) };
    },
    net: (it, m, tall, mid) => {
      const d = speed(m.rx), u = speed(m.tx), pd = speed(peak(m.rxH)), pu = speed(peak(m.txH));
      const bars = (h, dn) => { const mx = peak(h); return svgN(N * 10, 100, `<path d="${h.map((v, i) => { const l = Math.max(2, v / mx * 98); return rect(i * 10 + 1, dn ? 0 : 100 - l, 8, l); }).join('')}" fill="${dn ? INK : 'var(--acc)'}"/>`); };
      return { v: '↓ ' + d[0], u: d[1], pct: m.rx / 9 * 100,
        family: () => `<div class="two"><b style="color:var(--accT)">↓ ${d[0]}<small>${d[1]}</small></b><b>↑ ${u[0]}<small>${u[1]}</small></b></div>` + bars(m.rxH) + (mid ? bars(m.txH, true) + foot(`Spitze ↓ ${pd.join(' ')}`, `↑ ${pu.join(' ')}`) : ''),
        orbit: () => [`<svg class="orb" viewBox="0 0 200 200" aria-hidden="true">${NOW}${rays(m.rxH, peak(m.rxH), 66, 28, 1, 'var(--acc)')}${rays(m.txH, peak(m.txH), 61, 16, -1, INK)}<text x="100" y="97" class="ov" font-size="17" style="fill:var(--accT)">↓ ${d[0]}<tspan font-size="9" dx="2">${d[1]}</tspan></text><text x="100" y="117" class="ov" font-size="17">↑ ${u[0]}<tspan font-size="9" dx="2">${u[1]}</tspan></text></svg>`, [[pd.join(' '), 'Spitze ↓', 'var(--accT)'], [pu.join(' '), 'Spitze ↑']]],
        console: () => `<p>rx ↓</p><div class="cbig" style="color:var(--accT)">${d[0]}<small>${d[1]}</small></div>` + blocks(m.rxH.slice(-32), tall ? 8 : 4, peak(m.rxH.slice(-32))) + (tall ? `<p>tx ↑</p>${big(u[0], u[1])}${blocks(m.txH.slice(-32), 7, peak(m.txH.slice(-32)), INK)}${foot('skala: eigene spitze', '−48 s')}` : mid ? kv([['tx ↑', u.join(' ')]]) : '') };
    },
    temp: (it, m, tall, mid) => {
      const w = it.s.warn, list = [['CPU', m.temp], ['GPU', m.gput], ['SSD', m.ssd], ['Akku', m.bat]], hot = m.temp >= w, col = (v) => v >= w ? '#ff5d52' : 'var(--acc)', p = (v) => (v - 20) / 80 * 100;
      return { v: nf(m.temp), u: '°C', pct: p(m.temp),
        family: () => hero(hot ? 'CPU über Warnschwelle' : 'CPU', nf(m.temp), '°C', `Warnung ab ${nf(w)}°<br>Lüfter ${nf(m.fan)}/min`) + cells(p(m.temp), 32, col(m.temp)) + (mid ? `<div class="meters">${list.slice(1).map(([l, v]) => `<div><span>${l}</span>${cells(p(v), 20, col(v))}<b>${nf(v)}°</b></div>`).join('')}</div>` : ''),
        orbit: () => [orb(arc(84, 14, -37.5, 75, TR, 'round') + arc(84, 14, -37.5, 75 * clamp(p(m.temp), 2, 100) / 100, col(m.temp), 'round') + `<path d="M${P2(-.375 + .75 * p(w) / 100, 70)}L${P2(-.375 + .75 * p(w) / 100, 98)}" stroke="var(--ink)" stroke-width="3"/>`, nf(m.temp), '°', 'CPU', 44), [[nf(m.gput) + '°', 'GPU'], [nf(m.fan), 'Lüfter/min']]],
        console: () => (it.h > 2 ? big(nf(m.temp), '°C cpu') : '') + `<div class="rows">${list.slice(0, it.h > 2 ? 4 : 3).map(([l, v]) => `<div><span class="w">${l.toLowerCase()}</span>${cells(p(v), 28, col(v))}<b>${nf(v)}°</b></div>`).join('')}</div>` + (tall ? kv([['lüfter', nf(m.fan) + ' /min'], ['warnung', nf(w) + ' °C']]) : '') };
    },
    procs: (it, m, tall, mid) => {
      const list = [...m.procs].sort((a, b) => b[1] - a[1]), n = clamp(Math.floor((it.h * 100 - 70) / 42), 2, 8), mx = list[0][1], c4 = (i) => `color-mix(in srgb,var(--acc) ${100 - i * 24}%,#fff)`;
      return { v: nf(mx, 1), u: '%', pct: mx, label: list[0][0],
        family: () => (tall ? hero('Größter Verbraucher', nf(mx), '%', esc(list[0][0])) : '') + `<div class="meters names">${list.slice(tall ? 1 : 0, tall ? n - 1 : n).map(([l, v]) => `<div><span>${esc(l)}</span>${cells(v / mx * 100, 16)}<b>${nf(v, 1)}</b></div>`).join('')}</div>`,
        orbit: () => [orb(list.slice(0, 4).map((x, i) => arc(90 - i * 15, 11, 0, 100, TR) + arc(90 - i * 15, 11, 0, clamp(x[1] / 60 * 100, 2, 100), c4(i), 'round')).join(''), nf(mx), '%', '', 22), null, legend(list.slice(0, 4).map((x, i) => [c4(i), x[0], nf(x[1], 1) + ' %']))],
        console: () => `<p>prozess · % cpu</p><div class="rows names">${list.slice(0, n).map(([l, v]) => `<div><span class="w">${esc(l.toLowerCase())}</span>${cells(v / mx * 100, 10)}<b>${nf(v, 1)}</b></div>`).join('')}</div>` + (tall ? '<div class="push"></div>' + kv([['prozesse', '612'], ['threads', '4.180']]) : '') };
    },
    clock: (it, m, tall, mid) => {
      const t = m.now, s = it.s.seconds, dt = it.s.date, narrow = it.w < 4, day = (t.getHours() * 60 + t.getMinutes()) / 14.4, date = t.toLocaleDateString('de-DE', narrow ? { weekday: 'short', day: 'numeric', month: 'short' } : { weekday: 'long', day: 'numeric', month: 'long' });
      const wk = (() => { const d = new Date(Date.UTC(t.getFullYear(), t.getMonth(), t.getDate())); d.setUTCDate(d.getUTCDate() + 4 - (d.getUTCDay() || 7)); return Math.ceil(((d - Date.UTC(d.getUTCFullYear(), 0, 1)) / 864e5 + 1) / 7); })();
      const hand = (a, r, w, c) => `<path d="M${P2(a, -10)}L${P2(a, r)}" stroke="${c}" stroke-width="${w}" stroke-linecap="round"/>`;
      return { v: hm(t, s), u: '', pct: day, c: s ? 4.7 : 3, label: !dt || it.w < 3 ? '' : t.toLocaleDateString('de-DE', { weekday: 'short', day: 'numeric', month: 'short' }),
        family: () => `<div class="hero time" style="--c:${s ? 4.7 : 3}"><b>${hm(t, s)}</b></div>` + (dt ? `<div class="cap"><b>${date}</b><span>KW ${wk}</span></div>` : '') + (mid ? cap('Tag', nf(day) + ' %') + cells(day, 24) : ''),
        orbit: () => [`<svg class="orb" viewBox="0 0 200 200" aria-hidden="true">${rays(Array.from({ length: 60 }, (_, i) => (i + 1) % 5 ? 0 : 1), 1, 95, 9, -1, 'var(--mut)')}${s ? arc(80, 3, 0, t.getSeconds() / .6, 'var(--acc)', 'round') : ''}${hand((t.getHours() % 12 + t.getMinutes() / 60) / 12, 46, 8, INK)}${hand(t.getMinutes() / 60, 70, 6, INK)}${s ? hand(t.getSeconds() / 60, 78, 2.5, 'var(--acc)') : ''}<circle cx="100" cy="100" r="6" fill="var(--acc)"/></svg>`, [it.s.digital && [hm(t, s), 'Ortszeit'], dt && [t.toLocaleDateString('de-DE', { day: 'numeric', month: 'short' }), t.toLocaleDateString('de-DE', { weekday: 'long' })]].filter(Boolean)],
        console: () => `<div class="cbig time" style="--c:${s ? 4.8 : 3}">${hm(t, s)}</div>` + (dt ? `<p>${date.toLowerCase()}${narrow ? '' : ` · kw ${wk}`}</p>` : '') + cells(day, 24) + (mid ? foot('00:00', '12:00', '24:00') : '') };
    },
    weather: (it, m, tall, mid) => {
      const h0 = m.now.getHours(), lo = Math.min(...WX), hi = Math.max(...WX), hr = (i) => String((h0 + i) % 24).padStart(2, '0');
      return { v: WX[0], u: '°', pct: 40, label: it.s.city,
        family: () => hero(it.s.city, WX[0] + '°', '', `Regen möglich<br>${lo}° bis ${hi}°`) + (mid ? svgN(240, 100, `<path d="${WX.map((v, i) => rect(i * 10 + 1, 96 - v * 12, 8, 4 + v * 12)).join('')}" fill="${M50}"/><path d="${rect(1, 96 - WX[0] * 12, 8, 4 + WX[0] * 12)}" fill="var(--acc)"/>`) + foot('jetzt', hr(12) + ' Uhr', hr(23) + ' Uhr') : ''),
        orbit: () => [orb(NOW + rays(WX, hi, 68, 24, 1, 'var(--acc)', 7) + rays(RAIN, 100, 60, 14, -1, INK, 4), WX[0], '°', '', 32), [[`${lo}° / ${hi}°`, esc(it.s.city)], [Math.max(...RAIN) + ' %', 'Regen (innen)']]],
        console: () => big(WX[0], '°C ' + esc(it.s.city.toLowerCase())) + (mid ? blocks(WX, tall ? 8 : 6, hi) + foot('jetzt', '+12 h', '+24 h') : `<p>${lo}° bis ${hi}°</p>`) + (tall ? kv([['regen', Math.max(...RAIN) + ' %'], ['wind', '14 km/h']]) : '') };
    }
  };

  // Widget body as HTML. All profile strings are escaped: profiles may come from other people.
  function widgetBody(it, m) {
    const s = it.s, c = CATALOG[it.kind], title = esc(it.title);
    const head = (right = '') => it.title ? `<header>${icon(c.icon)}<b>${title}</b><span>${right}</span></header>` : '';
    if (it.kind === 'key') {
      const pic = s.src === 'img' ? s.img : s.src === 'app' ? appIcon(s) : '';
      const label = s.label.trim() && it.w > 1 && it.h > 1;
      return `<button type="button" class="key${it.on ? ' on' : ''}${label ? '' : ' solo'}" data-key="${esc(it.id)}"${s.toggle ? ` aria-pressed="${!!it.on}"` : ''} aria-label="${esc(s.label.trim() || 'Taste')}">${pic ? `<i class="pic"><img src="${esc(pic)}" alt="" draggable="false"></i>` : `<i>${icon(s.icon)}</i>`}${label ? `<span>${esc(s.label)}${s.toggle ? `<small>${it.on ? 'Ein' : 'Aus'}</small>` : ''}</span>` : ''}</button>`;
    }
    if (it.kind === 'text') return head() + `<div class="note">${esc(s.text)}</div>`;
    if (it.kind === 'media') {
      return `<div class="media"><svg viewBox="0 0 100 100" aria-hidden="true"><rect width="100" height="100" rx="16" fill="#123b57"/><circle cx="68" cy="34" r="16" fill="#ffd9a0"/><path d="M0 62C24 44 44 78 100 50V84a16 16 0 0 1-16 16H16A16 16 0 0 1 0 84z" fill="#e8644a"/><path d="M0 78C34 62 60 92 100 72V84a16 16 0 0 1-16 16H16A16 16 0 0 1 0 84z" fill="#7a2348"/></svg><div><b>Nachtzug</b><span>Halde Ost · Unterwegs</span><div class="prog"><i style="width:${m.now.getSeconds() / .6}%"></i></div>`
        + `<nav>${icon('prev')}<button type="button" data-key="${esc(it.id)}" aria-label="${it.on ? 'Pause' : 'Wiedergabe'}">${icon(it.on ? 'pause' : 'play')}</button>${icon('next')}</nav></div></div>`;
    }
    if (it.kind === 'cal') {
      const ev = [['10:00', 'Wochenplanung', '30 min', 1], ['11:30', 'Design-Review Dashboard', '45 min', 0], ['14:00', 'Zahnarzt', '1 Std.', 0], ['16:15', 'Homelab-Backup prüfen', '20 min', 0], ['19:00', 'Kochen mit Jule', '', 0]];
      return head(m.now.toLocaleDateString('de-DE', { weekday: 'short', day: 'numeric', month: 'short' })) + `<div class="evs">${ev.slice(0, clamp(Math.floor((it.h * 100 - 70) / 46), 1, 5)).map(([t, n, d, on]) => `<div${on ? ' class="on"' : ''}><b>${t}</b><span>${n}</span><em>${d}</em></div>`).join('')}</div>`;
    }
    const d = DRAW[it.kind](it, m, it.h >= 4, it.h >= 3);
    if (it.h === 1) {
      const label = d.label ?? it.title;
      return `<div class="strip"${d.c ? ` style="--c:${d.c}"` : ''}>${label ? `<span>${esc(label)}</span>` : ''}${it.w > 2 ? cells(d.pct, 20) : ''}<b>${d.v}<small>${d.u}</small></b></div>`;
    }
    if (it.look === 'orbit') {
      const [svg, st, extra] = d.orbit(), text = extra || (st.length ? stats(st) : ''), wide = text && it.w >= it.h * 1.3;
      return (it.h > 2 ? `<header><b>${title}</b></header>` : '') + `<div class="ow${wide ? ' wide' : ''}">${svg}${wide || it.h > 2 ? text : ''}</div>`;
    }
    if (it.look === 'console') return (it.title ? `<header class="ch"><b>${title.toLowerCase()}</b><i></i><span>ok</span></header>` : '') + d.console();
    return (it.h > 2 ? head('<u></u>Live') : '') + d.family();
  }
  function widgetHTML(it, m, cls = '', pos = `grid-column:${it.x + 1}/span ${it.w};grid-row:${it.y + 1}/span ${it.h};`) {
    const look = CATALOG[it.kind].looks ? it.look : '';
    return `<div class="wd ${cls}" data-id="${esc(it.id)}" style="${pos}${it.accent ? `--a0:${it.accent};` : ''}${it.tint == null ? '' : `--tint:${it.tint / 100};`}"><div class="glass"></div><div class="in k-${it.kind} ${look}">${widgetBody(it, m)}</div></div>`;
  }
  // Redraws only the contents, so the glass layers stay untouched between ticks.
  function paint(root, find, m, n = 0) {
    for (const e of root.querySelectorAll('.wd')) {
      const it = find(e);
      if (!it || n % it.rate) continue;
      const html = widgetBody(it, m);
      if (e.tsdHTML !== html) { e.querySelector('.in').innerHTML = html; e.tsdHTML = html; }
    }
  }
  function navHTML(P, m, cur) {
    const v = { cpu: ['CPU', nf(m.cpu) + ' %', m.cpu], ram: ['RAM', nf(m.ram / m.total * 100) + ' %', m.ram / m.total * 100], temp: ['Temp', nf(m.temp) + '°', (m.temp - 20) / .8], net: ['Netz', '↓ ' + speed(m.rx).join(' '), -1], clock: ['', hm(m.now), -1] };
    const side = (s) => { const l = P.nav.widgets.filter((w) => w.side === s); return `<div class="side ${s}">${l.length ? `<div class="pill"><div class="glass"></div>${l.map((w) => { const [a, b, p] = v[w.kind]; return `<span class="ni">${a ? `<em>${a}</em>` : ''}${b}${p >= 0 ? `<i><u style="width:${clamp(p, 0, 100).toFixed(0)}%"></u></i>` : ''}</span>`; }).join('')}</div>` : ''}</div>`; };
    return side('left') + `<div class="pill dots"><div class="glass"></div>${P.pages.map((p, i) => `<button type="button" class="dot${i === cur ? ' on' : ''}" data-page="${i}" aria-label="Seite ${esc(p.name)}"${i === cur ? ' aria-current="page"' : ''}></button>`).join('')}</div>` + side('right');
  }

  // Styles of the rendered screen, in device pixels; --u is one grid cell.
  const SCREEN_CSS = `
.scr{position:relative;overflow:hidden;color:var(--ink);transform-origin:0 0;line-height:1.2;-webkit-font-smoothing:antialiased}
.scr *{box-sizing:border-box;min-width:0}
.grid{position:absolute;left:0;right:0;top:0;display:grid;gap:calc(var(--u)*.1);padding:calc(var(--u)*.12) calc(var(--u)*.12) calc(var(--u)*.04)}
.wd,.pill{--acc:oklch(from var(--a0) max(l,.7) c h);--accT:color-mix(in srgb,var(--acc) 85%,var(--ink));position:relative;display:flex;min-height:0}
.light .wd,.light .pill{--acc:oklch(from var(--a0) min(l,.58) max(c,.13) h)}
.glass{position:absolute;inset:0;border-radius:var(--r);background:linear-gradient(145deg,rgba(255,255,255,.16),rgba(255,255,255,0) 42%),rgba(var(--gl),var(--tint));-webkit-backdrop-filter:blur(var(--blur)) saturate(1.45);backdrop-filter:blur(var(--blur)) saturate(1.45);box-shadow:0 10px 34px rgba(4,8,24,.26),inset 0 0 22px rgba(255,255,255,.1)}
.glass::before{content:"";position:absolute;inset:0;border-radius:inherit;padding:2.5px;background:linear-gradient(135deg,rgba(255,255,255,.95),rgba(255,255,255,.22) 24%,rgba(255,255,255,.08) 52%,rgba(255,255,255,.3) 78%,rgba(255,255,255,.8));-webkit-mask:linear-gradient(#000 0 0) content-box exclude,linear-gradient(#000 0 0);mask:linear-gradient(#000 0 0) content-box exclude,linear-gradient(#000 0 0)}
.flat .glass{background:rgba(var(--gl),var(--tint));-webkit-backdrop-filter:none;backdrop-filter:none;box-shadow:0 0 0 1.5px var(--line)}.flat .glass::before{display:none}
.in{position:relative;flex:1;min-height:0;border-radius:var(--r);padding:calc(var(--u)*.17);display:flex;flex-direction:column;gap:calc(var(--u)*.09);overflow:hidden;font-size:calc(var(--u)*.145);font-variant-numeric:tabular-nums}
.in p{margin:0;color:var(--mut);font-size:.9em;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.in header{display:flex;align-items:center;gap:.5em;font-size:1.15em;flex:none}.in header svg{width:1.5em;height:1.5em;color:var(--accT)}.in header>b{flex:1;font-weight:650;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.in header>span{font-size:.8em;color:var(--mut);display:flex;align-items:center;gap:.4em;white-space:nowrap}.in header u{width:.55em;height:.55em;border-radius:9px;background:var(--ok)}
.plot{display:block;flex:1;width:100%;min-height:0;height:0}.push{flex:1}
.hero{flex:none;background:var(--hero);color:var(--heroInk);border-radius:calc(var(--r)*.55);padding:.55em .8em .5em;font-weight:600}
.hero>div{display:flex;align-items:flex-end;justify-content:space-between;gap:.5em}.hero b{font-size:4em;line-height:.92;font-weight:700;letter-spacing:-.04em;white-space:nowrap}.hero small{font-size:.42em;letter-spacing:-.01em;margin-left:.12em}
.hero>span{display:block;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.hero em{font-style:normal;font-weight:500;font-size:.88em;text-align:right;opacity:.8;white-space:nowrap}
.hero.time{flex:1;display:flex;align-items:center;justify-content:center}.hero.time{container-type:size;padding:0}.hero.time b{font-size:min(90cqw/var(--c),84cqh);line-height:1}.k-clock{container-type:inline-size}.stats div:only-child{margin:auto;text-align:center}.ow.wide .stats div:only-child{margin:0}
.cells{height:calc(var(--u)*.075);background:var(--track);flex:none;width:100%;-webkit-mask:repeating-linear-gradient(90deg,#000 0 calc(100%/var(--n) - 3px),transparent 0 calc(100%/var(--n)));mask:repeating-linear-gradient(90deg,#000 0 calc(100%/var(--n) - 3px),transparent 0 calc(100%/var(--n)))}
.cells i{display:block;height:100%}
.cap,.foot,.two{display:flex;justify-content:space-between;align-items:baseline;gap:.6em;flex:none;white-space:nowrap}.cap b{font-weight:650;overflow:hidden;text-overflow:ellipsis}.cap span,.foot{color:var(--mut);font-size:.88em}
.two b{font-size:1.75em;font-weight:700;letter-spacing:-.03em}.two small{font-size:.5em;margin-left:.2em;letter-spacing:0}
.duo{display:flex;gap:1em;align-items:center;flex:none}.duo .ring{height:calc(var(--u)*1.12);flex:none}.duo span,.duo b{display:block;white-space:nowrap}.duo span{color:var(--mut);font-size:.88em}.duo b{font-size:1.12em;margin-bottom:.35em}
.stack{display:flex;gap:3px;height:calc(var(--u)*.16);background:var(--track);border-radius:6px;overflow:hidden;flex:none}
.leg{display:grid;gap:.45em;flex:none}.leg div{display:flex;align-items:center;gap:.6em}.leg i{width:.75em;height:.75em;border-radius:9px;flex:none}.leg span{flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.leg b{font-weight:650;white-space:nowrap}
.slots{flex:1;min-height:0;display:flex;gap:.6em}.slots>div{flex:1;display:flex;flex-direction:column;gap:.35em;text-align:center}.slots>div>div{flex:1;position:relative;background:var(--track);border-radius:calc(var(--r)*.4);overflow:hidden}.slots .cur{box-shadow:0 0 0 2.5px var(--ink)}
.slots i{position:absolute;left:0;right:0;bottom:0}.slots b{position:absolute;left:0;right:0;top:.5em}.slots span{font-size:.8em;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.meters,.rows{display:grid;gap:.35em;flex:1;align-content:space-around;min-height:0}.meters>div,.rows>div{display:flex;align-items:center;gap:.7em}.meters span{width:2.6em;flex:none;color:var(--mut)}.names span{width:6em!important;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.meters b,.rows b{width:2.5em;text-align:right;flex:none}
.ow{flex:1;min-height:0;display:flex;flex-direction:column;gap:calc(var(--u)*.12)}.ow.wide{flex-direction:row;align-items:center;gap:calc(var(--u)*.25)}.orb{flex:1;min-height:0;height:0;width:100%;overflow:visible}.ow.wide .orb{height:100%;width:auto;flex:none;aspect-ratio:1}.ow.wide>div{flex:1;border:0;padding:0}.ow.wide .stats{flex-direction:column;gap:.7em}.ow.wide .stats div:last-child{text-align:left}
.ov{fill:var(--ink);font-weight:700;text-anchor:middle;letter-spacing:-.03em}.os{fill:var(--mut);font-size:10px;text-anchor:middle}
.stats{display:flex;justify-content:space-between;border-top:1.5px solid var(--line);padding-top:.7em;flex:none}.stats b,.stats span{display:block;white-space:nowrap}.stats b{font-size:1.25em;font-weight:700}.stats span{color:var(--mut);font-size:.9em}.stats div:last-child{text-align:right}.ow:not(.wide)>.leg{border-top:1.5px solid var(--line);padding-top:.7em}
.console{font-family:ui-monospace,'SF Mono',Menlo,'JetBrains Mono',monospace;gap:calc(var(--u)*.075)}.ch i{flex:1;border-bottom:2px dotted var(--line)}.console .ch>b{flex:none;max-width:70%}.ch>span{color:var(--ok)!important}.ch>span::before{content:"";width:.6em;height:.6em;border-radius:9px;background:var(--ok)}
.cbig{font-size:3.3em;font-weight:700;line-height:.95;letter-spacing:-.05em;white-space:nowrap;flex:none}.cbig small{font-size:.36em;font-weight:500;color:var(--mut);letter-spacing:0;margin-left:.35em}.cbig.time{font-size:min(4.2em,98cqw/var(--c))}
.short{flex:none;height:calc(var(--u)*.72);display:flex}.rows .cells,.meters .cells{flex:1;width:auto}.short .plot{height:100%}.console .rows{gap:.2em}.rows span{color:var(--mut);flex:none}.rows .w{width:3em}
.map{display:grid;grid-template-columns:repeat(14,1fr);text-align:center;line-height:1.35;flex:none}.map b{color:var(--accT)}.map i,.map u,.map s{font-style:normal;text-decoration:none}.map u{color:var(--accT);opacity:.75}.map s{color:var(--mut)}
.kv{flex:none}.kv div{display:flex;justify-content:space-between;border-top:2px dotted var(--line);padding:.32em 0}.kv span{color:var(--mut)}.vol{display:grid;gap:.4em}.vol div:first-child{display:flex;gap:.8em}.vol span{flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.strip{flex:1;display:flex;align-items:center;gap:.9em;font-weight:600}.strip>span{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-size:1.1em}.strip .cells{flex:1}.strip b{font-size:1.9em;margin-left:auto;white-space:nowrap;letter-spacing:-.03em}.strip b:only-child{margin:auto}.k-clock .strip b{font-size:min(1.9em,98cqw/var(--c))}.k-clock .strip small{display:none}.strip small{font-size:.5em;margin-left:.25em;letter-spacing:0}
.note{font-size:1.2em;line-height:1.35;white-space:pre-line;overflow:hidden}
.media{flex:1;display:flex;gap:1.2em;min-height:0;align-items:center}.media>svg{height:100%;flex:none;aspect-ratio:1}.media>div{flex:1;display:grid;gap:.45em}.media b{font-size:1.6em;line-height:1.05}.media span{color:var(--mut);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.prog{height:.5em;border-radius:9px;background:var(--track);overflow:hidden}.prog i{display:block;height:100%;background:var(--ink);border-radius:9px}
.media nav{display:flex;align-items:center;justify-content:center;gap:1.3em}.media nav svg{width:2em;height:2em;display:block}.media button{border:0;border-radius:99px;background:var(--hero);color:var(--heroInk);width:3.6em;height:3.6em;display:grid;place-items:center;cursor:pointer;font:inherit}
.evs{flex:1;display:grid;gap:.35em;align-content:space-between}.evs div{display:flex;gap:.8em;align-items:center;padding:.4em .7em;border-radius:calc(var(--r)*.4)}.evs .on{background:var(--hero);color:var(--heroInk)}.evs span{flex:1;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.evs em{font-style:normal;opacity:.75;font-size:.9em;white-space:nowrap}
.k-key{padding:0;container-type:size}.key{flex:1;border:0;background:none;color:inherit;font:inherit;font-weight:650;position:relative;display:grid;place-items:center;padding:0;cursor:pointer;border-radius:var(--r);transition:transform .12s,background .2s;text-align:center;font-size:1.1em}
.key i{--s:min(64cqmin,100cqh - var(--u)*1.08);width:var(--s);height:var(--s);border-radius:50%;background:var(--track);display:grid;place-items:center}.key i svg{width:52%;height:52%}.key small{display:block;font-weight:500;opacity:.8;font-size:.88em}.key.on{background:var(--hero);color:var(--heroInk)}.key.on i{background:var(--acc);color:#1b1006}.key:active{transform:scale(.95)}.key span{position:absolute;left:calc(var(--u)*.12);right:calc(var(--u)*.12);bottom:calc(var(--u)*.13);line-height:1.15;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.key.solo i{--s:64cqmin}.key i.pic{--s:min(78cqmin,100cqh - var(--u)*1.02);background:none!important;border-radius:0}.key.solo i.pic{--s:78cqmin}.pic img{width:100%;height:100%;object-fit:contain;border-radius:18%;display:block}
.nav{position:absolute;left:0;right:0;bottom:0;display:flex;align-items:center;gap:20px;padding:0 calc(var(--u)*.12);font-size:calc(var(--navh)*.33);font-weight:600}
.pill{height:calc(var(--navh)*.8);align-items:center;padding:0 calc(var(--navh)*.35);gap:calc(var(--navh)*.45);--r:99px}.pill>*{position:relative}.pill>.glass{position:absolute}.side{flex:1;display:flex}.side.right{justify-content:flex-end}
.ni{display:flex;align-items:center;gap:.45em;white-space:nowrap;font-variant-numeric:tabular-nums}.ni em{font-style:normal;color:var(--mut)}.ni i{width:3em;height:.32em;border-radius:9px;background:var(--track);overflow:hidden}.ni u{display:block;height:100%;background:var(--acc)}
.dots{gap:0;padding:0 calc(var(--navh)*.12)}.dot{width:calc(var(--navh)*.7);height:calc(var(--navh)*.8);border:0;background:none;padding:0;display:grid;place-items:center;cursor:pointer}.dot::after{content:"";width:calc(var(--navh)*.18);height:calc(var(--navh)*.18);border-radius:99px;background:var(--ink);opacity:.55;transition:width .2s}.dot.on::after{width:calc(var(--navh)*.5);opacity:1}
@media (prefers-reduced-motion:reduce){.key,.dot::after{transition:none}}`;

  return { APPS, appIcon, KEY_SRC, ICON_MAX, MONITORS, LOOKS, RATES, FONTS, THEMES, ACTIONS, CATALOG, CATS, NAV_KINDS, WALLS, BG_TYPES, esc, clamp, nf, icon, uid, geo, free, spot, fit, makeItem, defaultProfile,
    checkTheme, checkProfile, bgCSS, wallURL, themeVars, themeCls, glass, createSim, widgetHTML, paint, navHTML, SCREEN_CSS };
})();
