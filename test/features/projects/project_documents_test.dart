// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What belongs to a project, on its page: the newest orders, invoices, credit notes, purchase orders and bills, each a
// link to its own page where the reader may open it, and all of them on request; what a reader or a server without them
// sees; a read that failed; and what the figures say of the orders and of documents in another currency.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart' show ProjectRow;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

const _page = '/money/projects/p-1';

/// Tall, so that the whole part is built at once.
const _sizes = {'phone': Size(390, 2600), 'desk': Size(1440, 2600)};

/// The functions of a business that sells and buys with orders.
const _allOn = {
  WorkspaceFeature.standaloneInvoicing,
  WorkspaceFeature.serviceCategories,
  WorkspaceFeature.invoicing,
  WorkspaceFeature.salesOrders,
  WorkspaceFeature.purchases,
  WorkspaceFeature.purchaseOrders,
};

/// Who issues the invoices and manages the purchases.
const _buyer = {WorkspacePermission.issueInvoices, WorkspacePermission.managePurchases};

/// One document as the server answers it; what [more] changes to null has no key.
ProjectRow _document(String kind, String id, [ProjectRow more = const {}]) => {
  ...{'kind': kind, 'id': id, 'number': 'NO-$id', 'day': '2026-12-20', 'net': 100000, 'currency': 'EUR'},
  ...more,
}..removeWhere((_, v) => v == null);

/// One of each kind, the newest first, and an order nobody confirmed yet.
final _everyKind = [
  _document('credit_note', 'n-1', {'number': 'CN-2026-0001', 'day': '2026-12-26', 'net': -20000, 'of': 'i-1'}),
  _document('invoice', 'i-1', {'number': 'INV-2026-0001', 'day': '2026-12-24', 'net': 952000, 'state': 'unpaid', 'of': 'o-1'}),
  _document('bill', 'b-1', {'number': null, 'day': '2026-12-22', 'net': null, 'state': 'pending', 'of': 'po-1'}),
  _document('purchase_order', 'po-1', {'number': 'PO-2026-0007', 'currency': 'USD', 'state': 'partly_received'}),
  _document('order', 'o-1', {'number': 'ORD-2026-0003', 'day': '2026-12-18', 'net': 952000, 'state': 'invoiced'}),
];

/// The figures every server gives, and what [more] adds.
ProjectRow _figures([ProjectRow more = const {}]) => {
  'minutes_posted': 0,
  'sales': {'planned': 0, 'ready': 0, 'in_review': 0, 'invoiced': 0, 'paid': 0},
  'unpaid': 0,
  ...more,
};

/// A door on one project with [documents]; null for a server that is asked for them and answers nothing of them.
FakeProjectDoor _door(List<ProjectRow>? documents, {int? rest, ProjectRow figures = const {}}) =>
    FakeProjectDoor(entries: [entry('t-1', 'Time')])
      ..answers['overview'] = _figures(figures)
      ..answers['documents'] = {'documents': documents ?? const <ProjectRow>[], 'rest': ?rest};

/// Opens the project of [door] on a window of [size].
Future<void> _open(
  WidgetTester tester,
  FakeProjectDoor door, {
  String size = 'phone',
  String lang = 'en',
  Set<WorkspaceFeature> features = _allOn,
  Set<WorkspacePermission> permissions = _buyer,
}) async {
  if (lang != 'en') await tester.runAsync(() => loadAppLocalizations(Locale(lang)));
  await pumpProjects(
    tester,
    door,
    at: _page,
    size: _sizes[size]!,
    clock: FixedClock(DateTime.utc(2026, 12, 26, 10)),
    locale: Locale(lang),
    features: features,
    permissions: permissions,
  );
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// The texts of the widget with [key], every space a plain one.
List<String> _saidIn(WidgetTester tester, String key) => [
  for (final t in tester.widgetList<Text>(find.descendant(of: _key(key), matching: find.byType(Text))))
    (t.data ?? '').replaceAll(RegExp(r'\s'), ' '),
];

/// Whether the row of the document [id] can be pressed.
bool _pressable(WidgetTester tester, String id) =>
    tester.widget<ListTile>(_key('project-document-$id')).onTap != null;

void main() {
  for (final size in _sizes.keys) {
    testWidgets('on a $size, each document says what it is, its day, its amount before VAT and its state', (tester) async {
      final door = _door(_everyKind);
      await _open(tester, door, size: size);
      expect(door.callsOf('documents').single.$2, {'project': 'p-1'});
      expect(_saidIn(tester, 'project-documents'), [
        'Documents',
        'Amounts before VAT',
        ...['Credit note CN-2026-0001', 'Dec 26, 2026 · -€200.00'],
        ...['Invoice INV-2026-0001', 'Dec 24, 2026 · €9,520.00 · Unpaid'],
        ...['Supplier bill', 'Dec 22, 2026 · Awaiting approval'],
        ...['Purchase order PO-2026-0007', 'Dec 20, 2026 · \$1,000.00 · Partly received'],
        ...['Sales order ORD-2026-0003', 'Dec 18, 2026 · €9,520.00 · Invoiced'],
      ]);
      expect(_key('project-all-documents'), findsNothing, reason: 'no more than are shown');
    });

    testWidgets('on a $size, every document opens its own page', (tester) async {
      const pages = {
        ...{'n-1': 'invoice-n-1', 'i-1': 'invoice-i-1', 'b-1': 'bill-b-1'},
        ...{'po-1': 'purchase-order-po-1', 'o-1': 'customer-order-o-1'},
      };
      for (final MapEntry(key: id, value: page) in pages.entries) {
        await _open(tester, _door(_everyKind), size: size);
        await tester.tap(_key('project-document-$id'));
        await settle(tester);
        expect(find.text(page), findsOneWidget, reason: id);
        // the next one starts on a page of its own
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('on a $size, the newest five stand there, and all of them when asked', (tester) async {
      final seven = [for (var i = 1; i <= 7; i++) _document('invoice', 'i-$i', {'state': 'paid'})];
      await _open(tester, _door(seven, rest: 3), size: size);
      expect(_key('project-document-i-5'), findsOneWidget);
      expect(_key('project-document-i-6'), findsNothing);
      await tester.tap(find.text('All documents (10)'));
      await settle(tester);
      expect(_key('project-document-i-7'), findsOneWidget);
      expect(_key('project-all-documents'), findsNothing);
      expect(find.text('3 older documents are not listed here'), findsOneWidget);
    });
  }

  testWidgets('back from a document the page reads the figures and the documents again', (tester) async {
    final door = _door(_everyKind);
    await _open(tester, door);
    await tester.tap(_key('project-document-i-1'));
    await settle(tester);
    Navigator.of(tester.element(find.text('invoice-i-1'))).pop();
    await settle(tester);
    expect((door.callsOf('overview').length, door.callsOf('documents').length), (2, 2));
  });

  testWidgets('a document whose page the reader may not open is text', (tester) async {
    const withoutOrders = {
      WorkspaceFeature.standaloneInvoicing,
      WorkspaceFeature.invoicing,
      WorkspaceFeature.purchases,
    };
    await _open(tester, _door(_everyKind), features: withoutOrders, permissions: {WorkspacePermission.issueInvoices});
    expect(
      {for (final id in ['n-1', 'i-1', 'b-1', 'po-1', 'o-1']) id: _pressable(tester, id)},
      {'n-1': true, 'i-1': true, 'b-1': false, 'po-1': false, 'o-1': false},
    );
    expect(find.text('Sales order ORD-2026-0003'), findsOneWidget);
  });

  testWidgets('a kind and a state this app does not know keep the words of the server', (tester) async {
    await _open(tester, _door([_document('waybill', 'w-1', {'state': 'lost'})]));
    expect(_pressable(tester, 'w-1'), isFalse);
    expect(_saidIn(tester, 'project-document-w-1').join(), allOf(contains('waybill'), contains('lost')));
  });

  testWidgets('a read that failed says so and takes nothing else away; Try again reads it', (tester) async {
    final door = _door(_everyKind)..failures['documents'] = Exception('no answer');
    await _open(tester, door);
    expect(_key('project-documents-retry'), findsOneWidget);
    for (final part in ['project-figures', 'project-timeline', 'project-invoice', 'project-edit']) {
      expect(_key(part), findsOneWidget, reason: part);
    }
    door.failures.clear();
    await tester.tap(_key('project-documents-retry'));
    await settle(tester);
    expect(_key('project-document-i-1'), findsOneWidget);
    expect(_key('project-documents-retry'), findsNothing);
    expect(door.callsOf('overview'), hasLength(1), reason: 'only what failed is read again');
  });

  testWidgets('no document, a reader who may not see them and a server of before show no section and no fault', (
    tester,
  ) async {
    const silent = <String, Exception?>{
      'no document': null,
      'the right to invoice is missing': Refusal(code: DkCode.dkn01, message: 'not allowed'),
      'refused by the database': Refusal(code: PgCode.insufficientPrivilege, message: 'not allowed'),
      'a server of before looks for an entry': Refusal(code: PgCode.noDataFound, message: 'query returned no rows'),
    };
    for (final MapEntry(key: why, value: refusal) in silent.entries) {
      final door = _door(const []);
      if (refusal != null) door.failures['documents'] = refusal;
      await _open(tester, door);
      expect(door.callsOf('documents'), isNotEmpty, reason: why);
      expect(find.text('Documents'), findsNothing, reason: why);
      expect(_key('project-documents-retry'), findsNothing, reason: why);
      expect(_key('project-figures'), findsOneWidget, reason: why);
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final size in _sizes.keys) {
    testWidgets('on a $size, the figures say the orders, and which documents they leave out', (tester) async {
      const orders = {
        'orders': {'ordered': 952000, 'invoiced': 400000, 'paid': 0},
        'in_other_currency': 2,
      };
      await _open(tester, _door(const [], figures: orders), size: size);
      final said = _saidIn(tester, 'project-figures');
      expect(said, containsAllInOrder(['Sales orders', '€9,520.00', 'ordered, €4,000.00 invoiced']));
      expect(said, containsAllInOrder(['Sales orders, invoiced', '€4,000.00']));
      expect(said, contains('2 documents in another currency are not in these figures'));
    });
  }

  testWidgets('without orders and other currencies the figures say neither', (tester) async {
    await _open(tester, _door(const []));
    final said = _saidIn(tester, 'project-figures').join('\n');
    expect(said, isNot(anyOf(contains('Sales orders'), contains('another currency'))));
  });

  testWidgets('one document in another currency is said as one, and in German', (tester) async {
    await _open(tester, _door(_everyKind, figures: {'in_other_currency': 1}), lang: 'de');
    expect(
      _saidIn(tester, 'project-figures'),
      contains('1 Dokument in einer anderen Währung ist in diesen Zahlen nicht enthalten'),
    );
    expect(
      _saidIn(tester, 'project-documents'),
      containsAllInOrder(['Dokumente', 'Rechnung INV-2026-0001', '24. Dez. 2026 · 9.520,00 € · Unbezahlt']),
    );
  });
}
