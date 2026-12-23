// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The passes a person bought online: until when a notice can be sent, the confirmation naming what is cancelled, and the
// acknowledgement with what was credited and what is open. A dropped answer is sent again as the same request.
import 'dart:async' show TimeoutException;

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/providers/withdrawal_providers.dart';
import 'package:deskilo/features/sessions/domain/class_purchase.dart';
import 'package:deskilo/features/sessions/presentation/bought_passes_card.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

BoughtPass _pass({WithdrawalTerms? terms, bool canSend = true}) => BoughtPass(
  purchaseId: 'p-1', workspace: 'ws-1', seller: 'Studio Place', pass: 'Cinq cours', number: 'F-7',
  terms: terms ?? WithdrawalTerms(WithdrawalTermsState.open, until: DateTime(2027, 1, 5)), canSend: canSend, upcoming: 2);

class _Port implements WithdrawalPort {
  _Port(this.pass, {this.fails = 0});

  /// What the next requests throw, first to last, before [fails] counts.
  final List<Exception> throws = [];

  final BoughtPass pass;
  int fails;
  final List<(String, String)> requests = [];

  @override
  Future<List<BoughtPass>> passes(String? workspace) async => [pass];

  @override
  Future<WithdrawalNotice> send(String workspace,
      {required String requestId, required String purchase, String statement = ''}) async {
    requests.add((requestId, statement));
    if (throws.isNotEmpty) throw throws.removeAt(0);
    if (fails-- > 0) throw StateError('the answer was lost');
    return WithdrawalNotice(
      id: 'n-1', invoiceId: 'i-1', pass: 'Cinq cours', number: 'F-7', memberName: 'Clara Dubois',
      receivedAt: DateTime.utc(2026, 12, 22, 9), state: WithdrawalState.refundOpen, statement: statement, givenBack: 2,
      creditNumber: 'A-1', creditMinor: 6000, currency: 'EUR');
  }

  @override
  Future<List<WithdrawalNotice>> notices(String workspace) async => const [];

  @override
  Future<void> settle(String workspace, {required String notice, required WithdrawalAction action, String note = ''}) async {}
}

Future<void> _pump(WidgetTester tester, _Port port) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [withdrawalPortProvider.overrideWith((ref, workspace) => port)],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: BoughtPassesCard(workspace: null))),
    ),
  ));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets('a notice is confirmed, sent again as the same request, and acknowledged', (tester) async {
    final port = _Port(_pass(), fails: 1);
    await _pump(tester, port);
    expect(find.textContaining('A withdrawal notice can be sent here until'), findsOneWidget);
    await tester.tap(_key('bought-pass-withdraw-p-1'));
    await tester.pumpAndSettle();
    expect(find.byType(WithdrawDialog), findsOneWidget);
    expect(find.text('2 booked classes that this pass pays for are cancelled.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'I moved away');
    await tester.tap(_key('withdraw-send'));
    await tester.pumpAndSettle();
    expect(_key('withdraw-problem'), findsOneWidget);
    await tester.tap(_key('withdraw-send'));
    await tester.pumpAndSettle();
    expect(port.requests.map((r) => r.$1).toSet(), hasLength(1));
    expect(port.requests.last.$2, 'I moved away');
    expect(find.text('Notice received'), findsOneWidget);
    expect(find.textContaining('credit note A-1'), findsOneWidget);
    expect(find.text('Still open: the business settles the credited money.'), findsOneWidget);
  });

  testWidgets('a notice stopped after a lost answer may still be there', (tester) async {
    final port = _Port(_pass())
      ..throws.addAll([TimeoutException('no answer'), const PostgrestException(message: 'stopped', code: PgCode.queryCanceled)]);
    await _pump(tester, port);
    await tester.tap(_key('bought-pass-withdraw-p-1'));
    await tester.pump(const Duration(seconds: 1));
    for (var i = 0; i < 2; i++) {
      await tester.tap(_key('withdraw-send'));
      await tester.pump(const Duration(seconds: 1));
    }
    expect(port.requests.map((r) => r.$1).toSet(), hasLength(1));
    expect(find.textContaining('We do not know whether it was saved'), findsOneWidget);
    expect(find.textContaining('Nothing was saved'), findsNothing);
  });

  testWidgets('without a recorded period the confirmation says who decides', (tester) async {
    await _pump(tester, _Port(_pass(terms: const WithdrawalTerms(WithdrawalTermsState.none))));
    expect(find.textContaining('No withdrawal period is recorded here'), findsOneWidget);
    await tester.tap(_key('bought-pass-withdraw-p-1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('decides. Until then your pass stays as it is'), findsOneWidget);
  });

  testWidgets('after the last day no notice is offered', (tester) async {
    await _pump(tester, _Port(_pass(canSend: false)));
    expect(find.textContaining('could be sent here until'), findsOneWidget);
    expect(_key('bought-pass-withdraw-p-1'), findsNothing);
  });

  test('the offer names what applies to each pass, and an older server names nothing', () {
    final offer = classBuyOfferFromJson({
      'products': [
        {'id': 'a', 'withdrawal': {'state': 'open', 'days': 14, 'until': '2027-01-05'}},
        {'id': 'b', 'withdrawal': {'state': 'excepted'}},
        {'id': 'c', 'withdrawal': {'state': 'none'}},
        {'id': 'd'},
      ],
    });
    expect([for (final p in offer.products) p.withdrawal.state], [
      WithdrawalTermsState.open, WithdrawalTermsState.excepted, WithdrawalTermsState.none, WithdrawalTermsState.unknown]);
    expect(offer.products.first.withdrawal.until, DateTime(2027, 1, 5));
  });
}
