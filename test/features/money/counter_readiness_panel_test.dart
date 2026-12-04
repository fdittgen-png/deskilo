// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4184 (CS1) -- the counter's readiness as the owner reads it shows the supported path and the unsupported one
// honestly: a supported operation names its specification, version and proof; an unavailable one says why, the
// registry's own note included; no row claims a confirmation that was not given; a country the registry does not
// name says that nothing is supported; the offline limit is always stated. At 390 and 1440.
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/presentation/counter_readiness_panel.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _issue = TillOperation(
  operation: 'issue_receipt',
  outcome: 'supported',
  reason: '',
  note: '',
  specification: 'CGI art. 286 I 3° bis',
  specificationVersion: '2018',
  effectiveFrom: '2018-01-01',
  adapter: 'counter_receipt_v1',
  evidence: 'pgTAP 520',
);
const _sign = TillOperation(operation: 'sign_fiscal', outcome: 'unavailable', reason: 'adapter_missing', note: '');
const _export = TillOperation(
  operation: 'export_fiscal',
  outcome: 'unavailable',
  reason: 'unavailable',
  note: 'A certified register is needed for this case.',
);

Future<void> _pump(WidgetTester tester, TillReadiness readiness, Size size) => pumpApp(
      tester,
      Scaffold(body: SingleChildScrollView(child: CounterReadinessPanel(readiness: readiness))),
      size: size,
      overrides: standardTestOverrides(),
    );

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    group('at ${size.width.toInt()}', () {
      testWidgets('a supported operation names its specification and proof; an unavailable one says why', (tester) async {
        await _pump(
          tester,
          const TillReadiness(country: 'FR', fiscalObligation: 'none', ready: true, operations: [_issue, _sign, _export]),
          size,
        );

        expect(find.text(_en.tillReadinessCase('FR', _en.tillDeclarationNone)), findsOneWidget);
        // supported, with what it rests on
        expect(find.byKey(const ValueKey('counter-readiness-issue_receipt-supported')), findsOneWidget);
        expect(find.textContaining('CGI art. 286 I 3° bis'), findsOneWidget);
        expect(find.textContaining('2018'), findsWidgets);
        expect(find.text(_en.tillReadinessEvidence('pgTAP 520')), findsOneWidget);
        // unavailable: the adapter is missing, said in words
        expect(find.byKey(const ValueKey('counter-readiness-sign_fiscal-unavailable')), findsOneWidget);
        expect(find.text(_en.tillReadinessAdapterMissing), findsOneWidget);
        // unavailable by the registry: its own note, and not the adapter's words
        expect(find.byKey(const ValueKey('counter-readiness-export_fiscal-unavailable')), findsOneWidget);
        expect(find.text('A certified register is needed for this case.'), findsOneWidget);
        // no operation claims a confirmation that no tax professional gave
        expect(find.text(_en.tillReadinessUnconfirmed), findsNWidgets(3));
        expect(find.text(_en.tillReadinessConfirmed), findsNothing);
        expect(find.byKey(const ValueKey('counter-readiness-offline')), findsOneWidget);
        expect(find.byKey(const ValueKey('counter-readiness-no-row')), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('#4371 France under a register obligation: off, it says where to turn the journal on; on, never certified',
          (tester) async {
        const off = TillOperation(operation: 'issue_receipt', outcome: 'unavailable', reason: 'adapter_off', note: '', adapter: 'isca_fr_v1');
        await _pump(
          tester,
          const TillReadiness(country: 'FR', fiscalObligation: 'register_required', ready: false, operations: [off]),
          size,
        );
        expect(find.byKey(const ValueKey('counter-readiness-issue_receipt-unavailable')), findsOneWidget);
        expect(find.text(_en.tillJournalOff), findsOneWidget);
        expect(find.text(_en.tillReadinessAdapterMissing), findsNothing);
        expect(find.text(_en.tillReadinessNotCertified), findsNothing);

        const on = TillOperation(operation: 'issue_receipt', outcome: 'supported', reason: '', note: '', adapter: 'isca_fr_v1');
        await _pump(
          tester,
          const TillReadiness(country: 'FR', fiscalObligation: 'register_required', ready: true, operations: [on, _sign]),
          size,
        );
        expect(find.byKey(const ValueKey('counter-readiness-issue_receipt-not-certified')), findsOneWidget);
        expect(find.text(_en.tillReadinessNotCertified), findsOneWidget);
        expect(find.text(_en.tillJournalOff), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a country the registry does not name: nothing is supported, nothing guessed', (tester) async {
        await _pump(
          tester,
          const TillReadiness(country: 'PT', fiscalObligation: 'register_required', ready: false, operations: []),
          size,
        );

        expect(find.text(_en.tillReadinessCase('PT', _en.tillDeclarationRegister)), findsOneWidget);
        expect(find.text(_en.tillReadinessUnknownCountry('PT')), findsOneWidget);
        expect(find.text(_en.tillReadinessSupported), findsNothing);
        expect(find.byKey(const ValueKey('counter-readiness-offline')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a confirmed row says so', (tester) async {
        const confirmed = TillOperation(
          operation: 'issue_receipt',
          outcome: 'supported',
          reason: '',
          note: '',
          adapter: 'counter_receipt_v1',
          confirmed: true,
        );
        await _pump(
          tester,
          const TillReadiness(country: 'DE', fiscalObligation: 'none', ready: true, operations: [confirmed]),
          size,
        );

        expect(find.text(_en.tillReadinessConfirmed), findsOneWidget);
        expect(find.text(_en.tillReadinessUnconfirmed), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });
  }
}
