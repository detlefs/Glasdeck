// Self-check: node prototype/shared/check.js
global.window = {}; Object.defineProperty(global, 'navigator', { value: { userAgent: 'node' }, configurable: true });
require('./apps.js'); require('./tsd.js');
const assert = require('assert'), T = window.TSD, sim = T.createSim(), P = T.defaultProfile();
for (let i = 0; i < 200; i++) sim.tick();
// Every widget draws in every look and size without broken numbers.
for (const kind of Object.keys(T.CATALOG)) for (const [look] of T.LOOKS) for (let w = 1; w <= 8; w++) for (let h = 1; h <= 6; h++) {
  const html = T.widgetHTML(T.makeItem(kind, 0, 0, w, h, {}, { look }), sim.m);
  assert(!/NaN|undefined|Infinity|\[object/.test(html), `${kind}/${look}/${w}x${h}`);
}
// The sample profile fits its display without overlaps or hidden widgets, and survives a round trip.
const mon = T.MONITORS.find((m) => m.id === P.display.monitor), g = T.geo(mon, 20, 's');
assert.deepStrictEqual([g.cols, g.rows], [18, 5]);
for (const p of P.pages) for (const it of T.fit(p.items, g.cols, g.rows)) { const o = p.items.find((x) => x.id === it.id); assert(!it.hidden && it.x === o.x && it.y === o.y && it.w === o.w && it.h === o.h, p.name + '/' + it.kind); }
assert(require('util').isDeepStrictEqual(T.checkProfile(JSON.parse(JSON.stringify(P))), P), 'round trip');
// Hostile profiles: markup is escaped, bad values fall back or throw.
const X = JSON.parse(JSON.stringify(P)); Object.assign(X.pages[0].items[0], { title: '<img src=x onerror=1>', look: 'evil', accent: 'red;}', rate: 0, id: '"><b>' });
const c = T.checkProfile(X).pages[0].items[0], html = T.widgetHTML(c, sim.m);
assert(c.look === 'family' && c.accent === null && c.rate === 1 && !html.includes('<img') && !html.includes('"><b>"'));
X.pages[0].items[0].kind = 'constructor'; assert.strictEqual(T.checkProfile(X).pages[0].items.length, 4);
X.pages[0].bg = { type: 'image', img: "data:image/png;base64,x'),url(http://e" }; assert.throws(() => T.checkProfile(X));
assert.throws(() => T.checkProfile({ format: 'touchscreendash.profile', version: 1 }));
// Key pictures: app icon by name or alias, shortcut icon, custom image, fallback to the symbol, no foreign URLs.
const key = (o) => T.widgetHTML(T.makeItem('key', 0, 0, 2, 2, o), sim.m), pic = (h) => /class="pic"/.test(h);
assert(pic(key({ action: 'app', param: 'musik' })) && T.appIcon({ action: 'app', param: 'Musik' }) === T.appIcon({ action: 'app', param: 'Music.app' }));
assert(pic(key({ action: 'shortcut', param: 'x' })) && !pic(key({ action: 'app', param: 'Unbekannt' })) && !pic(key({ action: 'url', param: 'Mail' })) && !pic(key({ src: 'sym', action: 'app', param: 'Mail' })));
assert(pic(key({ src: 'img', img: 'data:image/png;base64,AAAA' })) && !pic(key({ src: 'img' })));
for (const img of ['https://example.com/x.png', 'data:image/svg+xml;base64,AAAA', 'data:image/png;base64,' + 'A'.repeat(T.ICON_MAX)]) {
  const Y = T.defaultProfile(); Y.pages[0].items = [T.makeItem('key', 0, 0, 2, 2, { src: 'img', img })]; assert.throws(() => T.checkProfile(Y), /Tastenbild/);
}
console.log('ok');
