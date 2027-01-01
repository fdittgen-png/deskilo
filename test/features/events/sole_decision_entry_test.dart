// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The activity log's entry of a decision somebody took on what is their own as the only person who could: it says who,
// what, how much and on which document in five languages, a document in another currency keeps its own, a step this app
// does not know yet still reads, and the entry opens the document.
import 'package:deskilo/core/codes/sole_decision_kind.dart';
import 'package:deskilo/core/demo/data/event_visibility.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/events/presentation/event_labels.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/dictionary_labels.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

WorkspaceEvent _decided({String what = 'bill_approved', String currency = 'EUR', String purchase = 'p 1'}) =>
    WorkspaceEvent(
      id: 'e-1',
      workspaceId: 'ws-7',
      type: EventType.fromDb('sole_decision'),
      action: EventAction.created,
      actorMemberId: 'm-1',
      subjectMemberId: 'm-1',
      payload: {
        'what': what,
        'amount_cents': 12050,
        'currency': currency,
        'purchase_id': purchase,
        'reference': 'NC-118',
      },
      status: EventStatus.applied,
      createdAt: DateTime.utc(2026, 12),
    );

void main() {
  for (final language in const ['en', 'fr', 'de', 'es', 'it']) {
    test('$language: who, what, how much and which document', () {
      final l10n = lookupAppLocalizations(Locale(language));
      final euros = MoneyFormat('EUR', locale: l10n.localeName);
      String line(WorkspaceEvent e) => eventLine(l10n, e, const {'m-1': 'Tom'}, const {}, euros);
      for (final kind in SoleDecisionKind.values) {
        expect(
          line(_decided(what: kind.wire)),
          '${l10n.eventSoleDecision('Tom', l10n.soleDecisionLabel(kind.name), euros.formatMinor(12050))} · NC-118',
        );
        expect(l10n.soleDecisionLabel(kind.name), isNot(l10n.soleDecisionWhat('other')), reason: '$kind has words of its own');
      }
      expect(line(_decided(what: 'of_a_later_version')), contains(l10n.soleDecisionWhat('other')));
      expect(
        line(_decided(currency: 'CHF')),
        contains(moneyFormat('CHF', locale: l10n.localeName).formatMinor(12050)),
      );
      expect(eventTypeLabel(l10n, EventType.soleDecision), l10n.eventTypeSoleDecision);
    });

    test('$language: a request of one\'s own is named by its kind, and by its amount only when the entry tells it', () {
      final l10n = lookupAppLocalizations(Locale(language));
      final euros = MoneyFormat('EUR', locale: l10n.localeName);
      WorkspaceEvent about(String type, {int? cents}) => _decided().copyWith(
        payload: {'what': 'request_accepted', 'event_id': 'e-9', 'event_type': type, 'amount_cents': ?cents, 'currency': 'EUR'},
      );
      String line(WorkspaceEvent e) => eventLine(l10n, e, const {'m-1': 'Tom'}, const {}, euros);
      final what = l10n.soleDecisionWhat('requestAccepted');
      expect(what, isNot(l10n.soleDecisionWhat('other')));
      expect(
        line(about('price_negotiation')),
        '${l10n.eventSoleDecisionPlain('Tom', what)} · ${eventTypeLabel(l10n, EventType.priceNegotiation)}',
      );
      expect(
        line(about('expense', cents: 4200)),
        '${l10n.eventSoleDecision('Tom', what, euros.formatMinor(4200))} · ${eventTypeLabel(l10n, EventType.expense)}',
      );
    });
  }

  test('it is read by whoever reads the money or approves, and opens the document', () {
    expect(_decided().type, EventType.soleDecision);
    expect(eventTypeViewPermissions('sole_decision'), {
      WorkspacePermission.viewFinances,
      WorkspacePermission.approveExpenses,
    });
    expect(eventDestination(_decided()), '/money/purchases/doc/p%201');
  });
}
