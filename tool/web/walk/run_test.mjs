// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the walk decides without a browser. Run: node tool/web/walk/run_test.mjs
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { deflateRawSync } from 'node:zlib';
import { amountText, appDriver, centsAfter, centsBefore, centsIn, controlOf, esc, fieldsOf, fileOf, rowsOf, serve, unseenOf, wordsOf } from '../app_driver.mjs';
import { movementRow, openingOf, paidBetween, paidByTenth, receivedBy, SAYS, statementOf } from './french/bank.mjs';
import { orderedOf, orderOf, stockOf } from './french/buying.mjs';
import { checkFec, FEC_COLUMNS, readFec } from './french/fec.mjs';
import { BOOKS, outputOf } from './french/month_end.mjs';
import { CREDITS, creditOf, GOODS, issueSale, numberOf, wordsOfLine } from './french/sales.mjs';
import { refuseOnceBegun } from './french/setup.mjs';
import { askedOf, countOf, heaviest, together } from './calls.mjs';
import { assertLocal, endOf, failureReport, faultsOf, fixedWords, messageIn, stackOf, verdictOf, wordsFrom } from './guard.mjs';
import { BANK, BILLS, LEFT, ONLINE, RESULTS, SALES, totalsOf, workOut } from './french_month.mjs';
import { firstFileIn, firstOfNextMonth, halfDaysIn, tuesdayAfter } from './journeys/coworking.mjs';
import { bringItems } from './journeys/trade.mjs';
import { Person } from './person.mjs';
import { measureForm, sizeFaults, sizeLines, sizesVerdict } from './sizes.mjs';
import { lineOf, redOf, resultIn, tableOf } from './summary.mjs';
import { timeUp, within } from './time_up.mjs';
import { ALLOWED, sumOf, taskLines, turnsVerdict } from './turns.mjs';
import {
  arrive, chooseDay, clock, costOf, createBusiness, describeBusiness, enterBusiness, invoiceNumber, money, nameColumns, own, payBack, registerForVat,
  shownDay, typeCustomer, visitOverview,
} from './ways.mjs';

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

await test('a refusal the app counts on is known by its call and its message; any other one of that call is a fault', () => {
  const said = (path, says, status = 400) => faultsOf({ errors: [], calls: [{ method: 'POST', path, status, says }] });
  assert.deepEqual(said('/rest/v1/rpc/my_settings', 'not a member of the workspace'), []);
  assert.deepEqual(said('/rest/v1/rpc/my_settings', 'no such setting'), ['POST /rest/v1/rpc/my_settings answered 400 "no such setting"']);
  assert.equal(said('/rest/v1/rpc/my_settings', 'not a member of the workspace', 403).length, 1);
  assert.equal(said('/rest/v1/rpc/book', 'not a member of the workspace').length, 1);
  assert.deepEqual([messageIn('{"code":"P0001","message":"no"}'), messageIn('{}'), messageIn('<html>')], ['no', '', '']);
});

await test('a refused call is kept with what the server says, and counts as open until that is read', async () => {
  const owner = someone({});
  const on = {};
  owner.listen({ on: (event, act) => { on[event] = act; } }, 'http://127.0.0.1:1');
  const request = { url: () => 'http://127.0.0.1:1/rest/v1/rpc/book?key=k', method: () => 'POST' };
  on.request(request);
  const read = on.response({ request: () => request, status: () => 400, text: async () => '{"message":"the seat is taken"}' });
  assert.equal(owner.pending, 1);
  await read;
  assert.equal(owner.pending, 0);
  assert.deepEqual([owner.calls[0].path, owner.calls[0].says], ['/rest/v1/rpc/book', 'the seat is taken']);
});

/** A person on a page that calls what [answer] is told of; [route] is what Playwright hands over for a call. */
async function meeting(act) {
  const owner = someone({});
  const on = {};
  let staged = null;
  const done = []; // what the server did for a call that was met on purpose
  owner.listen({
    on: (event, listener) => { on[event] = listener; },
    route: async (which, answer) => { staged = { which, answer }; },
    unroute: async () => { staged = null; },
  }, 'http://127.0.0.1:1');
  /** One call of the page: what is routed answers it, else the server with [status]. */
  const call = async (name, status = 200) => {
    const url = 'http://127.0.0.1:1/rest/v1/rpc/' + name;
    const request = { url: () => url, method: () => 'POST' };
    on.request(request);
    let answered = { status };
    if (staged?.which(new URL(url))) {
      await staged.answer({
        request: () => request, fulfill: async (a) => { answered = a.response ?? a; },
        fetch: async () => { done.push(name); return { status }; }, abort: async (why) => { answered = { broken: why }; },
      });
    }
    if (answered.broken) {
      on.requestfailed(request);
      throw new Error(answered.broken);
    }
    await on.response({ request: () => request, status: () => answered.status, text: async () => answered.body ?? '' });
    return answered.status;
  };
  return act(owner, call, done);
}

await test('a call that is refused on purpose is no fault; any other answer of 503 is, also of the same call later', () =>
  meeting(async (owner, call) => {
    await owner.step('saves', async () => {
      const away = await owner.meet(/rpc\/save$/, { status: 503 });
      assert.equal(await call('save'), 503);
      assert.equal(await call('read'), 200);
      await away.over();
    });
    await assert.rejects(owner.step('saves again', () => call('save', 503)), /rpc\/save answered 503/);
    await assert.rejects(owner.step('saves', async () => {
      const away = await owner.meet(/rpc\/save$/, { status: 503 });
      await call('save');
      await call('read', 503);
      await away.over();
    }), { message: 'owner saves: POST /rest/v1/rpc/read answered 503' });
  }));

await test('an answer that is late on purpose is the one of the server, and a fault that nothing met is told', () =>
  meeting(async (owner, call) => {
    const slow = await owner.meet(/rpc\/save$/, { late: 60 });
    const from = Date.now();
    assert.equal(await call('save', 201), 201);
    assert.ok(Date.now() - from >= 55);
    await slow.over();
    await assert.rejects((await owner.meet(/rpc\/save$/, { late: 1 })).over(), /no call to .* was made/);
  }));

await test('an answer that is lost on purpose leaves the work done on the server and is no fault', () =>
  meeting(async (owner, call, done) => {
    await owner.step('saves', async () => {
      const broken = await owner.meet(/rpc\/save$/, { lost: true });
      await assert.rejects(call('save', 201), /connectionreset/);
      assert.deepEqual(done, ['save']);
      await broken.over();
    });
  }));

await test('the days and the plan of the coworking walk follow from the calendar', () => {
  assert.deepEqual(['2027-01-31', '2027-12-15'].map(firstOfNextMonth), ['2027-02-01', '2028-01-01']);
  assert.deepEqual(['2027-02-01', '2027-06-01'].map((first) => tuesdayAfter(first).toISOString().slice(0, 10)), ['2027-02-02', '2027-06-08']);
  assert.deepEqual(['2027-02-01', '2027-01-01'].map(halfDaysIn), [40, 42]);
});

await test('the first file of an archive is read, packed or not', () => {
  const archive = (text, packed) => {
    const body = packed ? deflateRawSync(Buffer.from(text)) : Buffer.from(text);
    const head = Buffer.alloc(30);
    head.writeUInt32LE(0x04034b50, 0);
    head.writeUInt16LE(packed ? 8 : 0, 8);
    head.writeUInt32LE(body.length, 18);
    head.writeUInt16LE(5, 26);
    return Buffer.concat([head, Buffer.from('a.csv'), body, Buffer.from('what follows')]);
  };
  assert.equal(firstFileIn(archive('INV-1;262.00', true)), 'INV-1;262.00');
  assert.equal(firstFileIn(archive('INV-1;262.00', false)), 'INV-1;262.00');
  assert.throws(() => firstFileIn(Buffer.alloc(40)), /no archive/);
});

await test('a wrong figure is kept as what was expected and what was seen, for the table of the night', async () => {
  const owner = someone({ amount: async () => 100 });
  await assert.rejects(owner.expectAmount('Total', 200), { step: 'reads "Total"', expected: '2.00', seen: '1.00' });
  await assert.rejects(owner.step('books', () => { throw new Error('no seat'); }), { expected: undefined, seen: 'no seat' });
});

await test('the creation goes through its screens as far as it is told, each text named by its key', async () => {
  const t = (key) => key;
  const page = (offers = ['meRunASpace']) => {
    const did = [];
    return {
      did, see: async () => {}, idle: async () => {}, tap: async (words) => { did.push(words); }, has: async (words) => offers.includes(words),
      fill: async (field, value) => { did.push(field + '=' + value); }, set: async (label, on) => { did.push(label + '=' + on); },
    };
  };
  const says = { country: 'land', kind: 'shop', answers: { quotes: true, till: false }, plan: 'tiny' };
  const name = ['meRunASpace', 'workspaceNameLabel=Atelier'];
  const full = page();
  await describeBusiness(full, t, 'Atelier', says);
  assert.deepEqual(full.did, [...name, 'wizardNext', 'workspaceCountryLabel=land', 'wizardNext', 'shop', 'wizardNext',
    'quotes=true', 'till=false', 'wizardNext', 'tiny']);
  // who has a place already finds the way to the next one behind "More"
  const second = page(['More']);
  await describeBusiness(second, t, 'Atelier', {});
  assert.deepEqual(second.did, ['More', 'meCreateSpace', 'workspaceNameLabel=Atelier']);
  const unplanned = page();
  await createBusiness({ step: (what, run) => run(unplanned) }, t, 'Atelier', { country: 'land', kind: 'shop' });
  assert.deepEqual(unplanned.did.slice(-6), ['wizardNext', 'shop', 'wizardNext', 'wizardNext', 'wizardNext', 'onboardingCreateButton']);
  const planned = page();
  await createBusiness({ step: (what, run) => run(planned) }, t, 'Atelier', { ...says, notice: 'ready' });
  assert.deepEqual(planned.did.slice(-3), ['wizardNext', 'onboardingCreateButton', 'commonOk']);
  const readyMade = page();
  await describeBusiness(readyMade, t, 'Atelier', { ...says, plan: { name: 'Studio' } });
  assert.equal(readyMade.did.at(-1), 'Studio');
  // a plan that does not stand among those of the kind is looked for behind the button that shows them all
  const hidden = page();
  let shown = false;
  hidden.tap = async (words) => {
    if (words === 'tiny' && !shown) throw new Error('no');
    shown ||= words === 'onboardingShowAllStarts';
    hidden.did.push(words);
  };
  await describeBusiness(hidden, t, 'Atelier', says);
  assert.deepEqual(hidden.did.slice(-3), ['wizardNext', 'onboardingShowAllStarts', 'tiny']);
  const named = page();
  await describeBusiness(named, t, 'Atelier', {});
  assert.deepEqual(named.did, name);
});

await test('after a reload the business is entered only when the page is not in it already', async () => {
  const t = (key) => key;
  const page = (words) => {
    const tapped = [];
    const see = async (asked) => { if (!words.includes(asked)) throw new Error('no'); };
    return { tapped, see, tap: async (asked) => { tapped.push(asked); }, sleep: async () => {} };
  };
  const [inside, places, today] = [page(['spaceBackToMe']), page(['mySpacesOpenTest']), page(['mySpacesAll'])];
  for (const app of [inside, places, today]) await enterBusiness(app, t);
  assert.deepEqual([inside.tapped, places.tapped, today.tapped], [[], ['mySpacesOpenTest'], ['mySpacesAll', 'mySpacesOpenTest']]);
  await assert.rejects(enterBusiness(page([]), t, { timeout: 0 }), /neither the business nor the way into it/);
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

await test('with goOn a failed step does not end the journey and can be taken once more', async () => {
  const owner = someone({});
  const met = [];
  owner.goOn = (failure, again) => { met.push(failure.step); return again(); };
  let tries = 0;
  assert.equal(await owner.step('books', async () => { if (tries++ === 0) throw new Error('no'); return 'booked'; }), 'booked');
  assert.deepEqual([met, owner.taken], [['books'], 1]);
});

await test('the amount before a label is the last one before it', () => {
  assert.equal(centsBefore('€177.60 already settled, €3,559.20 still owed', 'already settled'), 17760);
  assert.equal(centsBefore('already settled, €3,559.20', 'already settled'), null);
});

/** A node of a page as the driver reads it, in view and in the row at [y]. */
const node = (text, y, more = {}) => ({ text, y, x: 0, width: 100, height: 20, role: 'button', shown: true, whole: true, ...more });

await test('a field is found below the words above it, whatever is called the same further up', () => {
  const field = (text, y) => node(text, y, { role: 'field' });
  const all = [field('Barcode', 90), field('Barcode', 60), node('Ticked: 2 of 2.', 40, { role: '' }), field('Barcode', 10)];
  assert.equal(fieldsOf(all, 'Barcode').length, 3);
  assert.deepEqual(fieldsOf(all, 'Barcode', { below: 'Ticked: 2 of 2.' }).map((n) => n.y), [60, 90]);
  assert.deepEqual(fieldsOf(all, 'Barcode', { below: 'Ticked: 9 of 9.' }), []);
});

await test('a control is found by its whole name first, by the name of a field with its value, and in its row', () => {
  const all = [node('Unit price', 0), node('Unit\npiece', 20), node('Unit', 40, { role: '' })];
  assert.equal(controlOf(all, 'Unit')[0].y, 20);
  const rows = [node('Sales', 0, { role: '', typed: true }), node('More', 0), node('Sales', 30, { role: 'cell' }), node('More', 30)];
  assert.deepEqual(controlOf(rows, 'More', { beside: 'Sales' }).map((n) => n.y), [30]);
  assert.deepEqual(controlOf(rows, 'More', { nth: -1 }).map((n) => n.y), [30]);
  assert.deepEqual(controlOf(rows, 'More', { beside: 'Stock' }), []);
  const menu = [node('Sales', 0), node('Setup\n3', 50), node('Cash', 100), node('Setup\n2', 150), node('Workspace setup', 200)];
  assert.deepEqual(controlOf(menu, 'Setup', { below: 'Cash' }).map((n) => n.y), [150]);
  assert.deepEqual(controlOf(menu.slice(2), 'Setup', { below: 'Workspace setup' }), []);
  const order = [node('To deliver 1', 0, { role: 'checkbox' }), node('Deliver', 90)];
  assert.deepEqual(controlOf(order, 'Deliver', { exact: true }).map((n) => n.y), [90]);
  assert.deepEqual(controlOf(order.slice(0, 1), 'Deliver', { exact: true }), []);
  const talked = [node('Overview of Stock', 0, { role: 'cell' }), node('More', 0), node('Stock and its places', 50, { role: 'cell' }), node('More', 50)];
  assert.deepEqual(controlOf(talked, 'More', { beside: 'Stock' }).map((n) => n.y), [50]);
  const listed = [node('Customers', 0, { role: 'switch' }), node('Customers', 0, { role: 'checkbox' }), node('Customers', 900)];
  assert.deepEqual(controlOf(listed, 'Customers', { opens: true }).map((n) => n.y), [900]);
  assert.deepEqual(controlOf(listed.slice(0, 2), 'Customers', { opens: true }), []);
  const behind = [node('More. Set: Tax', 0), node('Tax', 60, { role: 'switch' })];
  assert.deepEqual(controlOf(behind, 'Tax', { sets: true }).map((n) => n.y), [60]);
  assert.deepEqual(controlOf(behind.slice(0, 1), 'Tax', { sets: true }), []);
  const tall = [node('Sales', 260, { role: 'cell', height: 105 }), node('More', 261, { height: 35 }), node('More', 370)];
  assert.deepEqual(controlOf(tall, 'More', { beside: 'Sales' }).map((n) => n.y), [261]);
  // a block that speaks of everybody holds the buttons of all: while the own button is out of view there is none
  const block = [node('People: Ada, Bo', 0, { role: 'cell', height: 300 }), node('Ada', 10, { role: 'cell' }), node('More', 12), node('Bo', 290, { role: 'cell' }), node('More', 90)];
  assert.deepEqual(controlOf(block, 'More', { beside: 'Bo' }), []);
  assert.deepEqual(controlOf(block, 'More', { beside: 'Ada' }).map((n) => n.y), [12]);
});

await test('a field is found by its whole name, then by a longer one, never by what stands in it', () => {
  const all = [node('Price', 0, { role: 'field', typed: true }), node('Unit price', 20, { role: 'field' }), node('Price', 40, { role: 'field' })];
  assert.deepEqual(fieldsOf(all, 'Price').map((n) => n.y), [40]);
  assert.deepEqual(fieldsOf(all.slice(0, 2), 'Price').map((n) => n.y), [20]);
  assert.deepEqual(fieldsOf(all.slice(0, 1), 'Price'), []);
  const noted = [node('Price', 0, { role: 'field' }), node('Price\nincl. VAT', 40, { role: 'field' })];
  assert.deepEqual(fieldsOf(noted, 'Price').map((n) => n.y), [0, 40]);
});

await test('a failed journey reports the words on each page, not what stands in a field or out of view', () => {
  const words = wordsOf([node('Save', 40, { off: true }), node('Total\n120.00', 20, { role: '' }), node('a secret', 0, { typed: true }),
    node('Below', 990, { shown: false }), node('Total 120.00 Save', 20, { whole: false })]);
  assert.deepEqual(words, ['Total 120.00', 'button: Save (switched off)']);
  assert.equal(failureReport('supply', 'no control "Send"', [{ who: 'seller', words }, { who: 'buyer', words: [] }]),
    'supply: no control "Send"\n\nThe page of seller says:\n  Total 120.00\n  button: Save (switched off)\n'
    + '\nThe page of buyer says:\n  (nothing)\n');
});

await test('rows of a list that say the same are counted where somebody asks for each', () => {
  const rows = [node('Lamp 1 piece', 0), node('Lamp 1 piece', 0), node('Lamp 1 piece', 40)];
  assert.deepEqual(wordsOf(rows), ['button: Lamp 1 piece']);
  assert.deepEqual(wordsOf(rows, { each: true }), ['button: Lamp 1 piece', 'button: Lamp 1 piece']);
});

await test('the report also names the buttons and fields that are not in view', () => {
  const page = [node('Save', 0), node('Save', 950, { shown: false }), node('Send', 990, { shown: false, off: true }),
    node('Note', 960, { role: 'field', shown: false }), node('Total 5', 970, { role: '', shown: false })];
  assert.deepEqual(unseenOf(page), ['field: Note', 'button: Send (switched off)']);
  assert.equal(failureReport('supply', 'no', [{ who: 'seller', words: ['button: Save'], unseen: ['field: Note'] }]),
    'supply: no\n\nThe page of seller says:\n  button: Save\nand holds, not in view:\n  field: Note\n');
});

await test('a journey marked with an open issue is red when it passes, or fails at another step', () => {
  const failure = { step: 'counts', text: 'owner counts: 10' };
  const red = (journey, end) => verdictOf(journey, end).red;
  assert.deepEqual([red({}, null), red({}, failure)], [false, true]);
  assert.deepEqual([red({ expectedToFail: 1 }, failure), red({ expectedToFail: 1 }, null)], [false, true]);
  assert.deepEqual([red({ expectedToFail: 1, failsAt: 'counts' }, failure), red({ expectedToFail: 1, failsAt: 'pays' }, failure)], [false, true]);
  assert.equal(red({ expectedToFail: 1 }, { text: 'the walk itself failed' }), true);
  assert.match(verdictOf({ expectedToFail: 1 }, null).note, /issue 1: take the mark off/);
});

await test('the words of the app are filled in, with their plural', () => {
  const t = wordsFrom({ left: '{name}: {left, plural, one{1 session left} other{{left} sessions left}}', open: 'open of {total} · due {date}' });
  assert.equal(t('left', { name: 'Pass', left: 9 }), 'Pass: 9 sessions left');
  assert.equal(t('left', { name: 'Trial', left: 1 }), 'Trial: 1 session left');
  assert.equal(fixedWords(t('open')), 'open of');
  assert.throws(() => t('gone'), /no words "gone"/);
});

await test('words that change with a choice are those of the value, with the plural in them, and "other" for one they do not name', () => {
  const t = wordsFrom({
    add: '{kind, select, items{{count, plural, one{Add {shown} item} other{Add {shown} items}}} other{{count, plural, one{Add {shown} line} other{Add {shown} lines}}}}',
    show: '{kind, select, customers{Show the customers} items{Show the items} other{Show the stock}}',
  });
  assert.equal(t('add', { kind: 'items', count: 2, shown: 2 }), 'Add 2 items');
  assert.equal(t('add', { kind: 'items', count: 1, shown: 1 }), 'Add 1 item');
  assert.equal(t('add', { kind: 'else', count: 2, shown: 2 }), 'Add 2 lines');
  assert.equal(t('show', { kind: 'items' }), 'Show the items');
  assert.equal(t('show', { kind: 'stock' }), 'Show the stock');
});

await test('the file a button asks for is handed to the button under the heading that is named, also beside another card', async () => {
  const says = (text, x, y) => ({ text, role: '', taps: false, wide: false, x, y, width: 81, height: 24, shown: true });
  const button = (text, x, y) => ({ ...says(text, x, y), role: 'button', taps: true, width: 231, height: 48 });
  // two cards beside each other, and the menu at the left names a page like a card
  const page = [button('Items', 20, 300), says('Customers', 327, 286), button('Choose a file', 327, 366), says('Items', 327, 510),
    button('Choose a file', 327, 610), says('Opening stock', 877, 510), button('Choose a file', 877, 590)];
  const clicked = [];
  let given = null;
  const app = appDriver(() => ({
    waitForEvent: async (event) => { assert.equal(event, 'filechooser'); return { setFiles: async (file) => { given = file; } }; },
    evaluate: async () => page, waitForTimeout: async () => {}, mouse: { click: async (x, y) => { clicked.push([x, y]); } },
  }));
  await app.upload('Choose a file', 'items.csv', 'Name\nTea cup\n', { under: 'Items' });
  assert.deepEqual(clicked, [[442.5, 634]]);
  assert.deepEqual(controlOf(page, 'Choose a file', { under: 'Suppliers' }), []);
  assert.deepEqual([given.name, given.mimeType, given.buffer.toString()], ['items.csv', 'text/csv', 'Name\nTea cup\n']);
});

await test('items come from a file whose columns are named as the app names them; what the check says is read before they are added', async () => {
  const t = (key, values) => key + (values?.count ? ' ' + values.count : '');
  const did = [];
  const app = {
    idle: async () => {}, has: async () => true, tap: async (words) => { did.push(words); }, see: async (words) => { did.push('sees ' + words); },
    upload: async (words, name, text, where) => { did.push([words, name, text, where]); },
  };
  await bringItems(someone(app), t, [{ old: '101', name: 'Tea cup', list: '9.60' }, { old: '102', name: 'Glass carafe', list: '23.04' }]);
  assert.deepEqual(did, [
    'stockItemsTitle', 'featureDataTakeOnTitle',
    ['takeOnChoose', 'items.csv', 'takeOnColumnKey,exportColumnNameName,standaloneInvoiceLineUnit,servicesPrice,standaloneInvoiceLineRate\n'
      + '101,Tea cup,standaloneUnitPiece,9.60,20\n102,Glass carafe,standaloneUnitPiece,23.04,20\n', { under: 'takeOnKindItems' }],
    'takeOnCheckLines 2', 'sees takeOnCanAdd 2', 'sees takeOnNotYet',
    'takeOnAdd 2', 'sees takeOnAdded 2', 'takeOnShow', 'sees stockItemAddButton', 'sees Tea cup', 'sees Glass carafe',
  ]);
});

await test('a fault of size turns a journey red, also one whose steps end as they should', () => {
  const none = { faults: [], open: [], over: [] };
  const end = (journey, failures, sizes) => { const e = endOf(journey, failures, sizes, 3); return [e.word.trim(), e.red, e.stepsRed]; };
  const failure = { step: 'pays', text: 'owner pays: no', seen: 'no' };
  assert.deepEqual(end({}, [], none), ['ok', false, false]);
  assert.deepEqual(end({}, [], { ...none, faults: [{}] }), ['FAIL', true, false]);
  assert.deepEqual(end({}, [], { ...none, over: [{}] }), ['FAIL', true, false]);
  assert.deepEqual(end({ expectedToFail: 7 }, [failure], none), ['open', false, false]);
  assert.deepEqual(end({ expectedToFail: 7 }, [failure], { ...none, faults: [{}] }), ['FAIL', true, false]);
  assert.deepEqual(endOf({}, [failure, failure], none, 3).later, ['owner pays: no']);
});

/** A page 390 wide with [nodes], as the driver reads it for measuring. */
const sheet = (nodes, more = {}) => ({ width: 390, height: 844, document: 390, strips: [], panes: [], ...more,
  nodes: nodes.map((n) => ({ value: '', whole: true, x: 24, width: 342, height: 48, ...n })) });
const kinds = (page, asked) => sizeFaults(page, asked).map((f) => f.kind + ' ' + f.what);

await test('a form that fits has no fault of size', () => {
  const page = sheet([node('Name', 100, { role: 'field', x: 24, width: 342, height: 56 }), node('Save', 700, { x: 240, width: 126, height: 48 })]);
  assert.deepEqual(kinds(page, { touch: 44, button: { words: 'Save', reached: true } }), []);
});

await test('a control outside the window is a fault, also one that the list it scrolls in cuts off', () => {
  const save = (x, width, more) => node('Save', 700, { x, width, height: 48, ...more });
  assert.deepEqual(kinds(sheet([save(300, 126)])), ['outside Save']);
  assert.deepEqual(kinds(sheet([save(-40, 126)])), ['outside Save']);
  const pane = { x: 0, y: 0, width: 390, height: 844 };
  const name = node('Name', 100, { role: 'field', x: 24, width: 342, height: 56, pane });
  assert.deepEqual(kinds(sheet([name, save(300, 90, { pane })])), ['outside Save']);
  assert.deepEqual(kinds(sheet([name, save(240, 126, { pane }), node('A row', 300, { width: 390, height: 48, pane })])), []);
});

await test('a part of the form that scrolls sideways is a fault', () => {
  const strip = (holds) => ({ strips: [{ text: 'Week Month Year', width: 342, holds }] });
  assert.deepEqual(kinds(sheet([], strip(500))), ['sideways Week Month Year']);
  assert.deepEqual(kinds(sheet([], strip(342))), []);
  assert.deepEqual(kinds(sheet([], { document: 460 })), ['sideways the page']);
});

await test('a touch target of 40 pixels is a fault on a phone, not on a computer or while it is cut by the end of the list', () => {
  const small = node('Close', 100, { x: 300, width: 40, height: 48 });
  assert.deepEqual(kinds(sheet([small]), { touch: 44 }), ['small Close']);
  assert.deepEqual(kinds(sheet([small])), []);
  assert.deepEqual(kinds(sheet([{ ...small, y: 830 }]), { touch: 44 }), []);
});

await test('a main button that cannot be brought into view is a fault', () => {
  assert.deepEqual(kinds(sheet([]), { button: { words: 'Save', reached: false } }), ['button Save']);
});

await test('a control that the edge of its list cuts is not measured there, however little of it is in view', () => {
  // 48 high in truth; the app gives it the box that is in view: 12 at the end of a list that goes on, 3.6 at its start
  const list = { x: 0, y: 100, width: 390, height: 600, down: true, before: 200, after: 300 };
  const at = (y, height, area = {}) => sheet([node('Select date', y, { height, areas: [{ ...list, ...area }] })]);
  assert.deepEqual(kinds(at(688, 12), { touch: 44 }), []);
  assert.deepEqual(kinds(at(100, 3.6), { touch: 44 }), []);
  assert.deepEqual(kinds(at(300, 32), { touch: 44 }), ['small Select date']);
  // at the end of all it holds nothing is cut any more, so what stands there is as high as it says
  assert.deepEqual(kinds(at(668, 32, { after: 0 }), { touch: 44 }), ['small Select date']);
  assert.deepEqual(kinds(at(100, 32, { before: 0 }), { touch: 44 }), ['small Select date']);
  const strip = { x: 24, y: 300, width: 342, height: 48, down: false, before: 0, after: 160 };
  assert.deepEqual(kinds(sheet([node('Year', 300, { x: 346, width: 20, height: 48, strip: true, areas: [strip] })]), { touch: 44 }), []);
});

/**
 * A form the runner can measure without a browser. [lost] empties it on the way, [reached] says where its button is. Its
 * list is 400 high, holds 1000 and stands scrolled down at first; "Pick" is [pick] high at 700 and cut by the list's end.
 * With [stale] there is "All" too: the list's end cuts it to 6, and it still says 6 once it is scrolled into view.
 */
function form({ lost = false, reached = () => true, pick = 48, stale = false } = {}) {
  const at = { width: 1440, height: 900 };
  const asked = { sizes: [], looks: 0 };
  let name = 'Atelier Nord';
  let top = 300;
  return {
    asked,
    layout: async () => {
      asked.looks++;
      const list = { x: 0, y: 100, width: at.width, height: 400 };
      const areas = [{ ...list, down: true, before: top, after: 600 - top }];
      const inView = (text, y, height, more) => {
        const [from, to] = [Math.max(y - top, 0), Math.min(y - top + height, 400)];
        return to > from ? [node(text, from + 100, { height: to - from, areas, pane: list, ...more })] : [];
      };
      return { ...at, document: at.width, strips: [], panes: [{ id: 'list', holds: 1000, top, ...list }],
        nodes: [...inView('Name', 0, 56, { role: 'field', value: name }), ...inView('Pick', 700, pick), node('Save', 600, { height: 48 }),
          ...(stale && top < 400 ? [node('All', 494 - top, { height: 6, areas, pane: list })] : [])] };
    },
    scroll: async (id, step) => { const from = top; top = Math.min(600, Math.max(0, top + step)); return top !== from; },
    resize: async ({ width, height }) => { asked.sizes.push(width); Object.assign(at, { width, height }); if (lost && width === 390) name = ''; },
    reaches: async () => reached(at.width),
    typedIn: async () => name,
  };
}

await test('a form is looked at from its top to its end at the three sizes, and is as large as before afterwards', async () => {
  const page = form();
  const met = await measureForm(page, { form: 'Customer', button: 'Save' });
  assert.deepEqual([met.faults, met.cut, met.names], [[], [], ['Name', 'Save', 'Pick']]);
  assert.deepEqual(page.asked.sizes, [390, 768, 1440, 1440]);
  const moved = await measureForm(form({ stale: true }), { form: 'Customer' });
  assert.deepEqual([moved.faults, moved.cut], [[], ['390 All', '768 All', '1440 All']]);
  assert.deepEqual((await measureForm(form({ pick: 32 }), { form: 'Customer' })).faults.map((f) => f.size + ' ' + f.says), ['390x844 "Pick" is 100 by 32']);
});

await test('what the change of size loses is a fault, and so is a button that is there only on a computer', async () => {
  const page = form({ lost: true, reached: (width) => width > 700 });
  await page.scroll('list', -300);
  const { faults } = await measureForm(page, { form: 'Customer', button: 'Save' });
  assert.deepEqual(faults.map((f) => f.size + ' ' + f.kind), ['390x844 button', '1440x900 lost']);
  assert.ok(!JSON.stringify(faults).includes('Atelier Nord')); // a report never tells what was typed
});

await test('a person without a second window measures nothing, and one with it hands over the form and its button', async () => {
  const owner = someone({});
  await owner.measure('Customer', { fill: () => assert.fail('no window'), button: 'Save' });
  const met = [];
  owner.sizes = async (...asked) => { met.push(asked); };
  const fill = () => {};
  await owner.measure('Customer', { fill, button: 'Save', nth: -1 });
  assert.deepEqual(met, [['Customer', { fill, button: 'Save', nth: -1 }]]);
});

await test('the second window comes to where the person is by then', async () => {
  const t = (key) => key;
  const page = (words, after = words) => {
    const done = [];
    const app = { done, fill: async (label) => { done.push(label); }, tap: async (label) => { done.push(label); words = after; },
      see: async (asked) => { if (!words.includes(asked)) throw new Error('no'); }, sleep: async () => {}, idle: async () => {} };
    return app;
  };
  const come = async (app, place) => { await arrive(app, t, Object.assign(someone({}), { place }), { timeout: 0 }); return app.done; };
  assert.deepEqual(await come(page(['authEmailLabel']), 'out'), []);
  const login = ['authEmailLabel', 'authPasswordLabel', 'authSignInButton'];
  assert.deepEqual(await come(page(['authEmailLabel'], ['meRunASpace']), 'me'), login);
  assert.deepEqual(await come(page(['mySpacesOpenTest']), 'business'), ['mySpacesOpenTest']);
  // the empty list of businesses that shows before they are read is not the place of somebody who is in one
  await assert.rejects(come(page(['meRunASpace']), 'business'), /does not come to where owner is/);
});

await test('after a choice the driver waits until the list has gone and the form is back', async () => {
  const nodesOf = { form: [node('Customer', 100), node('Billing customers', 700)], list: [node('Librairie Sillage', 300)], folding: [node('Billing customers', 700)] };
  let now = 'form';
  let looks = 0;
  const page = {
    evaluate: async () => { if (now === 'folding' && ++looks > 2) now = 'form'; return nodesOf[now]; },
    waitForTimeout: async () => {},
    mouse: { click: async () => { now = now === 'form' ? 'list' : 'folding'; } },
  };
  await appDriver(() => page).choose('Customer', 'Librairie Sillage');
  assert.equal(now, 'form');
});

await test('a part of the page that took too long is asked for again, and no more than three times', async () => {
  const late = { says: 'This part took too long', press: 'Try again' };
  let clicks = 0, comes = 2;
  const turns = [];
  const page = {
    evaluate: async () => (clicks < comes ? [node(late.says, 100), node(late.press, 200, { shown: true })] : [node('ORD-2031-0017', 300, { shown: true })]),
    waitForTimeout: async () => {}, viewportSize: () => ({ width: 1440, height: 900 }),
    mouse: { move: async () => {}, wheel: async () => {}, click: async () => { clicks++; } },
  };
  await appDriver(() => page, { late, did: (turn) => turns.push(turn) }).see('ORD-2031-0017', { timeout: 50 });
  assert.deepEqual([clicks, turns], [2, ['pressed', 'pressed']]);
  [clicks, comes] = [0, 9];
  await assert.rejects(appDriver(() => page, { late }).see('ORD-2031-0017', { timeout: 50 }), /does not say/);
  assert.equal(clicks, 3);
  clicks = 0;
  await assert.rejects(appDriver(() => page).see('ORD-2031-0017', { timeout: 50 }), /does not say/);
  assert.equal(clicks, 0);
});

await test('a form that is still opening is waited for before the choice', async () => {
  const menu = node('Billing customers', 700);
  const nodesOf = { opening: [menu], form: [node('Customer', 100), menu], list: [node('Librairie Sillage', 300)] };
  let now = 'opening';
  let looks = 0;
  const clicked = [];
  const page = {
    evaluate: async () => { if (now === 'opening' && ++looks > 3) now = 'form'; return nodesOf[now]; },
    waitForTimeout: async () => {},
    mouse: { click: async (x, y) => { clicked.push(y); now = now === 'form' ? 'list' : 'form'; } },
  };
  await appDriver(() => page).choose('Customer', 'Librairie Sillage');
  const middle = (at) => at.y + at.height / 2;
  assert.deepEqual(clicked, [middle(nodesOf.form[0]), middle(nodesOf.list[0])]);
});

await test('a control is reached in a list that stands at its end while the page still says it stands at the top', async () => {
  let [list, told] = [88, 0]; // where the list stands, and what the page says of it: it hears of a change only
  const clicked = [];
  const page = {
    evaluate: async () => [node('Features', 912 - told, { height: 48, shown: 936 - told <= 900, pane: { x: 856, y: 539 } })],
    waitForTimeout: async () => {}, viewportSize: () => ({ width: 1440, height: 900 }),
    mouse: {
      move: async () => {}, click: async (x, y) => { clicked.push(y); },
      wheel: async (x, y) => { const to = Math.min(88, Math.max(0, list + y)); if (to !== list) list = told = to; },
    },
  };
  await appDriver(() => page).tap('Features', { timeout: 500 });
  assert.deepEqual(clicked, [848]);
});

await test('a button at work is known by what turns beside "Cancel", and a page that stands still is not at work', async () => {
  const clips = [];
  const page = (turns) => {
    let n = 0;
    const one = { evaluate: async () => [node('Cancel', 700, { x: 1270, width: 76, shown: true })], waitForTimeout: async () => {},
      viewportSize: () => ({ width: 1440, height: 900 }),
      screenshot: async ({ clip }) => { clips.push(clip); return Buffer.from(turns ? String(n++) : 'still'); } };
    return appDriver(() => one);
  };
  assert.equal(await page(true).busy('Cancel'), true);
  assert.equal(await page(false).busy('Cancel'), false);
  assert.equal(await page(true).busy('Close'), false);
  assert.deepEqual([clips[0].x, clips[0].width], [1346, 94]);
});

await test('a fault of size is known by its form, its kind and its control; a mark goes with the fault', () => {
  const measured = [{ form: 'New customer', names: ['Close', 'Save'], faults: [{ size: '390x844', kind: 'small', what: 'Close', says: '"Close" is 40 by 40' }] },
    { form: 'New room', names: ['Close'], faults: [{ size: '390x844', kind: 'small', what: 'Close', says: '"Close" is 40 by 40' }] }];
  const mark = { form: 'New customer', kind: 'small', what: 'Close', issue: 7 };
  const seen = (known) => { const v = sizesVerdict(measured, known); return [v.faults.length, v.open.length, v.over.length]; };
  assert.deepEqual(seen([]), [2, 0, 0]);
  assert.deepEqual(seen([mark]), [1, 1, 0]);
  assert.deepEqual(seen([{ ...mark, form: '*' }]), [0, 2, 0]);
  assert.deepEqual(seen([mark, { ...mark, what: 'Save' }]), [1, 1, 1]);
  assert.deepEqual(seen([{ ...mark, form: 'Another form' }]), [2, 0, 0]);
  assert.deepEqual(sizeLines([{ form: 'New room', size: '', kind: 'broken', what: 'New room', says: 'no' }]), ['could not be measured: no -- in "New room"']);
  assert.deepEqual(sizeLines(sizesVerdict(measured, []).faults), ['390x844 smaller than 44 pixels: "Close" is 40 by 40 -- in "New customer", "New room"']);
});

await test('the table of the night tells green, marked, unstable and red apart, and takes a missing result for red', () => {
  const sizes = { faults: [], open: [], over: [] };
  const good = { red: false, stepsRed: false, step: '', expected: '', seen: '', sizes, seconds: 90 };
  const bad = { red: true, stepsRed: true, step: 'reads "Total"', expected: '2.00', seen: '1.00', sizes, seconds: 60 };
  const none = resultIn('/nowhere', 'start');
  const said = (first, again) => { const l = lineOf('start', first, again); return [l.state, l.red, l.step, l.expected, l.seen]; };
  assert.deepEqual(said(good), ['green', false, '', '', '']);
  assert.deepEqual(said({ ...bad, red: false, stepsRed: false, issue: 7 }), ['marked, issue 7', false, 'reads "Total"', '2.00', '1.00']);
  assert.deepEqual(said(bad, good), ['unstable', false, 'reads "Total"', '2.00', '1.00']);
  assert.deepEqual(said(bad, bad), ['red', true, 'reads "Total"', '2.00', '1.00']);
  assert.deepEqual(said(none, none).slice(0, 2), ['red', true]);
  const wide = { size: '390x844', kind: 'outside', what: 'Save', says: '"Save" stands from 300 to 426', form: 'New | room' };
  const small = { ...good, red: true, sizes: { ...sizes, faults: [wide] } };
  assert.deepEqual(said(small, small), ['red', true, 'size of its forms', 'every form fits', '1 of size, below']);
  assert.deepEqual(redOf(['a', 'b'], (name) => (name === 'a' ? good : none)), ['b']);
  const table = tableOf([lineOf('start', small, small)], [small]);
  assert.match(table, /\| start \| red \| size of its forms \|/);
  assert.match(table, /- 390x844 outside the window: "Save" stands from 300 to 426 -- in "New &#124; room"/);
});

await test('a record that belongs to one of another business makes the night red, also when the second walk is well', () => {
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), 'walk-links-'));
  const keep = (name, what) => fs.writeFileSync(path.join(folder, name), JSON.stringify(what));
  const walked = { red: false, stepsRed: false, step: '', expected: '', seen: '', seconds: 60 };
  for (const name of ['well', 'apart', 'blind', 'unasked']) keep(name + '.json', walked);
  keep('well.links.json', { keys: 377, held: 90, faults: [] });
  keep('apart.links.json', { keys: 377, held: 90, faults: ['seats.desk_id -> desks: 2'] });
  keep('blind.links.json', { keys: 0, held: 0, faults: [], error: 'psql gave no answer' });
  keep('late.links.json', { keys: 377, held: 90, faults: ['seats.desk_id -> desks: 2'] }); // the walk itself ran out of time
  const [well, apart, blind, unasked, late, never] = ['well', 'apart', 'blind', 'unasked', 'late', 'never'].map((name) => resultIn(folder, name));
  fs.rmSync(folder, { recursive: true });
  const said = (first, again) => { const l = lineOf('start', first, again); return [l.state, l.step, l.seen]; };
  assert.deepEqual(said(well), ['green', '', '']);
  assert.deepEqual(said(apart), ['red', 'whose its records are', '1 of business, below']);
  assert.deepEqual(said({ ...apart, red: true, stepsRed: true, step: 'saves' }, well), ['red', 'saves; whose its records are', '1 of business, below']);
  assert.deepEqual(said(blind), ['red', 'whose its records are', 'psql gave no answer']);
  assert.deepEqual(said(unasked), ['red', 'whose its records are', 'no answer was kept']);
  assert.equal(said({ ...blind, red: true, stepsRed: true, step: 'saves' }, well)[0], 'unstable');
  assert.equal(said(late, well)[0], 'red');
  assert.match(tableOf([lineOf('start', late, well)], [well]), /- start: seats\.desk_id -&#62; desks: 2/);
  assert.equal(said(never, well)[0], 'unstable');
  assert.match(tableOf([lineOf('start', apart)], [apart]), /another business\n\n- start: seats\.desk_id -&#62; desks: 2/);
});

await test('the calls of a journey are kept by name with their times; one the time limit stopped is named with its step', () => {
  const call = (path, ms, more = {}) => ({ step: 'saves the match', at: 0, ms, method: 'POST', path, status: 200, ...more });
  const limit = { status: 500, says: 'canceling statement due to statement timeout' };
  const owner = { who: 'owner', calls: [call('/rest/v1/rpc/book', 30), call('/rest/v1/members', 10), call('/rest/v1/rpc/match', 8000, limit)] };
  const guest = { who: 'guest', calls: [call('/rest/v1/rpc/book', 50), call('/auth/v1/token', 5), call('/rest/v1/rpc/book', 30000, { staged: true })] };
  const asked = askedOf([owner, guest]);
  assert.deepEqual(asked, {
    times: { 'rpc/book': [30, 50], members: [10], 'rpc/match': [8000], 'auth/token': [5] }, stopped: ['rpc/match, owner saves the match'],
  });
  assert.equal(countOf(asked), 5);
  const night = together([asked, undefined, askedOf([guest])]);
  assert.deepEqual([countOf(night), night.stopped.length], [7, 1]);
  assert.deepEqual(heaviest(night, 2), [{ name: 'rpc/match', calls: 1, within: 8000, all: 8000 }, { name: 'rpc/book', calls: 3, within: 50, all: 130 }]);
  const table = tableOf([], [{ asked }, resultIn('/nowhere', 'start')]);
  assert.match(table, /5 calls, 1 stopped by the time limit/);
  assert.match(table, /\| rpc\/match \| 1 \| 8\.0 s \| 8\.0 s \|/);
  assert.match(table, /- stopped: rpc\/match, owner saves the match/);
  assert.doesNotMatch(tableOf([], []), /Calls to the server/);
});

await test('a visit to the Overview is counted whole, and too many calls or none are a fault', async () => {
  assert.deepEqual(costOf([]), { calls: 0, seconds: 0, asked: '' });
  const [members, book] = ['/rest/v1/members', '/rest/v1/rpc/book'];
  assert.deepEqual(costOf([{ at: 1000, ms: 300, path: members }, { at: 1200, ms: 2140, path: book }, { at: 1100, ms: 50, path: book }]),
    { calls: 3, seconds: 2.3, asked: '2 book, members' });
  const visit = async (made) => {
    const person = { calls: [{ at: 0, ms: 9000 }], step: async (words, act) => {
      if (words === 'opens the Overview') person.calls.push(...Array.from({ length: made }, (_, i) => ({ at: 10000 + i, ms: 5, path: '/rest/v1/rpc/book' })));
      else await act();
    } };
    return visitOverview(person, (key) => key).then(() => 'well', (e) => e.message);
  };
  assert.equal(await visit(99), 'well');
  assert.equal(await visit(100), 'expected from 1 to 99 calls, seen 100 calls');
  assert.equal(await visit(0), 'expected from 1 to 99 calls, seen 0 calls');
});

/**
 * A person at a page of the app with a driver that tells of every turn; [says] lists the controls and fields of that page,
 * and [at] is where the person is, which a test changes as a press would.
 */
function trader(says, at = { page: '/#/orders', sheet: null }) {
  const page = {
    evaluate: async (f) => (/location/.test(String(f)) ? { ...at } : says),
    waitForTimeout: async () => {}, mouse: { click: async () => at.press?.(), move: async () => {}, wheel: async () => {} },
    keyboard: { press: async () => {} }, viewportSize: () => ({ width: 1440, height: 900 }),
    locator: () => ({ count: async () => 1, fill: async () => {}, inputValue: async () => '' }),
  };
  const person = new Person({ who: 'owner', email: '', password: '',
    app: { ...appDriver(() => page, { did: (turn) => person.did(turn) }), idle: async () => {} } });
  return { person, at };
}

await test('a task counts what is typed, chosen and pressed, and the pages and sheets that open; what is only read costs nothing', async () => {
  const { person, at } = trader([node('Quantity', 100, { role: 'field' }), node('Item', 200), node('Mugs', 300), node('Save', 400), node('Total 12.00', 500, { role: '' })]);
  at.press = () => { at.sheet = 'menu'; }; // a press outside of a task is not counted, nor what it opened
  await person.step('looks around', (app) => app.tap('Save'));
  at.press = undefined;
  await person.task('I bought mugs.', async () => {
    await person.step('orders', async (app) => {
      await app.choose('Item', 'Mugs');
      await app.fill('Quantity', '8');
      await app.press('Tab');
      at.press = () => { at.page = '/#/orders/7'; at.sheet = 'delivery'; };
      await app.tap('Save');
    });
    at.press = () => { at.sheet = null; };
    await person.step('closes the sheet and reads', async (app) => { await app.tap('Save'); await app.amount('Total'); await app.see('Mugs'); });
  });
  assert.deepEqual(person.tasks, [{
    who: 'owner', task: 'I bought mugs.', whole: true, steps: [
      { step: 'orders', typed: 1, chosen: 1, pressed: 1, pages: 1, sheets: 1 },
      { step: 'closes the sheet and reads', typed: 0, chosen: 0, pressed: 1, pages: 0, sheets: 0 },
    ],
  }]);
});

await test('a task in which a step failed is told and not judged, and a task does not start inside another', async () => {
  const { person } = trader([node('Save', 100)]);
  person.goOn = async () => {}; // the journey goes on
  await person.task('It is paid.', () => person.step('pays', () => { throw new Error('no'); }));
  assert.equal(person.tasks[0].whole, false);
  assert.deepEqual(turnsVerdict(person.tasks, {}, { ended: false }).faults, []);
  assert.deepEqual(taskLines(turnsVerdict(person.tasks, {}, { ended: false })), ['task "It is paid.": a step of it failed, so it is not judged']);
  await assert.rejects(person.task('One.', () => person.task('Two.', () => {})), /"Two\." starts before "One\." is over/);
});

await test('a task with one press too many is refused and named with the step; one that costs less asks for the lower number', () => {
  const walked = (steps) => [{ who: 'owner', task: 'The goods arrived.', whole: true, steps: steps.map((s) => ({ ...sumOf([]), ...s })) }];
  const may = { 'The goods arrived.': { aim: { pressed: 1 }, steps: { 'opens the delivery': { pressed: 1, sheets: 1 }, 'records it': { pressed: 1 } } } };
  const same = walked([{ step: 'opens the delivery', pressed: 1, sheets: 1 }, { step: 'reads', }, { step: 'records it', pressed: 1 }]);
  const says = (steps) => turnsVerdict(steps, may).faults.map((f) => f.says);
  assert.deepEqual(says(same), []);
  const dearer = walked([{ step: 'opens the delivery', pressed: 1, sheets: 1 }, { step: 'says where', chosen: 1 }, { step: 'records it', pressed: 2 }]);
  assert.deepEqual(says(dearer), ['"The goods arrived." costs more than allowed: 1 choice instead of 0, 3 presses instead of 2; '
    + '"says where" was added: 1 choice; "records it" asks for more: 2 presses']);
  assert.equal(turnsVerdict(dearer, may).faults[0].entry, '"The goods arrived.":{"aim":{"pressed":1},"steps":'
    + '{"opens the delivery":{"pressed":1,"sheets":1},"says where":{"chosen":1},"records it":{"pressed":2}}}');
  assert.deepEqual(says(walked([{ step: 'records it', pressed: 1 }])), ['"The goods arrived." costs less than allowed: '
    + '1 press instead of 2, 0 sheets instead of 1; write the lower number']);
  assert.deepEqual(turnsVerdict(same, {}).faults.map((f) => f.says), ['"The goods arrived." is not in task_costs.json yet']);
  assert.deepEqual(says([]), ['"The goods arrived." is in task_costs.json, and no step walks it: take it out']);
  assert.deepEqual(turnsVerdict([], may, { ended: false }).faults, []);
  assert.deepEqual(taskLines(turnsVerdict(same, may)), ['task "The goods arrived.": 2 presses, 1 sheet; aim: 1 press']);
});

await test('the cost of a task turns a journey red, and the table of the night shows it with its aim until it is reached', () => {
  const sizes = { faults: [], open: [], over: [] };
  const goods = (pressed) => [{ who: 'owner', task: 'The goods arrived.', whole: true, steps: [{ step: 'records it', ...sumOf([]), pressed }] }];
  const may = { 'The goods arrived.': { aim: { pressed: 1 }, steps: { 'records it': { pressed: 2 } } } };
  const night = (pressed) => ({ ...endOf({}, [], sizes, 0, turnsVerdict(goods(pressed), may)), seconds: 60 });
  assert.deepEqual([night(2).red, night(3).red, night(3).stepsRed, night(3).note], [false, true, false, '1 of the cost of a task']);
  const line = lineOf('trade', night(3), night(3));
  assert.deepEqual([line.state, line.step, line.expected, line.seen], ['red', 'cost of its tasks', 'every task costs what is allowed', '1 of cost, below']);
  const table = tableOf([line], [night(3)]);
  assert.match(table, /\| The goods arrived\. \| 0 \| 0 \| 3 \| 0 \| 0 \| 1 press \|/);
  assert.match(table, /### Tasks that cost more or less than allowed\n\n- "The goods arrived\." costs more than allowed: 3 presses instead of 2/);
  assert.match(tableOf([], [night(1)]), /\| 1 \| 0 \| 0 \| reached \|/);
  assert.doesNotMatch(tableOf([], [{ ...night(2), turns: undefined }]), /What a task costs/);
});

await test('every task that may cost something belongs to a journey that is still there', async () => {
  for (const name of Object.keys(ALLOWED)) assert.equal((await import('./journeys/' + name + '.mjs')).default.name, name);
});

await test('an amount is read as the French app writes it, and the number of a paper is no part of it', () => {
  const [thin, fixed] = [0x202f, 0xa0].map((code) => String.fromCharCode(code));
  for (const [text, cents] of [
    ['1' + thin + '330,80' + fixed + '€', 133080], ['Total : 60,14 €', 6014], ['-84,40 €', -8440], ['F-2027-0009 241,00 €', 24100],
    ['F9 241,00 €', 24100], ['TVA 20,00 %', null], ['01/02/2027', null], ['3,736.80', null],
  ]) assert.equal(centsIn(text, 'fr'), cents, text);
  assert.equal(centsAfter('HT 100,00 € TVA 20,00 € TTC 120,00 €', 'TVA', 'fr'), 2000);
  assert.equal(centsBefore('déjà 5,00 €, 1' + thin + '000,00 € restent dus', 'restent dus', 'fr'), 100000);
});

await test('a French journey has the words of the app and of Flutter in French', () => {
  const t = wordsFrom({ left: '{n, plural, one{{n} facture} other{{n} factures}}' }, 'fr');
  assert.deepEqual([0, 1, 2].map((n) => t('left', { n })), ['0 facture', '1 facture', '2 factures']);
  assert.deepEqual([own(t, 'save'), own(t, 'more'), own(undefined, 'save')], ['Enregistrer', 'Plus', 'Save']);
});

/** A page that notes what is typed into it, answers [says] as its words, and lets every other turn pass. */
function noting(says = () => []) {
  const typed = {};
  const uploads = [];
  const app = new Proxy({
    fill: async (label, value) => { typed[label] = value; },
    upload: async (_, name, text) => { uploads.push(text); },
    words: async () => says(),
    has: async () => true,
    held: async () => 'France',
  }, { get: (own, name) => (name === 'then' ? undefined : own[name] ?? (async () => {})) });
  return { app, typed, uploads, person: { step: (_, act) => act(app) } };
}

/** The words of the app in French, as a journey gets them. */
const inFrench = () => wordsFrom(JSON.parse(fs.readFileSync(path.resolve(path.dirname(run), '../../../lib/l10n/app_fr.arb'), 'utf8')), 'fr');

await test('a journey is at the day chosen for its business, and at the real one without', async () => {
  const late = new Date('2026-12-31T23:30:00Z'); // the new year has begun in Paris
  assert.equal(clock(late).date, '2027-01-01');
  const { date, year, weekday, minute } = clock(late, '2027-02-01');
  assert.deepEqual({ date, year, weekday, minute }, { date: '2027-02-01', year: '2027', weekday: 'Monday', minute: 30 });
  assert.equal(invoiceNumber(2, { day: '2031-05-01' }), 'INV-2031-0002');
  assert.equal(invoiceNumber(2), 'INV-' + clock().year + '-0002');
  const t = inFrench();
  t.day = '2027-02-03';
  const { app, uploads } = noting();
  await nameColumns(app, t, [{ amount: '288.00', text: 'F1' }]);
  assert.match(uploads[0], /^2027-02-03,288\.00,F1$/m);
});

await test('the date of a business is chosen once the page says it, and a day that stopped is told', async () => {
  const t = inFrench();
  assert.equal(shownDay('2027-02-01', 'fr'), '1 févr. 2027');
  assert.equal(shownDay('2027-02-01'), '1 Feb 2027');
  const there = noting(() => ['Date choisie : 1 févr. 2027, 14:05 · Europe/Paris']);
  await chooseDay(there.person, t, '2027-02-01');
  assert.equal(there.typed[t('systemDateNew')], '01/02/2027');
  assert.equal(t.day, '2027-02-01');
  const stopped = noting(() => ['La journée du 3 févr. 2027 n’a pas pu être terminée. Cette tâche s’est arrêtée : relances.']);
  await assert.rejects(chooseDay(stopped.person, t, '2027-02-04'), /3 févr\. 2027 n’a pas pu être terminée/);
  assert.equal(t.day, '2027-02-01');
});

await test('a business states the address its journey names, and a customer who is a person has two names', async () => {
  const t = inFrench();
  const { person, app, typed } = noting();
  await registerForVat(person, t, { street: '3 quai des Tanneurs', postalCode: '69001', city: 'Lyon' });
  assert.equal(typed[t('legalIdentityCity')], 'Lyon');
  assert.equal(typed[t('legalIdentityVatId')], 'FR44732829320');
  await registerForVat(person, t);
  assert.equal(typed[t('legalIdentityCity')], 'Strasbourg');
  await typeCustomer(app, t, { firstName: 'Ana', lastName: 'Morel', street: '1 rue', postalCode: '69001', city: 'Lyon' });
  assert.deepEqual([typed[t('personalInfoFirstName')], typed[t('billingCustomerLastName')]], ['Ana', 'Morel']);
  assert.equal(typed[t('billingCustomerCompany')], undefined);
});

await test('the first invoices of the French month are typed as in France, at the figures of the paper', async () => {
  const t = inFrench();
  t.day = '2027-02-01';
  let words = [];
  const { person, typed } = noting(() => words);
  const compared = [];
  person.expectAmount = async (_, cents) => { compared.push(cents); };
  words = [t('systemDateBanner', { moment: '1 févr. 2027, 09:00', zone: 'Europe/Paris' }), 'Date : 1 févr. 2027'];
  await issueSale(person, t, 'F3');
  assert.equal(typed[t('standaloneInvoiceLinePrice')], '130,00');
  assert.deepEqual(compared, [13000, 2600, 15600, 15600]);
  words = [words[0], 'Date : 31 déc. 2026'];
  await assert.rejects(issueSale(person, t, 'F3'), /expected 1 févr\., seen 31 déc\./);
});

await test('the French month on paper comes to its figures from its documents and its bank account', () => {
  assert.deepEqual([Object.keys(SALES).length, Object.keys(BILLS).length, BANK.length], [13, 6, 20]);
  assert.deepEqual(workOut(), RESULTS);
  const all = (amounts) => Object.values(amounts).reduce((a, b) => a + b, 0);
  // everything invoiced is paid, open or given up; the payouts lack the fees, and nobody knows what the 45.00 pay
  const fromCustomers = BANK.filter(({ text }) => /F\d|A\d/.test(text)).reduce((a, { amount }) => a + amount, RESULTS.fees);
  assert.equal(fromCustomers + all(LEFT.customers) + all(LEFT.givenUp), RESULTS.sales.gross);
  const toSuppliers = BANK.filter(({ text }) => /^B\d/.test(text)).reduce((a, { amount }) => a - amount, 0);
  assert.equal(toSuppliers + all(LEFT.suppliers), RESULTS.bills.gross);
  assert.deepEqual([totalsOf(SALES.F6).gross - 4000, totalsOf(SALES.F10).gross], [LEFT.customers.F6, LEFT.customers.F10]);
  for (const [number, paid] of Object.entries(ONLINE)) assert.equal(paid, totalsOf(SALES[number]).gross, number);
  const { books, mugs, value } = LEFT.stock;
  assert.equal(books.count * books.each + mugs.count * mugs.each, value);
});

await test('an hour of the room is typed as hours at their price, and comes to the line of the paper', () => {
  for (const key of ['F5', 'F6']) {
    const [line] = SALES[key].lines;
    const { quantity, price, unit } = wordsOfLine(line);
    assert.equal(unit, 'standaloneUnitHour');
    assert.equal(Number(quantity) * Number(price.replace(',', '.')) * 100, line[3], key);
  }
  assert.deepEqual(wordsOfLine(SALES.F4.lines[0]), { text: 'Place de travail, février 2027, temps plein', quantity: '1', price: '240,00' });
});

await test('what is ordered from the supplier comes to the bill of the paper', () => {
  for (const key of ['B1', 'B2']) {
    const lines = orderOf(key);
    assert.equal(lines.reduce((all, { item, quantity }) => all + Number(quantity) * item.cost, 0), totalsOf(BILLS[key]).net, key);
  }
  assert.deepEqual(orderOf('B1').map(({ item, quantity }) => [item.name, quantity]), [[GOODS.book.name, '10'], [GOODS.mug.name, '10']]);
  // the list price has the VAT in it: 20.00 with 5.5 % and 10.00 with 20 %
  assert.deepEqual([GOODS.book.list, GOODS.mug.list], ['21,10', '12,00']);
});

await test('the bank statement up to 10 February states every movement on its own day and both balances', () => {
  const lines = paidByTenth();
  assert.equal(lines.length, 7);
  assert.equal(lines.reduce((all, { amount }) => all + amount, 0), 505481);
  const xml = statementOf(lines, { account: 'Compte courant' });
  assert.equal(xml.match(/<Ntry>/g).length, 7);
  assert.match(xml, /<Cd>OPBD<\/Cd>.*?<Amt Ccy="EUR">0\.00<\/Amt>/s);
  assert.match(xml, /<Cd>CLBD<\/Cd>.*?<Amt Ccy="EUR">5054\.81<\/Amt><CdtDbtInd>CRDT/s);
  assert.match(xml, /<Amt Ccy="EUR">174\.60<\/Amt><CdtDbtInd>DBIT<\/CdtDbtInd>.*?<Dt>2027-02-09<\/Dt>/s);
  for (const { text } of lines) assert.ok(SAYS[text], text);
});

await test('an amount is looked for as the app writes it in the language of the journey', () => {
  assert.equal(money(147600), '€1,476.00');
  assert.equal(money(505481, 'fr'), '5\u{202f}054,81\xa0€');
  assert.equal(centsIn(money(505481, 'fr'), 'fr'), 505481);
  const t = inFrench();
  const said = t('invoicePagePartSettled', { settled: money(10000, 'fr'), open: money(18800, 'fr') });
  const label = fixedWords(t('invoicePagePartSettled'));
  assert.deepEqual([centsBefore(said, label, 'fr'), centsAfter(said, label, 'fr')], [10000, 18800]);
});

await test('goods are typed on an invoice of the French month as pieces of their item, at the price of the paper', async () => {
  const [books, mugs] = SALES.F7.lines.map(wordsOfLine);
  assert.deepEqual(books, { text: GOODS.book.name, goods: GOODS.book.name, quantity: '2', price: '20,00' });
  assert.deepEqual([mugs.goods, mugs.quantity, mugs.price], [GOODS.mug.name, '3', '10,00']);
  assert.equal(wordsOfLine(SALES.F9.lines[1]).goods, undefined); // the room is no goods
  const t = inFrench();
  t.day = '2027-02-11';
  const { person, app, typed } = noting(() => ['Date : 11 févr. 2027']);
  const chosen = [];
  const listen = new Proxy(app, { get: (own, name) => (name === 'choose' ? async (_, what) => { chosen.push(what); } : own[name]) });
  person.step = (_, act) => act(listen);
  person.expectAmount = async () => {};
  await issueSale(person, t, 'F7');
  assert.deepEqual(chosen, ['Ana Morel', GOODS.book.name, GOODS.mug.name]); // an item brings its unit and its rate along
  assert.equal(typed[t('standaloneInvoiceLinePrice')], '10,00');
});

await test('the papers of the French month are numbered in one row, credit notes along with invoices', () => {
  assert.deepEqual(['F1', 'F7', 'F8', 'A1', 'A2', 'F9', 'A3', 'F10'].map(numberOf),
    [1, 7, 8, 9, 10, 11, 12, 13].map((nth) => 'INV-2027-' + String(nth).padStart(4, '0')));
});

await test('what is credited in the French month comes to the credit notes of the paper', () => {
  for (const [key, { of, quantity }] of Object.entries(CREDITS)) {
    const [what, kind, rate, cents] = SALES[of].lines[0];
    const part = Number(quantity.replace(',', '.')) / Number(wordsOfLine(SALES[of].lines[0]).quantity);
    assert.deepEqual(totalsOf({ lines: [[what, kind, rate, -cents * part]] }), totalsOf(SALES[key]), key);
  }
  assert.deepEqual(creditOf('A1'), { net: 12000, vat: 2400, gross: 14400 });
});

await test('what the supplier takes back of the price is what the bill charged above its order', () => {
  assert.equal(-totalsOf(BILLS.B3c).gross, totalsOf(BILLS.B3).gross - orderedOf('B3'));
  assert.equal(orderedOf('B3'), 6330); // the order names 12.00, the bill 13.00
  assert.equal(orderedOf('B1'), totalsOf(BILLS.B1).gross);
});

await test('two deliveries of the same goods are counted both, though their rows say the same', () => {
  const row = (text, more) => ({ text, role: 'button', whole: true, x: 0, y: 0, width: 9, height: 9, ...more });
  const book = GOODS.book.name + '\n10 pièces\n120,00\xa0€';
  const all = [row(book), row(book, { y: 9 }), row(GOODS.mug.name + '\n7 pièces\n28,00\xa0€'), row(book, { whole: false }),
    row('Livraison : ' + GOODS.book.name), row(GOODS.book.name, { role: '' })];
  assert.deepEqual(rowsOf(all, GOODS.book.name), [book, book]);
  assert.deepEqual(stockOf(rowsOf(all, GOODS.book.name), GOODS.book.name, 'fr'), { count: 20, value: 24000 });
  assert.deepEqual(stockOf(rowsOf(all, GOODS.mug.name), GOODS.mug.name, 'fr'), { count: 7, value: 2800 });
  assert.deepEqual(stockOf([], GOODS.mug.name, 'fr'), { count: 0, value: 0 });
});

await test('the second statement of the French month begins where the first one ended', () => {
  const lines = paidBetween(11, 19);
  assert.deepEqual([lines.length, openingOf(lines)], [5, 505481]);
  const xml = statementOf(lines, { account: 'Compte courant', opening: openingOf(lines), nth: 2 });
  assert.match(xml, /<Cd>OPBD<\/Cd>.*?<Amt Ccy="EUR">5054\.81<\/Amt>/s);
  assert.match(xml, /<Cd>CLBD<\/Cd>.*?<Amt Ccy="EUR">5250\.84<\/Amt>/s);
  assert.notEqual(/<MsgId>.*?<\/MsgId>/.exec(xml)[0], /<MsgId>.*?<\/MsgId>/.exec(statementOf(paidByTenth(), { account: 'x' }))[0]);
  for (const { text } of lines) assert.ok(SAYS[text], text);
});

await test('what customers paid counts whole, what the provider kept of it included', () => {
  assert.deepEqual([receivedBy(10), receivedBy(19)], [83200, 130120]);
});

await test('the third statement of the French month ends at the balance of the paper', () => {
  const lines = paidBetween(20, 28);
  assert.deepEqual([lines.length, openingOf(lines)], [8, 525084]);
  const xml = statementOf(lines, { account: 'Compte courant', opening: openingOf(lines), nth: 3 });
  assert.match(xml, /<Cd>CLBD<\/Cd>.*?<Amt Ccy="EUR">5299\.14<\/Amt>/s);
  for (const { text } of lines) assert.ok(SAYS[text], text);
  assert.equal(receivedBy(28), 152420);
});

await test('a credit note is paid back in parts, each on its own earlier day', async () => {
  const typed = [];
  const see = [];
  const t = inFrench();
  await payBack(someone({
    tap: async () => {}, see: async (words) => { see.push(words); }, fill: async (label, value) => { typed.push([label, value]); },
  }), t, { number: 'INV-2027-0012', cents: 4000, owed: 8440, day: '2027-02-22' });
  assert.deepEqual(typed, [[t('payBackAmount'), '40,00'], [t('payBackDay'), '22/02/2027']]);
  assert.ok(see.includes(t('payBackIntro', { amount: money(8440, 'fr') })));
});

await test('the French month is refused once its first day is over', () => {
  refuseOnceBegun('2026-12-31');
  refuseOnceBegun('2027-02-01');
  assert.throws(() => refuseOnceBegun('2027-02-02'), /can be walked until 2027-02-01/);
});

await test('a run that is told to stop ends the journey under way, and waits only so long for what it keeps', async () => {
  let stop;
  const time = timeUp({ once: (signal, act) => { assert.equal(signal, 'SIGTERM'); stop = act; } });
  const never = new Promise(() => {});
  const raced = Promise.race([never, time.came]).catch((e) => e.message);
  assert.equal(time.is, false);
  stop();
  assert.deepEqual([time.is, await raced], [true, 'the time of this run is over']);
  const from = Date.now();
  await within(20, never);
  await within(5000, Promise.reject(new Error('no trace')));
  assert.ok(Date.now() - from < 2000);
});

await test('the VAT return and the books of the French month follow from its papers', () => {
  assert.deepEqual(outputOf(), { net: 105916, vat: { 20: 17984, 5.5: 880 } });
  assert.equal(outputOf().vat[20] + outputOf().vat[5.5] - RESULTS.vat.deducted, RESULTS.vat.toPay);
  // the statement less the unknown 45.00; the fees are the 5.16 of the provider and the 12.00 of the bank; the 5.00 given
  // up are 4.17 and 0.83 of VAT that was never due
  assert.deepEqual(BOOKS, { sales: 113000, vatOnSales: 20197, purchases: 86000, vatDeducted: 12850, givenUp: 417, fees: 1716, bank: 525414 });
});

await test('an accounting file is added up by account, and an entry that does not balance is named', () => {
  const row = (entry, account, debit, credit) => FEC_COLUMNS.map((name) => ({
    JournalCode: 'VE', EcritureNum: entry, EcritureDate: '20270201', CompteNum: account, Debit: debit, Credit: credit,
  }[name] ?? '')).join('\t');
  const fileOf = (...rows) => String.fromCharCode(0xFEFF) + [FEC_COLUMNS.join('\t'), ...rows].join('\r\n');
  const good = readFec(fileOf(row('1', '411000', '288,00', '0,00'), row('1', '706000', '0,00', '240,00'), row('1', '445740', '0,00', '48,00')));
  assert.deepEqual([good.length, good[0].debit, good[2].account], [3, 28800, '445740']);
  const { unbalanced, sums } = checkFec(good);
  assert.deepEqual([unbalanced, sums.sales, sums.vatOnSales, sums.bank], [[], 24000, 4800, 0]);
  assert.deepEqual(checkFec(readFec(fileOf(row('7', '512000', '1,00', '0,00')))).unbalanced, ['VE 7']);
  assert.throws(() => readFec('JournalCode\tJournalLib\n'), /columns/);
});

await test('a file the app makes is read under the name it is saved with', async () => {
  const at = path.join(fs.mkdtempSync(path.join(path.dirname(run), '.kept-')), 'x');
  fs.writeFileSync(at, 'a\tb');
  try {
    const app = appDriver(() => ({
      waitForEvent: async (event) => { assert.equal(event, 'download'); return { suggestedFilename: () => '999999915FEC20271231.txt', saveAs: async (to) => fs.copyFileSync(at, to) }; },
      evaluate: async () => [{ text: 'Export', role: 'button', taps: true, wide: false, shown: true, x: 20, y: 300, width: 200, height: 48 }], waitForTimeout: async () => {}, mouse: { click: async () => {} },
    }));
    assert.deepEqual(await app.download('Export'), { name: '999999915FEC20271231.txt', text: 'a\tb', bytes: Buffer.from('a\tb') });
  } finally { fs.rmSync(path.dirname(at), { recursive: true }); }
});

await test('French month: the row of a movement is in no other row, not even in that of the same amount that left', () => {
  // F1 and F2 have the same amount and are confirmed together, never opened
  const rows = [...new Set(BANK.map(({ amount }) => movementRow(amount, 'fr')))];
  for (const row of rows) assert.equal(rows.filter((other) => other.includes(row)).length, 1, row);
});

console.log('browser walk: ' + passed + ' cases passed');
