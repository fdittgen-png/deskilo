// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The steps of an invoice are read whole in the narrowest card: no word of a step is broken, in any language, at the
// usual text size and at a larger one.
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/presentation/invoice_journey.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_journey_view.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/whole_words.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

final _now = DateTime.utc(2026, 7, 10);

/// The journey of an invoice nobody has paid.
InvoiceJourney _journey() {
  final invoice = Invoice(
    id: 'inv-1',
    workspaceId: 'ws-1',
    memberId: 'member-1',
    number: 'INV-1',
    issuedAt: _now,
    period: '2026-07',
    title: '2026-07',
    lines: const [],
    totalCents: 25000,
    currency: 'EUR',
    memberName: 'Flo',
    memberAddress: '',
    workspaceName: 'Space',
    workspaceAddress: '',
    issuerName: 'Owner',
    signature: 'sig',
  );
  return InvoiceJourney.of(
    invoice: invoice,
    match: null,
    reminder: null,
    rules: const DunningRules(),
    at: (now: _now, today: _now),
    facts: journeyFactsOf(invoice, null, const []),  );
}

void main() {
  setUpAll(loadRealFonts);

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('the steps are whole in ${locale.languageCode}', (tester) async {
      for (final width in const <double>[250, 300, 358, 700]) {
        for (final scale in const <double>[1, 1.3]) {
          await pumpApp(
            tester,
            Scaffold(
              body: SingleChildScrollView(
                child: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(width: width, child: InvoiceJourneyBar(journey: _journey())),
                ),
              ),
            ),
            size: const Size(800, 800),
            locale: locale,
            textScale: scale,
          );
          final bar = find.byKey(const ValueKey('invoice-journey-bar'));
          expect(tester.takeException(), isNull);
          expect(brokenWords(tester, bar), isEmpty, reason: '$width px at $scale');
          for (final step in InvoiceStep.values) {
            expect(find.byKey(ValueKey('invoice-journey-step-${step.name}')), findsOneWidget);
          }
        }
      }
    });
  }
}
