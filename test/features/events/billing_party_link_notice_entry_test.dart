// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168: the notice that a business that bills this one asks to confirm its
// customer is this business, in every language: it names nobody (who asks is
// read on the links screen, by an admin); once answered it says so. Filed
// under money, read with manageMembers, it opens the links screen.
import 'package:deskilo/core/demo/data/event_visibility.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/notification_feed.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/events/presentation/event_labels.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

WorkspaceEvent _notice({String? ended}) => WorkspaceEvent(
  id: 'notice-$ended',
  workspaceId: 'ws-7',
  type: EventType.fromDb('billing_party_link_requested'),
  action: EventAction.created,
  actorMemberId: 'owner',
  subjectMemberId: 'owner',
  payload: {'link': 'link-1', 'ended': ?ended},
  status: EventStatus.applied,
  createdAt: DateTime.utc(2026, 11),
);

String _line(AppLocalizations l10n, WorkspaceEvent event) => eventLine(
  l10n,
  event,
  const {'owner': 'Ada'},
  const {},
  MoneyFormat('EUR', locale: null),
);

void main() {
  for (final language in const ['en', 'fr', 'de', 'es', 'it']) {
    test('$language: the notice names nobody, and says when it is answered', () {
      final l10n = lookupAppLocalizations(Locale(language));
      final open = _line(l10n, _notice());
      expect(open, l10n.eventBillingPartyLinkRequested);
      expect(
        _line(l10n, _notice(ended: 'confirmed')),
        '$open · ${l10n.eventBillingPartyLinkEnded}',
      );
      expect(open, isNot(contains('Ada')), reason: 'the owner is told, not named');
      expect(
        eventTypeLabel(l10n, EventType.billingPartyLinkRequested),
        l10n.eventTypeBillingPartyLinkRequested,
      );
    });
  }

  test('the wire word is read, filed under money, read with manageMembers, '
      'and opens the links asked of this business', () {
    final notice = _notice();
    expect(notice.type, EventType.billingPartyLinkRequested);
    expect(categoryOfEvent(notice), NotificationCategory.money);
    expect(eventTypeViewPermissions('billing_party_link_requested'), {
      WorkspacePermission.manageMembers,
    });
    expect(eventDestination(notice), '/settings/customer-links');
  });
}
