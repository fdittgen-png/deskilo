// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The country coverage cell where the owner decides and where the operation runs: one sentence per status with the
// reason and the next action, an unknown obligation never read as optional, the connector named in words, the till's
// cell read from the server's own answer with nothing added, and nothing drawn before a tax reference is ready.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_coverage.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/einvoice_providers.dart';
import 'package:deskilo/features/money/presentation/counter_readiness_panel.dart';
import 'package:deskilo/features/money/presentation/widgets/country_coverage_notice.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart'
    show TaxReferenceSet;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_workspace_context.dart';

final _en = AppLocalizationsEn();

CountryCoverage _with(
  CoverageOperation op,
  CoverageCell cell, {
  String country = 'IT',
}) => CountryCoverage(
  country: country,
  reference: ReferenceConfirmation.noRows,
  cells: {
    for (final o in CoverageOperation.values)
      o: o == op ? cell : const CoverageCell(CoverageStatus.unknown),
  },
);

TillOperation _op(
  String operation, {
  bool supported = true,
  String reason = '',
}) => TillOperation(
  operation: operation,
  outcome: supported ? 'supported' : 'unavailable',
  reason: reason,
  note: '',
);

String _bannerText(WidgetTester tester, Finder banner) => tester
    .widgetList<Text>(find.descendant(of: banner, matching: find.byType(Text)))
    .map((t) => t.data ?? '')
    .join(' ');

/// Words of this project's own workshop, by language: nobody who runs a business reads them.
const _workshopWords = {
  'en': ['return file', 'invoice file', 'the file', 'catalogue', 'module', 'installed', 'tax reference', 'qualified', 'stale', 'test only', 'authority'],
  'de': ['Datei', 'Katalog', 'Modul', 'installiert', 'Steuerreferenz', 'qualifiziert', 'veraltet', 'nur getestet', 'Behörde'],
  'fr': ['fichier', 'catalogue', 'module', 'installé', 'référence fiscale', 'qualifié', 'périmé', 'en test'],
  'es': ['fichero', 'catálogo', 'módulo', 'instalado', 'referencia fiscal', 'cualificado', 'desactualizado', 'en pruebas'],
  'it': ['file', 'catalogo', 'modulo', 'installato', 'riferimento fiscale', 'qualificato', 'superato', 'in prova'],
};

Finder _keyPrefix(String prefix) => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith(prefix),
);

Future<void> _openConfig(WidgetTester tester, String country) async {
  await tester.binding.setSurfaceSize(const Size(800, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(
    countryCode: country,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        money: DemoMoney(),
        workspace: workspace,
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push('/einvoice-config'),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('the sentence', () {
    test('an unknown obligation says it is not optional and who to ask', () {
      final text = coverageText(
        _en,
        _with(
          CoverageOperation.einvoiceTransmission,
          const CoverageCell(CoverageStatus.unknown),
        ),
        CoverageOperation.einvoiceTransmission,
      );
      expect(
        text,
        allOf(
          startsWith(_en.coverageOpEinvoiceTransmission),
          contains('do not take it as optional'),
        ),
      );
    });

    for (final MapEntry(key: language, value: words) in _workshopWords.entries) {
      test('every status of every operation is told without a word of the workshop: $language', () async {
        final l10n = await AppLocalizations.delegate.load(Locale(language));
        const details = {
          CoverageOperation.einvoiceGeneration: 'en16931Ubl',
          CoverageOperation.einvoiceTransmission: 'peppol, mandate from 2027-01-01',
        };
        for (final op in [
          ...setupCoverageOperations,
          CoverageOperation.counterSale,
          CoverageOperation.fiscalCounterSale,
        ]) {
          for (final status in CoverageStatus.values) {
            final text = coverageText(l10n, _with(op, CoverageCell(status, details[op] ?? '')), op);
            for (final word in [...words, 'en16931Ubl', 'mandate from', '()']) {
              expect(text.toLowerCase(), isNot(contains(word.toLowerCase())), reason: '${op.name}, ${status.name}');
            }
          }
        }
      });
    }

    test('the format of an e-invoice is named as its trade names it', () {
      String text(String detail) => coverageText(
        _en,
        _with(CoverageOperation.einvoiceGeneration, CoverageCell(CoverageStatus.testOnly, detail)),
        CoverageOperation.einvoiceGeneration,
      );
      expect(text('fatturaPa'), contains('(FatturaPA)'));
      expect(text('en16931Ubl'), contains('(EN 16931, UBL)'));
    });

    test('the VAT return names the country, not its code', () {
      final text = coverageText(
        _en,
        _with(CoverageOperation.vatFiling, const CoverageCell(CoverageStatus.unavailable), country: 'IE'),
        CoverageOperation.vatFiling,
      );
      expect(text, _en.coverageVatFilingUnavailable('Ireland'));
    });

    test('a connector is named in words; the English detail of a mandate never reaches the sentence', () {
      final text = coverageText(
        _en,
        _with(
          CoverageOperation.einvoiceTransmission,
          const CoverageCell(
            CoverageStatus.testOnly,
            'peppol, mandate from 2027-01-01',
          ),
        ),
        CoverageOperation.einvoiceTransmission,
      );
      expect(
        text,
        allOf(
          contains(_en.eInvoiceProviderPeppol),
          isNot(contains('mandate from')),
        ),
      );
    });

    test('needs setup names the national connector and where to set it up', () {
      final text = coverageText(
        _en,
        _with(
          CoverageOperation.einvoiceTransmission,
          const CoverageCell(CoverageStatus.needsSetup, 'it_sdi'),
        ),
        CoverageOperation.einvoiceTransmission,
      );
      expect(
        text,
        allOf(
          contains(_en.eInvoiceProviderItSdi),
          contains('e-invoicing platform settings'),
        ),
      );
    });

    test('VAT filing keeps its own sentences, without the internal name of its writer', () {
      final text = coverageText(
        _en,
        _with(
          CoverageOperation.vatFiling,
          const CoverageCell(CoverageStatus.testOnly, 'fr.vat_filing 2025'),
        ),
        CoverageOperation.vatFiling,
      );
      expect(text, _en.coverageVatFilingTestOnly);
      expect(text, isNot(contains('vat_filing')));
    });

    test(
      'only tested, qualified and not applicable are settled; unknown warns',
      () {
        expect(coverageSettled(CoverageStatus.testOnly), isTrue);
        expect(coverageSettled(CoverageStatus.unknown), isFalse);
        expect(coverageSettled(CoverageStatus.needsSetup), isFalse);
      },
    );
  });

  group('the connector stored', () {
    test("Italy's transmission is set up only by its national connector", () {
      expect(
        transmissionConnectorConfigured(
          'IT',
          configured: true,
          provider: EInvoiceProvider.itSdi,
        ),
        isTrue,
      );
      expect(
        transmissionConnectorConfigured(
          'IT',
          configured: true,
          provider: EInvoiceProvider.generic,
        ),
        isFalse,
      );
      expect(
        transmissionConnectorConfigured(
          'IT',
          configured: false,
          provider: EInvoiceProvider.itSdi,
        ),
        isFalse,
      );
    });
  });

  group("the till's answer", () {
    test(
      'a declaration picks its cell; one this app does not know picks none',
      () {
        expect(counterOperationOf('none'), CoverageOperation.counterSale);
        expect(
          counterOperationOf('register_required'),
          CoverageOperation.fiscalCounterSale,
        );
        expect(counterOperationOf('later'), isNull);
      },
    );

    test('supported and unconfirmed rows read tested only; a missing row reads unknown, never unavailable', () {
      CoverageStatus status(List<TillOperation> ops) =>
          installedCountryCoverage(
            'FR',
            const TaxReferenceSet([]),
            evidence: counterEvidenceOf(
              TillReadiness(
                country: 'FR',
                fiscalObligation: 'none',
                ready: true,
                operations: ops,
              ),
            ),
          )[CoverageOperation.counterSale].status;
      expect(
        status([_op('issue_receipt'), _op('reconcile_tender')]),
        CoverageStatus.testOnly,
      );
      expect(
        status([_op('issue_receipt', supported: false, reason: 'no_row')]),
        CoverageStatus.unknown,
      );
      expect(
        status([_op('issue_receipt', supported: false, reason: 'unavailable')]),
        CoverageStatus.unavailable,
      );
    });

    testWidgets(
      'the readiness panel shows the cell of the declared case, and none for an unknown declaration',
      (tester) async {
        Future<void> pump(String declaration) => pumpApp(
          tester,
          Scaffold(
            body: SingleChildScrollView(
              child: CounterReadinessPanel(
                items: const AsyncValue.data(1),
                readiness: TillReadiness(
                  country: 'FR',
                  fiscalObligation: declaration,
                  ready: true,
                  operations: [_op('issue_receipt'), _op('reconcile_tender')],
                ),
              ),
            ),
          ),
          size: const Size(390, 844),
          overrides: standardTestOverrides(),
        );
        await pump('none');
        expect(
          find.byKey(const ValueKey('coverage-counterSale-testOnly')),
          findsOneWidget,
        );
        await pump('later');
        expect(_keyPrefix('coverage-'), findsNothing);
      },
    );
  });

  group('the notices over the workspace reference', () {
    testWidgets(
      'a catalogue-only country says so for each operation of the choice',
      (tester) async {
        await pumpApp(
          tester,
          const Scaffold(
            body: CountryCoverageNotices(
              country: 'BE',
              operations: setupCoverageOperations,
            ),
          ),
          overrides: [testReadyWorkspaceContext()],
        );
        for (final op in setupCoverageOperations) {
          expect(
            find.byKey(ValueKey('coverage-${op.name}-catalogueOnly')),
            findsOneWidget,
          );
        }
      },
    );

    testWidgets('nothing is drawn before the reference is ready', (
      tester,
    ) async {
      await pumpApp(
        tester,
        const Scaffold(
          body: CountryCoverageNotices(
            country: 'BE',
            operations: setupCoverageOperations,
          ),
        ),
      );
      expect(_keyPrefix('coverage-'), findsNothing);
    });
  });

  group('the connector settings', () {
    testWidgets(
      'an Italian space with no connector stored reads that SdI needs setup',
      (tester) async {
        await _openConfig(tester, 'IT');
        final banner = find.byKey(
          const ValueKey('coverage-einvoiceTransmission-needsSetup'),
        );
        expect(banner, findsOneWidget);
        expect(
          _bannerText(tester, banner),
          contains(_en.eInvoiceProviderItSdi),
        );
      },
    );
  });
}
