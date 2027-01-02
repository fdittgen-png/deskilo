// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A service brings the unit its price is for: a day of consulting is a day, not a piece. A unit the business does not
// offer is never set in silence, the person's own later choice stays, and a service made from the line leaves what was
// typed.
import 'package:deskilo/features/money/domain/invoice_services.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/presentation/standalone/line_service_field.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/open_line.dart';

const _consulting = InvoiceService(id: 'consulting', name: 'Consulting', priceCents: 45000, saleUnit: 'day', durationMinutes: 480);
const _halfDay = InvoiceService(id: 'half', name: 'Half a day', priceCents: 24000, durationMinutes: 240);
const _hour = InvoiceService(id: 'hour', name: 'Coaching', priceCents: 6000, durationMinutes: 60);
const _short = InvoiceService(id: 'short', name: 'Short talk', priceCents: 2000, durationMinutes: 45);
const _drum = InvoiceService(id: 'drum', name: 'Cable', priceCents: 9000, saleUnit: 'drum', durationMinutes: 480);

/// The editor of one line over [form], for a business with its own [units].
Future<BuildContext> _pump(WidgetTester tester, StandaloneLineForm form, {List<LineUnit> units = const [], NewLineService? onNew}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late BuildContext context;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [invoicingBusinessProvider.overrideWithValue((id: 'ws', currency: 'EUR', country: 'FR', dayOf: (d) => d))],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (c, setState) {
                context = c;
                return StandaloneLineEditor(
                  index: 0,
                  form: form,
                  rates: const [],
                  services: const [_consulting, _halfDay, _hour, _short, _drum],
                  units: units,
                  workspaceId: 'ws',
                  onNewService: onNew,
                  onChanged: () => setState(() {}),
                  onRemove: null,
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
  return context;
}

/// Picks [name] in the choice with [key].
Future<void> _pick(WidgetTester tester, String key, String name) async {
  await openLine(tester, 0);
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

void main() {
  StandaloneLineForm newForm() {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    return form;
  }

  testWidgets('two days of consulting are two days at the price of a day', (tester) async {
    final form = newForm();
    final context = await _pump(tester, form);
    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-quantity')), '2');
    await _pick(tester, 'standalone-line-0-service', 'Consulting');
    final wire = form.toLine(context).toWire();
    expect((wire['quantity'], form.unit, wire['unit_price']), ('2', 'day', '450.00'));
  });

  testWidgets('an appointment is sold by the session whatever its length, and its own unit goes first', (tester) async {
    final form = newForm();
    await _pump(tester, form, units: const [LineUnit(code: 'drum', label: 'Drum')]);
    for (final (name, unit) in [('Half a day', 'session'), ('Coaching', 'session'), ('Short talk', 'session'), ('Cable', 'drum')]) {
      await _pick(tester, 'standalone-line-0-service', name);
      expect(form.unit, unit, reason: name);
      expect(form.unitNotOffered, isNull, reason: name);
    }
  });

  testWidgets('the e-invoice names a session by its own unit code', (tester) async {
    final form = newForm();
    final context = await _pump(tester, form);
    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-quantity')), '3');
    await _pick(tester, 'standalone-line-0-service', 'Short talk');
    expect(form.toLine(context).unEceCode, 'E48');
  });

  testWidgets('the unit the person chose afterwards stays', (tester) async {
    final form = newForm();
    await _pump(tester, form);
    await _pick(tester, 'standalone-line-0-service', 'Consulting');
    form.chooseUnit('week');
    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-quantity')), '3');
    await tester.pumpAndSettle();
    expect(form.unit, 'week');
  });

  testWidgets("a business's own day stands for the day of the service", (tester) async {
    final form = newForm();
    await _pump(tester, form, units: const [LineUnit(code: 'jour', label: 'Jour', unEceCode: 'DAY')]);
    await _pick(tester, 'standalone-line-0-service', 'Consulting');
    expect(form.unit, 'jour');
  });

  testWidgets('a unit the business does not offer is not set: the line counts pieces and says so until a unit is chosen', (tester) async {
    final form = newForm();
    await _pump(tester, form);
    await _pick(tester, 'standalone-line-0-service', 'Cable');
    expect(form.unit, 'piece');
    expect(find.textContaining('“drum”'), findsOneWidget);
    form.chooseUnit('day');
    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-quantity')), '1');
    await tester.pumpAndSettle();
    expect(find.textContaining('“drum”'), findsNothing);
  });

  testWidgets('a service made from the line is on it, and nothing typed is lost', (tester) async {
    final form = newForm();
    final context = await _pump(tester, form, onNew: () async => _consulting);
    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-description')), 'Kick-off');
    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-quantity')), '2');
    await tester.enterText(find.byKey(const ValueKey('standalone-line-0-price')), '400');
    await _pick(tester, 'standalone-line-0-service', 'New service');
    final wire = form.toLine(context).toWire();
    expect(wire['service_id'], 'consulting');
    expect((wire['description'], wire['quantity'], form.unit, wire['unit_price']), ('Kick-off', '2', 'day', '400'));
    expect(
      find.descendant(of: find.byKey(const ValueKey('standalone-line-0-service')), matching: find.text('Consulting')),
      findsOneWidget,
    );
  });

  testWidgets('a form of a new service that was left changes nothing', (tester) async {
    final form = newForm();
    await _pump(tester, form, onNew: () async => null);
    await _pick(tester, 'standalone-line-0-service', 'New service');
    expect((form.serviceId, form.unit), (null, 'piece'));
  });

  testWidgets('a person who may not make a service is not offered one', (tester) async {
    final form = newForm();
    await _pump(tester, form);
    await tester.tap(find.byKey(const ValueKey('standalone-line-0-service')));
    await tester.pumpAndSettle();
    expect(find.text('New service'), findsNothing);
  });
}
