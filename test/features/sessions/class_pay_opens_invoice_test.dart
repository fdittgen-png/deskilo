// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class whose place is held until it is paid: Pay leads to the person's finances of that business and opens the invoice
// of the purchase, from a booking the business's page refused and from the classes of every business in Me. The invoice
// carries the id of its server in front of the id of the business, as the pages read it.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/presentation/screens/my_finances_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/finance_invoice_peek.dart';
import 'package:deskilo/features/money/providers/finance_overview_provider.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/sessions/presentation/class_directory_panel.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/class_book.dart';
import '../../helpers/mock_providers.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

/// A book in which nothing the person holds pays for a class, as the server refuses it.
class _NothingPays extends ClassBook {
  _NothingPays() : super(() => kTestNow);

  @override
  Future<SessionBookingAnswer> book(String w, {required String requestId, required String sessionId, required String memberId}) =>
      Future.error(const PostgrestException(message: 'refused', code: DkCode.dko03, details: '{"reason": "nothing_to_take"}'));
}

/// A business that sells one pass and holds the place until its invoice i-1 is paid.
class _Shop extends Fake implements ClassDirectory {
  @override
  Future<ClassFeed> read(int offset, {String? booking}) async => ClassFeed(items: [
    ClassListing(
      id: 'c1', workspace: 'ws-1', service: 'Pilates', name: 'Studio', start: kTestNow.add(const Duration(days: 1)),
      end: kTestNow.add(const Duration(days: 1, hours: 1)), capacity: 6, left: 2, price: 1800, currency: 'EUR',
    ),
  ]);

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) async => const ClassBuyOffer(
    seller: 'Studio', cancelHours: 12, holdMinutes: 30,
    products: [ClassPassOption(id: 'p1', name: 'One class', priceMinor: 1800, currency: 'EUR')],
  );

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product,
      {required String requestId, PersonalInfo? buyer}) async => ClassBuyOutcome(
    booking: SessionBookingState.held,
    purchase: ClassPurchase(
      id: 'pp1', state: ClassPurchaseState.held, holdUntil: kTestNow.add(const Duration(minutes: 30)), totalMinor: 1800,
      currency: 'EUR', invoiceId: 'i-1', number: 'F-CLASS-9', product: 'One class',
    ),
  );
}

/// The app with [finances] to read and a place on sale.
Future<void> _start(WidgetTester tester, FakeAccountActivityRepository finances) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(accountActivity: finances, sessionBooking: _NothingPays(), homeInstallation: 'home'),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
        classDirectoryProvider.overrideWith((ref, _) => _Shop()),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// The invoice of the purchase, made by it: what My finances read before does not hold it. It stands on [installation].
void _invoiced(FakeAccountActivityRepository finances, String installation) => finances.financeOverview = FinanceOverview(
  invoices: [
    FinanceInvoice(
      id: 'i-1', workspaceId: 'ws-1', workspaceName: 'Studio', number: 'F-CLASS-9', issuedAt: kTestNow, totalCents: 1800,
      paidCents: 0, currency: 'EUR', state: FinanceState.open,
    ).onInstallation(installation),
  ],
);

/// Buys the place in the open purchase, presses Pay and says which business My finances then show, with the invoice open.
Future<String?> _payFor(WidgetTester tester) async {
  await tester.tap(_key('class-buy-confirm'));
  await tester.pumpAndSettle();
  expect(find.textContaining('F-CLASS-9'), findsOneWidget);
  await tester.tap(_key('class-buy-pay'));
  await tester.pumpAndSettle();
  expect(tester.widget<FinanceInvoicePeek>(find.byType(FinanceInvoicePeek)).invoice.number, 'F-CLASS-9');
  return tester.widget<MyFinancesScreen>(find.byType(MyFinancesScreen)).workspaceId;
}

void main() {
  testWidgets('a place bought after a refused booking is paid on its invoice', (tester) async {
    final finances = FakeAccountActivityRepository();
    await _start(tester, finances);
    final page = tester.element(find.byType(Scaffold).first);
    final here = ProviderScope.containerOf(page).read(financeCurrentTargetProvider)!;
    expect(here.financeKey, isNot(here.workspaceId));
    unawaited(GoRouter.of(page).push('/sessions/book'));
    await tester.pumpAndSettle();
    await tester.tap(_key('session-book-demo-session-yoga-1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buy this place'));
    await tester.pumpAndSettle();
    _invoiced(finances, here.installationId);
    expect(await _payFor(tester), here.financeKey);
  });

  testWidgets('a place bought from the classes in Me is paid on its invoice, on the home server of the person', (tester) async {
    final finances = FakeAccountActivityRepository();
    await _start(tester, finances);
    unawaited(showDialog<void>(
      context: tester.element(find.byType(Scaffold).first),
      builder: (_) => const Dialog.fullscreen(child: ClassDirectoryPanel()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(_key('c1'));
    await tester.pumpAndSettle();
    await tester.tap(_key('class-buy-c1'));
    await tester.pumpAndSettle();
    _invoiced(finances, 'home');
    // on a page where nothing has asked for the home server yet, the id of the business alone: My finances complete it
    expect(await _payFor(tester), anyOf('home:ws-1', 'ws-1'));
  });
}
