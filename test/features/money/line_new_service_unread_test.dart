// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A service made from a line whose list cannot be read again afterwards: the person is told, and the line keeps what was
// typed.
import 'package:deskilo/features/money/domain/invoice_services.dart';
import 'package:deskilo/features/money/presentation/standalone/line_service_field.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'support/four_line_quote.dart';

/// A catalogue that does not answer.
class _Unread implements InvoiceServiceCatalogue {
  int asked = 0;

  @override
  Future<List<InvoiceService>> services(String workspaceId) async {
    asked++;
    throw StateError('no answer');
  }
}

void main() {
  testWidgets('a new service that cannot be read back is said, and the line keeps what was typed', (tester) async {
    final form = StandaloneLineForm();
    addTearDown(form.dispose);
    final catalogue = _Unread();
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: Consumer(
            builder: (context, ref, _) => StandaloneLineEditor(
              index: 0,
              form: form,
              rates: const [],
              onNewService: () => LineServiceField.makeNew(context, ref, 'ws-1'),
              onChanged: () {},
              onRemove: null,
            ),
          ),
        ),
      ),
      size: const Size(1200, 1400),
      overrides: [...standardTestOverrides(), invoiceServiceCatalogueProvider.overrideWithValue(catalogue)],
    );
    await settleLines(tester);
    await tester.enterText(lineAt(0, 'quantity'), '2');
    await tester.enterText(lineAt(0, 'price'), '400');
    await tester.tap(lineAt(0, 'service'));
    await settleLines(tester);
    await tester.tap(lineAt(0, 'service-new').last);
    await settleLines(tester);
    await tester.enterText(find.byKey(const ValueKey('services-name')), 'Consulting day');
    await tester.enterText(find.byKey(const ValueKey('services-price')), '450');
    await settleLines(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('services-save')));
    await tester.tap(find.byKey(const ValueKey('services-save')));
    await settleLines(tester);

    expect(catalogue.asked, greaterThan(0));
    expect(find.text(AppLocalizationsEn().lineServiceUnread), findsOneWidget);
    expect((form.serviceId, form.quantityField.text, form.price.text), (null, '2', '400'));
    expect(tester.takeException(), isNull);
  });
}
