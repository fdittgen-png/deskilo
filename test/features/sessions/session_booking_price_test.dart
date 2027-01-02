// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price of a class on Classes: with the VAT inside and its rate, "Covered by your pass" when something the person
// holds pays for it, nothing for a free class, no VAT words where the business charges none. A read that fails says so
// and shows no price and no cover, while a place is still booked; read again, the prices are there. The price of one
// business is never shown on the classes of another. A booking refused because nothing pays for it says the price and
// offers to buy the place while the business sells one.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/sessions/presentation/session_booking_screen.dart';
import 'package:deskilo/features/sessions/providers/class_price_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/class_book.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

/// The business the page shows; a test changes it.
class _Business extends Notifier<String> {
  @override
  String build() => 'ws-1';

  void choose(String id) => state = id;
}

final _business = NotifierProvider<_Business, String>(_Business.new);

/// Prices as a test answers them, by business; every question is counted.
class _Prices implements ClassPricePort {
  _Prices(this.answer);

  Future<Map<String, ClassPrice>> Function(String workspaceId) answer;
  int asked = 0;

  @override
  Future<Map<String, ClassPrice>> prices(String workspaceId, {required DateTime from, required DateTime to}) {
    asked++;
    return answer(workspaceId);
  }
}

/// Yoga of tomorrow costs 18.00 with 20 % inside, Pilates is covered, Barre charges VAT at a rate not known, and the
/// Yoga of the day after is free.
Map<String, ClassPrice> _priced({bool vat = true}) => {
  for (final (id, percent, covered) in [('yoga-1', 20, false), ('pilates-1', 20, true), ('barre-2', null, false)])
    'demo-session-$id': ClassPrice(
      sessionId: 'demo-session-$id', priceMinor: 1800, currency: 'EUR', vatCharged: vat, vatPercent: vat ? percent : null,
      covered: covered),
};

/// A book in which nothing the person holds pays for a class, as the server refuses it.
class _NothingPays extends ClassBook {
  _NothingPays() : super(() => kTestNow);

  @override
  Future<SessionBookingAnswer> book(String w, {required String requestId, required String sessionId, required String memberId}) =>
      Future.error(const PostgrestException(message: 'refused', code: DkCode.dko03, details: '{"reason": "nothing_to_take"}'));
}

/// What the business sells for a class; [refused] when the class is not open to buying.
class _Shop extends Fake implements ClassDirectory {
  _Shop({this.refused = false, this.sells = true});

  final bool refused;
  final bool sells;
  final bought = <String>[];

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) async {
    if (refused) throw const PostgrestException(message: 'refused', code: DkCode.dkn01);
    return ClassBuyOffer(seller: 'Studio Lumière', cancelHours: 12, holdMinutes: 30, products: [
      if (sells) const ClassPassOption(id: 'p1', name: 'Un cours', priceMinor: 1800, currency: 'EUR'),
    ]);
  }

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product,
      {required String requestId, PersonalInfo? buyer, bool monthly = false}) async {
    bought.add('$workspace $session $product');
    return const ClassBuyOutcome(booking: SessionBookingState.booked);
  }
}

Future<ProviderContainer> _pump(WidgetTester tester, ClassPricePort prices,
    {Size size = const Size(390, 844), DemoSessionBooking? book, ClassDirectory? shop, Locale? locale}) async {
  final repository = FakeWorkspaceRepository.withWorkspace();
  final workspace = (await repository.fetchMyWorkspaces()).first;
  await pumpApp(
    tester,
    const SessionBookingScreen(),
    size: size,
    locale: locale,
    overrides: [
      ...standardTestOverrides(workspace: repository, sessionBooking: book, classPrices: prices),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
      currentWorkspaceProvider.overrideWith((ref) async => workspace.copyWith(id: ref.watch(_business))),
      if (shop != null) classDirectoryProvider.overrideWith((ref, _) => shop),
    ],
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(SessionBookingScreen)));
}

/// Everything the class [id] says in the list.
String _said(WidgetTester tester, String id) => [
  for (final text in tester.widgetList<Text>(find.descendant(of: _key('demo-session-$id'), matching: find.byType(Text))))
    text.data ?? '',
].join('\n');

/// Shows the day after the one on the page.
Future<void> _nextDay(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Next'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 1400), Size(768, 1024), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: a class says its price with the VAT, or that a pass covers it; a free one nothing',
        (tester) async {
      await _pump(tester, _Prices((_) async => _priced()), size: size);
      expect(_said(tester, 'yoga-1'), contains('€18.00 incl. VAT 20%'));
      expect(_said(tester, 'pilates-1'), contains('Covered by your pass'));
      expect(_said(tester, 'pilates-1'), isNot(contains('€')), reason: 'a covered class costs nothing more');
      if (find.byKey(const ValueKey('demo-session-barre-2')).evaluate().isEmpty) await _nextDay(tester);
      expect(_said(tester, 'barre-2'), contains('€18.00 incl. VAT'));
      expect(_said(tester, 'barre-2'), isNot(contains('%')), reason: 'a rate not known is not invented');
      expect(_said(tester, 'yoga-2'), isNot(anyOf(contains('€'), contains('Covered'), contains('VAT'))));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a business that charges no VAT says no word of it', (tester) async {
    await _pump(tester, _Prices((_) async => _priced(vat: false)));
    expect(_said(tester, 'yoga-1'), contains('€18.00'));
    expect(_said(tester, 'yoga-1'), isNot(contains('VAT')));
  });

  testWidgets('prices that cannot be read are said so, and never shown as covered or as zero; read again they are there',
      (tester) async {
    var fails = true;
    final prices = _Prices((_) => fails ? Future.error(Exception('offline')) : Future.value(_priced()));
    await _pump(tester, prices);
    expect(find.text('The prices of the classes could not be read.'), findsOneWidget);
    expect(find.textContaining('€'), findsNothing);
    expect(find.textContaining('Covered'), findsNothing);
    expect(_key('session-book-demo-session-yoga-1'), findsOneWidget, reason: 'a place is still booked');
    fails = false;
    await _tap(tester, 'class-prices-retry');
    expect(find.text('The prices of the classes could not be read.'), findsNothing);
    expect(_said(tester, 'yoga-1'), contains('€18.00 incl. VAT 20%'));

    // a later read that fails takes the earlier answer away: what a pass covers may have changed since
    fails = true;
    ProviderScope.containerOf(tester.element(find.byType(SessionBookingScreen))).invalidate(classPricesProvider);
    await tester.pumpAndSettle();
    expect(find.text('The prices of the classes could not be read.'), findsOneWidget);
    expect(find.textContaining('Covered'), findsNothing);
  });

  testWidgets('after a change of business the prices wait for that business\'s own answer', (tester) async {
    final other = Completer<Map<String, ClassPrice>>();
    final container = await _pump(tester, _Prices((ws) => ws == 'ws-1' ? Future.value(_priced()) : other.future));
    expect(_said(tester, 'yoga-1'), contains('€18.00'));
    container.read(_business.notifier).choose('ws-2');
    await tester.pumpAndSettle();
    expect(_key('demo-session-yoga-1'), findsOneWidget, reason: 'the classes of the new business are listed');
    expect(find.textContaining('€'), findsNothing);
    expect(find.textContaining('Covered'), findsNothing);
    other.complete(const {});
    await tester.pumpAndSettle();
    expect(find.textContaining('€'), findsNothing);
  });

  testWidgets('a booking nothing pays for says the price and buys the place', (tester) async {
    final shop = _Shop();
    final prices = _Prices((_) async => _priced());
    await _pump(tester, prices, book: _NothingPays(), shop: shop);
    await _tap(tester, 'session-book-demo-session-yoga-1');
    expect(find.textContaining('This class costs €18.00 incl. VAT 20%.'), findsOneWidget);
    await tester.tap(find.text('Buy this place'));
    await tester.pumpAndSettle();
    expect(_key('class-buy'), findsOneWidget);
    final asked = prices.asked;
    await _tap(tester, 'class-buy-confirm');
    expect(shop.bought, ['ws-1 demo-session-yoga-1 p1']);
    expect(find.text('Your place is booked.'), findsOneWidget);
    expect(prices.asked, greaterThan(asked), reason: 'the pass bought may cover other classes now');
  });

  for (final (why, shop) in [('the class is not open to buying', _Shop(refused: true)), ('nothing is on sale', _Shop(sells: false))]) {
    testWidgets('a booking nothing pays for says only the price when $why', (tester) async {
      await _pump(tester, _Prices((_) async => _priced()), book: _NothingPays(), shop: shop);
      await _tap(tester, 'session-book-demo-session-yoga-1');
      expect(find.textContaining('This class costs €18.00 incl. VAT 20%.'), findsOneWidget);
      expect(find.text('Buy this place'), findsNothing);
    });
  }

  testWidgets('a refusal whose price was not read says no price', (tester) async {
    await _pump(tester, _Prices((_) => Future.error(Exception('offline'))), book: _NothingPays(), shop: _Shop(sells: false));
    await _tap(tester, 'session-book-demo-session-yoga-1');
    expect(find.textContaining('This class costs'), findsNothing);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  test('a row without its price or its currency is refused, never read as zero', () {
    expect(() => ClassPrice.fromRow(const {'session_id': 's', 'currency': 'EUR'}), throwsA(anything));
    expect(() => ClassPrice.fromRow(const {'session_id': 's', 'price_minor': 1800}), throwsA(anything));
    final read = ClassPrice.fromRow(const {
      'session_id': 's', 'price_minor': 1800, 'currency': 'EUR', 'vat_charged': true, 'vat_percent': 5.5, 'covered': true});
    expect((read.priceMinor, read.currency, read.vatCharged, read.vatPercent, read.covered), (1800, 'EUR', true, 5.5, true));
  });
}
