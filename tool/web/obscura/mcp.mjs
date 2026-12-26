// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Starts the MCP server of Obscura, a small headless browser, for an assistant that looks at the web app
// (.mcp.json). How to use it and what it cannot do: tool/web/obscura/README.md.
//
//   node tool/web/obscura/mcp.mjs              the server, over stdin and stdout
//   node tool/web/obscura/mcp.mjs --install    fetches the browser only, and prints where it is
//
// The first start fetches the pinned release into the cache of this machine and compares it with the checksum below;
// a file that differs is never unpacked. OBSCURA_EXECUTABLE=<path> takes one that is installed already.
import { execFileSync, spawn } from 'node:child_process';
import { createHash } from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const VERSION = '0.2.9';

/** The release file for each machine, with the SHA-256 that the release's own SHA256SUMS states. */
export const RELEASES = {
  'darwin-arm64': ['obscura-aarch64-macos.tar.gz', '4b3dbc9326c935954c6e7f7f119d5e0919b7e9c8647e713f415b87bd036813ca'],
  'darwin-x64': ['obscura-x86_64-macos.tar.gz', '0d5a69b6a6cdecb3632df354962fe539f51640b8e0b8f79476a9134ceab817ef'],
  'linux-arm64': ['obscura-aarch64-linux.tar.gz', 'ef709abd0ebe8f1c777c8bf6b143420a9469a4982e3426f3eb626adcf029a527'],
  'linux-x64': ['obscura-x86_64-linux.tar.gz', 'c96b3997f6a9993b113d3f680d4c0799583dace51bc6329803b34d9ec9c71b25'],
  'win32-x64': ['obscura-x86_64-windows.zip', '3f0b770e5eee4aa2f3de8c0fff871cab47f5ec3c315312f7659b420acc9554e9'],
};

/** The release file, its checksum and its address for the machine [platform]-[arch]. */
export function releaseFor(platform, arch) {
  const found = RELEASES[platform + '-' + arch];
  if (!found) throw new Error('Obscura has no release for ' + platform + '-' + arch);
  const [file, sha256] = found;
  return { file, sha256, url: 'https://github.com/h4ckf0r0day/obscura/releases/download/v' + VERSION + '/' + file };
}

/** Fails unless [file] has the checksum [sha256]. */
export function assertChecksum(file, sha256) {
  const actual = createHash('sha256').update(fs.readFileSync(file)).digest('hex');
  if (actual !== sha256) throw new Error(path.basename(file) + ' has the checksum ' + actual + ', expected ' + sha256);
}

/** The pinned browser of this machine, fetched when it is not there yet. */
export function executable() {
  if (process.env.OBSCURA_EXECUTABLE) return process.env.OBSCURA_EXECUTABLE;
  const cache = process.env.XDG_CACHE_HOME || path.join(os.homedir(), '.cache');
  const home = path.join(cache, 'deskilo', 'obscura', VERSION);
  const binary = path.join(home, process.platform === 'win32' ? 'obscura.exe' : 'obscura');
  if (fs.existsSync(binary)) return binary;
  const { file, sha256, url } = releaseFor(process.platform, process.arch);
  fs.mkdirSync(path.dirname(home), { recursive: true });
  // unpacked beside its place and moved there whole, so that a start cut short leaves no half browser
  const fresh = fs.mkdtempSync(home + '-');
  try {
    const archive = path.join(fresh, file);
    console.error('Fetching Obscura ' + VERSION + ' from ' + url);
    execFileSync('curl', ['-fsSL', '--retry', '2', '-o', archive, url], { stdio: ['ignore', 'ignore', 'inherit'] });
    assertChecksum(archive, sha256);
    execFileSync('tar', ['-xf', file], { cwd: fresh, stdio: ['ignore', 'ignore', 'inherit'] });
    fs.rmSync(archive);
    try {
      fs.renameSync(fresh, home);
    } catch (e) {
      if (!fs.existsSync(binary)) throw e; // another session was faster
    }
  } finally {
    fs.rmSync(fresh, { recursive: true, force: true });
  }
  return binary;
}

function main() {
  const browser = executable();
  if (process.argv.includes('--install')) { console.log(browser); return; }
  // Local addresses are refused by default; the web build is served on one.
  const child = spawn(browser, ['mcp', '--allow-private-network', ...process.argv.slice(2)], { stdio: 'inherit' });
  for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) process.on(signal, () => child.kill(signal));
  child.on('error', (e) => { console.error(e.message); process.exit(1); });
  child.on('exit', (code) => process.exit(code ?? 1));
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { main(); } catch (e) { console.error(e.message); process.exitCode = 1; }
}
