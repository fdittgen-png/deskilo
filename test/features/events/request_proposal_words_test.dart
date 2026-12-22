// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a waiting request would change, as one sentence in the five languages, and what the server's answer about who
// decides says once read. A kind of request whose own line says all of it gets no second sentence.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/request_waits_from_json.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/request_proposal_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// A waiting request of the kind [type] with [payload].
WorkspaceEvent _event(EventType type, Map<String, dynamic> payload) => WorkspaceEvent(
  id: 'e-1',
  workspaceId: 'ws-1',
  type: type,
  action: EventAction.submitted,
  actorMemberId: 'm-1',
  subjectMemberId: 'm-2',
  payload: payload,
  status: EventStatus.pending,
  createdAt: DateTime.utc(2026, 12, 22),
);

/// The sentence of [event] in [language]; every kind of space is a plain one.
String? _said(WorkspaceEvent event, String language) => requestProposalText(
  lookupAppLocalizations(Locale(language)),
  event,
  MoneyFormat('EUR', locale: language),
  AppFormat(locale: language, currencyCode: 'EUR'),
)?.replaceAll(RegExp(r'\s'), ' ');

void main() {
  setUpAll(initializeDateFormatting);

  final deal = _event(EventType.priceNegotiation, {
    'fee_cents': 18000,
    'valid_from': '2027-01-01',
    'default': {'fee_cents': 22000},
  });

  for (final (language, words) in const [
    ('en', ['180.00', ' instead of ', '220.00', ' a month, from ', '2027']),
    ('fr', ['180,00', ' au lieu de ', '220,00', ' par mois, à partir du ', '2027']),
    ('de', ['180,00', ' statt ', '220,00', ' im Monat, ab ', '2027']),
    ('es', ['180,00', ' en lugar de ', '220,00', ' al mes, desde el ', '2027']),
    ('it', ['180,00', ' invece di ', '220,00', ' al mese, dal ', '2027']),
  ]) {
    test('$language: the new price, the old one and the first day', () {
      expect(_said(deal, language), stringContainsInOrder(words));
    });
  }

  test('a share names no old one when nothing changes, and no day when it starts with the decision', () {
    expect(_said(_event(EventType.subscriptionChange, {'before': 100, 'after': 60}), 'en'), contains('60%'));
    final same = _said(_event(EventType.subscriptionChange, {'before': 60, 'after': 60}), 'en');
    expect(same, isNot(contains('instead of')));
    expect(same, isNot(contains('from')));
  });

  test('nothing for a kind of request whose own line says all of it, nor for one without figures', () {
    expect(_said(_event(EventType.quota, {'half_days': 2}), 'en'), isNull);
    expect(_said(_event(EventType.priceNegotiation, const {}), 'en'), isNull);
  });

  test('the answer about who decides: names, alone, short, and who else decides the bills', () {
    final read = DecisionOverview.fromJson({
      'requests': [
        {'event_id': 'a', 'who': ['Ana'], 'more': 2, 'can_withdraw': true, 'required': 1, 'able': 3},
        {'event_id': 'b', 'who': <String>[], 'more': 0, 'alone': true},
        {'event_id': 'c', 'who': <String>[], 'more': 0, 'short': true, 'required': 2, 'able': 1},
      ],
      'bills': {'who': ['Ana'], 'more': 0},
    });
    final a = read.requests['a']!;
    expect(a.waits.who, ['Ana']);
    expect((a.waits.more, a.canWithdraw, a.alone, a.short), (2, true, false, false));
    expect(read.alone, {'b'});
    expect((read.requests['c']!.short, read.requests['c']!.required, read.requests['c']!.able), (true, 2, 1));
    expect(read.bills!.who, ['Ana']);
    expect(DecisionOverview.fromJson({'requests': <Object>[]}).bills, isNull);
  });
}
