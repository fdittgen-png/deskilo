// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The choice of the day the VAT falls due, as an owner reads it on the legal
// page: a French seller reads of services and goods apart, a seller of a
// country with one rule for both reads the words of before.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/presentation/widgets/vat_tax_point_field.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _apart = 'Services when paid, goods on delivery';
const _aboutBoth = 'Your choice is about services';
const _byCountry = 'The legal default depends on your country';

/// Shows the choice of a VAT-registered seller of [country] on [day]; answers what the owner picks.
Future<List<VatTaxPointOption>> _show(WidgetTester tester, String country, DateTime day) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(countryCode: country, vatRegime: 'vat_registered');
  final picked = <VatTaxPointOption>[];
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: VatTaxPointField(country: country, value: VatTaxPointOption.standard, onChanged: picked.add),
      ),
    ),
    overrides: standardTestOverrides(workspace: workspace, clock: FixedClock(day)),
    locale: const Locale('en'),
    size: const Size(900, 900),
  );
  await tester.pumpAndSettle();
  return picked;
}

void main() {
  final inForce = DateTime(2026, 12, 28);

  testWidgets('a French seller reads of services and goods, and can still choose invoices', (tester) async {
    final picked = await _show(tester, 'FR', inForce);
    expect(find.textContaining(_apart), findsOneWidget);
    expect(find.textContaining(_aboutBoth), findsOneWidget);
    expect(find.textContaining(_byCountry), findsNothing);

    await tester.tap(find.byKey(const ValueKey('legal-identity-exigibility')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('On invoices (accrual)').last);
    await tester.pumpAndSettle();
    expect(picked, [VatTaxPointOption.invoice]);
  });

  testWidgets('a French seller reads the words of before while the rule is not in force', (tester) async {
    await _show(tester, 'FR', DateTime(2026, 12, 20));
    expect(find.textContaining('On receipts (cash)'), findsOneWidget);
    expect(find.textContaining(_byCountry), findsOneWidget);
    expect(find.textContaining(_apart), findsNothing);
  });

  testWidgets('a German seller reads what stood there', (tester) async {
    await _show(tester, 'DE', inForce);
    expect(find.textContaining('When the service is performed'), findsOneWidget);
    expect(find.textContaining(_byCountry), findsOneWidget);
    expect(find.textContaining(_apart), findsNothing);
    expect(find.textContaining(_aboutBoth), findsNothing);
  });
}
