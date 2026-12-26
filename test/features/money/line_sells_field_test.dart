// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A line typed freely is asked whether it sells goods or a service, where the invoices of the seller's country state it and
// the business charges VAT. Nothing is chosen beforehand, and the answer goes when the line becomes an item or a service.
import 'package:deskilo/features/money/domain/customer_quote_lines.dart';
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/invoice_services.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_missing_text.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/open_line.dart';

const _coaching = InvoiceService(id: 'svc-coaching', name: 'Coaching', priceCents: 12000);
const _mugs = InvoiceGoodsItem(id: 'item-mugs', name: 'Mugs', unit: 'piece');
const _typed = StandaloneLine(description: 'Installation', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unitPrice: '50');
const _goods = ValueKey('standalone-line-0-sells-goods');
const _service = ValueKey('standalone-line-0-sells-service');

/// Shows the line of [form] in a business of [country]; [vat] says whether it charges VAT.
Future<void> _pump(WidgetTester tester, StandaloneLineForm form, {String country = 'FR', bool vat = true}) async {
  tester.view.physicalSize = const Size(400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      invoicingBusinessProvider.overrideWithValue((id: 'ws', currency: 'EUR', country: country, dayOf: (d) => d)),
      currentWorkspaceProvider.overrideWith((ref) async => Workspace(
        id: 'ws', name: 'W', countryCode: country, currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: '',
        defaultLocale: 'fr', environment: 'prod', vatRegime: vat ? 'vat_registered' : 'not_subject',
      )),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (context, setState) => StandaloneLineEditor(
              index: 0, form: form, rates: const [VatRate(id: 'std', label: 'Standard', percent: 20, isDefault: true)],
              goods: const [_mugs], services: const [_coaching], workspaceId: 'ws',
              onChanged: () => setState(() {}), onRemove: null,
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pump();
}

/// Whether the choice [key] is shown as chosen.
bool _chosen(WidgetTester tester, Key key) => tester.widget<ChoiceChip>(find.byKey(key)).selected;

/// The line [form] sends, read in the shown editor.
StandaloneLine _line(WidgetTester tester, StandaloneLineForm form) => form.toLine(tester.element(find.byType(StandaloneLineEditor)));

/// A form that holds [line] and goes with the test.
StandaloneLineForm _form([StandaloneLine line = _typed]) {
  final form = StandaloneLineForm(from: line);
  addTearDown(form.dispose);
  return form;
}

void main() {
  testWidgets('France with VAT: asked, nothing chosen, the answer goes out and can be taken back', (tester) async {
    final form = _form();
    await _pump(tester, form);
    expect(find.text('Goods or service?'), findsOneWidget);
    expect(find.text('Without an answer the invoice states neither goods nor services.'), findsOneWidget);
    expect([_chosen(tester, _goods), _chosen(tester, _service)], [false, false]);
    expect(_line(tester, form).toWire().containsKey('sells'), isFalse);

    await tester.tap(find.byKey(_goods));
    await tester.pump();
    expect([_chosen(tester, _goods), _chosen(tester, _service)], [true, false]);
    expect(_line(tester, form).toWire()['sells'], 'goods');

    await tester.tap(find.byKey(_goods));
    await tester.pump();
    expect(_line(tester, form).toWire().containsKey('sells'), isFalse);
  });

  testWidgets('France without VAT and Germany: not asked', (tester) async {
    await _pump(tester, _form(), vat: false);
    expect(find.byKey(_goods), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, _form(), country: 'DE');
    expect(find.byKey(_goods), findsNothing);
  });

  testWidgets('an item, a service of the catalogue and work on a property are not asked', (tester) async {
    for (final line in [
      _typed.withGoods((itemId: 'item-mugs', tags: const [])),
      _typed.withService('svc-coaching'),
      const StandaloneLine(description: 'Room', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unitPrice: '50', supply: 'property'),
    ]) {
      await _pump(tester, _form(line));
      expect(find.byKey(_goods), findsNothing, reason: line.supply);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the answer goes when the line becomes an item or a service, and stays gone', (tester) async {
    final item = _form()..sellsAnswer = 'service';
    await _pump(tester, item);
    item.sell(_mugs);
    expect([item.sellsAnswer, _line(tester, item).toWire().containsKey('sells')], [null, false]);
    item.sell(null);
    expect(_line(tester, item).sells, isNull);
    final service = _form()
      ..sellsAnswer = 'goods'
      ..pick(_coaching, priceText: '120.00');
    expect([service.sellsAnswer, _line(tester, service).toWire().containsKey('sells')], [null, false]);
  });

  testWidgets('a stored answer comes back into the form, and a refused word is named', (tester) async {
    final stored = StandaloneLine.fromJson(JsonReader.of(_typed.withSells('goods').toWire(), context: 'a stored line'));
    final read = _form(stored);
    await _pump(tester, read);
    expect(find.byKey(_goods), findsNothing, reason: 'an answered line is closed');
    await openLine(tester, 0);
    expect(_chosen(tester, _goods), isTrue);
    expect(_line(tester, read).sells, 'goods');
    expect(standaloneMissingList(AppLocalizationsEn(), const ['line_1_sells']), contains('goods or a service'));
  });

  test('the line of a sent quote keeps the answer for the next version of it', () {
    InvoiceLine sent(String? sells) => InvoiceLine(label: 'Installation', amountCents: 6000, commercial: commercialLineFromSnapshot({
      'version': 1, 'line_id': 'l1', 'quantity': '1', 'supply': 'general', 'sells': ?sells,
      'unit': {'code': 'piece', 'un_ece_code': 'H87', 'label': 'pc'},
      'unit_price': {'amount': '50', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
      'amounts': {'currency': 'EUR', 'net_minor': '5000', 'tax_minor': '1000', 'gross_minor': '6000', 'rule': 'half_up_per_line'},
    }));
    expect([frozenQuoteLine(sent('goods')).sells, frozenQuoteLine(sent(null)).sells], ['goods', null]);
  });
}
