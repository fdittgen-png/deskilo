// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a customer calls our articles, on its two cards: the article's page and the customer's record. The form sends what it
// says, tells each refusal at its field, and is there only for whoever keeps the stock and may read the customers.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/failure/problem_report.dart';
import 'package:deskilo/core/help/help_anchors.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_item_code.dart';
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/presentation/customer_codes/customer_code_form.dart';
import 'package:deskilo/features/money/presentation/customer_codes/customer_codes_section.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_item_code_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart' show invoiceGoodsItemsProvider;
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_variants.dart';
import 'package:deskilo/features/stock/domain/unit_conversions.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/stock/presentation/stock_item_page.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/stock/providers/workspace_units_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_customer_codes.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../stock/stock_items_fakes.dart';

final _en = AppLocalizationsEn();
const _on = {WorkspaceFeature.customerItemCodes, WorkspaceFeature.stockManagement, WorkspaceFeature.billingCustomers};
const _rights = {WorkspacePermission.viewFinances, WorkspacePermission.viewStock, WorkspacePermission.manageStock};
const CustomerCodesKey _ofMugs = (workspaceId: 'ws-1', customerId: null, itemId: 'i-mugs');
const CustomerCodesKey _ofLumi = (workspaceId: 'ws-1', customerId: 'c-lumi', itemId: null);

/// The customers Atelier Lumi, Bureau Nord, Anna Design, who left as a member in March 2026, and one archived.
FakeBillingCustomerRepository _customers() {
  final repo = FakeBillingCustomerRepository();
  for (final (id, name) in [('c-lumi', 'Atelier Lumi'), ('c-nord', 'Bureau Nord')]) {
    repo.seed('ws-1', BillingParty(subjectId: id, revision: 1, draft: BillingPartyDraft(company: name)));
  }
  return repo
    ..seed(
      'ws-1',
      BillingParty(
        subjectId: 'm-anna',
        revision: 1,
        draft: const BillingPartyDraft(company: 'Anna Design'),
        status: 'exited',
        formerMember: true,
        leftOn: DateTime(2026, 3, 14),
      ),
    )
    ..seed('ws-1', const BillingParty(subjectId: 'c-old', revision: 1, archived: true, draft: BillingPartyDraft(company: 'Old House')));
}

/// The stock of the business: Mugs are counted in pieces, packed in boxes of six and come in blue; nothing else is.
class _Stock extends FakeItemConfig {
  @override
  Future<StockItemConfig?> item(String workspaceId, String itemId) async => itemId == 'i-Wine'
      ? super.item(workspaceId, itemId)
      : StockItemConfig(
          itemId: itemId, revision: 1, stockable: true, purchasable: true, sellable: true, inventoryUnit: itemId == 'i-mugs' ? 'piece' : 'kg',
          tracking: 'none', shelfLifeDays: null, codes: const [],
          units: [if (itemId == 'i-mugs') const StockUnitDraft(unit: 'box', factorNum: 6, factorDen: 1)],
        );

  @override
  Future<List<StockVariant>> variants(String workspaceId, String itemId) async => [
    if (itemId == 'i-mugs') const StockVariant(id: 'v-blue', values: {}, priceCents: null, active: true, label: 'Blue'),
  ];
}

/// The units of the business, those the app brings.
class _Units implements WorkspaceUnits {
  @override
  Future<List<WorkspaceUnit>> units(String workspaceId) async => builtInUnits;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// No unit converts but by the article's own.
class _Conversions implements UnitConversions {
  @override
  Future<List<UnitConversion>> conversions(String workspaceId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Shows [page] of a business with [codes]; [on] are its functions and [held] the person's rights.
Future<void> _pump(
  WidgetTester tester,
  Widget page,
  FakeCustomerCodes codes, {
  Set<WorkspaceFeature> on = _on,
  Set<WorkspacePermission> held = _rights,
  Size size = const Size(1280, 1600),
  double? textScale,
}) async {
  await pumpApp(
    tester,
    page,
    size: size,
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(_customers()),
      customerItemCodesPortProvider.overrideWithValue(codes),
      enabledFeaturesSyncProvider.overrideWithValue(on),
      myPermissionsProvider.overrideWithValue(held),
      stockQueriesProvider.overrideWithValue(FakeItemQueries()),
      stockConfigCommandsProvider.overrideWithValue(_Stock()),
      workspaceUnitsProvider.overrideWithValue(_Units()),
      unitConversionsProvider.overrideWithValue(_Conversions()),
      stockRegistryProvider.overrideWithValue(FakeItemRegistry()),
      invoiceGoodsItemsProvider.overrideWith(
        (ref, _) async => const [
          InvoiceGoodsItem(id: 'i-beans', name: 'Beans', unit: 'kg'),
          InvoiceGoodsItem(id: 'i-mugs', name: 'Mugs', unit: 'piece'),
        ],
      ),
    ],
  );
  await tester.pumpAndSettle();
}

/// The card alone, as a page scrolls it.
Widget _card(CustomerCodesKey owner, {bool takesNew = true}) =>
    Scaffold(body: SingleChildScrollView(child: CustomerCodesSection(owner: owner, takesNew: takesNew)));

Finder _key(String key) => find.byKey(ValueKey(key));

/// Taps what has [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Chooses [text] in the list under [key].
Future<void> _choose(WidgetTester tester, String key, String text) async {
  await _tap(tester, key);
  await tester.tap(find.text(text).last);
  await tester.pumpAndSettle();
}

void main() {
  const blue = (id: 'v-blue', label: 'Blue');
  group('the cards', () {
    testWidgets('an article lists its codes with the customer, those no longer used under their own heading', (tester) async {
      await _pump(tester, _card(_ofMugs), FakeCustomerCodes([
        customerCode('LUMI-MUG', preferred: true),
        customerCode('N-7', customerId: 'c-nord', customerName: 'Bureau Nord', unit: 'box'),
        customerCode('LUMI-OLD', active: false),
        customerCode('LUMI-BEANS', article: beans),
      ]));
      expect(find.text('Atelier Lumi · Article number · preferred'), findsOneWidget);
      expect(find.textContaining('Bureau Nord'), findsOneWidget);
      expect(find.text('LUMI-BEANS'), findsNothing);
      final heading = tester.getTopLeft(find.text(_en.stockMappingNoLongerUsed)).dy;
      expect(tester.getTopLeft(find.text('N-7')).dy, lessThan(heading));
      expect(tester.getTopLeft(find.text('LUMI-OLD')).dy, greaterThan(heading));
    });

    testWidgets('the page of an article holds the card', (tester) async {
      await _pump(
        tester,
        const StockItemPage(itemId: 'i-Wine'),
        FakeCustomerCodes([customerCode('LUMI-WINE', article: const CodeArticle(id: 'i-Wine', name: 'Wine'))]),
      );
      expect(find.descendant(of: _key('stock-item-section-customer-codes'), matching: find.text('LUMI-WINE')), findsOneWidget);
      final help = find.descendant(of: _key('stock-item-section-customer-codes'), matching: find.byType(HelpDot));
      expect(tester.widget<HelpDot>(help).anchor, MoneyHelpAnchor.moneyCustomerCodes);
    });

    testWidgets('the record of a customer holds its codes with the article', (tester) async {
      await _pump(tester, const BillingCustomersScreen(), FakeCustomerCodes([
        customerCode('LUMI-BEANS', article: beans),
        customerCode('N-7', customerId: 'c-nord', customerName: 'Bureau Nord'),
      ]), size: const Size(1440, 2400));
      await tester.tap(find.text('Atelier Lumi').first);
      await tester.pumpAndSettle();
      expect(find.text(_en.customerCodesOwnTitle), findsOneWidget);
      expect(find.text('Beans · Article number'), findsOneWidget);
      expect(find.text('N-7'), findsNothing);
    });

    testWidgets('the card of a customer opens the guide at the customers\' own codes', (tester) async {
      await _pump(tester, _card(_ofLumi), FakeCustomerCodes([customerCode('LUMI-MUG')]));
      final help = tester.widget<HelpDot>(find.byType(HelpDot));
      expect(help.anchor, MoneyHelpAnchor.moneyCustomerCodes);
      expect(help.topic, 'Own codes');
    });

    testWidgets('a list that cannot be read says so and is asked again', (tester) async {
      final codes = FakeCustomerCodes([customerCode('LUMI-MUG')])..unread = StateError('down');
      await _pump(tester, _card(_ofMugs), codes);
      expect(find.text('LUMI-MUG'), findsNothing);
      codes.unread = null;
      await _tap(tester, 'customer-codes-retry');
      expect(find.text('LUMI-MUG'), findsOneWidget);
    });

    testWidgets('off, without the stock or without the customers nothing is shown and nothing read', (tester) async {
      for (final (on, held) in [
        ({..._on}..remove(WorkspaceFeature.customerItemCodes), _rights),
        ({..._on}..remove(WorkspaceFeature.stockManagement), _rights),
        (_on, {WorkspacePermission.viewStock, WorkspacePermission.manageStock}),
      ]) {
        final codes = FakeCustomerCodes([customerCode('LUMI-MUG')]);
        await _pump(tester, _card(_ofMugs), codes, on: on, held: held);
        expect(_key('customer-codes'), findsNothing);
        expect(codes.reads, 0);
      }
    });

    testWidgets('whoever only reads opens no form and adds none', (tester) async {
      await _pump(tester, _card(_ofMugs), FakeCustomerCodes([customerCode('LUMI-MUG')]), held: {WorkspacePermission.viewFinances});
      await _tap(tester, 'customer-code-id-LUMI-MUG-c-lumi');
      expect(_key('customer-code-save'), findsNothing);
      expect(_key('customer-code-add'), findsNothing);
    });

    testWidgets('an archived customer gets no new code', (tester) async {
      await _pump(tester, _card(_ofLumi, takesNew: false), FakeCustomerCodes([customerCode('LUMI-MUG')]));
      expect(_key('customer-code-add'), findsNothing);
      await _tap(tester, 'customer-code-id-LUMI-MUG-c-lumi');
      expect(_key('customer-code-save'), findsOneWidget);
    });
  });

  group('the form', () {
    testWidgets('a new code of an article: customer, variant, unit, kind, code, preferred', (tester) async {
      final codes = FakeCustomerCodes();
      await _pump(tester, _card(_ofMugs), codes);
      await _tap(tester, 'customer-code-add');
      await _tap(tester, 'customer-code-save');
      expect(find.text(_en.customerCodeRequiredCustomer), findsOneWidget);
      expect(find.text(_en.customerCodeRequiredCode), findsOneWidget);
      expect(codes.saves, isEmpty);

      await _tap(tester, 'customer-code-customer');
      expect(find.text('Old House'), findsNothing, reason: 'an archived customer is not offered');
      expect(find.text('Anna Design · Was a member until March 2026'), findsWidgets, reason: 'who left and is a customer');
      await tester.tap(find.text('Bureau Nord').last);
      await tester.pumpAndSettle();
      await _choose(tester, 'customer-code-variant', 'Blue');
      await _tap(tester, 'customer-code-unit');
      await tester.tap(find.text('box').last);
      await tester.pumpAndSettle();
      await _choose(tester, 'customer-code-kind', _en.stockItemFactBarcode);
      await tester.enterText(_key('customer-code-code'), ' N-9 ');
      await _tap(tester, 'customer-code-preferred');
      final readsBefore = codes.reads;
      await _tap(tester, 'customer-code-save');
      expect(codes.saves.single.sent, {
        'customer_id': 'c-nord', 'item_id': 'i-mugs', 'variant_id': 'v-blue', 'unit': 'box',
        'code': 'N-9', 'kind': 'barcode', 'preferred': true, 'per_unit': false, 'active': true,
      });
      expect(_key('customer-code-save'), findsNothing);
      expect(codes.reads, greaterThan(readsBefore), reason: 'the card reads what was saved');
    });

    testWidgets('a new code of a customer names the article; another article drops the unit', (tester) async {
      final codes = FakeCustomerCodes();
      await _pump(tester, _card(_ofLumi), codes);
      await _tap(tester, 'customer-code-add');
      expect(find.byType(CustomerCodeForm), findsOneWidget);
      expect(_key('customer-code-customer'), findsNothing);
      await _choose(tester, 'customer-code-item', 'Mugs');
      await _choose(tester, 'customer-code-unit', 'box');
      await _choose(tester, 'customer-code-item', 'Beans');
      await tester.enterText(_key('customer-code-code'), 'LUMI-B');
      await _tap(tester, 'customer-code-save');
      final sent = codes.saves.single.sent;
      expect((sent['customer_id'], sent['item_id'], sent['unit'], sent['variant_id']), ('c-lumi', 'i-beans', null, null));
    });

    testWidgets('taking a code out of use sends only that, for the code as it was read', (tester) async {
      final codes = FakeCustomerCodes([customerCode('LUMI-MUG')]);
      await _pump(tester, _card(_ofMugs), codes);
      await _tap(tester, 'customer-code-id-LUMI-MUG-c-lumi');
      await _tap(tester, 'customer-code-active');
      await _tap(tester, 'customer-code-save');
      expect(codes.saves.single.sent, {'active': false});
      expect((codes.saves.single.codeId, codes.saves.single.revision), ('id-LUMI-MUG-c-lumi', 3));
    });

    testWidgets('each refusal stands at its field; the next save goes through', (tester) async {
      final codes = FakeCustomerCodes([customerCode('LUMI-MUG', preferred: true, unit: 'box', variant: blue), customerCode('LUMI-M2', unit: 'box', variant: blue)]);
      await _pump(tester, _card(_ofMugs), codes);
      await _tap(tester, 'customer-code-id-LUMI-M2-c-lumi');
      await _tap(tester, 'customer-code-preferred');
      for (final (field, reason, text) in [
        ('preferred', CustomerCodeReason.preferredTwice, _en.customerCodeReasonPreferredTwice('LUMI-MUG')),
        ('code', CustomerCodeReason.codeDuplicate, _en.customerCodeReasonDuplicate),
        ('code', CustomerCodeReason.codeMalformed, _en.customerCodeReasonLength),
        ('customer_id', CustomerCodeReason.unknownReference, _en.customerCodeReasonCustomer),
        ('variant_id', CustomerCodeReason.variantUnknown, _en.customerCodeReasonVariant),
        ('unit', CustomerCodeReason.unitNotOfItem, _en.customerCodeReasonUnit),
      ]) {
        codes.refusal = CustomerCodeRefused(field, reason);
        await _tap(tester, 'customer-code-save');
        // once: said at the field, not again above the button
        expect(find.text(text), findsOneWidget, reason: '$field: $reason');
      }
      codes.refusal = null;
      await _tap(tester, 'customer-code-save');
      expect(_key('customer-code-save'), findsNothing);
    });

    testWidgets('a code changed or gone since, and a lost right, are said in words', (tester) async {
      final codes = FakeCustomerCodes([customerCode('LUMI-MUG')]);
      await _pump(tester, _card(_ofMugs), codes);
      await _tap(tester, 'customer-code-id-LUMI-MUG-c-lumi');
      for (final (refusal, text) in [
        (const CustomerCodeStale(), _en.customerCodeStale),
        (const CustomerCodeGone(), _en.customerCodeGone),
        (const CustomerCodesOff(), _en.customerCodesOff),
        (const CustomerCodesDenied(), _en.customerCodesDenied),
        (StateError('down'), causeUnknown(_en, _en.customerCodeNotSaved)),
      ]) {
        codes.refusal = refusal;
        final before = codes.reads;
        await _tap(tester, 'customer-code-save');
        expect(find.textContaining(text), findsOneWidget);
        expect(codes.reads, greaterThan(before), reason: 'the card shows what the server holds');
      }
    });
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('card and form hold at $width px with larger text', (tester) async {
      final long = customerCode('LUMI-2026-LONG-REFERENCE-0001', unit: 'box', preferred: true, variant: (id: 'v-blue', label: 'Blue'));
      await _pump(tester, _card(_ofMugs), FakeCustomerCodes([long]), size: Size(width, 900), textScale: 1.3);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(_key('customer-code-add')).height, greaterThanOrEqualTo(48));
      await _tap(tester, 'customer-code-${long.id}');
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(_key('customer-code-active'));
      expect(tester.getRect(_key('customer-code-code')).right, lessThanOrEqualTo(width));
    });
  }
}
