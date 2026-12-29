// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Cancelling a credit note asks where the goods are that it brought in: nothing is chosen beforehand, the button waits,
// what follows from the answers stands below, and a refusal names the goods. At three widths, in German, in large text.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/presentation/invoicing/credit_note_words.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_void_dialog.dart';
import 'package:deskilo/features/money/providers/credit_note_goods_providers.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/linked_invoices.dart';
import '../../helpers/pump_app.dart';

final _de = AppLocalizationsDe();

/// Answers [goods] and counts how often it was asked; throws while [fails].
class _Port implements CreditNoteGoodsPort {
  _Port(this.goods, {this.fails = false});

  final List<GoodsOfCreditNote>? goods;
  bool fails;
  int reads = 0;

  @override
  Future<List<GoodsOfCreditNote>?> ofCreditNote(String workspaceId, String creditNoteId) async {
    reads++;
    return fails ? throw StateError('unreadable') : goods;
  }
}

/// Two pieces of line [id] on a shelf.
GoodsOfCreditNote _goods(String id, {String name = 'Tassen', bool again = true, String? closed}) => GoodsOfCreditNote(
  lineId: id,
  name: name,
  quantity: '2',
  unit: 'Stück',
  place: 'Hauptlager, Regal 4',
  mayGoAgain: again,
  closedOrder: closed,
);

/// Three lines with long names, one of a closed order and one that cannot go again.
List<GoodsOfCreditNote> _long() => [
  _goods('a', name: 'Höhenverstellbarer Schreibtisch mit Kabelkanal und Eichenplatte', closed: 'A-2026-0042'),
  _goods('b', name: 'Bürodrehstuhl mit verstellbaren Armlehnen und Kopfstütze', again: false),
  _goods('c', name: 'Akustiktrennwand für Gruppenarbeitsplätze, anthrazit meliert'),
];

/// A credit note with one line of goods, or with a line of another kind.
Invoice _note({bool goods = true}) => soldTo('m-1').copyWith(creditOfInvoiceId: 'inv-1', totalCents: -1200, lines: [
  invoiceLineFromSnapshot({
    'kind': 'service',
    'label': 'Tassen',
    'amount_cents': -1200,
    'vat_percent': 0,
    'vat_category': 'S',
    'commercial': {
      'version': 1,
      'line_id': 'a',
      'credits_line_id': 'l-1',
      'quantity': '1',
      'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
      'unit_price': {'amount': '12', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
      'supply': goods ? 'goods' : 'general',
      'tax_facts': <String, Object?>{},
      'amounts': {'currency': 'EUR', 'net_minor': '-1200', 'tax_minor': '0', 'gross_minor': '-1200', 'rule': 'half_up_per_line'},
    },
  }),
]);

/// Opens the question about [note] over [port] and returns what it closes with.
Future<List<InvoiceVoidChoice?>> _open(WidgetTester tester, _Port port, {double width = 390, double? textScale, Invoice? note}) async {
  final closed = <InvoiceVoidChoice?>[];
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () async => closed.add(
          await showDialog<InvoiceVoidChoice>(context: context, builder: (_) => InvoiceVoidDialog(invoice: note ?? _note())),
        ),
        child: const Text('open'),
      ),
    ),
    overrides: [creditNoteGoodsPortProvider.overrideWithValue(port)],
    size: Size(width, 844),
    textScale: textScale,
    locale: const Locale('de'),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return closed;
}

/// Whether the button that cancels can be pressed.
bool _ready(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const ValueKey('invoice-void-confirm'))).onPressed != null;

/// What stands below the lines.
String _hint(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('invoice-void-goods-hint'))).data!;

/// Checks that [words] stand at the line [id] itself: below its place and above its answers.
void _hintBelow(WidgetTester tester, String id, String words) {
  final hint = find.byKey(ValueKey('invoice-void-goods-$id-note'));
  expect(tester.widget<Text>(hint).data, words);
  final place = find.byKey(ValueKey('invoice-void-goods-$id-place'));
  expect(tester.getTopLeft(hint).dy, greaterThanOrEqualTo(tester.getBottomLeft(place).dy));
  expect(tester.getTopLeft(hint).dy - tester.getBottomLeft(place).dy, lessThan(16));
  expect(tester.getBottomLeft(hint).dy, lessThanOrEqualTo(tester.getTopLeft(find.byKey(ValueKey('invoice-void-goods-$id-here'))).dy));
}

/// Presses what carries [key].
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('at $width and text $scale every answer can be given and exactly these are given back', (tester) async {
        final closed = await _open(tester, _Port(_long()), width: width, textScale: scale);
        expect(_ready(tester), isFalse);
        _hintBelow(tester, 'a', _de.creditVoidGoodsOrderClosed('A-2026-0042'));
        _hintBelow(tester, 'b', _de.creditVoidGoodsCreditOnly);
        expect(find.byKey(const ValueKey('invoice-void-goods-c-note')), findsNothing);
        for (final id in ['a', 'b', 'c']) {
          await _tap(tester, 'invoice-void-goods-$id-gone');
          await _tap(tester, 'invoice-void-goods-$id-here');
        }
        await _tap(tester, 'invoice-void-goods-c-gone');
        await _tap(tester, 'invoice-void-confirm');
        expect(closed.single!.creditGoods, {
          'a': CreditGoodsWhere.here,
          'b': CreditGoodsWhere.here,
          'c': CreditGoodsWhere.gone,
        });
        expect(closed.single!.goods, isNull);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('the button waits for the last answer', (tester) async {
    await _open(tester, _Port(_long()));
    for (final id in ['a', 'b', 'c']) {
      expect(_ready(tester), isFalse);
      expect(_hint(tester), contains(_de.invoiceVoidGoodsUnanswered));
      await _tap(tester, 'invoice-void-goods-$id-gone');
    }
    expect(_ready(tester), isTrue);
    // everything left again: nothing is left to be sent or credited
    expect(_hint(tester), isEmpty);
  });

  testWidgets('what stays can be sent again; what cannot says so at its own line', (tester) async {
    await _open(tester, _Port([_goods('a'), _goods('b', name: 'Tee', again: false)]));
    expect(_hint(tester), isNot(contains(_de.creditVoidGoodsAgain)));
    await _tap(tester, 'invoice-void-goods-a-here');
    await _tap(tester, 'invoice-void-goods-b-here');
    expect(_hint(tester), _de.creditVoidGoodsAgain);
    _hintBelow(tester, 'b', _de.creditVoidGoodsCreditOnly);
  });

  testWidgets('the question names a credit note, and an invoice where it is one', (tester) async {
    await _open(tester, _Port(null));
    expect(find.text(_de.creditVoidConfirm(_note().number)), findsOneWidget);
    await _tap(tester, 'invoice-void-confirm');
    await _open(tester, _Port(null), note: soldTo('m-1').copyWith(lines: []));
    expect(find.text(_de.invoiceVoidConfirm(soldTo('m-1').number)), findsOneWidget);
  });

  testWidgets('goods that can only be credited anew say so before the answer', (tester) async {
    await _open(tester, _Port([_goods('a', again: false)]));
    _hintBelow(tester, 'a', _de.creditVoidGoodsCreditOnly);
  });

  testWidgets('a list that cannot be read is said, the button waits, and it is read again', (tester) async {
    final port = _Port([_goods('a')], fails: true);
    await _open(tester, port);
    expect(find.byKey(const ValueKey('invoice-void-goods-failed')), findsOneWidget);
    expect(_ready(tester), isFalse);
    port.fails = false;
    await _tap(tester, 'invoice-void-goods-retry');
    expect(find.byKey(const ValueKey('invoice-void-goods-a-here')), findsOneWidget);
  });

  testWidgets('a server of before asks nothing and gets no answer', (tester) async {
    final closed = await _open(tester, _Port(null));
    await _tap(tester, 'invoice-void-confirm');
    expect(closed.single, (goods: null, creditGoods: null));
  });

  testWidgets('a credit note without goods reads nothing', (tester) async {
    final port = _Port([_goods('a')]);
    await _open(tester, port, note: _note(goods: false));
    expect((port.reads, _ready(tester)), (0, true));
  });

  test('a refusal names the goods and their place, and a missing answer is said as for an invoice', () {
    String? said(String details) => invoiceVoidRefusalText(_de, Refusal(message: 'no', code: DkCode.dki04, details: details), _note());
    expect(
      said('{"reason": "goods_not_there", "goods": "Tassen", "place": "Regal 4"}'),
      _de.creditVoidGoodsNotThere('Tassen', 'Regal 4'),
    );
    expect(said('{"reason": "goods_unanswered"}'), _de.invoiceVoidGoodsUnanswered);
  });
}
