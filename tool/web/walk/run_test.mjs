// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the walk decides without a browser. Run: node tool/web/walk/run_test.mjs
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { amountText, centsAfter, centsIn, esc, fileOf, serve } from '../app_driver.mjs';
import { assertLocal, faultsOf, stackOf } from './guard.mjs';
import { Person } from './person.mjs';

const run = path.join(path.dirname(fileURLToPath(import.meta.url)), 'run.mjs');
let passed = 0;
const test = async (name, body) => {
  try { await body(); passed++; } catch (e) { console.error('FAIL ' + name + ': ' + e.message); process.exitCode = 1; }
};
/** A person whose page answers [app] and is never loading. */
const someone = (app) => new Person({ who: 'owner', email: '', password: '', app: { idle: async () => {}, ...app } });

await test('a server of this machine is taken, without its last slash', () => {
  assert.equal(assertLocal('http://127.0.0.1:54321/'), 'http://127.0.0.1:54321');
  assert.equal(assertLocal('http://localhost:54321'), 'http://localhost:54321');
});

await test('any other server is refused, however it is written', () => {
  for (const url of ['https://abc.supabase.co', 'http://127.0.0.1.example.com', 'http://localhost@example.com',
    'http://user:pw@localhost', 'http://0.0.0.0:54321', 'file://localhost/etc', 'localhost:54321', '']) {
    assert.throws(() => assertLocal(url), /^Error: refused/, url);
  }
});

await test('the runner stops at a server that is not local, before a browser starts', () => {
  const r = spawnSync(process.execPath, [run, '--api', 'https://abc.supabase.co', '--anon', 'a', '--service', 's'], { encoding: 'utf8' });
  assert.equal(r.status, 2);
  assert.match(r.stderr, /refused: abc\.supabase\.co is not this machine/);
});

await test('the build is served from its folder and nothing outside it', async () => {
  const root = path.dirname(run);
  assert.equal(fileOf(root, '/run.mjs?v=1'), run);
  assert.equal(fileOf(root, '/money/suppliers'), path.join(root, 'index.html'));
  for (const asked of ['/../app_driver.mjs', '/%2e%2e/app_driver.mjs', '/..%2fapp_driver.mjs', '/a%00b', '/%']) {
    assert.equal(fileOf(root, asked), null, asked);
  }
  const host = await serve(root);
  try {
    assert.equal((await fetch('http://127.0.0.1:' + host.port + '/run.mjs')).status, 200);
    assert.equal((await fetch('http://127.0.0.1:' + host.port + '/..%2fapp_driver.mjs')).status, 404);
  } finally { host.close(); }
});

await test('the values of the local stack are read, a missing one is named', () => {
  const status = 'ANON_KEY="a"\nAPI_URL="http://127.0.0.1:54321"\nSERVICE_ROLE_KEY="s"\n';
  assert.deepEqual(stackOf(status), { api: 'http://127.0.0.1:54321', anon: 'a', service: 's' });
  assert.throws(() => stackOf('API_URL="x"\nSERVICE_ROLE_KEY="s"'), /names no anon/);
});

await test('an amount is read as cents; a date, a rate and a count are none', () => {
  for (const [text, cents] of [['€3,736.80', 373680], ['793.43 €', 79343], ['-€177.60', -17760], ['€−97.59', -9759],
    ['EUR 1,234,567.00', 123456700], ['22.12.2026', null], ['20.00%', null], ['20.00 %', null], ['10 sessions', null]]) {
    assert.equal(centsIn(text), cents, text);
  }
});

await test('the amount of a label is the one after it', () => {
  assert.equal(centsAfter('Net 100.00 VAT 20.00 Total 120.00', 'VAT'), 2000);
  assert.equal(centsAfter('Net 100.00', 'Total'), null);
});

await test('cents are written as the app writes them', () => {
  assert.deepEqual([373680, 5, -17760, 123456700].map(amountText), ['3,736.80', '0.05', '-177.60', '1,234,567.00']);
});

await test('a label with signs is matched literally', () => {
  assert.ok(new RegExp('^' + esc('Total (€) $1.5?') + '$').test('Total (€) $1.5?'));
});

await test('a refusal is a fault unless the step announced it; an answer of 500 always is', () => {
  const calls = [400, 500, 200].map((status) => ({ method: 'POST', path: '/rest/v1/rpc/book', status }));
  assert.equal(faultsOf({ errors: [], calls }).length, 2);
  const announced = [{ status: 400, path: /rpc\/book$/ }, { status: 500, path: /./ }];
  assert.deepEqual(faultsOf({ errors: [], calls }, announced), ['POST /rest/v1/rpc/book answered 500']);
});

await test('a wrong figure names the person, the label, the expected and the seen amount', async () => {
  const owner = someone({ amount: async () => 373600 });
  await assert.rejects(owner.expectAmount('Total', 373680), { message: 'owner reads "Total": expected 3,736.80, seen 3,736.00' });
  await owner.expectAmount('Total', 373600);
});

await test('a console error is kept without the query of an address; live updates count only where the server has them', () => {
  const said = (text, live) => {
    const owner = someone({});
    const on = {};
    owner.listen({ on: (event, act) => { on[event] = act; } }, 'http://127.0.0.1:1', { live });
    on.console({ type: () => 'error', text: () => text });
    return owner.errors;
  };
  const socket = "WebSocket connection to 'ws://127.0.0.1:1/realtime/v1/websocket?apikey=k&vsn=2' failed: 503";
  assert.deepEqual(said(socket, true), ["console error: WebSocket connection to 'ws://127.0.0.1:1/realtime/v1/websocket' failed: 503"]);
  assert.deepEqual(said(socket, false), []);
  assert.deepEqual(said('RangeError: no', false), ['console error: RangeError: no']);
});

await test('an error of the page fails the step it came in, and only that one', async () => {
  const owner = someone({});
  await assert.rejects(owner.step('books', async () => { owner.errors.push('page error: no'); }), /owner books: page error: no/);
  await owner.step('goes on', async () => {});
});

console.log('browser walk: ' + passed + ' cases passed');
