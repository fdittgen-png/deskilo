// SPDX-License-Identifier: AGPL-3.0-or-later
// Gives a web build a folder of its own, so that the next publication does
// not take away the parts an open tab still asks for: the program with its
// parts, the assets and the engine move to b/<commit>/, and the start file
// tells Flutter's loader that folder. index.html and its base address stay.
// The start file also learns how large the files of the program and of the
// engine are, unpacked: a server that packs them does not say it, and the page
// says how far it is. It learns as well which parts hold the whole app, which
// somebody who is signed in needs from the start.
// Every large file of the program is also laid down in small packed pieces, for
// a line that broke in the middle of it (web/boot_status.js). A page that puts
// one together runs it as a text of its own, so the content policy of
// index.html gets the checksums of these files: these texts and no others.
//
//   node tool/web/versioned_build.mjs --dir build/web --build <commit>
//
// It checks everything first and stops with a sentence before it moves a file.
import {cp, mkdir, readFile, readdir, rename, stat, writeFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {dirname, join, resolve} from 'node:path';
import {gzipSync} from 'node:zlib';
import {buildFolder, option} from './build_layout.mjs';

const bootstrap = 'flutter_bootstrap.js';
const loaderCall = '_flutter.loader.load();';

/// What must be there to be moved; the parts of the program come with it.
const moved = ['main.dart.js', 'assets', 'canvaskit/canvaskit.js', 'canvaskit/canvaskit.wasm'];

/// What is asked for at the root as well, from outside the running program:
/// the guide pages link the pictures of the help; the notification plugin
/// registers its worker by a fixed path under the page, and a worker keeps
/// its address from one build to the next.
const copiedToRoot = [
  'assets/assets/help/images',
  'assets/packages/flutter_local_notifications_web/web/notifications_service_worker.js',
];

/// What a build also carries in its folder: the version an open tab names is
/// read beside its assets first, and stays its own.
const copiedToFolder = ['version.json'];

/// The files of the engine, of which a browser asks for one kind.
const ofTheEngine = ['canvaskit/', 'canvaskit/chromium/']
  .flatMap((folder) => [`${folder}canvaskit.js`, `${folder}canvaskit.wasm`]);

/// How many bytes of a file of the program one piece holds, unpacked: about a
/// quarter of a megabyte on the line. A smaller file has no pieces.
const pieceBytes = 1 << 20;

/// The name under which the program asks for the whole app: the prefix of its
/// deferred import (lib/app/whole_app_gate.dart).
const wholeApp = 'whole';

/// The scripts the entry page allows, before the checksums of the program.
const allowed = "script-src 'self' 'wasm-unsafe-eval'";

/// The size of each file of [names] that is in [dir], by its name.
async function sizesOf(dir, names) {
  const sizes = {};
  for (const name of names) if (await exists(join(dir, name))) sizes[name] = (await stat(join(dir, name))).size;
  return sizes;
}

/// The files that hold the whole app, as the [program] lists them for itself.
function partsOfTheApp(program) {
  const libraries = /deferredLibraryParts:\{([^}]*)\}/.exec(program)?.[1] ?? '';
  const files = /deferredPartUris:(\[[^\]]*\])/.exec(program)?.[1];
  const own = new RegExp(`(?:^|,)${wholeApp}:\\[([\\d,]*)\\]`).exec(libraries)?.[1];
  if (!own || !files) {
    throw new Error(`looked in main.dart.js for the parts of the library ${wholeApp} and did not find them: ` +
      'dart2js lists them differently now, or the import in lib/app/whole_app_gate.dart has another name');
  }
  const names = JSON.parse(files);
  return own.split(',').map((at) => names[Number(at)]);
}

/// Whether there is a file or folder at [path].
const exists = (path) => stat(path).then(() => true, () => false);

/// The start file [text] with the loader sent to [folder], and what the page's
/// own status [knows] of the build. The addresses are made whole against the base address of the page: a deep link finds the
/// build too, and the plugin that reads the version accepts only whole ones.
function withFolder(text, folder, knows) {
  const calls = text.split('_flutter.loader.load(').length - 1;
  const found = text.split(loaderCall).length - 1;
  if (calls !== 1 || found !== 1) {
    throw new Error(`looked for the call ${loaderCall} exactly once in ${bootstrap} and found it ` +
      `${found === 0 ? 0 : calls} times: Flutter writes this file differently now`);
  }
  const address = (path) => `new URL(${JSON.stringify(path)}, document.baseURI).href`;
  const known = Object.entries(knows).map(([name, value]) => `_flutter.${name} = ${JSON.stringify(value)};\n`).join('');
  return text.replace(loaderCall, () => `${known}_flutter.loader.load({config: {
  entrypointBaseUrl: ${address(folder)},
  assetBase: ${address(folder)},
  canvasKitBaseUrl: ${address(folder + 'canvaskit/')},
}});`);
}

/// The entry page [html], which also runs each of [texts].
function withTexts(html, texts) {
  if (html.split(allowed).length !== 2) throw new Error(`looked for ${allowed} exactly once in index.html and did not find it so`);
  const sums = texts.map((text) => ` 'sha256-${createHash('sha256').update(text).digest('base64')}'`);
  return html.replace(allowed, () => allowed + sums.join(''));
}

/// Lays [text] down in packed pieces in [folder].
async function layPieces(text, folder) {
  await mkdir(folder, {recursive: true});
  for (let at = 0; at < text.length; at += pieceBytes) {
    await writeFile(join(folder, `${at / pieceBytes}.bin`), gzipSync(text.subarray(at, at + pieceBytes), {level: 9}));
  }
}

/// Moves the build in [dir] into the folder of [commit].
async function version(dir, commit) {
  const folder = buildFolder(commit);
  const target = join(dir, folder);
  if (await exists(target)) throw new Error(`the folder ${folder} is there already: this build was versioned before`);
  for (const path of [bootstrap, ...moved, ...copiedToRoot, ...copiedToFolder]) {
    if (!await exists(join(dir, path))) {
      throw new Error(`looked for ${path} in ${dir} and did not find it: is this a finished web build?`);
    }
  }
  const made = await readFile(join(dir, bootstrap), 'utf8');
  const parts = (await readdir(dir)).filter((name) => name.startsWith('main.dart.js'));
  const scripts = parts.filter((name) => name.endsWith('.js'));
  const sizes = await sizesOf(dir, [...scripts, ...ofTheEngine]);
  // A build of an earlier commit has a page that counts nothing.
  const counts = made.includes('deskiloBootStatus');
  const inPieces = counts ? scripts.filter((name) => sizes[name] > pieceBytes) : [];
  const texts = await Promise.all(inPieces.map((name) => readFile(join(dir, name))));
  const start = withFolder(made, folder, counts ? {
    deskiloSizes: sizes, deskiloPiece: pieceBytes, deskiloApp: partsOfTheApp(await readFile(join(dir, 'main.dart.js'), 'utf8')),
  } : {});
  const page = counts ? withTexts(await readFile(join(dir, 'index.html'), 'utf8'), texts) : null;

  await mkdir(target, {recursive: true});
  for (const name of [...parts, 'assets', 'canvaskit']) await rename(join(dir, name), join(target, name));
  for (const path of copiedToRoot) await copy(join(target, path), join(dir, path));
  for (const path of copiedToFolder) await copy(join(dir, path), join(target, path));
  await writeFile(join(dir, bootstrap), start);
  if (page !== null) {
    for (const [at, name] of inPieces.entries()) await layPieces(texts[at], join(target, `${name}.pieces`));
    await writeFile(join(dir, 'index.html'), page);
  }
  console.log(`${folder}: ${parts.length} program files, the assets and the engine`);
}

/// Copies a file or a folder, with the folders above it.
async function copy(from, to) {
  await mkdir(dirname(to), {recursive: true});
  await cp(from, to, {recursive: true});
}

const args = process.argv.slice(2);
try {
  await version(resolve(option(args, '--dir', 'build/web')), option(args, '--build', ''));
} catch (error) {
  console.error(`versioned build: ${error.message}`);
  process.exitCode = 1;
}
