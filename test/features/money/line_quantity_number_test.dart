// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The quantity of a line in the numbers of the person's language: what the app prints ("12 500", "4,5") can be typed back,
// a text that is no quantity is marked at once, and a line says its quantity the same way before and after it is issued.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

const _format = AppFormat(locale: 'fr_FR', currencyCode: 'EUR');
final _quantity = find.byKey(const ValueKey('standalone-line-0-quantity'));

/// Pumps the editor of [form] on a French page, drawn again after each change as the page of a document does.
Future<void> _pumpEditor(WidgetTester tester, StandaloneLineForm form) => pumpApp(
  tester,
  Scaffold(
    body: SingleChildScrollView(
      child: StatefulBuilder(
        builder: (context, setState) =>
            StandaloneLineEditor(index: 0, form: form, rates: const [], onChanged: () => setState(() {}), onRemove: null),
      ),
    ),
  ),
  size: const Size(900, 900),
  locale: const Locale('fr'),
  overrides: [
    appFormatProvider.overrideWithValue(_format),
    pickableUnitsProvider.overrideWith((ref, ws) => const <LineUnit>[]),
  ],
);

void main() {
  testWidgets('a quantity typed with the thousands space the app prints is the quantity', (tester) async {
    final form = StandaloneLineForm();
    await _pumpEditor(tester, form);
    final context = tester.element(find.byType(StandaloneLineEditor));
    for (final typed in ['12500', '12 500', '12\xA0500', _format.quantityText('12500')]) {
      await tester.enterText(_quantity, typed);
      await tester.pump();
      expect(form.toLine(context).quantity, '12500', reason: '"$typed"');
      expect(find.text(AppLocalizationsFr().invoiceCreditNoteQuantityInvalid), findsNothing);
    }
    await tester.enterText(_quantity, _format.quantityText('1234.5'));
    expect(form.toLine(context).quantity, '1234.5');
  });

  testWidgets('a text that is no quantity is marked at once, and no more once it is one', (tester) async {
    await _pumpEditor(tester, StandaloneLineForm());
    final words = find.text(AppLocalizationsFr().invoiceCreditNoteQuantityInvalid);
    for (final typed in ['deux', '12 50', '1,2,3']) {
      await tester.enterText(_quantity, typed);
      await tester.pump();
      expect(words, findsOneWidget, reason: '"$typed"');
    }
    for (final typed in ['2', '']) {
      await tester.enterText(_quantity, typed);
      await tester.pump();
      expect(words, findsNothing, reason: '"$typed"');
    }
  });

  testWidgets('a saved quantity stands in its field as it is typed', (tester) async {
    final form = StandaloneLineForm(
      from: const StandaloneLine(description: 'Travail', quantity: '4.5', unitCode: 'hour', unitLabel: 'heure', unitPrice: '12.5'),
      locale: 'fr_FR',
    );
    await _pumpEditor(tester, form);
    expect(form.quantityField.text, '4,5');
    expect(form.price.text, '12,5');
    final line = form.toLine(tester.element(find.byType(StandaloneLineEditor)));
    expect((line.quantity, line.unitPrice), ('4.5', '12.5'));
  });
}
