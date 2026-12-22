// SPDX-License-Identifier: AGPL-3.0-or-later
//
// No notice starts or ends with a gap where a name belongs: whoever has no name
// is said to have none, in the five languages.
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/features/events/presentation/event_person_name.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nobody is unknown before the names are read, and whoever left is', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(eventPersonName(l10n, const {}, 'gone'), '…');
    expect(eventPersonName(l10n, const {'here': 'Mara'}, 'gone'), l10n.eventPersonUnknown);
  });

  const forWords = {'en': 'for', 'de': 'für', 'fr': 'pour', 'es': 'para', 'it': 'per'};
  for (final MapEntry(key: code, value: word) in forWords.entries) {
    test('$code: no line of any kind ends at "$word" or starts with a gap', () {
      final l10n = lookupAppLocalizations(Locale(code));
      for (final names in [<String, String>{}, {'actor': '', 'subject': ' '}, {'somebody else': 'Mara'}]) {
        for (final type in EventType.values) {
          for (final action in EventAction.values) {
            final line = eventLine(
              l10n,
              WorkspaceEvent(
                id: 'e',
                workspaceId: 'w',
                type: type,
                action: action,
                actorMemberId: 'actor',
                subjectMemberId: 'subject',
                payload: const {'amount_cents': 12000, 'number': 'INV-2026-0102', 'name': 'Coffee', 'provider': 'Stripe', 'settlement_id': 'po_1'},
                status: EventStatus.confirmed,
                createdAt: DateTime.utc(2026, 12, 22),
              ),
              names,
              const {},
              MoneyFormat('EUR', locale: 'en'),
            );
            expect(line.trimRight(), isNot(endsWith(' $word')), reason: '$type $action');
            expect(line, isNot(startsWith(' ')), reason: '$type $action');
          }
        }
      }
    });
  }
}
