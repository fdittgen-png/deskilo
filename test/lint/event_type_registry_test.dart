// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 -- the event types are ROWS (`event_type_entries`, 1178): whether a type waits for a validators' decision and
// who reads it are read by event_type_waits_for_decision and event_type_view_permissions from the rows, and a new type
// is one row between the markers `-- BEGIN EVENT TYPE ROWS` / `-- END EVENT TYPE ROWS`. The two functions are never
// restated or patched again. The rows name every event type of the app (EventType), and the Demo reads an event with
// the same rights the rows name.
import 'package:deskilo/core/demo/data/event_visibility.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:flutter_test/flutter_test.dart';

import 'event_type_rows.dart';
import 'lint_sources.dart';

Map<String, String> _migrations() => {
  for (final f in sqlFiles('supabase/migrations')) f.uri.pathSegments.last.substring(0, 4): f.readAsStringSync(),
};

Map<String, EventTypeRow> _rows() {
  final sources = _migrations();
  return accumulatedEventTypes([for (final k in sources.keys.toList()..sort()) sources[k]!]);
}

void main() {
  test('the parser reads every block, a later row replacing an earlier one', () {
    const open = '-- BEGIN EVENT TYPE ROWS (x)\ninsert into public.event_type_entries (event_type, waits_for_decision, '
        'view_permissions) values\n';
    const close = 'on conflict (event_type) do update set waits_for_decision = excluded.waits_for_decision;\n'
        '-- END EVENT TYPE ROWS\n';
    final rows = accumulatedEventTypes([
      "$open('payment', true, '{viewFinances,issueInvoices}'),\n('session_booked', false, '{}')\n$close",
      "$open('payment', false, '{viewFinances}')\n$close",
    ]);
    expect(rows['payment']!.waits, isFalse);
    expect(rows['payment']!.viewers, ['viewFinances']);
    expect((rows['session_booked']!.waits, rows['session_booked']!.viewers.isEmpty), (false, true));
  });

  test('the rows name every event type of the app, and only those', () {
    final app = {for (final t in EventType.values) if (t != EventType.unknown) t.dbName};
    final rows = _rows().keys.toSet();
    expect(rows.difference(app), isEmpty, reason: 'a row the app has no EventType for');
    expect(app.difference(rows), isEmpty, reason: 'an EventType with no row between the event type markers');
  });

  test('the Demo reads an event with the rights its row names', () {
    final drift = [
      for (final MapEntry(:key, :value) in _rows().entries)
        if (!_same({for (final p in eventTypeViewPermissions(key)) p.name}, value.viewers.toSet()))
          '$key: Demo ${[for (final p in eventTypeViewPermissions(key)) p.name]}, row ${value.viewers}',
    ];
    expect(drift, isEmpty, reason: 'event_visibility.dart follows the event type rows');
  });

  test('no migration after $eventTypeRowsFrom restates or patches the two event type functions: a type is a row', () {
    expect(eventTypeFunctionsTouched(_migrations()), isEmpty,
        reason: 'insert the row between the event type markers instead ($eventTypeRowsFrom)');
  });

  test('the guard can fail: a restatement and an anchored patch are both named', () {
    expect(
      eventTypeFunctionsTouched({
        '9998': 'create or replace function public.event_type_waits_for_decision(p_type text)',
        '9999': "select pg_get_functiondef('public.event_type_view_permissions(text)'::regprocedure)",
        eventTypeRowsFrom: 'create or replace function public.event_type_view_permissions(p_type text)',
      }),
      ['event_type_waits_for_decision@9998', 'event_type_view_permissions@9999'],
    );
  });
}

bool _same(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);
