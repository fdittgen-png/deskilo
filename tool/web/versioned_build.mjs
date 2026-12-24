// SPDX-License-Identifier: AGPL-3.0-or-later
// Gives a web build a folder of its own, so that the next publication does
// not take away the parts an open tab still asks for: the program with its
// parts, the assets and the engine move to b/<commit>/, and the start file
// tells Flutter's loader that folder. index.html and its base address stay.
//
//   node tool/web/versioned_build.mjs --dir build/web --build <commit>
//
// It checks everything first and stops with a sentence before it moves a file.
import {cp, mkdir, readFile, readdir, rename, stat, writeFile} from 'node:fs/promises';
import {dirname, join, resolve} from 'node:path';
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

/// Whether there is a file or folder at [path].
const exists = (path) => stat(path).then(() => true, () => false);

/// The start file [text] with the loader sent to [folder]. The addresses are
/// made whole against the base address of the page: a deep link finds the
/// build too, and the plugin that reads the version accepts only whole ones.
function withFolder(text, folder) {
  const calls = text.split('_flutter.loader.load(').length - 1;
  const known = text.split(loaderCall).length - 1;
  if (calls !== 1 || known !== 1) {
    throw new Error(`looked for the call ${loaderCall} exactly once in ${bootstrap} and found it ` +
      `${known === 0 ? 0 : calls} times: Flutter writes this file differently now`);
  }
  const address = (path) => `new URL(${JSON.stringify(path)}, document.baseURI).href`;
  return text.replace(loaderCall, () => `_flutter.loader.load({config: {
  entrypointBaseUrl: ${address(folder)},
  assetBase: ${address(folder)},
  canvasKitBaseUrl: ${address(folder + 'canvaskit/')},
}});`);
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
  const start = withFolder(await readFile(join(dir, bootstrap), 'utf8'), folder);

  await mkdir(target, {recursive: true});
  const program = (await readdir(dir)).filter((name) => name.startsWith('main.dart.js'));
  for (const name of [...program, 'assets', 'canvaskit']) await rename(join(dir, name), join(target, name));
  for (const path of copiedToRoot) await copy(join(target, path), join(dir, path));
  for (const path of copiedToFolder) await copy(join(dir, path), join(target, path));
  await writeFile(join(dir, bootstrap), start);
  console.log(`${folder}: ${program.length} program files, the assets and the engine`);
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
