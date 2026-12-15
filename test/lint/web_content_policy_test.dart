// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3915 — each page the web build publishes says what it may load and
// where it may connect, in a content policy that runs no inline script and
// no eval. The policies are pinned here: a change is a reviewed change of
// this file. The app page's policy is proven in a real browser by the web
// build's start-up step (tool/web/first_load_trace.mjs), which fails on any
// load the policy refuses.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app page: its own files, the engine's compiled code and the style
/// elements it inserts, and any server a person chooses at run time over
/// TLS (its requests and its images), or a local one being set up.
/// #5136 -- `blob:` under connect-src: a file a person picks is handed to
/// the app as a blob address, and the app reads it with a request. Without
/// it no picked file can be read: an import answers that it cannot open it.
const _appPolicy =
    "default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; "
    "style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https:; "
    "font-src 'self'; "
    "connect-src 'self' https: wss: http://localhost:* http://127.0.0.1:* "
    // #4831 -- no `http://[::1]:*`: a browser rejects a bracketed IPv6 host with a port wildcard
    'ws://localhost:* ws://127.0.0.1:* blob:; '
    "manifest-src 'self'; object-src 'none'; base-uri 'self'; "
    "form-action 'self'";

String? _policyOf(String page) =>
    RegExp(r'<meta http-equiv="Content-Security-Policy" content="([^"]+)">')
        .firstMatch(page)
        ?.group(1);

void main() {
  final pages = {'web/index.html': _appPolicy};

  for (final MapEntry(key: path, value: pinned) in pages.entries) {
    test('$path carries its pinned content policy', () {
      expect(_policyOf(File(path).readAsStringSync()), pinned);
    });
  }

  test('no page policy runs an inline script or eval', () {
    for (final pinned in pages.values) {
      final scripts = RegExp(r'script-src ([^;]+)').firstMatch(pinned)!;
      expect(scripts.group(1), isNot(contains("'unsafe-inline'")));
      expect(pinned, isNot(contains("'unsafe-eval'")));
    }
  });

  test('no page carries an inline script or a handler in its markup', () {
    for (final path in pages.keys) {
      final page = File(path).readAsStringSync();
      expect(
        RegExp(r'<script(\s[^>]*)?>\s*[^<\s]').hasMatch(page),
        isFalse,
        reason: '$path: a script is a file the page loads',
      );
      expect(
        RegExp(r'\son[a-z]+="').hasMatch(page),
        isFalse,
        reason: '$path: a handler is wired from a script file',
      );
    }
  });

  test('the web build starts the app under its policy and fails on a '
      'refused load', () {
    final trace = File('tool/web/first_load_trace.mjs').readAsStringSync();
    expect(trace, contains("'securitypolicyviolation'"));
    expect(trace, contains("failOnRefusal('before the first frame')"));
    expect(
      trace,
      contains('the page cannot read a file a person picks'),
      reason: '#5136: the start-up step reads a blob the way a picked file is',
    );
    final workflow = File('.github/workflows/web.yml').readAsStringSync();
    expect(workflow, contains('node tool/web/first_load_trace.mjs'));
  });
}
