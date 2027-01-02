// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words with which a test says who holds an object (test/helpers/who_holds.dart), on a small memory written here by hand:
// the real one of a test process has hundreds of megabytes.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/test_bundles/scan.dart';
import '../helpers/who_holds.dart';

/// A whole number as the VM writes it: seven bits in each byte, the lowest first.
List<int> _number(int value) => value < 0x80 ? [value] : [value & 0x7F | 0x80, ..._number(value >> 7)];

/// A text as the VM writes it: its length and its bytes.
List<int> _text(String text) => [..._number(utf8.encode(text).length), ...utf8.encode(text)];

/// A memory with [objects], from number 1, the process, on: the class of each, its data, what it refers to and its hash.
WrittenMemory _memory(List<({int kind, List<int> data, List<int> to, int hash})> objects) {
  const classes = [
    ('Router', 'package:app/router.dart', ['location', 'app']),
    ('App', 'package:app/app.dart', <String>[]),
    ('_WeakReference', 'dart:core', <String>[]),
    ('_Closure', 'dart:core', <String>[]),
    ('Function', '', <String>[]),
  ];
  return WrittenMemory(Uint8List.fromList([
    ...ascii.encode('dartheap'),
    ..._number(0),
    ..._text('main'),
    for (var i = 0; i < 3; i++) ..._number(300),
    ..._number(classes.length),
    for (final (name, library, fields) in classes) ...[
      ..._number(0),
      ..._text(name),
      ..._text('a library'),
      ..._text(library),
      ..._text(''),
      ..._number(fields.length),
      for (final (place, field) in fields.indexed) ...[..._number(0), ..._number(place), ..._text(field), ..._text('')],
    ],
    ..._number([for (final o in objects) ...o.to].length),
    ..._number(objects.length),
    for (final o in objects) ...[
      ..._number(o.kind),
      ..._number(16),
      ...o.data,
      ..._number(o.to.length),
      for (final to in o.to) ..._number(to),
    ],
    ..._number(1), // one piece of memory outside the heap
    ..._number(2),
    ..._number(4096),
    ..._text('a picture'),
    for (final o in objects) ..._number(o.hash),
  ]));
}

const _nothing = [0];

void main() {
  test('the holders are named from the nearest one to the process, with their fields and functions', () {
    final memory = _memory([
      (kind: 0, data: _nothing, to: [2, 3], hash: 0),
      // who only holds it weakly is the shorter way and is not named
      (kind: 3, data: _nothing, to: [6], hash: 0),
      (kind: 4, data: _nothing, to: [4, 5], hash: 0),
      (kind: 5, data: [8, ..._text('listen')], to: const [], hash: 0),
      (kind: 1, data: [5, ..._number(200), ..._text('cut')], to: [2, 6], hash: 0),
      (kind: 2, data: _nothing, to: const [], hash: 123456789),
    ]);
    expect(memory.holdersOf('App', 123456789), [
      'Router.app (package:app/router.dart)',
      '_Closure "listen" (dart:core)',
      'the process',
    ]);
    expect(memory.holdersOf('App<int>', 5).single, startsWith('nobody: it was let go'));
  });

  test('an object that only a weak reference still knows is held by nobody', () {
    final memory = _memory([
      (kind: 0, data: _nothing, to: [2], hash: 0),
      (kind: 3, data: _nothing, to: [3], hash: 0),
      (kind: 2, data: _nothing, to: const [], hash: 77),
    ]);
    expect(memory.holdersOf('App', 77).single, startsWith('nobody: the process reaches it no more'));
  });

  test('something else than a written memory is refused', () {
    expect(() => WrittenMemory(Uint8List.fromList(ascii.encode('something else'))), throwsFormatException);
  });

  test('the files before one in its bundle are read from the entrypoint; alone there are none', () {
    final folder = Directory.systemTemp.createTempSync('who_holds_test');
    addTearDown(() => folder.deleteSync(recursive: true));
    final entrypoint = File('${folder.path}/test_bundles/preview4_2.dart')
      ..createSync(recursive: true)
      ..writeAsStringSync(bundleSource('build/test_bundles/preview4_2.dart', const [
        'test/core/a_test.dart',
        'test/core/b_test.dart',
        'test/core/c_test.dart',
      ]));
    final declared = StackTrace.fromString('#0 main (file:///work/test/core/c_test.dart:20:5)\n'
        '#1 main.<anonymous closure> (file://${entrypoint.path}:40:60)\n');
    expect(filesBefore('test/core/c_test.dart', declared), ['test/core/a_test.dart', 'test/core/b_test.dart']);
    expect(filesBefore('test/core/a_test.dart', declared), isEmpty);
    expect(filesBefore('test/core/c_test.dart', StackTrace.current), isEmpty);
  });
}
