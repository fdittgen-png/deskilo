// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refused accounting export that the person can put right carries a button
// to the place: every refusal here with where it leads, or that it leads
// nowhere. The pages are then opened in the app itself, by who may open them.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/not_found/not_found_page.dart';
import 'package:deskilo/app/route_ownership.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/ui/app_snack.dart';
import 'package:deskilo/features/money/application/generic_journal_export.dart';
import 'package:deskilo/features/money/domain/accounting_export_formats.dart';
import 'package:deskilo/features/money/domain/fr_ereporting_capacity.dart';
import 'package:deskilo/features/money/presentation/accounting_export_journal.dart';
import 'package:deskilo/features/money/presentation/accounting_export_refusals.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import 'till_in_returns_fake.dart';

const _button = ValueKey('snack-way-out');
const _keeper = '/money/accounting/chart?step=keeper';
const _accounts = '/money/accounting/chart?step=accounts';
const _identity = '/legal-identity';
const _payments = '/payment-methods';
const _suppliers = '/money/suppliers';
const _purchases = '/money/purchases';
const _customers = '/money/customers';

/// What the export's own questions, asked again, put on the screen.
const _again = 'asked again';

final _parties = {
  'bill': const PostingParty(kind: 'supplier', number: '', name: 'Paper Ltd'),
  'bill-2': const PostingParty(kind: 'supplier', number: '70007', name: 'Chairs Ltd'),
  'invoice': const PostingParty(kind: 'member', number: '', name: 'Ana Kowalczyk'),
};

SafTGap _company(String field) => SafTGap(SafTGapKind.company, field);

/// Every refusal of a posted file: its button's words, and where it leads;
/// null for both where nothing entered in the app would change it.
final _journals = <(String, GenericJournal, String?, String?)>[
  ('no local book', const JournalNeedsLocalBook(), 'Say who keeps the books', _keeper),
  ('kinds of entry without an account', const JournalBlocked(['bank']), 'Complete the accounts', _accounts),
  ('documents that could not be booked', const JournalBlocked([], documents: ['INV-7']), null, null),
  ('nothing booked', const JournalNothingPosted(3), 'Complete the accounts', _accounts),
  ('no address of the business', const JournalWithoutIssuer(1, 'INV-1'), null, null),
  ('unreadable entries', const JournalUnreadable(2), null, null),
  ('no exchange rate', const JournalNeedsRates(['BILL-1 (USD)']), 'Open the purchases', _purchases),
  (
    'opening balances without an account',
    JournalOpeningRefused(FiscalYear.calendar(2025), const ['bank'], cause: const JournalBlocked(['bank'])),
    'Complete the accounts',
    _accounts,
  ),
  (
    'opening balances without a rate',
    JournalOpeningRefused(
      FiscalYear.calendar(2025),
      const ['BILL-1 (USD)'],
      cause: const JournalNeedsRates(['BILL-1 (USD)']),
    ),
    'Open the purchases',
    _purchases,
  ),
  (
    'a supplier without a number in the FEC',
    const JournalRefused([FecBlocker(FecBlock.partyCode, 'Paper Ltd ()')]),
    'Open the suppliers',
    _suppliers,
  ),
  (
    'a member without a number in the FEC',
    const JournalRefused([FecBlocker(FecBlock.partyCode, 'Ana Kowalczyk ()')]),
    null,
    null,
  ),
  (
    'a document without a rate in the FEC',
    const JournalRefused([FecBlocker(FecBlock.missingRate, 'BILL-1')]),
    'Open the purchases',
    _purchases,
  ),
  (
    'another currency than the euro in the FEC',
    const JournalRefused([FecBlocker(FecBlock.currency, 'USD'), FecBlocker(FecBlock.missingRate, 'BILL-1')]),
    null,
    null,
  ),
  for (final field in ['TaxRegistration', 'RegistrationNumber', 'Name', 'Address', 'BuildingNumber'])
    ('SAF-T company field $field', JournalSafTRefused([_company(field)]), 'Open the legal identity', _identity),
  ('SAF-T bank account', JournalSafTRefused([_company('BankAccount')]), 'Open the payment instructions', _payments),
  for (final field in ['TaxAccountingBasis', 'TaxEntity', 'TaxRegistrationNumber', 'Kleinunternehmer_AT'])
    ('SAF-T answer $field', JournalSafTRefused([_company(field)]), 'Enter the details again', _again),
  ('SAF-T country', JournalSafTRefused([_company('Country')]), null, null),
  (
    'SAF-T contact',
    const JournalSafTRefused([SafTGap(SafTGapKind.contact, 'ContactPerson')]),
    'Enter the details again',
    _again,
  ),
  (
    'SAF-T standard account the person confirms',
    const JournalSafTRefused([SafTGap(SafTGapKind.standardAccount, '4000 Rent')], standardsAsked: true),
    'Enter the details again',
    _again,
  ),
  (
    'SAF-T standard account of the reference',
    const JournalSafTRefused([SafTGap(SafTGapKind.standardAccount, '4000 Rent')]),
    null,
    null,
  ),
  (
    'SAF-T supplier without an address',
    const JournalSafTRefused([SafTGap(SafTGapKind.party, '70007 Address')]),
    'Open the suppliers',
    _suppliers,
  ),
  (
    'SAF-T registration number too long',
    const JournalSafTRefused([SafTGap(SafTGapKind.tooLong, 'RegistrationNumber: 123')]),
    'Open the legal identity',
    _identity,
  ),
  (
    'SAF-T contact name too long',
    const JournalSafTRefused([SafTGap(SafTGapKind.tooLong, 'LastName: Long')]),
    'Enter the details again',
    _again,
  ),
  for (final kind in [SafTGapKind.standardTaxCode, SafTGapKind.taxRate, SafTGapKind.tooLong])
    ('SAF-T ${kind.name}', JournalSafTRefused([SafTGap(kind, 'x')]), null, null),
  (
    'the first gap with a place decides',
    JournalSafTRefused([const SafTGap(SafTGapKind.taxRate, 'x'), _company('Name')]),
    'Open the legal identity',
    _identity,
  ),
  (
    'a supplier without a number Sage takes',
    const JournalSageRefused([SageBlocker(SageBlock.accountReference, 'Paper Ltd')]),
    'Open the suppliers',
    _suppliers,
  ),
  (
    'a member without a number Sage takes',
    const JournalSageRefused([SageBlocker(SageBlock.accountReference, 'Ana Kowalczyk')]),
    null,
    null,
  ),
  (
    'a nominal code too long for Sage',
    const JournalSageRefused([SageBlocker(SageBlock.fieldTooLong, '123456789 (> 8)')]),
    'Enter the details again',
    _again,
  ),
  (
    'a document reference too long for Sage',
    const JournalSageRefused([SageBlocker(SageBlock.fieldTooLong, 'INV (> $sageReferenceLength)')]),
    null,
    null,
  ),
  for (final block in [SageBlock.deferredTax, SageBlock.currency, SageBlock.taxCode])
    ('Sage ${block.name}', JournalSageRefused([SageBlocker(block, 'x')]), null, null),
  for (final (block, label, place) in [
    (InterchangeBlock.missingIssuer, 'Say who keeps the books', _keeper),
    (InterchangeBlock.unconvertedCurrency, 'Open the purchases', _purchases),
    (InterchangeBlock.unusableAccount, 'Complete the accounts', _accounts),
    (InterchangeBlock.missingRevision, null, null),
    (InterchangeBlock.unbalancedEntry, null, null),
    (InterchangeBlock.unknownDocument, null, null),
    (InterchangeBlock.sourceTooLong, null, null),
  ])
    ('journal file ${block.name}', JournalInterchangeRefused([InterchangeProblem(block, 'x')]), label, place),
  ('no MWST code', const JournalTaxCodesMissing(['tax:standard']), null, null),
];

/// Why no button follows, for a refusal that nothing entered in the app changes.
const _forMakers = 'Nothing you enter in the app changes this. Report it at';

/// Why no button follows, where the page is closed to the reader.
const _closed = 'The page where this is entered is closed to you';

/// The refusals of [_journals] for the makers of the app. Every other one
/// without a button says all there is: another currency than the file takes, a
/// text too long for it, a newer app, a number the member's own record holds.
const _reported = {
  'documents that could not be booked',
  'no address of the business',
  'SAF-T standard account of the reference',
  'SAF-T standardTaxCode',
  'SAF-T taxRate',
  'Sage taxCode',
  'journal file missingRevision',
  'journal file unbalancedEntry',
  'journal file unknownDocument',
  'no MWST code',
};

/// Every DATEV problem, and the place that puts it right.
final _datev = <(DatevProblem, ExportFix?)>[
  (const DatevConsultantNumber('1'), ExportFix.again),
  (const DatevClientNumber('x'), ExportFix.again),
  (const DatevSachkontenlaenge(3), ExportFix.again),
  (const DatevAccountLength('84000', 4), ExportFix.again),
  (const DatevAutomaticClash(7, '8400'), ExportFix.again),
  (const DatevReferenceTooLong('KOST1', 'x'), ExportFix.again),
  (const DatevReferenceTooLong('Belegfeld 1', 'x'), null),
  (const DatevSupplierNumber('Paper Ltd', ''), ExportFix.suppliers),
  (const DatevCreditorClash('70007', ['a', 'b']), ExportFix.suppliers),
  (const DatevFiscalYearStarts(), ExportFix.bookKeeper),
  (const DatevBooksBlocked(['BILL-1 (USD)']), ExportFix.purchases),
  (const DatevCurrency('USD'), null),
  (const DatevMemberNumber('Ana', ''), null),
  (const DatevDebtorClash('10001', ['a', 'b']), null),
  (const DatevTaxKeyMissing(7, '8300'), null),
];

/// Taps [what] and waits for what follows.
Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// Pumps a small app whose button runs [refuse], with a page at the address of
/// every place an export leads to that shows where it is.
Future<void> _pump(
  WidgetTester tester,
  void Function(BuildContext context) refuse, {
  Set<WorkspaceFeature>? features,
  Set<WorkspacePermission>? permissions,
  bool owner = true,
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  final member = workspace.myMember.copyWith(isOwner: owner);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: Builder(
            builder: (context) => TextButton(onPressed: () => refuse(context), child: const Text('export')),
          ),
        ),
      ),
      for (final path in {
        for (final fix in ExportFix.values)
          if (fix.route case final route?) Uri.parse(route).path,
      })
        GoRoute(path: path, builder: (context, state) => Scaffold(body: Text('at ${state.uri}'))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(permissions ?? WorkspacePermission.values.toSet()),
        myMemberProvider.overrideWith((ref) async => member),
      ],
      child: Consumer(
        // the shell of the app keeps the person's own record read
        builder: (context, ref, child) {
          ref.watch(myMemberProvider);
          return child!;
        },
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, find.text('export'));
  expect(find.byType(SnackBar), findsOneWidget);
}

/// The words of the way out on the notice, null without one.
String? _labelShown(WidgetTester tester) {
  if (find.byKey(_button).evaluate().isEmpty) return null;
  final text = find.descendant(of: find.byKey(_button), matching: find.byType(Text));
  return tester.widget<Text>(text).data;
}

/// Refuses [journal] as an export that asked questions of its own.
void _refuse(BuildContext context, GenericJournal journal) => unawaited(
  exportGenericJournal(
    context,
    () async => journal,
    save: (_) async => fail('a refused file was saved'),
    parties: _parties,
    again: () => AppSnack.info(context, _again),
  ),
);

/// The periods of a business that closed none; a refused export logs nothing.
class _NoPeriods implements BookPeriodRepository {
  @override
  Future<BookPeriodsOverview> fetch(String workspaceId) async => const BookPeriodsOverview();

  @override
  dynamic noSuchMethod(Invocation invocation) => fail('the export called ${invocation.memberName}');
}

/// The whole app of a business in [country] with one invoice and [legalId] as
/// its registration number, for its owner; [off] are switched off.
Future<GoRouter> _app(
  WidgetTester tester,
  String country, {
  String legalId = '',
  Set<WorkspaceFeature> off = const {},
}) async {
  final money = DemoMoney();
  await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: 'member-1', period: '2026-06');
  // taxed, and issued to a customer whose capacity nobody had recorded
  money.invoices[0] = money.invoices[0].copyWith(
    issuedAt: DateTime(2026, 6, 15),
    legalSnapshot: const {'schema': 1, 'buyer_capacity': 'unknown'},
    lines: [for (final l in money.invoices[0].lines) l.copyWith(vatPercent: 20)],
  );
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(
    countryCode: country,
    currencyCode: 'EUR',
    legalId: legalId,
  );
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, workspace: workspace),
        tillSalesLeftOutReaderProvider.overrideWithValue(FakeTill()),
        bookPeriodRepositoryProvider.overrideWithValue(_NoPeriods()),
        enabledFeaturesSyncProvider.overrideWithValue(
          effectiveFeatures(WorkspaceFeature.values.toSet().difference(off)),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider);
}

/// That app with the export sheet of its invoice register open, where it keeps
/// no books, no periods and no accounting systems.
Future<GoRouter> _sheet(WidgetTester tester, String country, {String legalId = ''}) async {
  final router = await _app(
    tester,
    country,
    legalId: legalId,
    off: {
      WorkspaceFeature.accountingBook,
      WorkspaceFeature.accountingPeriods,
      WorkspaceFeature.accountingConnectors,
      WorkspaceFeature.accountingExportProfiles,
    },
  );
  router.go('/invoice-register');
  await tester.pumpAndSettle();
  await _tap(tester, find.byKey(const ValueKey('invoice-accounting-export')));
  return router;
}

/// Chooses [format] in the open sheet.
Future<void> _choose(WidgetTester tester, String format) async {
  final row = find.byKey(ValueKey('accounting-export-$format'));
  await tester.ensureVisible(row);
  await tester.pumpAndSettle();
  await _tap(tester, row);
}

/// Uses the button of the refusal on the screen, which says [label].
Future<void> _use(WidgetTester tester, String? label) async {
  expect(_labelShown(tester), label);
  await _tap(tester, find.byKey(_button));
}

void main() {
  for (final (name, journal, label, place) in _journals) {
    testWidgets('$name: ${place == null ? 'no button' : 'the button leads to $place'}', (tester) async {
      await _pump(tester, (context) => _refuse(context, journal));
      expect(_labelShown(tester), label);
      expect(find.textContaining(_forMakers), _reported.contains(name) ? findsOneWidget : findsNothing);
      expect(find.textContaining(_closed), findsNothing);
      if (place == null) return;
      // it waits for the person
      await tester.pump(const Duration(minutes: 1));
      expect(find.byKey(_button), findsOneWidget);
      await _use(tester, label);
      expect(find.text(place == _again ? _again : 'at $place'), findsOneWidget);
    });
  }

  test('every refusal for the makers of the app is one without a button', () {
    final without = {for (final (name, _, _, place) in _journals) if (place == null) name};
    expect(_reported.difference(without), isEmpty);
  });

  test('a DATEV tax key the app misses, and books it could not post, are for its makers', () {
    for (final (problem, _) in _datev) {
      expect(datevForMakers([problem], const JournalNeedsRates(['BILL-1 (USD)'])), problem is DatevTaxKeyMissing, reason: '${problem.runtimeType}');
    }
    expect(
      datevForMakers(const [DatevBooksBlocked(['BILL-1'])], const JournalBlocked([], documents: ['BILL-1'])),
      isTrue,
    );
  });

  test('every DATEV problem leads to its place, or nowhere', () {
    for (final (problem, fix) in _datev) {
      expect(
        datevFixOf([problem], const JournalNeedsRates(['BILL-1 (USD)'])),
        fix,
        reason: '${problem.runtimeType}',
      );
    }
    expect(datevFixOf([for (final (p, _) in _datev.reversed) p], null), ExportFix.bookKeeper);
  });

  test('a document the e-reporting cannot sort leads to the customers, a line it cannot read nowhere', () {
    ExportFix? of(FrUnresolvedReason reason) => eReportingFixOf([
      FrUnresolved(invoiceId: 'i', number: 'INV-1', reasons: [reason]),
    ]);
    const recorded = {
      FrUnresolvedReason.noFrozenCapacity,
      FrUnresolvedReason.capacityUnknown,
      FrUnresolvedReason.buyerCountryMissing,
      FrUnresolvedReason.buyerVatIdMissing,
      FrUnresolvedReason.tillCustomerUnknown,
    };
    for (final reason in FrUnresolvedReason.values) {
      expect(of(reason), recorded.contains(reason) ? ExportFix.customers : null, reason: reason.name);
    }
  });

  testWidgets('a person who may not open the page reads the refusal without a button', (tester) async {
    await _pump(
      tester,
      (context) => _refuse(context, const JournalNeedsRates(['BILL-1 (USD)'])),
      permissions: {WorkspacePermission.issueInvoices},
      owner: false,
    );
    expect(find.textContaining('BILL-1 (USD)'), findsOneWidget);
    expect(find.textContaining(_closed), findsOneWidget, reason: 'why there is no button');
    expect(_labelShown(tester), isNull);
  });

  testWidgets('the export sheet keeps a place only where the person may open it', (tester) async {
    late Map<String, FormatRefusal> open, closed;
    await _pump(
      tester,
      (context) {
        final refusal = journalRefusalOf(context, const JournalNeedsRates(['BILL-1 (USD)']));
        final fec = exportFormats.firstWhere((f) => f.id == 'fec');
        Map<String, FormatRefusal> shown(ExportFix? Function(ExportFix fix) opens) =>
            formatRefusals([fec], refusal, country: 'FR', hasLocalBook: true, opens: opens);
        open = shown((fix) => openExportFix(context, fix));
        closed = shown((_) => null);
        AppSnack.info(context, 'read');
      },
    );
    expect(open.values.single.fix, ExportFix.purchases);
    expect(closed.values.single.fix, isNull);
    expect(closed.values.single.why, open.values.single.why);
  });

  testWidgets('books that are switched off lead to their switch', (tester) async {
    await _pump(
      tester,
      (context) => _refuse(context, const JournalNeedsLocalBook()),
      features: WorkspaceFeature.values.toSet().difference({WorkspaceFeature.accountingBook}),
    );
    await _use(tester, 'Switch it on');
    expect(find.text('at /features?feature=accountingBook'), findsOneWidget);
  });

  testWidgets('every place opens in the app for the owner', (tester) async {
    final router = await _app(tester, 'FR');
    for (final fix in ExportFix.values) {
      final route = fix.route;
      if (route == null) continue;
      router.go(route);
      await tester.pumpAndSettle();
      expect(currentRouteOf(router).path, Uri.parse(route).path, reason: fix.name);
      expect(find.byType(NotFoundPage), findsNothing, reason: fix.name);
    }
  });

  testWidgets('the FEC without a registration number opens the legal identity', (tester) async {
    final router = await _sheet(tester, 'FR');
    await _choose(tester, 'fec');
    expect(find.textContaining('registration number'), findsOneWidget);
    await _use(tester, 'Open the legal identity');
    expect(currentRouteOf(router).path, _identity);
  });

  testWidgets('the Swiss archive without an export log opens the switch of the book periods', (tester) async {
    final router = await _sheet(tester, 'CH', legalId: 'CHE-123.456.789');
    await _choose(tester, 'bundle');
    await _use(tester, 'Switch it on');
    expect(currentRouteOf(router).toString(), '/features?feature=accountingPeriods');
  });

  for (final (country, format, dialog) in [('FR', 'xero_invoice_csv', 'xero-invoice'), ('DE', 'datev', 'datev-accounts')]) {
    testWidgets('$format with nothing typed asks its questions again', (tester) async {
      await _sheet(tester, country);
      await _choose(tester, format);
      final confirm = find.byKey(ValueKey('$dialog-confirm'));
      await _tap(tester, confirm);
      expect(confirm, findsNothing);
      await _use(tester, 'Enter the details again');
      expect(confirm, findsOneWidget);
    });
  }

  testWidgets('the e-reporting of an unsorted customer opens the customers', (tester) async {
    final router = await _sheet(tester, 'FR');
    await _choose(tester, 'fr_ereporting');
    await _use(tester, 'Open the billing customers');
    expect(currentRouteOf(router).path, _customers);
  });
}
