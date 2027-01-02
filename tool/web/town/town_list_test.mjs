// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page about the ten businesses lists every kind of line as the robot has decided it, and every kind once.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { KINDS } from './kinds.mjs';
import { BY_LINE, listOfKinds, PAGE, withList } from './list.mjs';

test('the page holds the list as the robot has it: write it again with list.mjs --write', () => {
  const page = readFileSync(PAGE, 'utf8');
  assert.equal(page, withList(page, listOfKinds()));
});

test('every kind stands in the list once, and a kind decided by its line says what it is', () => {
  const rows = listOfKinds().split('\n').filter((row) => row.startsWith('| ') && !row.startsWith('| Kind |')).map((row) => row.slice(2, row.indexOf(' |')));
  assert.deepEqual([...rows].sort(), Object.keys(KINDS).sort());
  assert.deepEqual(Object.keys(BY_LINE).sort(), Object.keys(KINDS).filter((kind) => typeof KINDS[kind] === 'function').sort());
});

test('a page without its marks is not written', () => assert.throws(() => withList('words', 'list'), /marks/));
