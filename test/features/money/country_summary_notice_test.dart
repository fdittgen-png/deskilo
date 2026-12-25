// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What works in a country, in one sentence beside its choice: which sentence each bundled country gets, one banner that
// informs and never warns, the three details behind More, and nothing before the tax reference is ready.
import 'package:deskilo/core/country/country_seed.g.dart';
import 'package:deskilo/core/ui/inline_banner.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/application/jurisdiction/installed_coverage.dart';
import 'package:deskilo/features/money/domain/country_summary.dart';
import 'package:deskilo/features/money/presentation/widgets/country_coverage_notice.dart';
import 'package:deskilo/features/money/presentation/widgets/country_summary_notice.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/test_workspace_context.dart';

final _en = AppLocalizationsEn();

/// The sentence of every country that has more than its invoices; all others are [CountrySummary.invoicesOnly]. A new
/// module of a country changes its line here on purpose.
const _expected = {
  CountrySummary.ready: {'DE', 'ES', 'FR', 'IT', 'CH', 'GB', 'CA'},
  CountrySummary.ownReturn: {'IE', 'PL', 'RO'},
  CountrySummary.noVatReturn: {'US'},
  CountrySummary.invoicesOnly: {
    'AT', 'BE', 'CY', 'EE', 'FI', 'GR', 'HR', 'LT', 'LU', 'LV', 'MT', 'NL', 'PT', 'SI', 'SK', 'BG', 'CZ', 'DK', 'HU', //
    'SE', 'NO',
  },
};

/// A coverage with the three cells a choice rests on, the others unknown.
CountryCoverage _cells(CoverageStatus vat, CoverageStatus eInvoice, CoverageStatus sending) => CountryCoverage(
  country: 'XX',
  reference: ReferenceConfirmation.noRows,
  cells: {
    for (final op in CoverageOperation.values)
      op: CoverageCell(switch (op) {
        CoverageOperation.vatFiling => vat,
        CoverageOperation.einvoiceGeneration => eInvoice,
        CoverageOperation.einvoiceTransmission => sending,
        _ => CoverageStatus.unknown,
      }),
  },
);

/// Draws the notice of [country] as a page of its own that scrolls.
Future<void> _pump(WidgetTester tester, String country, {bool ready = true, Size? size, double? textScale}) => pumpApp(
  tester,
  Scaffold(body: SingleChildScrollView(child: CountrySummaryNotice(country: country))),
  size: size,
  textScale: textScale,
  overrides: [if (ready) testReadyWorkspaceContext()],
);

/// Every banner on the screen.
List<InlineBanner> _banners(WidgetTester tester) => tester.widgetList<InlineBanner>(find.byType(InlineBanner)).toList();

void main() {
  group('which sentence', () {
    test('each bundled country gets the sentence of what the app does there', () {
      final found = <CountrySummary, Set<String>>{};
      for (final country in bundledCountries) {
        final coverage = installedCountryCoverage(country.code, ActiveTaxReference.current.on('2026-12-24'));
        found.putIfAbsent(countrySummaryOf(coverage), () => {}).add(country.code);
      }
      expect(found, _expected);
    });

    test('what is still to confirm or to fill in counts as working', () {
      for (final status in const [
        CoverageStatus.testOnly,
        CoverageStatus.qualified,
        CoverageStatus.stale,
        CoverageStatus.needsSetup,
      ]) {
        expect(countrySummaryOf(_cells(status, status, status)), CountrySummary.ready, reason: status.name);
      }
    });

    test('an unknown VAT rule is never told as "there is no VAT return"', () {
      expect(
        countrySummaryOf(_cells(CoverageStatus.unknown, CoverageStatus.testOnly, CoverageStatus.unknown)),
        CountrySummary.invoicesOnly,
      );
    });

    test('e-invoices are not ready where the country prescribes a platform nothing sends to', () {
      expect(
        countrySummaryOf(_cells(CoverageStatus.testOnly, CoverageStatus.testOnly, CoverageStatus.unavailable)),
        CountrySummary.invoicesOnly,
      );
    });
  });

  group('the notice', () {
    testWidgets('Austria reads one sentence that informs, and no detail', (tester) async {
      await _pump(tester, 'AT');
      final banner = _banners(tester).single;
      expect(banner.severity, InlineBannerSeverity.info);
      expect(banner.text, _en.countrySummaryInvoicesOnly('Austria'));
      expect(banner.text, startsWith('Austria: '));
      expect(find.byType(CoverageNotice), findsNothing);
    });

    testWidgets('More opens the three details in place, Less closes them', (tester) async {
      await _pump(tester, 'AT');
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      expect(
        [for (final n in tester.widgetList<CoverageNotice>(find.byType(CoverageNotice))) n.operation],
        setupCoverageOperations,
      );
      expect({for (final b in _banners(tester)) b.severity}, {InlineBannerSeverity.info});
      expect(find.text('More'), findsNothing);

      await tester.tap(find.text('Less'));
      await tester.pumpAndSettle();
      expect(find.byType(CoverageNotice), findsNothing);
      expect(find.text('More'), findsOneWidget);
    });

    testWidgets('nothing is drawn before the tax reference is ready', (tester) async {
      await _pump(tester, 'AT', ready: false);
      expect(find.byType(CountrySummaryNotice), findsOneWidget);
      expect(find.byType(InlineBanner), findsNothing);
    });

    testWidgets('nothing is drawn for no country', (tester) async {
      await _pump(tester, '');
      expect(find.byType(InlineBanner), findsNothing);
    });

    testWidgets('it fits a phone with text at twice its size, closed and open', (tester) async {
      await _pump(tester, 'DE', size: const Size(390, 844), textScale: 2);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('country-summary-toggle')));
      await tester.pumpAndSettle();
      expect(find.byType(CoverageNotice), findsNWidgets(setupCoverageOperations.length));
      expect(tester.takeException(), isNull);
    });
  });
}
