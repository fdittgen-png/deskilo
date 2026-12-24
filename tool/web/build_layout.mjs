// SPDX-License-Identifier: AGPL-3.0-or-later
// Where the files of a web build lie. The published site keeps several builds
// side by side, each in b/<commit>/ (tool/web/versioned_build.mjs); the other
// hosts serve the plain layout Flutter makes, with everything at the root.

/// A whole commit, the only name a build may have: it becomes part of a path.
export const commitPattern = /^[0-9a-f]{40}$/;

/// The folder of the build made from [commit], relative to the site.
export function buildFolder(commit) {
  if (!commitPattern.test(commit)) {
    throw new Error(`the build is named by its commit, 40 characters 0-9 and a-f; got '${commit}'`);
  }
  return `b/${commit}/`;
}

/// The value after [name] on the command line [args], or [fallback].
export function option(args, name, fallback = null) {
  const i = args.indexOf(name);
  return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
}
