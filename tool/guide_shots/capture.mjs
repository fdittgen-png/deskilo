// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Re-shoots the user guide's screenshots from a built web app, in the Demo
// workspace, in every guide language. Everything a shot needs is in
// shots.json — a new build, a changed screen or a new language is one run.
//
//   npm i playwright-core                       (once, in a scratch directory)
//   flutter build web --release -o /tmp/guide-web
//   node tool/guide_shots/capture.mjs --web /tmp/guide-web [--lang fr,de] [--only reserve]
//
// Output: docs/wiki/images/<id>.<lang>.jpg — the id is the guide anchor with
// its dots turned into dashes (docs/wiki/User-Guide.md), `--<part>` names a
// cut-out, and the language is the last name segment. Re-shooting overwrites
// the file, so no link in any guide changes.
import { createRequire } from 'module';
import fs from 'fs';
import path from 'path';
import { appDriver, esc, serve } from '../web/app_driver.mjs';

const require = createRequire(process.env.PW_DIR ? process.env.PW_DIR + '/' : import.meta.url);
const { chromium } = require('playwright-core');

const argv = process.argv.slice(2);
const opt = (n, d) => { const i = argv.indexOf('--' + n); return i < 0 ? d : argv[i + 1]; };
const root = path.resolve(opt('web', 'build/web'));
const outDir = path.resolve(opt('out', 'docs/wiki/images'));
const langs = opt('lang', 'en,fr,de,es,it').split(',');
const only = opt('only', '').split(',').filter(Boolean);
// 1.2 device pixels and quality 62 keep a screenshot near 20 KB: the in-app help bundles five languages of them.
const quality = Number(opt('quality', '62'));
const repo = path.resolve(opt('repo', '.'));
// One file per guide chapter: tool/guide_shots/shots/<chapter>.json
const shotsDir = path.join(repo, 'tool/guide_shots/shots');
const chapters = opt('chapter', '').split(',').filter(Boolean);
const spec = { shots: fs.readdirSync(shotsDir).filter(f => f.endsWith('.json') && (!chapters.length || chapters.some(c => f.startsWith(c))))
  .sort().flatMap(f => JSON.parse(fs.readFileSync(path.join(shotsDir, f), 'utf8')).shots) };
// The build the shots were taken from is part of every file name:
// <id>[--part].<lang>.b<commit>.jpg — a re-shoot from a newer build writes a
// new name, rewrites the guides' references to it and removes the old file.
import { execSync } from 'child_process';
const sha = opt('build', execSync('git rev-parse --short=8 HEAD', { cwd: opt('repo', '.') }).toString().trim());
const version = (() => { try { const v = JSON.parse(fs.readFileSync(path.join(root, 'version.json'), 'utf8')); return `${v.version}+${v.build_number}`; } catch { return 'unknown'; } })();
const stamp = `b${sha}`;
const taken = new Date().toISOString().slice(0, 10);
const made = [];
const LOCALE = { en: 'en-US', fr: 'fr-FR', de: 'de-DE', es: 'es-ES', it: 'it-IT' };
// --phone WxH overrides the phone window (store screenshots: 430x932 at --dpr 3 is 1290x2796).
// The Demo's place is in Pézenas: its hours read as they do there, wherever the pictures are taken.
const ZONE = 'Europe/Paris';
const VIEW = { phone: opt('phone', '390x844').split('x').map(Number), tablet: [820, 1100], desktop: [1280, 860] };
const PERSONA = { owner: 'demoPersonaOwner', admin: 'demoPersonaAdmin', member: 'demoPersonaMember', kiosk: 'demoPersonaKiosk' };

const server = await serve(root);
const port = server.port;

const exe = opt('chrome', process.env.HOME + '/Library/Caches/ms-playwright/chromium_headless_shell-1208/chrome-headless-shell-mac-arm64/chrome-headless-shell');
const browser = await chromium.launch({ executablePath: exe, args: ['--use-gl=angle', '--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });

const ROLES = '[role=button],[role=tab],[role=menuitem],[role=link],[role=checkbox],[role=switch],[role=radio],[role=option],[role=menuitemradio]';
const sleep = (p, ms) => p.waitForTimeout(ms);
let failures = 0;

for (const lang of langs) {
  const arb = JSON.parse(fs.readFileSync(path.join(repo, `lib/l10n/app_${lang}.arb`), 'utf8'));
  const t = k => { const v = arb[k]; if (typeof v !== 'string') throw new Error(`no string ${k} in ${lang}`); return v; };
  // `@key` is an ARB string; `@key|name=Ada;count=3` fills its {placeholders}, `@key|unit=@other` with another string.
  const txt = s => {
    if (typeof s !== 'string' || !s.startsWith('@')) return s;
    const [key, args] = s.slice(1).split('|');
    let out = t(key);
    for (const pair of (args ?? '').split(';').filter(Boolean)) { const [k, v] = pair.split('='); out = out.split(`{${k}}`).join(txt(v)); }
    return out;
  };
  let w = 0, h = 0, h0 = 0, ctx = null, page = null, persona = null, entered;
  const app = appDriver(() => page, { lang, txt });
  const { locate, click } = app;

  // [link] is the query of an address into the Demo (business, person, page): the door then leads there.
  async function boot(view, link) {
    if (ctx) await ctx.close();
    [w, h] = VIEW[view]; h0 = h;
    ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: Number(opt('dpr', '1.2')), locale: LOCALE[lang], timezoneId: ZONE });
    page = await ctx.newPage();
    await page.goto(`http://localhost:${port}/#/demo${link ? `?${link}` : ''}`);
    await sleep(page, 9000);
    await app.showWords();
    await sleep(page, 1200);
    // The demo page opens on its door (demoEntryAction), which enters the demo; an older build asks again
    // in a sheet (demoEntryStart).
    try { await click(t('demoEntryAction')); } catch { await click(t('demoEntryStart')); }
    await sleep(page, 4500);
    persona = new URLSearchParams(link ?? '').get('persona') ?? 'owner';
    entered = link;
  }
  // A static page of the web build (the setup wizard): no demo, plain DOM.
  async function bootPlain(view, url) {
    if (ctx) await ctx.close();
    [w, h] = VIEW[view]; h0 = h;
    ctx = await browser.newContext({ viewport: { width: w, height: h }, deviceScaleFactor: Number(opt('dpr', '1.2')), locale: LOCALE[lang], timezoneId: ZONE });
    page = await ctx.newPage();
    await page.goto(`http://localhost:${port}${url.replace('{lang}', lang)}`);
    await sleep(page, 2500);
    persona = null;
  }
  // The demo bar names the person in use; a tap there unfolds all four, and a tap on one of them folds them again.
  async function setPersona(p) {
    if (persona === p) return;
    if (!PERSONA[p]) throw new Error(`no such person: ${p}`);
    await click(t(PERSONA[persona]));
    await sleep(page, 900);
    await click(t(PERSONA[p]));
    await sleep(page, 3500);
    persona = p;
  }
  async function run(steps) {
    for (const s of steps) {
      if (s.hash) { await page.evaluate(x => { location.hash = x; }, s.hash); await sleep(page, s.wait ?? 3200); }
      else if (s.click) {
        const target = Array.isArray(s.click) ? s.click : txt(s.click);
        // `via`: a tab that does not fit the row lives behind the overflow button.
        if (s.via) { try { await click(target, s.nth ?? 0); } catch { await click(s.via); await sleep(page, 700); await click(target, s.nth ?? 0); } }
        else await click(target, s.nth ?? 0); await sleep(page, s.wait ?? 1400); }
      else if (s.at) { const top = await topOfApp(); await page.mouse.click(s.at[0], top + s.at[1]); await sleep(page, s.wait ?? 1400); }
      else if (s.viewport) { [w, h] = s.viewport; await page.setViewportSize({ width: w, height: h }); await sleep(page, 1500); }
      // a control that asks for a file gets one of the repository, invented like the Demo itself
      else if (s.file) { const [asked] = await Promise.all([page.waitForEvent('filechooser', { timeout: 15000 }), click(txt(s.file[0]))]); await asked.setFiles(path.join(repo, s.file[1])); await sleep(page, s.wait ?? 2500); }
      else if (s.type) { await page.keyboard.type(s.type, { delay: 40 }); await sleep(page, 500); }
      else if (s.fill) await app.fill(txt(s.fill[0]), txt(s.fill[1]), { nth: s.nth }); // the lines of a document have fields of one name
      else if (s.scroll != null) { await page.mouse.move(w / 2, h / 2); await page.mouse.wheel(0, s.scroll); await sleep(page, s.wait ?? 900); }
      else if (s.show) await show(s.show);
      else if (s.press) { await page.keyboard.press(s.press); await sleep(page, 700); }
      else if (s.css) { await page.locator(s.css).first().click(); await sleep(page, s.wait ?? 900); }
      else if (s.eval) { await page.evaluate(s.eval); await sleep(page, s.wait ?? 600); }
      else if (s.wait) await sleep(page, s.wait);
      else throw new Error('unknown step ' + JSON.stringify(s));
    }
  }
  // Scrolls until the control that says [label] stands well inside the page, as a person does before tapping it: what is
  // off the screen has a place too, and a tap there goes nowhere.
  async function show(label) {
    let before = null;
    for (let i = 0; i < 40; i++) {
      const box = await boxOf(label).catch(() => null), top = await topOfApp();
      if (box && box.y >= top + 130 && box.y + Math.min(box.height, h / 2) <= h - 60) return;
      if (box && before === box.y) return; // the end of the list
      before = box?.y ?? null;
      await page.mouse.move(w / 2, h * 0.6);
      await page.mouse.wheel(0, box ? Math.max(-600, Math.min(600, Math.round(box.y - (top + 160)))) : 400);
      await sleep(page, 600);
    }
    throw new Error('not on the page: ' + label + ' (' + lang + ')');
  }
  // The demo banner sits above the app; every shot starts below it. The fixed cuts of the recipes are measured from a
  // line this far below the banner; a whole picture begins at the app's own edge.
  const BAR_GAP = 8;
  // How far the Demo's bar itself reaches below its controls: a whole picture begins under it.
  const BAR_RIM = 4;
  async function topOfApp() {
    let bottom = 0;
    for (const k of ['demoSessionLeave', 'demoSessionReset']) {
      const loc = page.locator(ROLES).filter({ hasText: new RegExp(esc(t(k)), 'i') });
      // The banner's own control, never a container that holds the whole page with it (the wide window).
      for (const r of await Promise.all((await loc.all()).map(l => l.boundingBox()))) {
        if (r && r.height < 120) bottom = Math.max(bottom, r.y + r.height);
      }
    }
    return bottom ? Math.ceil(bottom) + BAR_GAP : 0;
  }
  // A tip is a help bubble over the content: click it away, never shoot it.
  async function clearTips() {
    for (const label of [t('helpHintDismiss'), t('gettingStartedNotNow')]) {
      for (let i = 0; i < 8; i++) {
        const loc = page.locator(ROLES).filter({ hasText: new RegExp(esc(label), 'i') });
        if (await loc.count() === 0) break;
        // The tip's own button: the smallest control that says it, never a container that holds the tip with the
        // rest of the page (at the desk the first match is the whole frame, and its middle is another control).
        const boxes = (await Promise.all((await loc.all()).map(l => l.boundingBox().catch(() => null))))
          .filter(Boolean).sort((a, b) => a.width * a.height - b.width * b.height);
        const box = boxes[0];
        if (!box) break;
        await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
        await sleep(page, 500);
      }
    }
  }
  // A form that is still loading is work in progress: wait for the spinners
  // to go and for two renders, 700 ms apart, to come out byte-identical.
  // The pointer waits in a corner: where it rests, a control says its name over the picture.
  async function settle(keepTips = false) {
    if (!keepTips) await clearTips();
    await page.mouse.move(1, 1);
    await app.settle();
  }
  // Grow the window until the screen no longer scrolls, so a long form is
  // shot whole. Returns a function that puts the window back.
  async function grow() {
    const extent = () => page.evaluate(() => Math.max(0, ...[...document.querySelectorAll('flt-semantics')].map(e => e.scrollHeight - e.clientHeight)));
    for (let i = 0; i < 3; i++) {
      const ext = await extent();
      if (ext < 8) break;
      // A browser canvas is blank beyond 8192 device pixels: never grow past that.
      const cap = Math.floor(8000 / Number(opt('dpr', '1.2')));
      h = Math.min(h + ext + 40, cap);
      await page.setViewportSize({ width: w, height: h });
      await sleep(page, 1500);
    }
  }
  async function shoot(file, clip) {
    // A redirect failure also settles to a stable frame. Reject it before
    // writing the guide asset so the existing retry can start a fresh page.
    const failed = await page.evaluate(() => [...document.querySelectorAll('flt-semantics')]
      .some(e => e.getClientRects().length && [e.textContent, e.getAttribute('aria-label')]
        .some(value => /GoException:|Cannot use the Ref of routerProvider|^Page Not Found$/i.test(value?.trim() ?? ''))));
    if (failed) throw new Error('Router error screen during guide capture');
    const top = await topOfApp();
    const edge = Math.max(0, top - BAR_GAP + BAR_RIM);
    const c = clip ? [clip[0], clip[1] + top, clip[2], clip[3]] : [0, edge, w, h - edge];
    await page.screenshot({ path: file, type: 'jpeg', quality, clip: { x: c[0], y: c[1], width: c[2], height: c[3] } });
  }
  function name(id, partId) { return path.join(outDir, `${id}${partId ? '--' + partId : ''}.${lang}.${stamp}.jpg`); }
  // Where the control that says [label] stands. A field says its name on the input inside its node, where [locate]
  // does not look: `field:NAME` is the field that is called exactly so, not a text that contains the words.
  async function boxOf(label) {
    if (typeof label !== 'string' || !label.startsWith('field:')) return locate(Array.isArray(label) ? label.map(txt) : txt(label));
    const words = txt(label.slice('field:'.length));
    const box = await page.getByLabel(words, { exact: true }).first().boundingBox({ timeout: 5000 }).catch(() => null);
    if (!box) throw new Error('no field is called "' + words + '" (' + lang + ')');
    return box;
  }
  // Where a part starts or ends: a label on screen, relative to the app.
  async function yOf(label, top, pad = 10) {
    const box = await boxOf(label);
    return Math.max(0, Math.floor(box.y - top - pad));
  }
  // Where a part ends that closes with a control: the lower edge of what says [label], relative to the app.
  async function below(label, top, pad = 10) {
    const box = await boxOf(label);
    return Math.min(h - top, Math.ceil(box.y + box.height - top + pad));
  }
  async function part(file, p, top) {
    if (p.steps) await run(p.steps);
    if (p.from || p.to || p.below) {
      const y0 = p.from ? await yOf(p.from, top, p.pad ?? 10) : 0;
      const y1 = p.below ? await below(p.below, top, p.padBelow ?? p.pad ?? 10) : p.to ? await yOf(p.to, top, p.padTo ?? p.pad ?? 10) : h - top;
      await shoot(file, [0, y0, w, Math.max(40, y1 - y0)], true);
    } else await shoot(file, p.clip, true);
  }

  let view = null;
  for (const sh of spec.shots) {
    if (only.length && !only.some(o => sh.id.includes(o))) continue;
    for (let attempt = 1; attempt <= 2; attempt++) try {
      if (sh.url) {
        view = sh.view ?? 'phone'; await bootPlain(view, sh.url);
        await run(sh.steps ?? []);
      } else {
        if (sh.view !== view || sh.fresh || sh.link !== entered) { view = sh.view ?? 'phone'; await boot(view, sh.link); }
        await setPersona(sh.persona ?? 'owner');
        await run(sh.steps ?? []);
        await settle(sh.keepTips);
        if (sh.full !== false) await grow();
        await settle(sh.keepTips);
      }
      if (process.env.GUIDE_SHOTS_DEBUG) await page.screenshot({ path: path.join(process.env.TMPDIR || '/tmp', `guide-shots-debug-${sh.id}.${lang}.png`) });
      const top = await topOfApp();
      if (sh.cut) await part(name(sh.id), sh.cut, top);
      else if (sh.clip !== false) await shoot(name(sh.id), sh.clip, true);
      for (const p of sh.parts ?? []) await part(name(sh.id, p.id), p, top);
      await page.setViewportSize({ width: w, height: (h = h0) });
      made.push({ id: sh.id, lang, file: path.basename(name(sh.id)), parts: (sh.parts ?? []).map(p => path.basename(name(sh.id, p.id))), persona: sh.persona ?? 'owner', view: sh.view ?? 'phone', build: sha, version, taken, shows: sh.shows ?? '' });
      console.log(`${lang} ok   ${sh.id}`);
      break;
    } catch (e) {
      view = null; // a failed step leaves the app in an unknown place: start clean
      if (attempt === 2 && page) await page.screenshot({ path: path.join(process.env.TMPDIR || '/tmp', `guide-shots-fail-${sh.id}.${lang}.png`) }).catch(() => {});
      if (attempt === 2) { failures++; console.log(`${lang} FAIL ${sh.id}: ${e.message.split('\n')[0]}`); }
    }
  }
  if (ctx) await ctx.close();
}
await browser.close();
server.close();

// Bookkeeping: one manifest per language (languages are shot in parallel),
// and the files of builds this run superseded are removed. The guides keep
// writing the logical name; tool/build_user_guide.dart resolves it.
for (const lang of langs) {
  const mine = made.filter(m => m.lang === lang);
  if (!mine.length) continue;
  const file = path.join(outDir, `_shots.${lang}.json`);
  const manifest = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, 'utf8')) : { shots: [] };
  for (const m of mine) manifest.shots = manifest.shots.filter(o => o.id !== m.id);
  manifest.shots.push(...mine);
  manifest.shots.sort((a, b) => a.id.localeCompare(b.id));
  fs.writeFileSync(file, JSON.stringify(manifest, null, 1) + '\n');
}
const current = new Set(made.flatMap(m => [m.file, ...m.parts]));
for (const f of fs.readdirSync(outDir)) {
  const m = f.match(/^(.*\.(?:en|fr|de|es|it))\.b[0-9a-f]+\.jpg$/);
  if (!m || current.has(f)) continue;
  if ([...current].some(c => c.startsWith(m[1] + '.b'))) fs.unlinkSync(path.join(outDir, f));
}
process.exitCode = failures ? 1 : 0;
