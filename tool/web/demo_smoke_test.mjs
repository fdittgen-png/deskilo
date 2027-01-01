// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo smoke decides without a browser: which links, in which
// window, when a page is there, what is a fault and what the server answers
// before and after the next publication.
//
//   node --test tool/web/demo_smoke_test.mjs
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {test} from 'node:test';
import {
  answerOf, atOnce, isOwnFault, isThere, languageFault, languageFiles, lineOf, linkAddress, loadsOf, readLinks, sizes, verdict, wordsFrom,
} from './demo_smoke.mjs';

const link = (space, persona, to = '/calendar') => ({space, business: 'The ' + space, persona, to});
const shop = link('shop', 'member', '/money');
const listOf = (...links) => JSON.stringify({links, old_tab: link('pezenas', 'owner', '/members')});

test('the list of the repository is whole and opens each link at both widths', () => {
  const {links, oldTab} = readLinks(readFileSync(new URL('./demo_links.json', import.meta.url), 'utf8'));
  assert.equal(oldTab.to, '/members');
  assert.equal(loadsOf(links).length, links.length * 2);
});

test('--only takes one link, and a name the list does not have is refused', () => {
  const text = listOf(shop, link('shop', 'owner'), link('pezenas', 'member'));
  assert.deepEqual(readLinks(text, 'shop/member').links, [shop]);
  assert.throws(() => readLinks(text, 'shop/admin'), /no link is named 'shop\/admin'/);
});

test('a list with a broken link, the same link twice or nothing is refused', () => {
  for (const broken of [{...shop, to: 'https://elsewhere'}, {...shop, business: ''}, {...shop, space: 'a&b'}, null]) {
    assert.throws(() => readLinks(listOf(broken)), /not a link/);
  }
  assert.throws(() => readLinks(listOf(shop, {...shop, to: '/calendar'})), /twice/);
  assert.throws(() => readLinks(listOf()), /no link/);
});

test('a link has the address the app reads', () => {
  assert.equal(linkAddress(shop), '#/demo?space=shop&persona=member&to=/money');
});

test('with too many loads the widths take turns, and each business is still seen at both', () => {
  const links = [link('a', 'owner'), link('a', 'admin'), link('a', 'member'), link('b', 'owner')];
  assert.equal(loadsOf(links, 8).length, 8);
  const loads = loadsOf(links, 7);
  assert.equal(loads.length, 5);
  for (const space of ['a', 'b']) {
    assert.deepEqual(new Set(loads.filter((l) => l.link.space === space).map((l) => l.size)), new Set(sizes), space);
  }
});

test('a page is there when the address shows it and it names the business', () => {
  const at = 'http://x/deskilo/#/money';
  assert.equal(isThere(shop, at, ['button: Back', 'The shop, My finances']), true);
  assert.equal(isThere(shop, at + '?month=5', ['The shop']), true);
  assert.equal(isThere(shop, at, ['My finances']), false);
  assert.equal(isThere(shop, 'http://x/deskilo/' + linkAddress(shop), ['The shop']), false);
  assert.equal(isThere(shop, 'http://x/deskilo/#/money/cash', ['The shop']), false);
});

test('a good load has no reason; a fault says what is missing and what went wrong, once each', () => {
  assert.equal(verdict({}), null);
  assert.equal(verdict({missing: 'no page', faults: ['a\n b', 'a\n b']}), 'no page; a b');
  assert.match(verdict({faults: ['1', '2', '3', '4', '5', '6']}), /^1; 2; 3; 4; and 2 more$/);
});

test('the line of a load names build, business, person, page, width, seconds and the reason', () => {
  assert.equal(lineOf('0123456789', shop, 390, 6.04, null), 'ok | 0123456789 | shop (The shop) | member | /money | 390 | 6.0 s');
  assert.equal(lineOf('0123456789', shop, 390, 60, 'no page'),
    'FAULT | 0123456789 | shop (The shop) | member | /money | 390 | 60.0 s | no page');
});

test('only a failed request of the own address is a fault, none the page took back and none that asked only the browser', () => {
  const site = 'http://127.0.0.1:80/deskilo/';
  assert.equal(isOwnFault(site, 'http://127.0.0.1:80/deskilo/a.js', 'net::ERR_FAILED'), true);
  assert.equal(isOwnFault(site, 'https://fonts.example/a.woff2', 'net::ERR_FAILED'), false);
  assert.equal(isOwnFault(site, 'http://127.0.0.1:80/deskilo/a.js', 'net::ERR_ABORTED'), false);
  assert.equal(isOwnFault(site, 'http://127.0.0.1:80/deskilo/a.js', 'net::ERR_CACHE_MISS'), false);
});

const folder = `b/${'1'.repeat(40)}/`;
const files = new Set(['index.html', 'flutter_bootstrap.js', 'builds.json', 'favicon.png', 'main.dart.js', 'assets/a.md',
  folder + 'main.dart.js', folder + 'main.dart.js_5.part.js', folder + 'assets/a.md']);
const has = (path) => files.has(path);

test('before the publication the server answers every file of the build, and 404 for others', () => {
  const answer = (path) => answerOf(path, {folder, next: false, has});
  assert.deepEqual(answer(''), {status: 200, file: 'index.html'});
  for (const path of files) assert.deepEqual(answer(path), {status: 200, file: path}, path);
  assert.equal(answer(folder + 'none.js').status, 404);
});

test('after the publication only the folder of the build is left of it', () => {
  const answer = (path) => answerOf(path, {folder, next: true, has});
  for (const path of ['main.dart.js_5.part.js', 'assets/a.md']) {
    assert.deepEqual(answer(folder + path), {status: 200, file: folder + path});
  }
  assert.equal(answer(folder + 'none.js').status, 404);
  for (const path of ['main.dart.js', 'assets/a.md', 'b/' + '2'.repeat(40) + '/main.dart.js']) assert.equal(answer(path).status, 404, path);
  for (const path of ['', 'index.html', 'flutter_bootstrap.js', 'builds.json']) {
    assert.equal(answer(path).status, 200, path);
    assert.equal(answer(path).file, undefined, path + ' is another file now');
  }
  assert.deepEqual(answer('favicon.png'), {status: 200, file: 'favicon.png'});
});

test('as many run at a time as asked, and each item once', async () => {
  let running = 0;
  let most = 0;
  const done = [];
  await atOnce(3, [1, 2, 3, 4, 5, 6, 7], async (item) => {
    most = Math.max(most, ++running);
    await new Promise((ready) => { setTimeout(ready, 5); });
    running--;
    done.push(item);
  });
  assert.equal(most, 3);
  assert.deepEqual(done.sort(), [1, 2, 3, 4, 5, 6, 7]);
});

// As the compiler writes it: each deferred import with the numbers of its files.
const program = 'x.deferredLibraryParts[a];y={deferredLibraryParts:{runtime:[0,1],in_de:[2],in_fr:[3],seed:[4]},' +
  'deferredPartUris:["main.dart.js_32.part.js","main.dart.js_31.part.js","main.dart.js_1.part.js","main.dart.js_2.part.js","main.dart.js_12.part.js"],z:1}';

test('the files of the languages are read from the program, and a program without them is refused', () => {
  assert.deepEqual(languageFiles(program), {de: ['main.dart.js_1.part.js'], fr: ['main.dart.js_2.part.js']});
  for (const other of ['', program.replace('in_fr:[3],', ''), program.replace('in_fr:[3]', 'in_fr:[9]')]) {
    assert.throws(() => languageFiles(other), /does not list the files/);
  }
});

test('a visit fetches its own language and no other; the fault names the file', () => {
  const files = languageFiles(program);
  const at = (...names) => names.map((name) => 'http://x/deskilo/b/1/main.dart.js' + name);
  assert.equal(languageFault('fr', files, at('', '_2.part.js', '_12.part.js')), null);
  assert.equal(languageFault('en', files, at('', '_12.part.js')), null);
  assert.equal(languageFault('fr', files, at('', '_12.part.js')), "the file of the language 'fr' did not arrive: main.dart.js_2.part.js");
  assert.equal(languageFault('en', files, at('', '_1.part.js')), "a visit in 'en' fetched another language: main.dart.js_1.part.js (de)");
  assert.match(languageFault('fr', files, at('_1.part.js', '_2.part.js')), /main\.dart\.js_1\.part\.js \(de\)$/);
});

test('the words come from the app, without what it fills in; a key it lost is said', () => {
  const word = wordsFrom({searchFieldName: 'Search ({shortcut})', a: 'Filter'});
  assert.equal(word('a'), 'Filter');
  assert.equal(word('searchFieldName'), 'Search (');
  assert.throws(() => word('gone'), /no text 'gone'/);
});
