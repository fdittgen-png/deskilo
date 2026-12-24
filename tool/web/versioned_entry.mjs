// SPDX-License-Identifier: AGPL-3.0-or-later
// Gives every script and stylesheet the entry page of a build names an address
// of this build: name.js?v=<commit>. The host of www.deskilo.org lets browsers
// keep such files for 31 days, whatever its server says; only an address that
// changes brings a returning visitor the new app. The manifest, the icons and
// the base address stay, and so does what comes from another host.
//
//   node tool/web/versioned_entry.mjs --dir build/web --build <commit>
//
// It runs after versioned_build.mjs and before the list of the offline copy is
// written, whose checksums are those of the final files.
import {readFile, writeFile} from 'node:fs/promises';
import {join, resolve} from 'node:path';
import {buildFolder, option} from './build_layout.mjs';

const entry = 'index.html';

/// The address in a script or link tag, with what stands before it and the quote after it.
const addresses = /(<(?:script|link)\b[^>]*?\s(?:src|href)=(["']))([^"']+)(\2)/g;

/// Whether [address] is a script or a stylesheet of the site itself.
const isOwn = (address) => !/^([a-z][a-z0-9+.-]*:|\/\/)/i.test(address) && /\.(css|m?js)$/.test(address.split(/[?#]/)[0]);

/// The page [html] with the [commit] behind the address of each of its own scripts and stylesheets.
function withCommit(html, commit) {
  let named = 0;
  const page = html.replace(addresses, (all, head, _, address, quote) => {
    if (!isOwn(address)) return all;
    if (/[?#]/.test(address)) throw new Error(`${address} in ${entry} has a version already`);
    named++;
    return `${head}${address}?v=${commit}${quote}`;
  });
  if (!named) throw new Error(`${entry} names no script of its own: is this the page of the app?`);
  return page;
}

/// Gives the entry page in [dir] the addresses of the build made from [commit].
async function version(dir, commit) {
  buildFolder(commit); // stops unless this is a whole commit
  const path = join(dir, entry);
  await writeFile(path, withCommit(await readFile(path, 'utf8'), commit));
  console.log(`${entry}: its scripts and stylesheets are named with ?v=${commit}`);
}

const args = process.argv.slice(2);
try {
  await version(resolve(option(args, '--dir', 'build/web')), option(args, '--build', ''));
} catch (error) {
  console.error(`versioned entry: ${error.message}`);
  process.exitCode = 1;
}
