// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 (CS5) -- the cash drawer as a cashier uses it, at a phone and at a desk: a till is opened with its float (or by
// denomination), cash is paid out with a reason from the business's list, and the drawer is counted and closed. Counted
// blind, the expected cash is not shown before the count and a difference is closed with its reason once the server asks
// for it; someone who may see the finances sees the expected cash and the difference as they type. #4373 -- an open
// session lists the sales recorded offline that the server refused, with their reason, and the numbers it never received.
import 'dart:async' show TimeoutException;

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/domain/till_offline.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_drawer_screen.dart';
import 'package:deskilo/features/money/presentation/till_text.dart';
import 'package:deskilo/features/money/providers/lease_site_names_provider.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/money/providers/till_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show cashValuesOf;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _blind = DrawerSettings(blindCount: true, byDenomination: false, paidOutLimitMinor: 0);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  // a till's editor and its lay-out are entries of the card's menu
  for (final entry in const ['drawer-edit-', 'drawer-layout-']) {
    if (key.startsWith(entry)) await _tap(tester, 'drawer-menu-${key.substring(entry.length)}');
  }
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(ValueKey(key)), text);
  await tester.pump();
}

Future<void> _open(
  WidgetTester tester,
  DemoTillDrawer drawer,
  Size size, {
  DrawerSettings settings = _blind,
  String currency = 'EUR',
  TillOfflinePort? offline,
  List<PurchaseSummary> purchases = const [],
  Set<WorkspacePermission>? permissions,
  Map<String, String> sites = const {},
  bool keepsReasons = false,
  bool settingsFail = false,
  List<Supplier> suppliers = const [],
}) async {
  drawer.rules = () => settings;
  await pumpApp(
    tester,
    TillDrawerScreen(workspaceId: 'ws-1', currency: currency, canManage: true),
    size: size,
    overrides: [
      tillDrawerPortProvider.overrideWithValue(drawer),
      drawerSettingsProvider.overrideWith((ref) => settingsFail ? Future<DrawerSettings>.error(StateError('settings not read')) : settings),
      if (offline != null) tillOfflinePortProvider.overrideWithValue(offline),
      purchasesProvider.overrideWith((ref, id) async => purchases),
      suppliersProvider.overrideWith((ref, id) async => suppliers),
      leaseSiteNamesProvider.overrideWithValue(sites),
      cashReasonsEditableProvider.overrideWithValue(keepsReasons),
      if (permissions != null) ...[
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases}),
        myPermissionsProvider.overrideWithValue(permissions),
      ],
    ],
  );
  await _settle(tester);
}

/// #4626 -- the drawer whose reasons and expected cash are not read.
class _FailingReads extends DemoTillDrawer {
  @override
  Future<List<CashReason>> cashReasons(String workspaceId) => Future.error(StateError('reasons not read'));

  @override
  Future<DrawerCash> expected(String workspaceId, {required String sessionId}) => Future.error(StateError('expected not read'));
}

/// #4631 -- the drawer that counts the till saves it is asked for.
class _CountingSaves extends DemoTillDrawer {
  int saves = 0;

  @override
  Future<DrawerTill> saveTill(String workspaceId, {required String requestId, required DrawerTillEdit till}) {
    saves++;
    return super.saveTill(workspaceId, requestId: requestId, till: till);
  }
}

/// The drawer whose session is not opened: it throws [throws], first to last.
class _LostOpen extends DemoTillDrawer {
  _LostOpen(this.throws);

  final List<Exception> throws;
  final requests = <String>[];

  @override
  Future<DrawerOpened> openSession(String workspaceId, {required String requestId, required String tillId, required int floatMinor, Denominations? denominations}) async {
    requests.add(requestId);
    throw throws.removeAt(0);
  }
}

/// The drawer that keeps the last entry it was given, to read what a paid-out named.
class _Recording extends DemoTillDrawer {
  DrawerEntry? last;

  @override
  Future<DrawerEntryMade> cashEntry(String workspaceId, {required String requestId, required String sessionId, required DrawerEntry entry}) {
    last = entry;
    return super.cashEntry(workspaceId, requestId: requestId, sessionId: sessionId, entry: entry);
  }
}

PurchaseSummary _bill(String id, {String currency = 'EUR', PurchaseState state = PurchaseState.approved, PurchaseKind kind = PurchaseKind.bill, String? supplierId}) =>
    PurchaseSummary(id: id, kind: kind, state: state, category: 'Food', reference: id, currency: currency, grossCents: 1240, supplierId: supplierId);

/// The drawer with the front counter already open on [float].
Future<DemoTillDrawer> _openedDrawer({int float = 10000, bool seesFinances = false}) async {
  final drawer = DemoTillDrawer()..canSeeFinances = () => seesFinances;
  await drawer.openSession('ws-1', requestId: 'seed', tillId: 'demo-till-front', floatMinor: float);
  return drawer;
}

void main() {
  _demoRefusesOutsideThePick();
  _offlineReview();
  for (final size in const [Size(390, 844), Size(1024, 768), Size(1440, 900)]) {
    group('the till drawer at ${size.width.toInt()}', () {
      testWidgets('the tills are listed closed, and a till is opened with its float', (tester) async {
        final drawer = DemoTillDrawer();
        await _open(tester, drawer, size);
        expect(find.text('Front counter'), findsOneWidget);
        // #4627 -- a business without till boards sees its tills first, no console above them
        expect(find.byKey(const ValueKey('terminal-console')), findsNothing);
        expect(find.byKey(const ValueKey('drawer-state-demo-till-front')), findsOneWidget);
        expect(find.text(_en.tillDrawerStateClosed), findsWidgets);
        await _tap(tester, 'drawer-open-demo-till-front');
        await _type(tester, 'drawer-float', '100');
        await _tap(tester, 'drawer-open-submit');
        expect(find.textContaining('100.00'), findsWidgets);
        expect(find.byKey(const ValueKey('drawer-close-demo-till-front')), findsOneWidget);
      });

      testWidgets('an opening stopped after a lost answer may still be there', (tester) async {
        final drawer = _LostOpen([TimeoutException('no answer'), const PostgrestException(message: 'stopped', code: PgCode.queryCanceled)]);
        await _open(tester, drawer, size);
        await _tap(tester, 'drawer-open-demo-till-front');
        await _type(tester, 'drawer-float', '100');
        await _tap(tester, 'drawer-open-submit');
        await _tap(tester, 'drawer-open-submit');
        expect(drawer.requests, hasLength(2));
        expect(drawer.requests.toSet(), hasLength(1));
        expect(find.text(_en.failureServerNoAnswer), findsOneWidget);
      });

      testWidgets('an open sheet without a float says so under the field', (tester) async {
        await _open(tester, DemoTillDrawer(), size);
        await _tap(tester, 'drawer-open-demo-till-front');
        await _tap(tester, 'drawer-open-submit');
        expect(find.text(_en.tillDrawerAmountInvalid), findsWidgets);
      });

      testWidgets('#4820 a float below zero is refused as below zero, not as unreadable', (tester) async {
        final drawer = DemoTillDrawer();
        await _open(tester, drawer, size);
        await _tap(tester, 'drawer-open-demo-till-front');
        await _type(tester, 'drawer-float', '-5');
        await _tap(tester, 'drawer-open-submit');
        expect(find.text(_en.amountFieldNegative), findsWidgets);
        expect(find.text(_en.tillDrawerAmountInvalid), findsNothing);
      });

      // #4511 -- the till's notes and coins are listed; only how many of each is entered
      testWidgets('by denomination the till\'s notes and coins are listed and add up to the float', (tester) async {
        const settings = DrawerSettings(blindCount: true, byDenomination: true, paidOutLimitMinor: 0);
        await _open(tester, DemoTillDrawer(), size, settings: settings);
        await _tap(tester, 'drawer-open-demo-till-front');
        final fifty = cashValuesOf('EUR').indexOf(5000);
        expect(find.byKey(const ValueKey('drawer-denom-add')), findsNothing, reason: 'no value is typed');
        expect(find.byKey(ValueKey('drawer-denom-count-${cashValuesOf('EUR').length - 1}')), findsOneWidget, reason: 'down to the cent');
        await _type(tester, 'drawer-denom-count-$fifty', '2');
        expect(find.text(_en.tillDrawerDenomTotal('€100.00')), findsOneWidget);
        await _tap(tester, 'drawer-open-submit');
        expect(find.byKey(const ValueKey('drawer-close-demo-till-front')), findsOneWidget);
      });

      testWidgets('a till that carries no cents lists none, and its pick is made in its sheet', (tester) async {
        const settings = DrawerSettings(blindCount: true, byDenomination: true, paidOutLimitMinor: 0);
        final drawer = DemoTillDrawer();
        await _open(tester, drawer, size, settings: settings);
        await _tap(tester, 'drawer-edit-demo-till-front');
        expect(find.byKey(const ValueKey('drawer-till-note-1')), findsOneWidget);
        await _tap(tester, 'drawer-till-note-1');
        await _tap(tester, 'drawer-till-note-2');
        await _tap(tester, 'drawer-till-save');
        final front = (await drawer.tills('ws-1')).firstWhere((t) => t.id == 'demo-till-front');
        expect(front.denominations, [for (final v in cashValuesOf('EUR')) if (v > 2) v]);
        await _tap(tester, 'drawer-open-demo-till-front');
        expect(find.byKey(ValueKey('drawer-denom-count-${cashValuesOf('EUR').length - 3}')), findsOneWidget);
        expect(find.byKey(ValueKey('drawer-denom-count-${cashValuesOf('EUR').length - 2}')), findsNothing, reason: 'no 1 and 2 cents');
      });

      // #4631 -- a new till is set up whole and saved in one command
      testWidgets('a new till takes its site, its receipt and its notes before its first save, in one save', (tester) async {
        final drawer = _CountingSaves();
        await _open(tester, drawer, size, sites: const {'site-hall': 'Market hall'});
        await _tap(tester, 'drawer-add-till');
        await _type(tester, 'drawer-till-name', 'Kiosk');
        await _tap(tester, 'drawer-till-site');
        await tester.tap(find.text('Market hall').last);
        await _settle(tester);
        await _tap(tester, 'drawer-till-receipt');
        await tester.tap(find.text(_en.tillDrawerTillReceiptShare).last);
        await _settle(tester);
        await _tap(tester, 'drawer-till-note-1');
        await _tap(tester, 'drawer-till-save');
        final kiosk = (await drawer.tills('ws-1')).firstWhere((t) => t.name == 'Kiosk');
        expect(drawer.saves, 1, reason: 'one command for the whole till');
        expect([kiosk.siteId, kiosk.receiptOffer], ['site-hall', TillReceiptOffer.share]);
        expect(kiosk.denominations, [for (final v in cashValuesOf('EUR')) if (v != 1) v]);
      });

      testWidgets('switching off the last note or coin says a drawer keeps one, and keeps it', (tester) async {
        final drawer = DemoTillDrawer();
        await _frontWith(drawer, 'one', const TillSettingsEdit(denominations: [5000]));
        await _open(tester, drawer, size);
        await _tap(tester, 'drawer-edit-demo-till-front');
        expect(find.byKey(const ValueKey('drawer-till-notes-keep-one')), findsNothing);
        await _tap(tester, 'drawer-till-note-5000');
        expect(find.text(_en.tillDrawerTillNotesKeepOne), findsOneWidget);
        await _tap(tester, 'drawer-till-save');
        expect((await drawer.tills('ws-1')).firstWhere((t) => t.id == 'demo-till-front').denominations, [5000]);
      });

      // #4366 -- what the till offers of the receipt once a sale is made, set in its sheet and given back to the device
      testWidgets('a till is set to open its receipt to share, and given back to its device', (tester) async {
        final drawer = DemoTillDrawer();
        await _open(tester, drawer, size);
        Future<TillReceiptOffer?> offer() async => (await drawer.tills('ws-1')).firstWhere((t) => t.id == 'demo-till-front').receiptOffer;
        Future<void> pick(String label) async {
          await _tap(tester, 'drawer-till-receipt');
          await tester.tap(find.text(label).last);
          await _settle(tester);
          await _tap(tester, 'drawer-till-save');
        }

        await _tap(tester, 'drawer-edit-demo-till-front');
        expect(find.text(_en.tillDrawerTillReceiptDevice), findsOneWidget, reason: 'a till follows its device until set');
        await pick(_en.tillDrawerTillReceiptShare);
        expect(await offer(), TillReceiptOffer.share);

        await _tap(tester, 'drawer-edit-demo-till-front');
        expect(find.text(_en.tillDrawerTillReceiptShare), findsOneWidget);
        await pick(_en.tillDrawerTillReceiptDevice);
        expect(await offer(), isNull);
      });

      // #4368 -- what opens the till's cash drawer, set in its sheet and given back to the device
      testWidgets("a till's drawer is set to open by hand only, and given back to its device", (tester) async {
        final drawer = DemoTillDrawer();
        await _open(tester, drawer, size);
        Future<TillDrawerTransport?> transport() async =>
            (await drawer.tills('ws-1')).firstWhere((t) => t.id == 'demo-till-front').drawerTransport;
        Future<void> pick(String label) async {
          await _tap(tester, 'drawer-till-drawer');
          await tester.tap(find.text(label).last);
          await _settle(tester);
          await _tap(tester, 'drawer-till-save');
        }

        await _tap(tester, 'drawer-edit-demo-till-front');
        expect(find.text(_en.tillDrawerTillDrawerDevice), findsOneWidget, reason: 'a till leaves its drawer to its device until set');
        await pick(_en.tillDrawerTillDrawerNone);
        expect(await transport(), TillDrawerTransport.none);

        await _tap(tester, 'drawer-edit-demo-till-front');
        expect(find.text(_en.tillDrawerTillDrawerNone), findsOneWidget);
        await pick(_en.tillDrawerTillDrawerDevice);
        expect(await transport(), isNull);
      });

      testWidgets('a currency the reference does not list is counted with typed values, as before', (tester) async {
        const settings = DrawerSettings(blindCount: true, byDenomination: true, paidOutLimitMinor: 0);
        await _open(tester, DemoTillDrawer(currency: 'THB'), size, settings: settings, currency: 'THB');
        await _tap(tester, 'drawer-open-demo-till-front');
        await _type(tester, 'drawer-denom-value-0', '50');
        await _type(tester, 'drawer-denom-count-0', '2');
        await _tap(tester, 'drawer-open-submit');
        expect(find.byKey(const ValueKey('drawer-close-demo-till-front')), findsOneWidget);
      });

      testWidgets('cash paid out is recorded with a reason from the list', (tester) async {
        final drawer = await _openedDrawer(seesFinances: true);
        await _open(tester, drawer, size);
        await _tap(tester, 'drawer-entry-demo-till-front');
        await _tap(tester, 'drawer-entry-submit');
        expect(find.text(_en.tillDrawerEntryReasonMissing), findsOneWidget);
        await _type(tester, 'drawer-entry-amount', '5');
        await _tap(tester, 'drawer-entry-reason-expense');
        await _tap(tester, 'drawer-entry-submit');
        expect(find.text(_en.tillDrawerEntryDone), findsOneWidget);
        expect(find.textContaining('95.00'), findsWidgets);
      });

      // #4626 -- a till's act whose read fails says so, with Try again; a double tap opens one sheet
      testWidgets('opening a till whose settings are not read says so, and opens nothing', (tester) async {
        await _open(tester, DemoTillDrawer(), size, settingsFail: true);
        await _tap(tester, 'drawer-open-demo-till-front');
        expect(find.descendant(of: find.byType(SnackBar), matching: find.textContaining(_en.readStateFailed)), findsOneWidget);
        expect(find.descendant(of: find.byType(SnackBar), matching: find.text(_en.commonRetry)), findsOneWidget);
        expect(find.byKey(const ValueKey('drawer-float')), findsNothing);
      });

      testWidgets('paying in or out and closing, when the reasons or the expected cash are not read, say so', (tester) async {
        final drawer = _FailingReads()..canSeeFinances = () => true;
        await drawer.openSession('ws-1', requestId: 'seed', tillId: 'demo-till-front', floatMinor: 10000);
        await _open(tester, drawer, size);
        await _tap(tester, 'drawer-entry-demo-till-front');
        expect(find.descendant(of: find.byType(SnackBar), matching: find.textContaining(_en.readStateFailed)), findsOneWidget);
        expect(find.byKey(const ValueKey('drawer-entry-submit')), findsNothing);
        ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
        await _settle(tester);
        await _tap(tester, 'drawer-close-demo-till-front');
        expect(find.descendant(of: find.byType(SnackBar), matching: find.textContaining(_en.readStateFailed)), findsOneWidget);
      });

      testWidgets('two quick taps on Open the till open one sheet', (tester) async {
        await _open(tester, DemoTillDrawer(), size);
        final open = find.byKey(const ValueKey('drawer-open-demo-till-front'));
        await tester.ensureVisible(open);
        await tester.tap(open);
        await tester.tap(open, warnIfMissed: false);
        await _settle(tester);
        expect(find.byKey(const ValueKey('drawer-float')), findsOneWidget);
      });

      // #4629 -- a kind without an active reason: said, and leading to the reasons for whoever keeps them
      for (final keeps in const [true, false]) {
        testWidgets('no active reason to pay out with: the sheet says so, ${keeps ? 'and leads to the reasons' : 'and who adds them'}', (tester) async {
          final drawer = await _openedDrawer(seesFinances: true);
          for (final r in await drawer.cashReasons('ws-1')) {
            if (r.processes.contains(CashReasonProcess.paidOut)) {
              await drawer.saveCashReason('ws-1', code: r.code, name: r.name ?? '', processes: r.processes, archived: true);
            }
          }
          await _open(tester, drawer, size, keepsReasons: keeps);
          await _tap(tester, 'drawer-entry-demo-till-front');
          expect(find.text(_en.tillDrawerReasonsNone), findsOneWidget);
          expect(find.byKey(const ValueKey('drawer-reasons-open')), keeps ? findsOneWidget : findsNothing);
          expect(find.text(_en.tillDrawerReasonsAsk), keeps ? findsNothing : findsOneWidget);
        });
      }

      // #4632 -- a purchase is found by its supplier or its reference, an older one too
      testWidgets('a paid-out finds its purchase by supplier, past the newest thirty', (tester) async {
        final drawer = _Recording()..canSeeFinances = () => true;
        await drawer.openSession('ws-1', requestId: 'seed', tillId: 'demo-till-front', floatMinor: 10000);
        await _open(tester, drawer, size, permissions: {WorkspacePermission.viewFinances}, suppliers: const [
          Supplier(id: 'sup-dairy', number: 'S1', name: 'Laiterie Morel'),
          Supplier(id: 'sup-bakery', number: 'S2', name: 'Boulangerie Petit'),
        ], purchases: [
          for (var i = 0; i < 35; i++) _bill('BREAD-$i', supplierId: 'sup-bakery'),
          _bill('MILK-OLD', supplierId: 'sup-dairy'),
        ]);
        await _tap(tester, 'drawer-entry-demo-till-front');
        await _tap(tester, 'drawer-entry-purchase');
        expect(find.textContaining('MILK-OLD'), findsNothing, reason: 'the newest thirty are listed first');
        await tester.enterText(find.byKey(const ValueKey('drawer-entry-purchase')), 'morel');
        await _settle(tester);
        expect(find.textContaining('Laiterie Morel · MILK-OLD'), findsOneWidget);
        await tester.tap(find.textContaining('MILK-OLD').last);
        await _settle(tester);
        await _type(tester, 'drawer-entry-amount', '12.40');
        await _tap(tester, 'drawer-entry-reason-expense');
        await _tap(tester, 'drawer-entry-submit');
        expect(drawer.last?.purchaseDocumentId, 'MILK-OLD');
      });

      testWidgets('a paid-out names the purchase it paid; a paid-in names none', (tester) async {
        final drawer = _Recording()..canSeeFinances = () => true;
        await drawer.openSession('ws-1', requestId: 'seed', tillId: 'demo-till-front', floatMinor: 10000);
        await _open(tester, drawer, size, permissions: {WorkspacePermission.viewFinances}, purchases: [
          _bill('MILK-0412'),
          _bill('USD-1', currency: 'USD'),
          _bill('GONE', state: PurchaseState.cancelled),
          _bill('CREDIT', kind: PurchaseKind.creditNote),
        ]);
        await _tap(tester, 'drawer-entry-demo-till-front');
        await _tap(tester, 'drawer-entry-purchase');
        expect(find.textContaining('MILK-0412'), findsWidgets);
        for (final hidden in const ['USD-1', 'GONE', 'CREDIT']) {
          expect(find.textContaining(hidden), findsNothing, reason: 'another currency, a cancelled bill and a credit note are not offered');
        }
        await tester.tap(find.textContaining('MILK-0412').last);
        await _settle(tester);
        await _type(tester, 'drawer-entry-amount', '12.40');
        await _tap(tester, 'drawer-entry-reason-expense');
        await _tap(tester, 'drawer-entry-submit');
        expect(find.text(_en.tillDrawerEntryDone), findsOneWidget);
        expect(drawer.last?.purchaseDocumentId, 'MILK-0412');
        await _tap(tester, 'drawer-entry-demo-till-front');
        await _tap(tester, 'drawer-entry-paid_in');
        expect(find.byKey(const ValueKey('drawer-entry-purchase')), findsNothing, reason: 'money paid in pays no purchase');
      });

      testWidgets('who may not read the purchases is told why a paid-out offers none', (tester) async {
        await _open(tester, await _openedDrawer(), size, permissions: const {}, purchases: [_bill('MILK-0412')]);
        await _tap(tester, 'drawer-entry-demo-till-front');
        expect(find.byKey(const ValueKey('drawer-entry-purchase')), findsNothing);
        expect(find.text(_en.tillDrawerEntryPurchaseNotAllowed), findsOneWidget);
        expect(find.textContaining('MILK-0412'), findsNothing);
      });

      testWidgets('with no purchase in the drawer\'s currency a paid-out says there is none to name', (tester) async {
        await _open(tester, await _openedDrawer(), size, permissions: {WorkspacePermission.managePurchases}, purchases: [_bill('USD-1', currency: 'USD')]);
        await _tap(tester, 'drawer-entry-demo-till-front');
        expect(find.byKey(const ValueKey('drawer-entry-purchase')), findsNothing);
        expect(find.text(_en.tillDrawerEntryPurchaseNoneToName), findsOneWidget);
      });

      testWidgets('a business that keeps no purchases hears nothing of them at a paid-out', (tester) async {
        await _open(tester, await _openedDrawer(seesFinances: true), size);
        await _tap(tester, 'drawer-entry-demo-till-front');
        expect(find.byKey(const ValueKey('drawer-entry-purchase')), findsNothing);
        expect(find.text(_en.tillDrawerEntryPurchaseNotAllowed), findsNothing);
      });

      testWidgets('a paid-in offers its own reasons, by name (#4514)', (tester) async {
        final drawer = await _openedDrawer(seesFinances: true);
        await _open(tester, drawer, size);
        await _tap(tester, 'drawer-entry-demo-till-front');
        expect(find.text(_en.tillCashReasonExpense), findsOneWidget);
        await _tap(tester, 'drawer-entry-reason-expense');
        await _tap(tester, 'drawer-entry-paid_in');
        expect(find.byKey(const ValueKey('drawer-entry-reason-expense')), findsNothing);
        expect(find.text(_en.tillCashReasonChange), findsOneWidget);
        await _type(tester, 'drawer-entry-amount', '5');
        await _tap(tester, 'drawer-entry-submit');
        expect(find.text(_en.tillDrawerEntryReasonMissing), findsOneWidget, reason: 'the paid-out reason was dropped with the kind');
        await _tap(tester, 'drawer-entry-reason-change');
        await _tap(tester, 'drawer-entry-submit');
        expect(find.text(_en.tillDrawerEntryDone), findsOneWidget);
      });

      testWidgets('counted blind, the expected cash is not shown before the count; a difference asks for its reason', (tester) async {
        final drawer = await _openedDrawer();
        await _open(tester, drawer, size);
        expect(find.text(_en.tillDrawerExpectedHidden), findsOneWidget);
        await _tap(tester, 'drawer-close-demo-till-front');
        expect(find.byKey(const ValueKey('drawer-close-expected')), findsNothing);
        await _type(tester, 'drawer-counted', '90');
        await _tap(tester, 'drawer-close-submit');
        expect(find.byKey(const ValueKey('drawer-close-reasons')), findsOneWidget);
        expect(find.text(_en.tillDrawerRefusalDifference), findsOneWidget);
        // #4514 -- the count-difference reasons, by name; not a paid-out one
        expect(find.byKey(const ValueKey('drawer-close-reason-expense')), findsNothing);
        await _tap(tester, 'drawer-close-reason-counting_error');
        await _tap(tester, 'drawer-close-submit');
        expect(find.byKey(const ValueKey('drawer-closed-counts')), findsOneWidget);
        expect(find.text(_en.tillDrawerClosedShort('€10.00')), findsOneWidget);
      });

      testWidgets('someone who may see the finances sees the expected cash and the difference while counting', (tester) async {
        final drawer = await _openedDrawer(seesFinances: true);
        await _open(tester, drawer, size);
        expect(find.byKey(const ValueKey('drawer-expected-demo-session-1')), findsOneWidget);
        await _tap(tester, 'drawer-close-demo-till-front');
        expect(find.byKey(const ValueKey('drawer-close-expected')), findsOneWidget);
        await _type(tester, 'drawer-counted', '100');
        expect(find.byKey(const ValueKey('drawer-close-reasons')), findsNothing);
        await _tap(tester, 'drawer-close-submit');
        expect(find.text(_en.tillDrawerClosedSame), findsOneWidget);
      });

      testWidgets('a banked amount above the counted cash is refused under its field', (tester) async {
        final drawer = await _openedDrawer(seesFinances: true);
        await _open(tester, drawer, size);
        await _tap(tester, 'drawer-close-demo-till-front');
        await _type(tester, 'drawer-counted', '100');
        await _type(tester, 'drawer-banked', '150');
        await _tap(tester, 'drawer-close-submit');
        expect(find.text(_en.tillDrawerBankedAbove), findsWidgets);
      });

      // #4633 -- an amount that cannot be read says so, never "more than the counted cash"
      testWidgets('a banked amount that cannot be read is said so under its field', (tester) async {
        final drawer = await _openedDrawer(seesFinances: true);
        await _open(tester, drawer, size);
        await _tap(tester, 'drawer-close-demo-till-front');
        await _type(tester, 'drawer-counted', '100');
        await _type(tester, 'drawer-banked', '1..2');
        await _tap(tester, 'drawer-close-submit');
        expect(find.text(_en.tillDrawerAmountInvalid), findsWidgets);
        expect(find.text(_en.tillDrawerBankedAbove), findsNothing);
      });
    });
  }

  testWidgets('with no till yet, the manager is told to add one and the others to ask', (tester) async {
    final drawer = DemoTillDrawer(tills: const []);
    await pumpApp(
      tester,
      const TillDrawerScreen(workspaceId: 'ws-1', currency: 'EUR', canManage: true),
      overrides: [tillDrawerPortProvider.overrideWithValue(drawer), drawerSettingsProvider.overrideWith((ref) => _blind)],
    );
    await _settle(tester);
    expect(find.text(_en.tillDrawerNoTills), findsOneWidget);
    expect(find.byKey(const ValueKey('drawer-add-till')), findsOneWidget);
  });
}

// #4511 -- the Demo refuses what the server refuses: a value the till does not carry
/// The server's list of a session's offline sales: sale 2 refused for its price, sale 4 never received.
class _OfflineList implements TillOfflinePort {
  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) async => OfflineList(
    sales: [
      for (final (seq, ok) in const [(1, true), (2, false), (3, true)])
        OfflineSaleRow(
          seq: seq,
          accepted: ok,
          reason: ok ? '' : 'price',
          number: ok ? 'R-0000$seq' : '',
          totalMinor: 250,
          cashGivenMinor: 500,
          changeMinor: 250,
          occurredAt: DateTime.utc(2026, 11, 28, 10),
        ),
    ],
    gaps: const [4],
  );

  @override
  Future<OfflineSyncAnswer> sync(String workspaceId, {required String sessionId, required DateTime offlineSince, required List<OfflineSale> sales, required int minorDigits}) =>
      throw UnimplementedError('the drawer only reads the list');
}

void _offlineReview() {
  testWidgets('an open session lists the offline sales the server refused, with their reason, and the numbers it never received', (tester) async {
    await _open(tester, await _openedDrawer(), const Size(1440, 900), offline: _OfflineList());
    expect(find.text(_en.tillOfflineReviewTitle), findsOneWidget);
    expect(find.text(_en.tillOfflineReportRefused(2, tillOfflineReasonText(_en, OfflineSaleReason.fromWire('price')))), findsOneWidget);
    expect(find.byKey(const ValueKey('drawer-offline-refused-1')), findsNothing, reason: 'an accepted sale needs no look');
    expect(find.text(_en.tillOfflineGaps('4')), findsOneWidget);
  });

  testWidgets('where the offline till is not wired, the drawer says nothing about offline sales', (tester) async {
    await _open(tester, await _openedDrawer(), const Size(1440, 900));
    expect(find.text(_en.tillOfflineReviewTitle), findsNothing);
  });

  // #4628 -- a failed read is said with Try again, never shown as nothing to look at
  testWidgets('an offline review that cannot be read says so, with Try again', (tester) async {
    await _open(tester, await _openedDrawer(), const Size(1440, 900), offline: _OfflineUnread());
    expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('drawer-offline-retry-')), findsOneWidget);
  });

  testWidgets("a till card whose expected cash cannot be read says so, with Try again", (tester) async {
    final drawer = _FailingReads()..canSeeFinances = () => true;
    await drawer.openSession('ws-1', requestId: 'seed', tillId: 'demo-till-front', floatMinor: 10000);
    await _open(tester, drawer, const Size(1440, 900));
    expect(find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('drawer-expected-retry-')), findsOneWidget);
  });
}

/// #4628 -- the offline list that cannot be read.
class _OfflineUnread extends _OfflineList {
  @override
  Future<OfflineList> list(String workspaceId, {required String sessionId}) => Future.error(StateError('offline list not read'));
}

void _demoRefusesOutsideThePick() {
  test('a float naming a coin the till does not carry is refused; a currency not listed takes any value', () async {
    final drawer = DemoTillDrawer();
    await _frontWith(drawer, 'pick', const TillSettingsEdit(denominations: [5000, 1000]));
    await expectLater(
      drawer.openSession('ws-1', requestId: 'r1', tillId: 'demo-till-front', floatMinor: 5001, denominations: const Denominations({5000: 1, 1: 1})),
      throwsA(isA<Object>()),
    );
    expect(
      await drawer.openSession('ws-1', requestId: 'r2', tillId: 'demo-till-front', floatMinor: 6000, denominations: const Denominations({5000: 1, 1000: 1})),
      isNotNull,
    );
    await expectLater(_frontWith(drawer, 'bad', const TillSettingsEdit(denominations: [300])), throwsA(isA<Object>()));
  });
}

/// #4631 -- the Demo's front till saved again with [settings], as the till sheet saves it.
Future<void> _frontWith(DemoTillDrawer drawer, String requestId, TillSettingsEdit settings) async {
  final t = (await drawer.tills('ws-1')).firstWhere((t) => t.id == 'demo-till-front');
  await drawer.saveTill('ws-1', requestId: requestId, till: DrawerTillEdit(tillId: t.id, name: t.name, siteId: t.siteId, active: t.active, sellingPlaceId: t.sellingPlaceId, settings: settings));
}
