// SPDX-License-Identifier: AGPL-3.0-or-later
// Where the files of a web build lie. The published site keeps several builds
// side by side, each in b/<commit>/ (tool/web/versioned_build.mjs); the other
// hosts serve the plain layout Flutter makes, with everything at the root.
import {readdir, stat} from 'node:fs/promises';
import {join} from 'node:path';

/// A whole commit, the only name a build may have: it becomes part of a path.
export const commitPattern = /^[0-9a-f]{40}$/;

/// The folder of the build made from [commit], relative to the site.
export function buildFolder(commit) {
  if (!commitPattern.test(commit)) {
    throw new Error(`the build is named by its commit, 40 characters 0-9 and a-f; got '${commit}'`);
  }
  return `b/${commit}/`;
}

/// The [path] of a file as the plain layout has it: without the folder of a
/// build at its start. A leading slash stays.
export const plainPath = (path) => path.replace(/^(\/?)b\/[0-9a-f]{40}\//, '$1');

/// The folder, relative to [dir], that holds the program of the one build in
/// it: empty for the plain layout. With several builds side by side nobody
/// can say which is meant, so it stops.
export async function currentFolder(dir) {
  const has = (path) => stat(join(dir, path)).then((s) => s.isFile(), () => false);
  const names = await readdir(join(dir, 'b')).catch(() => []);
  const folders = ['', ...names.filter((name) => commitPattern.test(name)).map(buildFolder)];
  const found = [];
  for (const folder of folders) if (await has(folder + 'main.dart.js')) found.push(folder);
  if (found.length !== 1) {
    throw new Error(`looked for the one build in ${dir} by its main.dart.js and found ${found.length} builds`);
  }
  return found[0];
}

/// The group the first-load trace counts a requested [path] in, the same in
/// both layouts.
export function traceGroup(path) {
  const plain = plainPath(path);
  return plain.startsWith('/assets/assets/help/images/') ? 'help_images'
    : plain.startsWith('/assets/assets/help/') ? 'help_text'
    : plain.startsWith('/assets/assets/instance/') ? 'instance_bundle'
    : plain.startsWith('/assets/') ? 'other_assets'
    : plain.startsWith('/canvaskit/') ? 'engine'
    : plain.endsWith('.js') ? 'scripts' : 'other';
}

/// The value after [name] on the command line [args], or [fallback].
export function option(args, name, fallback = null) {
  const i = args.indexOf(name);
  return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
}
