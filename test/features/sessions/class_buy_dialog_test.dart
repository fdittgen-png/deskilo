// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A purchase whose answer was lost may have been made. The dialog says so and
// sends the same request again, so a class is never bought twice; only a
// refusal, which made nothing, is followed by a new request.
import 'dart:async';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/sessions/presentation/class_buy_dialog.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/pump_app.dart';

final _now = DateTime.utc(2026, 12, 10, 9);

ClassPassOption _pass(String id) => ClassPassOption(id: id, name: 'Pass $id', priceMinor: 6000, currency: 'EUR');

/// Sells two passes; each purchase throws the next of [failures], then holds the place.
class _Shop implements ClassDirectory {
  _Shop(this.failures);

  final List<Exception> failures;

  /// The request id and the pass of every purchase asked for.
  final asked = <({String request, String? pass})>[];

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) async =>
      ClassBuyOffer(seller: 'Studio', cancelHours: 12, holdMinutes: 30, products: [_pass('p1'), _pass('p2')]);

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product,
      {required String requestId, PersonalInfo? buyer}) async {
    asked.add((request: requestId, pass: product));
    if (failures.isNotEmpty) throw failures.removeAt(0);
    return ClassBuyOutcome(
      booking: SessionBookingState.held,
      purchase: ClassPurchase(id: 'pp1', state: ClassPurchaseState.held, holdUntil: _now.add(const Duration(minutes: 25)),
          totalMinor: 6000, currency: 'EUR', invoiceId: 'inv1', number: 'F-1', product: 'Pass p1'),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The dialog over [shop], its offer read.
Future<void> _open(WidgetTester tester, _Shop shop) async {
  await pumpApp(
    tester,
    Scaffold(
      body: ClassBuyDialog(
        directory: shop,
        row: ClassListing(id: 'c1', workspace: 'ws-1', service: 'Pilates', name: 'Studio', start: _now, end: _now, capacity: 6, left: 2),
        format: const AppFormat(locale: 'en', currencyCode: 'EUR'),
        now: () => _now,
        onPay: (_) {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Presses Buy and waits for the answer.
Future<void> _buy(WidgetTester tester) async {
  await tester.tap(_key('class-buy-confirm'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('bought again after a timeout, it is the same request', (tester) async {
    final shop = _Shop([TimeoutException('no answer')]);
    await _open(tester, shop);
    await _buy(tester);
    expect(find.textContaining('nothing is booked twice'), findsOneWidget);
    expect(tester.widget<ChoiceChip>(_key('class-buy-pass-p2')).onSelected, isNull,
        reason: 'another pass would be another purchase beside one that may be made');

    await _buy(tester);
    expect(shop.asked, hasLength(2));
    expect(shop.asked.toSet(), hasLength(1), reason: 'the server answers the same request with the purchase it made');
    expect(_key('class-buy-time-left'), findsOneWidget);
    expect(_key('class-buy-problem'), findsNothing);
  });

  testWidgets('a server that stopped the second attempt says nothing of the first: the request stays', (tester) async {
    final shop = _Shop([
      TimeoutException('no answer'),
      const PostgrestException(message: 'canceling statement due to statement timeout', code: '57014'),
    ]);
    await _open(tester, shop);
    await _buy(tester);
    await _buy(tester);
    expect(find.textContaining('nothing is booked twice'), findsOneWidget);
    await _buy(tester);
    expect(shop.asked, hasLength(3));
    expect(shop.asked.toSet(), hasLength(1));
  });

  testWidgets('after a refusal the next purchase is a new request, and another pass can be chosen', (tester) async {
    final shop = _Shop([const PostgrestException(message: 'full', code: PgCode.raiseException)]);
    await _open(tester, shop);
    await _buy(tester);
    expect(_key('class-buy-problem'), findsOneWidget);
    await tester.tap(_key('class-buy-pass-p2'));
    await tester.pumpAndSettle();
    await _buy(tester);
    expect(shop.asked.map((a) => a.pass), ['p1', 'p2']);
    expect(shop.asked.map((a) => a.request).toSet(), hasLength(2));
  });
}
