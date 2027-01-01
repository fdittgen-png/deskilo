// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A pass is not sold to a customer who left the business: the till says so as soon as the customer and the pass are both
// there, whichever came first, asks the server for nothing and offers no payment. Without the pass, or for somebody else,
// the same basket is priced and paid.
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'till_phone_harness.dart';

const _pass = TillKey(id: 'oven', name: 'Ten classes', unit: '', grossMinor: 123456);
const _left = TillCustomer(id: 'm-lea', name: 'Lea Roux', wasMember: (until: null));
const _member = TillCustomer(id: 'm-ada', name: 'Ada Lovelace');

TillSession _session(TillAtPrices till) {
  final s = TillSession(port: till, workspaceId: 'ws-1', passes: () => {_pass.id});
  addTearDown(s.dispose);
  return s;
}

void main() {
  for (final passFirst in const [true, false]) {
    test('said when the ${passFirst ? 'customer' : 'pass'} comes second; goods, or another customer, are sold', () async {
      final s = _session(TillAtPrices());
      await s.add(itemId: 'chair', name: 'Chair', unit: 'piece');
      if (!passFirst) await s.setCustomer(_left);
      expect(s.state.value.problem, isNull, reason: 'goods are sold to them as before');
      await s.add(itemId: _pass.id, name: _pass.name, unit: _pass.unit);
      if (passFirst) await s.setCustomer(_left);
      expect(s.state.value.problem, isA<TillPassHolderLeft>());
      expect(s.state.value.draft, isNull, reason: 'nothing to pay');
      await s.payCash(1000000);
      expect(s.state.value.sold, isNull);

      await s.setCustomer(_member);
      expect(s.state.value.draft, isNotNull, reason: 'a member may have it');
      await s.setCustomer(_left);
      await s.remove(1);
      expect(s.state.value.problem, isNull);
      await s.payCash(s.state.value.draft!.totals.grossMinor);
      expect(s.state.value.sold, isNotNull, reason: 'the same sale without the pass goes through');
    });
  }

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('${locale.languageCode}: the till of a phone says it where the payment stands', (tester) async {
      await openTillOnAPhone(tester, size: const Size(390, 844), locale: locale, passes: const [_pass], customers: const [_left, _member]);
      final l10n = await AppLocalizations.delegate.load(locale);
      await tester.tap(tillPart('till-key-chair'));
      await tillSettle(tester);
      final session = tillSessionOf(tester);
      session.add(itemId: _pass.id, name: _pass.name, unit: _pass.unit).ignore();
      session.setCustomer(_left).ignore();
      await tillSettle(tester);
      expect(find.text(l10n.refusalSessionSaleHolderLeft), findsOneWidget);
      session.remove(1).ignore();
      await tillSettle(tester);
      expect(find.text(l10n.refusalSessionSaleHolderLeft), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
