// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Serves a web build to this machine only, with page.js in front of the app, so that Obscura can start it.
//
//   node tool/web/obscura/serve.mjs [--web build/web] [--port 8099]
import fs from 'node:fs';
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { fileOf, MIME } from '../app_driver.mjs';

const here = path.dirname(fileURLToPath(import.meta.url));

/** The page [html] with [script] before anything else in its head. */
export function withScript(html, script) {
  if (!html.includes('<head>')) throw new Error('the page has no <head>');
  return html.replace('<head>', () => '<head><script>' + script + '</script>');
}

/** Serves the build in [root] on [port] (0: a free one); an address without a file gets the app, with page.js in it. */
export async function serveBuild(root, port = 0) {
  const app = path.join(path.resolve(root), 'index.html');
  if (!fs.existsSync(app)) throw new Error('no web build in ' + root + ': run flutter build web first');
  const script = fs.readFileSync(path.join(here, 'page.js'), 'utf8');
  const server = http.createServer((request, response) => {
    const file = fileOf(root, request.url);
    if (!file) { response.writeHead(404).end(); return; }
    response.writeHead(200, { 'content-type': MIME[path.extname(file)] || 'application/octet-stream' });
    if (file === app) response.end(withScript(fs.readFileSync(app, 'utf8'), script));
    else fs.createReadStream(file).pipe(response);
  });
  // The app can be busy for longer than Node's 5 seconds; the browser then asks on a connection that is closed.
  server.keepAliveTimeout = 120000;
  await new Promise((ready, failed) => { server.once('error', failed); server.listen(port, '127.0.0.1', ready); });
  return { port: server.address().port, close: () => server.close() };
}

if (process.argv[1] && fs.realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const opt = (name, otherwise) => { const i = process.argv.indexOf('--' + name); return i < 0 ? otherwise : process.argv[i + 1]; };
  try {
    const { port } = await serveBuild(opt('web', 'build/web'), Number(opt('port', '8099')));
    console.log('http://127.0.0.1:' + port + '/#/demo');
  } catch (e) { console.error(e.message); process.exitCode = 1; }
}
