// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business's own design that cannot be printed is said, once, on whatever
// page is open: with the way to the designer for who may design, as a fact for
// everybody else. The documents go through the paths the app prints with. A
// refused layout of the app's own is nobody's design and is not said.
import 'package:deskilo/app/design_fallback_notice.dart';
import 'package:deskilo/core/files/pdf_glyph_gap_notice.dart' show pdfGlyphGapNotices;
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/presentation/design_fallbacks.dart';
import 'package:deskilo/features/money/presentation/document_pictures.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/printed_design.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

final _en = AppLocalizationsEn();

/// A layout the engine refuses.
const _broken = '<report-layout><body><nosuch/></body></report-layout>';

/// A layout the engine prints.
const _sound = '<report-layout><body><text>x</text></body></report-layout>';

/// Bands the template engine refuses.
const _brokenBands = ReportBands(body: '{% if %}broken');

/// The business the documents are of; [positioned] switches the layouts on.
Workspace _workspace({bool positioned = true}) => Workspace(
  id: 'ws-1', name: 'Test Space', countryCode: 'FR', currencyCode: 'EUR',
  timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'en', environment: 'prod',
  featureFlags: {
    'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true,
    'reportLayouts': positioned, 'letterStandard': false,
  },
);

/// One invoice of one line.
final _invoice = Invoice(
  id: 'i1', workspaceId: 'ws-1', memberId: 'member-1', number: 'INV-2026-0042',
  issuedAt: DateTime(2026, 7, 31), title: '2026-07', period: '2026-07',
  lines: const [InvoiceLine(kind: 'adjustment', label: 'Desk', amountCents: 1000)],
  totalCents: 1000, currency: 'EUR', memberName: 'Ana Martin', memberAddress: '1 Rue Test, 34120 Pezenas',
  workspaceName: 'Test Space', workspaceAddress: '2 Place du Marche, 34120 Pezenas', issuerName: 'Flo',
  signature: 'f' * 64, documentLanguage: 'en', formatLocale: 'en',
);

/// Pumps the app with the notice host over one page, for a business that
/// designed [template]; the person holds [rights]. Returns the page.
Future<(BuildContext, WidgetRef)> _pump(
  WidgetTester tester,
  InvoicePdfTemplate template, {
  Set<WorkspacePermission> rights = const {WorkspacePermission.designDocuments},
  bool designer = true,
}) async {
  late (BuildContext, WidgetRef) page;
  final router = GoRouter(routes: [
    GoRoute(
      path: '/',
      builder: (_, _) => Scaffold(body: Consumer(builder: (context, ref, _) {
        page = (context, ref);
        return const Text('page');
      })),
    ),
    GoRoute(path: '/report-editor', builder: (_, _) => const Scaffold(body: Text('designer'))),
  ]);
  addTearDown(router.dispose);
  designFallbacks.take();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      currentWorkspaceProvider.overrideWith((ref) async => _workspace()),
      enabledFeaturesSyncProvider.overrideWithValue({
        WorkspaceFeature.invoicePdfTemplate, WorkspaceFeature.reportLayouts,
        if (designer) WorkspaceFeature.reportDesigner,
      }),
      myPermissionsProvider.overrideWithValue(rights),
      invoicePdfTemplateProvider.overrideWith((ref) async => template),
    ],
    child: MaterialApp.router(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      routerConfig: router,
      builder: (_, child) => DesignFallbackNoticeHost(router: router, child: child!),
    ),
  ));
  await tester.pumpAndSettle();
  await page.$2.read(invoicePdfTemplateProvider.future);
  await page.$2.read(currentWorkspaceProvider.future);
  return page;
}

/// Makes documents in real time, as fonts are read, then lets the host's wait
/// run out and its notice slide in.
Future<void> _make(WidgetTester tester, Future<void> Function() documents) async {
  await tester.runAsync(() async {
    await documents();
    await Future<void>.delayed(DesignFallbackNoticeHost.settle + const Duration(milliseconds: 100));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// The letter of a kind printed by [layoutXml], which is the business's [own]; its file must come out, and
/// its title, which names a person, stays out of the trace.
Future<void> _letter(WidgetRef ref, String layoutXml, {bool own = true}) async {
  final made = await letterPdfOf(DocumentPictures(ref), (
    report: const RenderedReport(header: [], body: [], footer: []),
    title: 'Agreement Ana Martin', data: const {},
    layoutXml: LayoutDesign(layoutXml, own: own,
        onBands: const BandDesign(ReportBands.empty, own: false, shipped: ReportBands.empty)), images: const {},
  ), kind: 'agreement', pageLabel: 'Page');
  expect(made.bytes, isNotEmpty);
  expect(TraceLogger.instance.entries.map((entry) => entry.message), everyElement(isNot(contains('Ana Martin'))));
}

/// The invoice of a business that designed [template]; its file must come out.
Future<void> _invoiceFile(BuildContext context, InvoicePdfTemplate template, {bool positioned = true}) async {
  final made = await buildInvoicePdfFile(context, _invoice, InvoicePdfFileOptions(
    reference: ActiveTaxReference.current, workspace: _workspace(positioned: positioned), template: template));
  expect(made.bytes, isNotEmpty);
}

void main() {
  final own = find.text(_en.reportOwnDesignNotPrinted);
  final business = find.text(_en.reportBusinessDesignNotPrinted);
  tearDown(() {
    designFallbacks.take();
    pdfGlyphGapNotices.take();
  });

  testWidgets('an own layout that is refused is said to who may design, with the way to the designer', (tester) async {
    final (_, ref) = await _pump(tester, const InvoicePdfTemplate(layouts: {'agreement': _broken}));
    await _make(tester, () => _letter(ref, _broken));
    expect(own, findsOneWidget);
    expect(business, findsNothing);
    await tester.tap(find.text(_en.reportOpenEditor));
    await tester.pumpAndSettle();
    expect(find.text('designer'), findsOneWidget);
  });

  testWidgets('who may not design is told the fact, without a button', (tester) async {
    for (final (rights, designer) in const [
      (<WorkspacePermission>{}, true),
      // Keeps the links of the document library, and could not save a design.
      ({WorkspacePermission.manageDocuments}, true),
      ({WorkspacePermission.designDocuments}, false),
    ]) {
      final (_, ref) = await _pump(tester, const InvoicePdfTemplate(layouts: {'agreement': _broken}),
          rights: rights, designer: designer);
      await _make(tester, () => _letter(ref, _broken));
      expect(business, findsOneWidget);
      expect(own, findsNothing);
      expect(find.text(_en.reportOpenEditor), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('three documents in a row say it once', (tester) async {
    const template = InvoicePdfTemplate(layouts: {'invoice': _broken, 'agreement': _broken});
    final (context, ref) = await _pump(tester, template);
    await _make(tester, () async {
      await _letter(ref, _broken);
      await _invoiceFile(context, template);
      await _letter(ref, _broken);
    });
    expect(own, findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing, reason: 'nothing waits behind it');
  });

  testWidgets('an invoice whose own layout is refused says it', (tester) async {
    const template = InvoicePdfTemplate(layouts: {'invoice': _broken});
    final (context, _) = await _pump(tester, template);
    await _make(tester, () => _invoiceFile(context, template));
    expect(own, findsOneWidget);
  });

  testWidgets('an own design of another language is an own design', (tester) async {
    final (_, ref) = await _pump(tester,
        const InvoicePdfTemplate(translations: {'fr': InvoicePdfTemplate(layouts: {'agreement': _broken})}));
    await _make(tester, () => _letter(ref, _broken));
    expect(own, findsOneWidget);
  });

  testWidgets('a refused layout that is not the business\'s own says nothing', (tester) async {
    final (_, ref) = await _pump(tester, const InvoicePdfTemplate(layouts: {'agreement': _sound}));
    await _make(tester, () => _letter(ref, _broken, own: false));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a letter whose own bands do not render says it', (tester) async {
    final (context, ref) = await _pump(tester, const InvoicePdfTemplate(extraDocs: {'agreement': _brokenBands}));
    await _make(tester, () async => renderLetterDoc(context, ref, docId: 'agreement', data: const {}));
    expect(own, findsOneWidget);
  });

  testWidgets('own bands that stand behind an own layout are not what is printed: nothing is said', (tester) async {
    final (context, ref) = await _pump(tester,
        const InvoicePdfTemplate(extraDocs: {'agreement': _brokenBands}, layouts: {'agreement': _sound}));
    await _make(tester, () async {
      renderLetterDoc(context, ref, docId: 'agreement', data: const {});
      await _letter(ref, _sound);
    });
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('an invoice whose own bands do not render says it; one without a design says nothing', (tester) async {
    final (context, _) = await _pump(tester, InvoicePdfTemplate.empty);
    await _make(tester, () => _invoiceFile(context, InvoicePdfTemplate.empty, positioned: false));
    expect(find.byType(SnackBar), findsNothing);
    await _make(tester, () => _invoiceFile(context, const InvoicePdfTemplate(body: '{% if %}broken'), positioned: false));
    expect(own, findsOneWidget);
  });
}
