// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4067 — the purchases table's supplier cell: the supplier's name, "No
// supplier" for a purchase that has none, "Not read" when the suppliers could
// not be read; never a blank. At desk width (the table) and at phone width
// (the cards); sorting and search keep working on the names.
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/screens/purchases_desk.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

PurchaseSummary _doc(String id, {String? supplierId}) => PurchaseSummary(
  id: id,
  kind: PurchaseKind.bill,
  state: PurchaseState.approved,
  category: 'Cat $id',
  reference: 'REF-$id',
  currency: 'EUR',
  grossCents: 1000,
  supplierId: supplierId,
);

final _docs = [_doc('a', supplierId: 's1'), _doc('b')];

Future<void> _open(
  WidgetTester tester,
  Size size, {
  required Future<List<Supplier>> Function() suppliers,
  List<PurchaseSummary>? docs,
  List<PayableRow> payables = const [],
  Locale locale = const Locale('en'),
}) async {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(
          body: PurchasesDesk(workspaceId: 'ws', held: {}, doors: []),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    locale: locale,
    overrides: [
      ...standardTestOverrides(),
      purchasesProvider.overrideWith((ref, ws) async => docs ?? _docs),
      payablesProvider.overrideWith((ref, ws) async => payables),
      suppliersProvider.overrideWith((ref, ws) => suppliers()),
    ],
  );
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

const _desk = Size(1400, 900);
const _phone = Size(390, 844);

Future<List<Supplier>> _read() async => const [
  Supplier(id: 's1', number: '1', name: 'Atelier Martin'),
];

Future<List<Supplier>> _failed() async => throw StateError('refused');

/// A bill in [state] that names no category; its line is for stock.
PurchaseSummary _bare(String id, PurchaseState state) => PurchaseSummary(
  id: id,
  kind: PurchaseKind.bill,
  state: state,
  category: '',
  reference: 'REF-$id',
  currency: 'EUR',
  grossCents: 1000,
  supplierId: 's1',
  purpose: PurchasePurpose.stock,
);

/// What the bill [doc] made the space owe, with [left] of it still open.
PayableRow _owes(PurchaseSummary doc, int left, {bool held = false}) => PayableRow(
  purchase: doc,
  obligation: PurchaseObligation(
    id: 'o-${doc.id}',
    purchaseId: doc.id,
    creditorKind: CreditorKind.supplier,
    creditorId: 's1',
    amountCents: 1000,
    currency: 'EUR',
    appliedCents: 1000 - left,
    remainingCents: left,
    state: held ? ObligationState.held : ObligationState.open,
  ),
);

void main() {
  const withdrawn = {'en': 'Withdrawn', 'de': 'Zurückgezogen', 'fr': 'Retirée', 'es': 'Anulada', 'it': 'Ritirata'};
  for (final MapEntry(key: language, value: word) in withdrawn.entries) {
    testWidgets('$language: a withdrawn bill says so in one word, the first of the sentence on its page', (tester) async {
      const by = PurchaseWithdrawal(id: 'w', billId: 'p', invoiceId: 'i', invoiceReference: 'RE-9');
      await _open(
        tester,
        _desk,
        suppliers: _read,
        docs: [_bare('p', PurchaseState.approved).withWithdrawal(by)],
        locale: Locale(language),
      );
      await tester.pumpAndSettle();
      final l10n = lookupAppLocalizations(Locale(language));
      expect(find.descendant(of: find.byKey(const ValueKey('records-row-p')), matching: find.text(word)), findsOneWidget);
      expect(l10n.billStateWithdrawn, startsWith(word));
    });
  }

  for (final (label, size) in [('desk', _desk), ('phone', _phone)]) {
    testWidgets('$label: the list says where each bill stands, in the words of its page', (tester) async {
      final paid = _bare('p', PurchaseState.approved), held = _bare('h', PurchaseState.approved);
      await _open(
        tester,
        size,
        suppliers: _read,
        docs: [_bare('d', PurchaseState.draft), held, paid],
        payables: [_owes(held, 1000, held: true), _owes(paid, 0)],
      );
      for (final word in ['Draft', 'On hold', 'Paid']) {
        expect(find.text(word), findsOneWidget, reason: word);
      }
      expect(find.textContaining('Goods for resale'), findsWidgets, reason: 'the purpose stands where no category is set');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a draft shows no 0.00: nothing is open before the approval', (tester) async {
    await _open(tester, _desk, suppliers: _read, docs: [_bare('d', PurchaseState.draft)]);
    expect(find.text('STATE'), findsOneWidget);
    expect(find.textContaining('0.00'), findsWidgets, reason: 'the total of 10.00');
    expect(find.textContaining(RegExp(r'(^|[^\d])0\.00')), findsNothing);
  });

  for (final (label, size) in [('desk', _desk), ('phone', _phone)]) {
    testWidgets('$label: a purchase without a supplier says "No supplier"', (
      tester,
    ) async {
      await _open(tester, size, suppliers: _read);
      expect(find.text('Atelier Martin'), findsOneWidget);
      expect(find.text('No supplier'), findsOneWidget);
      expect(find.text('Not read'), findsNothing);
      final muted = tester.widget<Text>(find.text('No supplier'));
      expect(muted.style?.color, isNotNull, reason: 'it is muted text');
    });

    testWidgets('$label: unread suppliers say "Not read", never a blank', (
      tester,
    ) async {
      await _open(tester, size, suppliers: _failed);
      expect(find.text('Not read'), findsOneWidget);
      expect(find.text('No supplier'), findsOneWidget);
      expect(find.text('Atelier Martin'), findsNothing);
    });
  }

  testWidgets('search finds a purchase by its supplier name', (tester) async {
    await _open(tester, _desk, suppliers: _read);
    final search = find.byType(TextField);
    expect(search, findsWidgets);
    await tester.enterText(search.first, 'martin');
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('Atelier Martin'), findsOneWidget);
    expect(find.text('No supplier'), findsNothing);
  });
}
