// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The activity log says when the operator put the business to rest and when it goes on again, in each language, and opens the
// settings of the business.
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// The notice as the server writes it, with [change] rested or woken.
WorkspaceEvent _notice(String change) => WorkspaceEvent(
      id: 'e1',
      workspaceId: 'ws-1',
      type: EventType.businessRest,
      action: EventAction.modified,
      actorMemberId: 'ada',
      subjectMemberId: 'ada',
      payload: {'change': change, 'reason': 'moving_away'},
      status: EventStatus.applied,
      createdAt: DateTime.utc(2026, 11, 15),
    );

void main() {
  test('the log tells the rest from the waking, names nobody and opens the settings', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      String line(String change) =>
          eventLine(l10n, _notice(change), const {'ada': 'Ada'}, const {}, MoneyFormat('EUR', locale: null));
      expect(line('rested'), l10n.eventBusinessRested, reason: '$locale');
      expect(line('woken'), l10n.eventBusinessWoken, reason: '$locale');
      expect(line('rested'), isNot(contains('Ada')), reason: '$locale');
    }
    expect(eventDestination(_notice('rested')), '/workspace-settings');
  });
}
