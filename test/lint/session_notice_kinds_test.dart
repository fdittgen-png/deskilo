// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 -- a session notice's kind lives in three places that must agree: the server's lists (the outbox's kinds and
// the account feed's event types), the push function's text table (SESSION_KINDS and a line per language), and the
// app's EventType. A kind added to one and not the others is a notice the server writes and nobody can read, a push
// with the generic fallback line, or an entry the app shows as unknown.
import 'dart:io';

import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

const _sendPush = 'supabase/functions/send-push/index.ts';

/// The words of `SESSION_KINDS` in [ts].
Set<String> sessionKindsOf(String ts) {
  final start = ts.indexOf('export const SESSION_KINDS = new Set([');
  if (start < 0) return const {};
  final end = ts.indexOf(']);', start);
  return {
    for (final m in RegExp(r'"(\w+)"').allMatches(ts.substring(start, end)))
      m.group(1)!,
  };
}

/// For each language of the text table in [ts], the kinds it has a line for.
Map<String, Set<String>> bodiesOf(String ts) {
  final start = ts.indexOf('const BODIES');
  final end = ts.indexOf('\n};', start);
  final table = ts.substring(start, end);
  final out = <String, Set<String>>{};
  String? locale;
  for (final line in table.split('\n')) {
    final open = RegExp(r'^  (\w\w): \{').firstMatch(line);
    if (open != null) {
      locale = open.group(1);
      out[locale!] = {};
      continue;
    }
    final entry = RegExp(r'^    (\w+): "').firstMatch(line);
    if (locale != null && entry != null) out[locale]!.add(entry.group(1)!);
  }
  return out;
}

/// The kinds the latest definition of the outbox's kind check in [migrations] allows.
Set<String> outboxKindsOf(Iterable<String> migrations) {
  String? latest;
  for (final sql in migrations) {
    final i = sql.lastIndexOf('add constraint session_notices_kind_check');
    if (i >= 0) latest = sql.substring(i, sql.indexOf(')),', i));
  }
  return {
    for (final m in RegExp(r"'(\w+)'").allMatches(latest ?? '')) m.group(1)!,
  };
}

void main() {
  test('the parsers read the push table and the outbox check', () {
    const ts =
        'export const SESSION_KINDS = new Set([\n  "a_b",\n  "c",\n]);\n'
        'const BODIES: X = {\n  en: {\n    a_b: "x",\n  },\n  fr: {\n    c: "y",\n  },\n};\n';
    expect(sessionKindsOf(ts), {'a_b', 'c'});
    expect(bodiesOf(ts), {
      'en': {'a_b'},
      'fr': {'c'},
    });
    expect(
      outboxKindsOf([
        "alter table t add constraint session_notices_kind_check check (kind in ('x', 'y')),",
      ]),
      {'x', 'y'},
    );
  });

  test('every session notice kind is an outbox kind, a feed event type, a push line in each language and an EventType', () {
    final ts = File(_sendPush).readAsStringSync();
    final kinds = sessionKindsOf(ts);
    expect(kinds, isNotEmpty);
    final migrations = [
      for (final f in sqlFiles('supabase/migrations')) f.readAsStringSync(),
    ];
    expect(
      outboxKindsOf(migrations),
      kinds,
      reason: 'the outbox writes exactly the kinds push knows',
    );
    final feedTypes = migrations
        .where((sql) => sql.contains('events_type_check'))
        .join('\n');
    final appTypes = {for (final t in EventType.values) t.dbName};
    final bodies = bodiesOf(ts);
    expect(bodies.keys, containsAll(['en', 'fr', 'de', 'es', 'it']));
    for (final kind in kinds) {
      expect(
        feedTypes,
        contains("'$kind'"),
        reason: '$kind is an event type of the account feed',
      );
      expect(
        appTypes,
        contains(kind),
        reason: '$kind is an EventType of the app',
      );
      for (final entry in bodies.entries) {
        expect(
          entry.value,
          contains(kind),
          reason: '$kind has a push line in ${entry.key}',
        );
      }
    }
  });
}
