// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3635 -- the event types as the migrations' rows (`event_type_entries`, from 1182): one row per type, whether it
// waits for a decision and who reads it. Read by the lints that once parsed the bodies of
// event_type_waits_for_decision and event_type_view_permissions.

/// The migration that makes the event types rows: from it on, nothing restates or patches the two functions.
const eventTypeRowsFrom = '1182';

/// One event type's row.
typedef EventTypeRow = ({bool waits, List<String> viewers});

final _block = RegExp(r'-- BEGIN EVENT TYPE ROWS[^\n]*\n(.*?)-- END EVENT TYPE ROWS', dotAll: true);
final _row = RegExp(r"^\('([a-z_]+)', (true|false), '\{([A-Za-z,]*)\}'\)", multiLine: true);

/// Every block of [migrations] (in migration order), a later row of a type replacing the earlier one.
Map<String, EventTypeRow> accumulatedEventTypes(Iterable<String> migrations) => {
  for (final sql in migrations)
    for (final block in _block.allMatches(sql))
      for (final m in _row.allMatches(block.group(1)!))
        m.group(1)!: (
          waits: m.group(2) == 'true',
          viewers: [for (final p in m.group(3)!.split(',')) if (p.isNotEmpty) p],
        ),
};

/// The migrations after [eventTypeRowsFrom] that restate or patch event_type_waits_for_decision or
/// event_type_view_permissions, as `function@migration`. [sources] maps a migration's number to its text.
List<String> eventTypeFunctionsTouched(Map<String, String> sources) => [
  for (final MapEntry(:key, :value) in sources.entries)
    if (key.compareTo(eventTypeRowsFrom) > 0)
      for (final f in const ['event_type_waits_for_decision', 'event_type_view_permissions'])
        if (RegExp('create\\s+or\\s+replace\\s+function\\s+public\\.$f\\s*\\(', caseSensitive: false).hasMatch(value) ||
            RegExp("pg_get_functiondef\\s*\\(\\s*'public\\.$f", caseSensitive: false).hasMatch(value))
          '$f@$key',
];
