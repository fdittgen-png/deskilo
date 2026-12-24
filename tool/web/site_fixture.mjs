// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the tests of the package of www.deskilo.org share: a small fake web build, the way
// through the real tools that makes a package of it, and the server the host runs.
import assert from 'node:assert/strict';
import {spawn, spawnSync} from 'node:child_process';
import {mkdirSync, readFileSync, writeFileSync} from 'node:fs';
import {dirname, join} from 'node:path';
import {fileURLToPath} from 'node:url';

export const repository = fileURLToPath(new URL('../../', import.meta.url));
export const commit = '15ea3c2c99' + 'a'.repeat(30);

/// The files of a fake web build: path to content.
export const fakeBuild = {
  'index.html': '<base href="/app/"><link rel="icon" href="favicon.png">\n<script src="boot_status.js"></script>\n' +
    '<script src="flutter_bootstrap.js" async></script>',
  'favicon.png': 'icon',
  'boot_status.js': 'status',
  'flutter_bootstrap.js': '_flutter.loader.load();',
  'version.json': '{}',
  'main.dart.js': 'app',
  'main.dart.js_1.part.js': 'part',
  'assets/FontManifest.json': '[]',
  'assets/assets/help/images/plan.jpg': 'picture',
  'assets/packages/flutter_local_notifications_web/web/notifications_service_worker.js': 'worker',
  'canvaskit/canvaskit.js': 'engine',
  'canvaskit/canvaskit.wasm': 'engine bytes',
  'welcome/index.html': 'welcome',
  'guide/en.html': 'guide',
  'guide/setup-en.html': 'setup',
};

/// A server that answers like server.js of the package, for a checkout without the branch it lives on.
const standIn = `const fs = require('fs'), path = require('path');
const root = path.join(__dirname, 'public');
const server = require('http').createServer((req, res) => {
  let name = new URL(req.url, 'http://localhost').pathname;
  if (name === '/healthz') return res.end('ok');
  if (name === '/') return res.writeHead(302, {Location: '/welcome/#top'}).end();
  const app = name.startsWith('/app/');
  if (app) name = name.slice(4);
  if (name.endsWith('/')) name += 'index.html';
  if (app && !path.extname(name)) name = '/index.html';
  fs.readFile(path.join(root, name), (error, data) => error ? res.writeHead(404).end() : res.end(data));
});
server.listen(process.env.PORT, () => console.log('DesKilo site on ' + server.address().port));
`;

/// The server the web host runs: the file SITE_SERVER names (the workflow has the branch it lives
/// on beside this checkout), else from that branch; nothing where this checkout does not know it.
function readHostServer() {
  if (process.env.SITE_SERVER) return readFileSync(process.env.SITE_SERVER, 'utf8');
  const branch = spawnSync('git', ['show', 'origin/hosting/godaddy:server.js'], {cwd: repository, encoding: 'utf8'});
  return branch.status === 0 ? branch.stdout : null;
}
export const hostServer = readHostServer();

/// Runs the tool [script] of the repository with [args] for the build of [source]; a tool that fails ends the test.
export function runTool(script, args, source = commit) {
  const run = spawnSync('node', [join(repository, script), ...args], {
    encoding: 'utf8',
    env: {PATH: process.env.PATH, SITE_URL: 'https://www.example.org', SOURCE_SHA: source},
  });
  assert.equal(run.status, 0, run.stderr);
}

/// Writes [files], path to content, under [dir].
export function writeFiles(dir, files) {
  for (const [path, content] of Object.entries(files)) {
    mkdirSync(dirname(join(dir, path)), {recursive: true});
    writeFileSync(join(dir, path), content);
  }
}

/// Gives the build of [source] in [web] its folder and its addresses, as the workflow does.
export function sideBySide(web, source = commit) {
  runTool('tool/web/versioned_build.mjs', ['--dir', web, '--build', source]);
  runTool('tool/web/versioned_entry.mjs', ['--dir', web, '--build', source]);
}

/// Makes the package in [site] of the build in [web]: the site and the server of the host.
export function pack(web, site, source = commit) {
  runTool('tool/site/build_site.mjs', ['--web', web, '--out', join(site, 'public')], source);
  writeFileSync(join(site, 'server.js'), hostServer ?? standIn);
}

/// Starts the server of the package in [site] on a free port; answers its address and how to stop it.
export async function serve(site) {
  const child = spawn('node', [join(site, 'server.js')], {env: {PATH: process.env.PATH, PORT: '0'}});
  let said = '';
  const port = await new Promise((ok, fail) => {
    child.stdout.on('data', (text) => {
      said += text;
      const found = /^DesKilo site on (\d+)/m.exec(said);
      if (found) ok(Number(found[1]));
    });
    child.stderr.on('data', (text) => { said += text; });
    child.on('exit', () => fail(new Error(`the server of the package did not start: ${said}`)));
  });
  return {base: `http://127.0.0.1:${port}`, stop: () => child.kill()};
}
