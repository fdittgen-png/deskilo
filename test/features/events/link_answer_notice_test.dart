// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The notice of an answered link says the answer, opens the record's list and is no task.
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/features/events/presentation/link_answer_line.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

WorkspaceEvent _answer(String type, String kind, String answer) => WorkspaceEvent(
  id: 'answer',
  workspaceId: 'ws',
  type: EventType.fromDb(type),
  action: EventAction.created,
  actorMemberId: 'me',
  subjectMemberId: 'me',
  payload: {'answered_link': 'l', 'subject_kind': kind, 'answer': answer, 'ended': answer},
  status: EventStatus.applied,
  createdAt: DateTime.utc(2026, 12, 24),
);

void main() {
  for (final language in const ['en', 'fr', 'de', 'es', 'it']) {
    test('$language: the line says what was answered, not that somebody asks', () {
      final l10n = lookupAppLocalizations(Locale(language));
      String line(WorkspaceEvent e) => eventLine(l10n, e, const {'me': 'Ada'}, const {}, MoneyFormat('EUR', locale: null));
      expect(
        line(_answer('billing_party_link_requested', 'customer', 'confirmed')),
        l10n.labelWithValue(l10n.eventTypeBillingPartyLinkRequested, l10n.businessLinkStateConfirmed),
      );
      expect(
        line(_answer('party_link_requested', 'supplier', 'refused')),
        l10n.labelWithValue(l10n.eventTypePartyLinkRequested, l10n.businessLinkStateRefused),
      );
    });
  }

  test('it opens the list that holds the record; an opposite link opens the links asked', () {
    String? opens(String kind) => linkAnswerDestination(_answer('party_link_requested', kind, 'confirmed'));
    expect(opens('customer'), '/money/customers');
    expect(opens('supplier'), '/money/suppliers');
    expect(opens('teacher'), '/sessions/practitioners');
    expect(opens('opposite'), isNull);
  });
}
