// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3855 / #4690: the feed's lines of a party (and, step 3, a teacher's or supplier's link asked of this business). A supplier linked to a member (or unlinked) names who did it, is read
// with managePurchases and opens the suppliers. A member who left names the roles that stay without them: the teacher
// with their future classes, the supplier records by count only (their names are for those who manage purchases);
// it is read with manageMembers and opens the teachers first.
import 'package:deskilo/core/demo/data/event_visibility.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/events/presentation/event_labels.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

WorkspaceEvent _event(String type, Map<String, Object?> payload) =>
    WorkspaceEvent(
      id: 'e-$type',
      workspaceId: 'ws-7',
      type: EventType.fromDb(type),
      action: EventAction.modified,
      actorMemberId: 'm-1',
      subjectMemberId: 'm-1',
      payload: payload,
      status: EventStatus.applied,
      createdAt: DateTime.utc(2026, 12),
    );

String _line(AppLocalizations l10n, WorkspaceEvent event) => eventLine(
  l10n,
  event,
  const {'m-1': 'Tom'},
  const {},
  MoneyFormat('EUR', locale: null),
);

void main() {
  for (final language in const ['en', 'fr', 'de', 'es', 'it']) {
    test('$language: the link and the roles left are said in words', () {
      final l10n = lookupAppLocalizations(Locale(language));
      expect(
        _line(
          l10n,
          _event('supplier_party_link', {'supplier': 's-1', 'linked': true}),
        ),
        l10n.eventSupplierPartyLinked('Tom'),
      );
      expect(
        _line(
          l10n,
          _event('supplier_party_link', {'supplier': 's-1', 'linked': false}),
        ),
        l10n.eventSupplierPartyUnlinked('Tom'),
      );
      final left = _line(
        l10n,
        _event('member_roles_left', {
          'teachers': [
            {'practitioner': 'p-1', 'name': 'Tom', 'future': 6},
          ],
          'suppliers': 1,
        }),
      );
      expect(
        left,
        l10n.eventMemberRolesLeft(
          'Tom',
          '${l10n.eventRoleTeacher('Tom', 6)}; ${l10n.eventRoleSupplier(1)}',
        ),
      );
      expect(
        eventTypeLabel(l10n, EventType.memberRolesLeft),
        l10n.eventTypeMemberRolesLeft,
      );
      // #4690 step 3 -- a teacher's or supplier's link asked of this business, then answered
      expect(_line(l10n, _event('party_link_requested', {'link': 'l-1'})), l10n.eventPartyLinkRequested);
      expect(
        _line(l10n, _event('party_link_requested', {'link': 'l-1', 'ended': 'confirmed'})),
        '${l10n.eventPartyLinkRequested} · ${l10n.eventBillingPartyLinkEnded}',
      );
      expect(eventTypeLabel(l10n, EventType.partyLinkRequested), l10n.eventTypePartyLinkRequested);
    });
  }

  test('the wire words are read, each by its own right, each opening where its roles are', () {
    final link = _event('supplier_party_link', {
      'supplier': 's-1',
      'linked': true,
    });
    expect(link.type, EventType.supplierPartyLink);
    expect(eventTypeViewPermissions('supplier_party_link'), {
      WorkspacePermission.managePurchases,
    });
    expect(eventDestination(link), '/money/suppliers');
    final teacherLeft = _event('member_roles_left', {
      'teachers': [
        {'practitioner': 'p-1', 'name': 'Tom', 'future': 0},
      ],
      'suppliers': 0,
    });
    expect(teacherLeft.type, EventType.memberRolesLeft);
    expect(eventTypeViewPermissions('member_roles_left'), {
      WorkspacePermission.manageMembers,
    });
    expect(eventDestination(teacherLeft), '/sessions/practitioners');
    expect(
      eventDestination(
        _event('member_roles_left', {'teachers': const [], 'suppliers': 1}),
      ),
      '/money/suppliers',
    );
    final asked = _event('party_link_requested', {'link': 'l-1'});
    expect(asked.type, EventType.partyLinkRequested);
    expect(eventTypeViewPermissions('party_link_requested'), {WorkspacePermission.manageMembers});
    expect(eventDestination(asked), '/settings/customer-links');
  });
}
