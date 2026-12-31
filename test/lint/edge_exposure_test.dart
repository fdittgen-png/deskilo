// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1614 — every Edge function is classified, and the class is enforced in
// its source: a user-facing or system function refuses a delegated (MCP)
// token before its first privileged client; a webhook never takes a
// bearer token as its authority. A new function without a row fails here,
// so it cannot ship unclassified.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'lint_sources.dart';

void main() {
  final manifest = (jsonDecode(File('supabase/functions/exposure.json').readAsStringSync())
      as Map<String, dynamic>)['functions'] as Map<String, dynamic>;
  final functions =
      directoryNames('supabase/functions').where((n) => !n.startsWith('_')).toSet();

  test('the manifest names exactly the functions that exist', () {
    expect(manifest.keys.toSet(), functions);
  });

  test('user-facing and system functions refuse a delegated token first', () {
    for (final entry in manifest.entries) {
      final cls = (entry.value as Map)['class'];
      if (cls != 'user_facing' && cls != 'system') continue;
      var source = File('supabase/functions/${entry.key}/index.ts').readAsStringSync();
      // #3335 — a function may keep its decisions in a testable handler
      // that index.ts only serves: the guard is then the handler's first act.
      final handler = File('supabase/functions/${entry.key}/handler.ts');
      var serveMarker = 'Deno.serve(';
      if (handler.existsSync() && source.contains('./handler.ts')) {
        source = handler.readAsStringSync();
        serveMarker = 'export async function handle(';
      }
      // The mail senders only hand their document to the shared course, whose
      // first act is the opening with the guard (held by the test below).
      final marker = source.contains('sendDocument(req') ? 'sendDocument(req' : 'refuseDelegated(req';
      if (marker == 'sendDocument(req') {
        expect(_firstPrivileged(source), source.length,
            reason: '${entry.key} does privileged work beside the shared course');
      }
      final guard = source.indexOf(marker);
      expect(guard, greaterThan(0), reason: '${entry.key} never refuses a delegated token');
      final serve = source.indexOf(serveMarker);
      final body = source.substring(serve);
      expect(body.indexOf(marker), lessThan(_firstPrivileged(body)),
          reason: '${entry.key} refuses the delegated token only after privileged work');
    }
  });

  test('the shared mail opening refuses a delegated token before anything else', () {
    final source = File('supabase/functions/_shared/mail_send.ts').readAsStringSync();
    final open = source.substring(source.indexOf('export async function openMailRequest'));
    final guard = open.indexOf('refuseDelegated(req');
    expect(guard, greaterThan(0));
    expect(guard, lessThan(open.indexOf('readBoundedText(')));
    expect(guard, lessThan(_firstPrivileged(open)));
    final course = source.substring(source.indexOf('export async function sendDocument'));
    final opening = course.indexOf('openMailRequest(req');
    expect(opening, greaterThan(0));
    expect(opening, lessThan(_firstPrivileged(course)));
    expect(opening, lessThan(course.indexOf('deps.')));
  });

  test('the MCP endpoint accepts only delegated tokens and never the service role', () {
    for (final entry in manifest.entries) {
      if ((entry.value as Map)['class'] != 'mcp') continue;
      final source = File('supabase/functions/${entry.key}/index.ts').readAsStringSync();
      expect(source, contains('delegatedClient(authorization) === null'), reason: entry.key);
      expect(source, isNot(contains('SERVICE_ROLE')), reason: '${entry.key} must never run as service_role');
    }
  });

  test('webhooks never use a bearer token as their authority', () {
    for (final entry in manifest.entries) {
      if ((entry.value as Map)['class'] != 'webhook') continue;
      final source = File('supabase/functions/${entry.key}/index.ts').readAsStringSync();
      expect(source, isNot(contains('auth.getUser(')), reason: entry.key);
    }
  });
}

/// Where the first privileged act of [body] is: a client, an RPC, a table
/// read or a fetch (its length when there is none).
int _firstPrivileged(String body) => [
      body.indexOf('createClient('),
      body.indexOf('.rpc('),
      body.indexOf('.from('),
      body.indexOf('fetch('),
    ].where((i) => i >= 0).fold<int>(body.length, (a, b) => a < b ? a : b);
