// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Buying a place in a class from the class directory. A priced class offers "Buy for this class" beside Book, a free
// one does not. The purchase shows the seller, the pass, its total, the free cancellation and the hold time; bought, the
// place is held and the dialog shows the invoice, the total and the time left, with Pay and Release. A held place is
// shown as awaiting payment after the page is read again, and its purchase resumes from the server. A refused purchase
// says why and stays open, and the next try is a new request that can succeed. A class the person's pass pays for is
// booked from the dialog and confirmed as any booking. The seller, the total and the time left are each read by a
// screen reader, and the purchase is made from the keyboard.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/late_deposits.dart';
import 'package:deskilo/features/sessions/presentation/class_buy_dialog.dart';
import 'package:deskilo/features/sessions/presentation/class_directory_panel.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

final _now = DateTime.utc(2026, 12, 10, 9);

/// A directory selling one pass: each read answers the page as the purchase left it; each purchase answers the next
/// of [answers] (an [Exception] is thrown). Records what it was asked.
class _Shop implements ClassDirectory {
  _Shop({this.answers = const [], this.covered = false, this.offerFails = false});

  final List<Object> answers;
  final bool covered;
  final bool offerFails;
  final calls = <String>[];
  final requests = <String>[];
  SessionBookingState state = SessionBookingState.unknown;
  ClassPurchase? pending;

  @override
  Future<ClassFeed> read(int offset, {String? booking}) async =>
      ClassFeed(items: [_pilates(state), _yoga()]);

  @override
  Future<void> publish(String workspace, String kind, String? id, String value) async {}

  @override
  Future<void> reserve(String workspace, String id, String? cancel) async => calls.add('reserve $id');

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) async {
    calls.add('offer $session');
    if (offerFails) throw Exception('offline');
    return ClassBuyOffer(
      seller: 'Studio Lumière',
      cancelHours: 12,
      holdMinutes: 30,
      covered: covered,
      products: const [ClassPassOption(id: 'p5', name: 'Cinq cours', priceMinor: 6000, currency: 'EUR')],
      pending: pending,
      late: [
        ClassPurchase(id: 'old', state: ClassPurchaseState.lapsed, holdUntil: _now, totalMinor: 6000, currency: 'EUR',
            lateMinor: 6000, lateState: LateDepositState.keptAsCredit),
      ],
    );
  }

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product, {required String requestId}) async {
    calls.add('buy $session $product');
    requests.add(requestId);
    final next = answers.removeAt(0);
    if (next is Exception) throw next;
    final outcome = next as ClassBuyOutcome;
    state = outcome.booking;
    pending = outcome.purchase;
    return outcome;
  }

  @override
  Future<ClassPurchase> release(String workspace, String purchase) async {
    calls.add('release $purchase');
    state = SessionBookingState.unknown;
    pending = null;
    return ClassPurchase(id: purchase, state: ClassPurchaseState.lapsed, holdUntil: _now, totalMinor: 6000, currency: 'EUR');
  }
}

ClassListing _pilates(SessionBookingState state) => ClassListing(
  id: 'c1',
  workspace: 'ws-1',
  service: 'Pilates',
  name: 'Studio Lumière',
  start: DateTime.utc(2026, 12, 14, 9),
  end: DateTime.utc(2026, 12, 14, 10),
  capacity: 6,
  left: 2,
  price: 1500,
  currency: 'EUR',
  state: state,
  booking: state == SessionBookingState.unknown ? null : 'b1',
);

ClassListing _yoga() => ClassListing(
  id: 'c2',
  workspace: 'ws-1',
  service: 'Yoga',
  name: 'Studio Lumière',
  start: DateTime.utc(2026, 12, 14, 18),
  end: DateTime.utc(2026, 12, 14, 19),
  capacity: 6,
  left: 3,
);

/// The place held for 25 minutes from [_now], its invoice to pay.
ClassBuyOutcome _held() => ClassBuyOutcome(
  booking: SessionBookingState.held,
  purchase: ClassPurchase(id: 'pp1', state: ClassPurchaseState.held, holdUntil: _now.add(const Duration(minutes: 25)),
      totalMinor: 6000, currency: 'EUR', invoiceId: 'inv1', number: 'F-2026-0042', product: 'Cinq cours'),
);

Future<void> _open(WidgetTester tester, _Shop shop) async {
  await pumpApp(
    tester,
    const Scaffold(body: ClassDirectoryButton()),
    overrides: [
      ...formatPinOverrides(),
      classDirectoryProvider.overrideWith((ref, _) => shop),
      clockProvider.overrideWithValue(FixedClock(_now)),
    ],
    size: const Size(1200, 900),
  );
  await tester.tap(_key('discover-classes'));
  await _frames(tester);
}

/// Lets the task or the dialog open and the read answer, without waiting for every animation to end.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('a priced class offers Buy beside Book; the purchase holds the place and shows what to pay', (tester) async {
    final shop = _Shop(answers: [_held()]);
    await _open(tester, shop);

    expect(_key('class-buy-c1'), findsOneWidget);
    expect(_key('class-buy-c2'), findsNothing, reason: 'a free class books directly and sells nothing');

    await tester.tap(_key('class-buy-c1'));
    await _frames(tester);
    expect(find.byType(ClassBuyDialog), findsOneWidget);
    expect(find.text('Seller: Studio Lumière'), findsOneWidget);
    expect(find.textContaining('Cinq cours'), findsOneWidget);
    expect(find.textContaining('Free cancellation until 12 hours'), findsOneWidget);
    expect(find.textContaining('held for 30 minutes'), findsOneWidget);
    expect(_key('class-buy-late-old'), findsOneWidget, reason: 'money that arrived after an earlier hold is told');

    await tester.tap(_key('class-buy-confirm'));
    await _frames(tester);

    expect(shop.calls, ['offer c1', 'buy c1 p5']);
    expect(find.text('Invoice F-2026-0042'), findsOneWidget);
    expect(find.textContaining('25 minutes left'), findsOneWidget);
    expect(_key('class-buy-pay'), findsOneWidget);

    await tester.tap(_key('class-buy-pay'));
    await _frames(tester);

    expect(find.byType(ClassBuyDialog), findsNothing);
    expect(find.text('Awaiting payment'), findsOneWidget, reason: 'the page read again shows the held place');
    expect(_key('class-buy-resume-c1'), findsOneWidget);
  });

  testWidgets('a held place resumes from the server after a reload and can be released', (tester) async {
    final shop = _Shop()
      ..state = SessionBookingState.held
      ..pending = _held().purchase;
    await _open(tester, shop);

    await tester.tap(_key('class-buy-resume-c1'));
    await _frames(tester);
    expect(find.textContaining('25 minutes left'), findsOneWidget, reason: 'the pending purchase is the server\'s');

    await tester.tap(_key('class-buy-release'));
    await _frames(tester);

    expect(shop.calls, ['offer c1', 'release pp1']);
    expect(find.byType(ClassBuyDialog), findsNothing);
    expect(find.text('The place was released and its invoice credited.'), findsOneWidget);
    expect(_key('class-buy-c1'), findsOneWidget, reason: 'the place is free to buy again');
  });

  testWidgets('a refused purchase says why and stays open; the next try is a new request and holds the place',
      (tester) async {
    final shop = _Shop(answers: [
      const PostgrestException(message: 'refused', code: DkCode.dko08, details: '{"reason": "full"}'),
      _held(),
    ]);
    await _open(tester, shop);
    await tester.tap(_key('class-buy-c1'));
    await _frames(tester);

    await tester.tap(_key('class-buy-confirm'));
    await _frames(tester);
    expect(_key('class-buy-problem'), findsOneWidget);
    expect(find.byType(ClassBuyDialog), findsOneWidget);

    await tester.tap(_key('class-buy-confirm'));
    await _frames(tester);
    expect(_key('class-buy-problem'), findsNothing);
    expect(_key('class-buy-pay'), findsOneWidget);
    expect(shop.requests.toSet(), hasLength(2), reason: 'a refused request is not sent again under the same id');
  });

  testWidgets('an offer that cannot be read says so, and the dialog closes', (tester) async {
    await _open(tester, _Shop(offerFails: true));
    await tester.tap(_key('class-buy-c1'));
    await _frames(tester);

    expect(_key('class-buy-problem'), findsOneWidget);
    expect(_key('class-buy-confirm'), findsNothing);
    await tester.tap(_key('class-buy-close'));
    await _frames(tester);
    expect(find.byType(ClassBuyDialog), findsNothing);
  });

  testWidgets('a class the person\'s pass pays for is booked from the dialog, with no purchase, and confirmed',
      (tester) async {
    final shop = _Shop(covered: true, answers: [const ClassBuyOutcome(booking: SessionBookingState.booked)]);
    await _open(tester, shop);
    await tester.tap(_key('class-buy-c1'));
    await _frames(tester);

    expect(_key('class-buy-covered'), findsOneWidget);
    await tester.tap(_key('class-buy-book'));
    await _frames(tester);

    expect(shop.calls, ['offer c1', 'buy c1 null']);
    expect(_key('class-booked'), findsOneWidget);
  });

  testWidgets('the seller, the total and the time left are read by a screen reader; the purchase is made from the '
      'keyboard', (tester) async {
    final semantics = tester.ensureSemantics();
    final shop = _Shop(answers: [_held()]);
    await _open(tester, shop);
    await tester.tap(_key('class-buy-c1'));
    await _frames(tester);

    expect(find.bySemanticsLabel(RegExp('Seller: Studio Lumière')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Total: ')), findsOneWidget);

    // Tab moves through the dialog's controls until the purchase is focused; Enter makes it
    var focused = false;
    for (var i = 0; i < 12 && !focused; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      focused = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<FilledButton>()?.key ==
          const ValueKey('class-buy-confirm');
    }
    expect(focused, isTrue, reason: 'the purchase is reached from the keyboard');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await _frames(tester);

    expect(shop.calls.last, 'buy c1 p5');
    expect(find.bySemanticsLabel(RegExp('25 minutes left')), findsOneWidget);
    semantics.dispose();
  });
}
