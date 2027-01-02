// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The report SUITE (#494): the financial agreement, the monthly
// payments report and the workspace report — engine documents with
// their own presets, self-service on the Money tab, sendable per member
// and exportable from workspace settings.
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/price_negotiation.dart';
import 'package:deskilo/features/money/domain/report_data_letters.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_facts_of.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/own_prices_provider.dart';
import 'package:deskilo/features/plan/providers/accessory_providers.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices, seededMoney;
import '../../helpers/screens/report_designer.dart' show pickPreset;

/// Builds the agreement's data model off a floor plan, in English —
/// the document body itself is rendered by the shared report engine, so
/// what a member is DISCLOSED is exactly this line list.
Future<List<Map<String, Object?>>> agreementLines(
  WidgetTester tester,
  FakeFloorPlanRepository plans,
) async {
  List<Map<String, Object?>>? lines;
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(floorPlan: plans),
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Consumer(
          builder: (context, ref, _) {
            // The builder reads the plan providers synchronously, so
            // wait for them here exactly as the screens do.
            final levels = ref.watch(levelsProvider).value;
            if (levels == null) return const SizedBox.shrink();
            for (final level in levels) {
              if (ref.watch(floorPlanProvider(level.id)).value == null) {
                return const SizedBox.shrink();
              }
            }
            // #3680 — the agreement is built only from reads that answered:
            // wait for its prices too, as the letter's warm-up does.
            if (!ref.watch(feeBandsProvider).hasValue ||
                !ref.watch(servicesProvider).hasValue ||
                !ref.watch(packagesProvider).hasValue ||
                !ref.watch(accessoriesProvider()).hasValue) {
              return const SizedBox.shrink();
            }
            // and for the prices of the member the agreement is for
            if (!ref.watch(agreementFactsProvider('member-1')).hasValue) return const SizedBox.shrink();
            lines = (agreementReportData(
              reportStringsFor(context, localeName: 'en'),
              agreementFactsOf(ref, 'member-1'),
              memberName: 'Flo',
              subscriptionPct: 100, reference: ActiveTaxReference.current,
            )['lines'] as List)
                .cast<Map<String, Object?>>();
            return const SizedBox.shrink();
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(lines, isNotNull, reason: 'the agreement data never built');
  return lines!;
}

/// Asks for the agreement while [source] does not answer, then once it does: the message with Retry and no document
/// first, the document after.
Future<void> _failsThenPrints(WidgetTester tester, Override Function(bool Function() answers) source) async {
  var answering = false;
  await pumpInvoices(tester, money: await seededMoney(), overrides: [source(() => answering)]);
  await tester.pageBack();
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('money-face-documents')));
  await tester.pumpAndSettle();
  final agreement = find.byKey(const ValueKey('agreement-report-button'));
  await tester.ensureVisible(agreement);
  await tester.tap(agreement);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  expect(
      find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('This could not be loaded. Try again.')),
      findsOneWidget);
  expect(find.byKey(const ValueKey('member-doc-quick')), findsNothing);
  expect(tester.takeException(), isNull);

  answering = true;
  await tester.tap(find.byKey(const ValueKey('print-read-retry')));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  expect(find.byKey(const ValueKey('member-doc-quick')), findsOneWidget);
  expect(tester.takeException(), isNull);
}

void main() {
  group('the three new documents ship professional and legacy presets (#494)', () {
    for (final doc in ['agreement', 'payments', 'workspace']) {
      test(doc, () {
        final presets = presetsForDoc(doc, englishL10n);
        expect(presets.map((p) => p.id),
            ['professional', 'classic', 'simple', 'verbose', 'formal']);
        expect(presets.first.bands.header,
            defaultBandsForDoc(doc, englishL10n).header);
        expect(defaultBandsForDoc(doc, englishL10n).hasBands, isTrue);
      });
    }
  });

  testWidgets(
      'the agreement DISCLOSES a bookable desk price (#638) beside the '
      'office one — a member cannot be charged a price their own '
      'agreement never named', (tester) async {
    final plans = FakeFloorPlanRepository()..seedSmallPlan();
    plans.desks[0] = plans.desks[0]
        .copyWith(bookableAsWhole: true, priceCents: 1800);
    plans.offices[0] = plans.offices[0]
        .copyWith(bookableAsWhole: true, priceCents: 4200);

    final lines = await agreementLines(tester, plans);
    final labels = [for (final l in lines) l['label'] as String];

    expect(
      labels,
      contains('Window desk — Desk reservations'),
      reason: 'desks are priced, billed and shown on the bill',
    );
    expect(labels, contains('Main room — Office reservations'));
    final desk = lines.firstWhere(
        (l) => (l['label'] as String).startsWith('Window desk'));
    expect(desk['amount'], contains('18'));
  });

  testWidgets('a desk that is not bookable as a whole, or free, stays '
      'off the agreement (#638)', (tester) async {
    final plans = FakeFloorPlanRepository()..seedSmallPlan();
    // Priced but not offered as a whole: nothing to disclose.
    plans.desks[0] = plans.desks[0].copyWith(priceCents: 1800);

    final lines = await agreementLines(tester, plans);

    expect(
      [for (final l in lines) l['label'] as String],
      isNot(contains(startsWith('Window desk'))),
    );
  });

  test('extraDocs round-trip through the template jsonb (#494)', () {
    const template = InvoicePdfTemplate(extraDocs: {
      'agreement': ReportBands(header: '# A'),
      'workspace': ReportBands(body: 'B'),
    });
    final restored = InvoicePdfTemplate.fromJson(
        template.toJson().cast<String, dynamic>());
    expect(restored.docBands('agreement')!.header, '# A');
    expect(restored.docBands('workspace')!.body, 'B');
    expect(restored.docBands('payments'), isNull);
    // withDoc replaces one and keeps the rest.
    final next =
        restored.withDoc('payments', const ReportBands(header: '# P'));
    expect(next.docBands('agreement')!.header, '# A');
    expect(next.docBands('payments')!.header, '# P');
  });

  testWidgets('the editor lists the three documents as chips and saves '
      'their bands into extraDocs (#494)', (tester) async {
    final money = await pumpInvoices(tester, money: await seededMoney());

    await tapInvoicingTool(tester, 'invoice-template-button');
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-doc-agreement')));
    await tester
        .tap(find.byKey(const ValueKey('invoice-template-doc-agreement')));
    await tester.pumpAndSettle();
    await pickPreset(tester, 'simple');
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-save')));
    await tester.tap(find.byKey(const ValueKey('invoice-template-save')));
    await tester.pumpAndSettle();

    final agreement = money.pdfTemplate.docBands('agreement');
    expect(agreement, isNotNull);
    expect(agreement!.header, contains('{{ document_title }}'));
    // The invoice's own bands stayed untouched.
    expect(money.pdfTemplate.invoiceBands.hasBands, isFalse);
  });

  // #3680 — the agreement awaits its sources: one that did not answer ends
  // in the read-failed message with Retry, never an uncaught error and never
  // a document; Retry prints it once the source answers.
  testWidgets('a failed source ends in the message with Retry, not in a '
      'document', (tester) async {
    await _failsThenPrints(tester, (answers) => servicesProvider.overrideWith((ref) async {
          if (!answers()) throw StateError('offline');
          return const <ServiceItem>[];
        }));
  });

  testWidgets('a deal that cannot be read stops the document; no price of the catalogue stands in for it', (tester) async {
    await _failsThenPrints(tester, (answers) => priceNegotiationProvider.overrideWith((ref, memberId) async {
          if (!answers()) throw StateError('offline');
          return const PriceNegotiation(defaultFeeCents: 0, defaultOverageFeeCents: 0);
        }));
  });

  testWidgets('the Money tab offers the self-service documents with '
      'quick view / download / share (#494)', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    // Back to the Money tab root (pumpInvoices navigates to /invoices).
    await tester.pageBack();
    await tester.pumpAndSettle();

    // #720 — the reports live on the Documents face.
    await tester.tap(find.byKey(const ValueKey('money-face-documents')));
    await tester.pumpAndSettle();
    // the buttons stand below the member's own prices, which grow with the catalogue
    await tester.scrollUntilVisible(find.byKey(const ValueKey('payments-report-button')), 200,
        scrollable: find.byType(Scrollable).last);
    expect(find.byKey(const ValueKey('payments-report-button')),
        findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('agreement-report-button')));
    await tester.pump();
    expect(find.byKey(const ValueKey('agreement-report-button')),
        findsOneWidget);

    await tester
        .tap(find.byKey(const ValueKey('agreement-report-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('member-doc-quick')), findsOneWidget);
    expect(find.byKey(const ValueKey('member-doc-download')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('member-doc-share')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('member-doc-quick')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-quick-preview')),
        findsOneWidget);
    // #496 — the DE fixture workspace resolves the document language to
    // German: nothing is agreed with this member, so the document is a Preisübersicht.
    expect(find.textContaining(RegExp('preisübersicht', caseSensitive: false)), findsWidgets);
  });
}
