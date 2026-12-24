// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The offline copy holds the running build once, whether the build lies at
// the root or in a folder of its own beside the copies for the guide pages.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/task_tool_manifest.dart' as manifest;

/// The files the app needs to open, relative to the folder of the build.
const _build = [
  'assets/FontManifest.json',
  'assets/assets/help/images/a.jpg',
  'canvaskit/canvaskit.wasm',
  'main.dart.js',
  'main.dart.js_1.part.js',
  'main.dart.js_12.part.js',
];

/// What the compiler writes beside the program for a debugger only.
const _maps = ['main.dart.js.map', 'main.dart.js_1.part.js.map'];

/// The files at the root of the site in every layout.
const _site = ['boot_status.js', 'flutter.js', 'flutter_bootstrap.js', 'index.html', 'version.json'];

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('task-tool-manifest-'));
  tearDown(() => dir.deleteSync(recursive: true));

  /// Puts a file at each of [paths] under the fake build.
  void put(Iterable<String> paths) {
    for (final path in paths) {
      File('${dir.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(path);
    }
  }

  /// The paths the manifest of the fake build lists.
  List<String> listed() {
    manifest.main([dir.path]);
    final json = jsonDecode(File('${dir.path}/task_tool_manifest.json').readAsStringSync()) as Map<String, dynamic>;
    return [for (final f in json['files'] as List) (f as Map<String, dynamic>)['path'] as String];
  }

  test('the plain layout is listed whole, without the pages beside the app', () {
    put([..._build, ..._maps, ..._site, 'guide/en.html', '404.html']);
    expect(listed(), unorderedEquals([..._build, ..._site]));
  });

  test('a build in its own folder is listed there, without the copies at the root', () {
    final folder = 'b/${'c0' * 20}/';
    put([
      for (final path in [..._build, ..._maps, 'version.json']) '$folder$path',
      ..._site,
      'assets/assets/help/images/a.jpg',
      'guide/en.html',
    ]);
    expect(
      listed(),
      unorderedEquals([for (final path in [..._build, 'version.json']) '$folder$path', ..._site]),
    );
  });

  test('every script the page of the app names is in the copy', () {
    final page = File('web/index.html').readAsStringSync();
    final scripts = [for (final m in RegExp(r'<script\b[^>]*\bsrc="([^"]+)"').allMatches(page)) m[1]!];
    expect(scripts, isNotEmpty);
    put([..._build, ..._site, ...scripts]);
    expect(listed(), containsAll(scripts));
  });

  test('it stops without the program, and with two builds in the site', () {
    put(['canvaskit/canvaskit.wasm', ..._site]);
    expect(() => manifest.main([dir.path]), throwsStateError);
    put([
      for (final build in ['c0' * 20, 'd1' * 20])
        for (final path in _build) 'b/$build/$path',
    ]);
    expect(() => manifest.main([dir.path]), throwsStateError);
  });
}
