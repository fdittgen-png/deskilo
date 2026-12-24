// SPDX-License-Identifier: AGPL-3.0-or-later
// Assembles public/, the whole site the package of www.deskilo.org serves. No dependencies.
//
//   Pages and the web app, from the output of flutter build web (what the workflow does):
//     SITE_URL=https://www.example.com node tool/site/build_site.mjs --web build/web --out DIR
//   Pages only, from a DesKilo checkout (no web app):
//     SITE_URL=https://www.example.com node tool/site/build_site.mjs --src . --out DIR
//
//   --web DIR     a Flutter web build (built with --base-href /app/): the app is served
//                 under /app/, and the welcome page, guides and setup pages are already in it
//   --src DIR     a DesKilo checkout (needs web/ and assets/help/images/)
//                 (its program lies at the root, or in b/<commit>/ after versioned_build.mjs)
//   --out DIR     what to write; it is emptied first (default: public/ beside this file's folder)
//   --keep N      how many of the builds in DIR stay beside the new one, the newest first
//                 (default 1): a tab that is open while the site changes asks for their parts
//   SITE_URL      where the site will live, no trailing slash. Empty = relative
//   APP_URL       where the web app lives (default: SITE_URL/app/ with --web, else GitHub Pages)
//   SOURCE_SHA    the DesKilo commit, recorded in BUILD.txt
//
// It copies the pages, points the links that were written for GitHub Pages at
// SITE_URL (our pages) and APP_URL (the app), and fails if a relative link or
// image does not resolve. builds.json lists the builds in b/ with the time of
// their publication, FILES.txt every served file with its SHA-256 and size, and
// BUILD.txt names the digest of that list. The package carries a copy of this file and of
// build_layout.mjs, so that its branch shows what made it.
import {createHash} from 'node:crypto';
import {cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, renameSync, rmSync, statSync,
  writeFileSync} from 'node:fs';
import {dirname, join, relative, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {buildFolder, commitPattern, currentFolder, option} from '../web/build_layout.mjs';

const pagesUrl = 'https://fdittgen-png.github.io/deskilo/';

/// Links written for GitHub Pages: first those to our pages, then what is left is the app.
const ourLinks = /https:\/\/fdittgen-png\.github\.io\/deskilo\/(?=welcome\/|guide\/|setup\.html|product\.html|privacy\.html|api\/)/g;
const appLinks = /https:\/\/fdittgen-png\.github\.io\/deskilo\//g;

/// The setup guides link each other by the names of their wiki pages; on the site those are setup-<lang>.html.
const wikiPages = {
  'Setup-Guide': 'setup-en.html', 'Guide-de-demarrage': 'setup-fr.html', 'Einrichtungsanleitung': 'setup-de.html',
  'Guia-de-puesta-en-marcha': 'setup-es.html', 'Guida-di-avvio': 'setup-it.html',
};
const wikiLinks = new RegExp(`(href=")(${Object.keys(wikiPages).join('|')})(?=[#"])`, 'g');

/// The folders and files under web/ that make the site without the app.
const pageFolders = ['welcome', 'guide', 'api', 'workspace-xml', 'icons'];
const pageFiles = ['product.html', 'product.js', 'product_capabilities.js', 'product_webmcp.js', 'webmcp.js',
  'cost_planner.js', 'privacy.html', 'favicon.png'];

/// The list of the builds in b/, the note about this site, and the list of its files.
const buildList = 'builds.json';
const buildNote = 'BUILD.txt';
const fileList = 'FILES.txt';

/// A reason to stop before anything is written: a wrong call or a wrong folder.
class UsageError extends Error {}

/// What this run works with, from the command line [args] and the environment [env].
function settings(args, env) {
  const web = option(args, '--web');
  const src = option(args, '--src');
  if (!web && !src) throw new UsageError('usage: build_site.mjs (--web WEB_BUILD | --src DESKILO_CHECKOUT) [--out DIR] [--keep N]');
  const keep = option(args, '--keep', '1');
  if (!/^\d+$/.test(keep)) throw new UsageError(`--keep takes a number of builds; got '${keep}'`);
  const siteUrl = (env.SITE_URL ?? '').replace(/\/+$/, '');
  const besideThisFolder = resolve(dirname(fileURLToPath(import.meta.url)), '..', 'public');
  return {
    web: web && resolve(web),
    src: src && resolve(src),
    out: resolve(option(args, '--out', besideThisFolder)),
    siteUrl,
    appUrl: (env.APP_URL ?? (web ? `${siteUrl}/app/` : pagesUrl)).replace(/\/*$/, '/'),
    commit: env.SOURCE_SHA || '',
    keep: Number(keep),
  };
}

/// Stops unless each of [paths] is in [dir], which should be [what].
function requireIn(dir, paths, what) {
  for (const path of paths) {
    if (!existsSync(join(dir, path))) throw new UsageError(`not a DesKilo ${what}: ${path} missing in ${dir}`);
  }
}

/// Stops unless the source of this run is what it says it is; answers the commit whose folder
/// holds the program, or nothing where the program lies at the root or there is none.
async function checkSource({web, src, commit}) {
  if (!web) {
    requireIn(src, ['web/welcome/index.html', 'web/guide/en.html', 'web/guide/setup-en.html', 'assets/help/images'],
      'checkout');
    return null;
  }
  requireIn(web, ['index.html', 'flutter_bootstrap.js', 'welcome/index.html', 'guide/en.html', 'guide/setup-en.html'],
    'web build');
  const folder = await currentFolder(web).catch((error) => { throw new UsageError(error.message); });
  if (!folder) return null;
  if (commit && folder !== buildFolder(commit)) {
    throw new UsageError(`this should be the build of ${commit}, but its program lies in ${folder}`);
  }
  return folder.split('/')[1];
}

/// The builds the site in [out] says it holds, the newest first. A list that is missing or
/// cannot be read is no reason to stop: then nobody knows which build is the newest.
function listedBuilds(out) {
  let list;
  try {
    list = JSON.parse(readFileSync(join(out, buildList), 'utf8'));
  } catch {
    return [];
  }
  if (!Array.isArray(list)) return [];
  return list
    .filter((build) => commitPattern.test(build?.commit) && !Number.isNaN(Date.parse(build.time)) &&
      existsSync(join(out, buildFolder(build.commit), 'main.dart.js')))
    .map(({commit, time}) => ({commit, time}))
    .sort((a, b) => Date.parse(b.time) - Date.parse(a.time));
}

/// Empties [out] but for the folders of the builds [kept]. They wait beside it for a moment,
/// on the same disk, so that no file of them is copied.
function emptyBut(kept, out) {
  mkdirSync(dirname(out), {recursive: true});
  const aside = mkdtempSync(join(dirname(out), '.kept-builds-'));
  for (const {commit} of kept) renameSync(join(out, buildFolder(commit)), join(aside, commit));
  empty(out);
  if (kept.length) mkdirSync(join(out, 'b'));
  for (const {commit} of kept) renameSync(join(aside, commit), join(out, buildFolder(commit)));
  rmSync(aside, {recursive: true});
}

/// Leaves [out] as an empty folder.
function empty(out) {
  rmSync(out, {recursive: true, force: true});
  mkdirSync(out, {recursive: true});
}

/// Copies the pages of the checkout [src] with the pictures they show; answers how many pictures.
function copyPages(src, out) {
  const copy = (from, to) => cpSync(join(src, from), join(out, to), {recursive: true});
  // What is copied is what the checkout has: a page that is gone is found by the check of the links.
  for (const path of [...pageFolders, ...pageFiles]) if (existsSync(join(src, 'web', path))) copy(`web/${path}`, path);
  const pictures = new Set();
  for (const name of readdirSync(join(out, 'guide')).filter((name) => name.endsWith('.html'))) {
    const html = readFileSync(join(out, 'guide', name), 'utf8');
    for (const match of html.matchAll(/assets\/assets\/help\/images\/([^"'\s)]+)/g)) pictures.add(match[1]);
  }
  for (const name of pictures) copy(`assets/help/images/${name}`, `assets/assets/help/images/${name}`);
  return pictures.size;
}

/// Every file under [dir], as paths relative to it with forward slashes.
function filesIn(dir, below = '') {
  return readdirSync(join(dir, below), {withFileTypes: true}).flatMap((entry) => {
    const path = below + entry.name;
    return statSync(join(dir, path)).isDirectory() ? filesIn(dir, path + '/') : [path];
  });
}

/// Whether the offline copy of the app holds a checksum of [path], or it belongs to one build
/// for good: such a file is never rewritten.
const isPinned = (path) => /^(assets|b|canvaskit|icons)\//.test(path) ||
  ['index.html', 'boot_status.js', 'manifest.json', 'version.json', 'flutter_bootstrap.js', 'flutter.js'].includes(path);

/// Whether [path] is a text that may name an address: the program and the engine are not.
const hasLinks = (path) => /\.(html|css|json|txt)$/.test(path) ||
  (/\.js$/.test(path) && !/(^|\/)(main\.dart|canvaskit)[^/]*\.js$/.test(path) && !path.includes('/canvaskit/'));

/// Rewrites those of [paths] under [out] that [change] gives another text; answers how many.
function rewrite(out, paths, change) {
  let changed = 0;
  for (const path of paths) {
    const before = readFileSync(join(out, path), 'utf8');
    const after = change(before);
    if (after === before) continue;
    writeFileSync(join(out, path), after);
    changed++;
  }
  return changed;
}

/// Points the links in [out] that were written for GitHub Pages at this site and its app.
function pointLinksHere({out, siteUrl, appUrl}) {
  return rewrite(out, filesIn(out).filter((path) => hasLinks(path) && !isPinned(path)), (text) => text
    .replace(ourLinks, () => `${siteUrl}/`)
    .replace(appLinks, () => appUrl)
    .replace(wikiLinks, (_, head, page) => head + wikiPages[page]));
}

/// Gives the stylesheets and scripts the information pages name the [stamp] of the build.
///
/// The host's front end tells browsers to keep .css and .js for 31 days whatever the server answers, while
/// the pages themselves are asked for again. With the stamp a returning visitor gets the new page and the
/// new files, never the new page with last month's stylesheet.
function stampPages(out, stamp) {
  const pages = filesIn(out).filter((path) => path.endsWith('.html') && !isPinned(path));
  return rewrite(out, pages, (html) => html.replace(
    /(<(?:script|link)\b[^>]*?\b(?:src|href)=")([^"?#:]+\.(?:css|js))(")/g,
    (all, head, ref, tail) => (ref.startsWith('/') ? all : `${head}${ref}?v=${stamp}${tail}`)));
}

/// The relative links and pictures of the pages in [out] that lead nowhere, as "page -> link".
/// The builds [kept] from earlier were checked when they were new.
function brokenLinks(out, kept) {
  const broken = new Set();
  const isKept = (path) => kept.some(({commit}) => path.startsWith(buildFolder(commit)));
  for (const page of filesIn(out).filter((path) => path.endsWith('.html') && !isKept(path))) {
    const html = readFileSync(join(out, page), 'utf8');
    for (const [, link] of html.matchAll(/\b(?:href|src)="([^"]+)"/g)) {
      const path = link.split(/[?#]/)[0];
      if (!path || /^([a-z][a-z0-9+.-]*:|\/\/|#)/i.test(link) || path.startsWith('/') || /['+]/.test(path)) continue;
      const target = resolve(dirname(join(out, page)), path);
      if (!existsSync(target) && !existsSync(join(target, 'index.html'))) broken.add(`${page} -> ${link}`);
    }
  }
  return [...broken];
}

/// The SHA-256 of [data] in hex.
const sha256 = (data) => createHash('sha256').update(data).digest('hex');

/// Writes FILES.txt, one line for each served file but the two notes themselves, sorted by path;
/// answers the line of BUILD.txt that names it.
function writeFileList(out) {
  const lines = filesIn(out).filter((path) => path !== buildNote && path !== fileList).sort().map((path) => {
    const bytes = readFileSync(join(out, path));
    return `${sha256(bytes)}  ${bytes.length}  ${path}\n`;
  });
  const list = lines.join('');
  writeFileSync(join(out, fileList), list);
  return `files: ${lines.length} sha256:${sha256(list)}`;
}

/// Writes BUILD.txt, which says what this site was made from, when and for which address, and
/// carries the line [files] about the list of its files.
function writeBuildNote({out, commit, siteUrl, appUrl, web}, time, files) {
  writeFileSync(join(out, buildNote), [
    `source: fdittgen-png/deskilo@${commit || '(unknown)'}`,
    `built: ${time}`,
    `site_url: ${siteUrl || '(relative)'}`,
    `app_url: ${appUrl}`,
    `mode: ${web ? 'pages + web app' : 'pages only'}`,
    files,
    '',
  ].join('\n'));
}

/// Builds the site [run] describes and says on the console what came of it.
async function build(run) {
  const {web, src, out, siteUrl, appUrl, commit, keep} = run;
  const own = await checkSource(run);
  // Without the app nothing under /app/ is served, and no tab can ask for a part of it.
  const kept = web ? listedBuilds(out).filter((build) => build.commit !== own).slice(0, keep) : [];
  emptyBut(kept, out);
  let pictures = 0;
  if (web) cpSync(web, out, {recursive: true});
  else pictures = copyPages(src, out);
  const pointed = pointLinksHere(run);
  const stamp = commit.slice(0, 8) || Date.now().toString(36);
  const stamped = stampPages(out, stamp);
  console.log(`${stamped} pages name their stylesheets and scripts with ?v=${stamp}`);

  const time = new Date().toISOString();
  const builds = [...(own ? [{commit: own, time}] : []), ...kept];
  writeFileSync(join(out, buildList), JSON.stringify(builds, null, 1) + '\n');
  console.log(`builds in b/: ${builds.map((build) => build.commit).join(', ') || 'none'}`);

  const files = filesIn(out);
  const size = files.reduce((sum, path) => sum + statSync(join(out, path)).size, 0);
  console.log(`public/: ${files.length} files, ${(size / 1048576).toFixed(1)} MB, ${pictures} guide images, ${pointed} files re-pointed`);
  console.log(`site ${siteUrl || '(relative)'} · app ${appUrl} · ${web ? 'with the web app' : 'pages only'}`);
  writeBuildNote(run, time, writeFileList(out));

  // A site that answers 404 to its own pictures is worse than no new site.
  const broken = brokenLinks(out, kept);
  if (broken.length) throw new Error(`${broken.length} unresolved reference(s):\n  ${broken.slice(0, 30).join('\n  ')}`);
}

try {
  await build(settings(process.argv.slice(2), process.env));
} catch (error) {
  console.error(error.message);
  process.exitCode = error instanceof UsageError ? 2 : 1;
}
