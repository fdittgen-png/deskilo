// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever accepts a request to join reads that the person becomes an administrator; a pause is told with its days.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// The line of an entry of [type] about Bruno with [payload].
String _line(AppLocalizations l10n, EventType type, Map<String, dynamic> payload, EventStatus status) => eventLine(
  l10n,
  WorkspaceEvent(
    id: 'e1',
    workspaceId: 'ws-1',
    type: type,
    action: EventAction.created,
    actorMemberId: 'ada',
    subjectMemberId: 'bruno',
    payload: payload,
    status: status,
    createdAt: DateTime.utc(2027, 1, 2),
  ),
  const {'ada': 'Ada', 'bruno': 'Bruno'},
  const {},
  MoneyFormat('EUR', locale: null),
  format: AppFormat(locale: l10n.localeName, currencyCode: 'EUR'),
);

void main() {
  setUpAll(initializeDateFormatting);

  test('the request with the code of an administrator says so, in each language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final plain = _line(l10n, EventType.memberJoin, const {'as_admin': false}, EventStatus.pending);
      final admin = _line(l10n, EventType.memberJoin, const {'as_admin': true}, EventStatus.pending);
      expect(plain, l10n.eventMemberJoinOf('Bruno'));
      expect(admin, l10n.eventMemberJoinAdmin('Bruno'));
      expect(admin, isNot(plain));
    }
  });

  test('a pause names the member, its first and its last day', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    const days = {'after': 'paused', 'effective_on': '2027-01-05', 'until': '2027-02-09'};
    final applied = _line(l10n, EventType.memberStatusChange, days, EventStatus.applied);
    expect(applied, allOf(startsWith('The membership of Bruno is paused from'), contains('5'), contains('9')));
    expect(_line(l10n, EventType.memberStatusChange, days, EventStatus.pending), startsWith('Asked: '));
    expect(
      _line(l10n, EventType.memberStatusChange, const {'after': 'paused', 'effective_on': '2027-01-05'}, EventStatus.applied),
      endsWith('until it is resumed.'),
    );
    // any other change reads as before
    expect(
      _line(l10n, EventType.memberStatusChange, const {'after': 'active'}, EventStatus.applied),
      isNot(contains('paused')),
    );
  });
}
