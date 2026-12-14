// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4143 -- the event types that can wait for a decision are those a
// validation rule decides: the app's validation cards (_cardTypes in
// validation_settings_screen.dart) and the server's types that wait for a
// decision (the rows of event_type_entries, 1182, which
// event_type_waits_for_decision reads) list the same types. A validator's
// rule reads only those types.
import 'dart:io';

import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:flutter_test/flutter_test.dart';

import 'event_type_rows.dart';
import 'lint_sources.dart';

/// The db names of the `EventType.x` entries of `_cardTypes` in [dart].
Set<String> cardTypes(String dart) {
  final start = dart.indexOf('const _cardTypes = [');
  final end = dart.indexOf('];', start);
  final names = RegExp(r'EventType\.(\w+)')
      .allMatches(
        dart.substring(start, end).replaceAll(RegExp(r'//[^\n]*'), ''),
      )
      .map((m) => m.group(1)!);
  return {for (final n in names) EventType.values.byName(n).dbName};
}

void main() {
  test('the parser reads the cards', () {
    expect(
      cardTypes(
        'const _cardTypes = [\n  EventType.payment,\n  // EventType.expense,\n  EventType.memberJoin,\n];',
      ),
      {'payment', 'member_join'},
    );
  });

  test(
    'the types that wait for a decision are the app\'s validation cards',
    () {
      final cards = cardTypes(
        File(
          'lib/features/events/presentation/screens/validation_settings_screen.dart',
        ).readAsStringSync(),
      );
      final server = {
        for (final MapEntry(:key, :value) in accumulatedEventTypes([
          for (final f in sqlFiles('supabase/migrations')) f.readAsStringSync(),
        ]).entries)
          if (value.waits) key,
      };
      expect(cards, isNotEmpty);
      expect(server, cards);
    },
  );
}
