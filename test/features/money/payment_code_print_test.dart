// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payment code on paper: an invoice and a reminder in euros carry it with
// its words and the amount left to pay, in each way the app draws them, and
// never on one page more than without it.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/banded_letter_pdf.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/invoice_payment_code.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/payment_term_profile_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

const _scan = 'Scan with your bank app';

/// An invoice of [totalCents] over [lines] equal lines.
Invoice _invoice({int totalCents = 373680, int lines = 1, String currency = 'EUR'}) => Invoice(
  id: 'i1',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'INV-2026-0042',
  issuedAt: DateTime(2026, 7, 31),
  title: '2026-07',
  period: '2026-07',
  lines: [
    for (var i = 0; i < lines; i++)
      InvoiceLine(kind: 'adjustment', label: 'Desk ${i + 1}', amountCents: totalCents ~/ lines),
  ],
  totalCents: totalCents,
  currency: currency,
  memberName: 'Ana Martin',
  memberAddress: '1 Rue Test, 34120 Pezenas',
  workspaceName: 'Test Space',
  workspaceAddress: '2 Place du Marche, 34120 Pezenas',
  issuerName: 'Flo',
  signature: 'f' * 64,
  documentLanguage: 'en',
  formatLocale: 'en',
);

/// The part payment that leaves 1,559.20.
final _part = InvoiceMatch(
  invoiceId: 'i1', paidCents: 217760, resolution: 'under_accepted', matchedAt: DateTime(2026, 8, 10));

Workspace _workspace({bool positioned = true, String iban = 'FR76 3000 1007 9412 3456 7890 185'}) => Workspace(
  id: 'ws-1', name: 'Test Space', countryCode: 'FR', currencyCode: 'EUR',
  timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'en', environment: 'prod',
  paymentInstructions: {'iban': iban},
  featureFlags: {
    'invoicePdfTemplate': true, 'reportDesigner': true, 'invoicing': true,
    'reportLayouts': positioned, 'letterStandard': positioned,
  },
);

/// [invoice] printed through the app's own document path.
Future<Uint8List> _print(
  WidgetTester tester,
  Invoice invoice, {
  InvoiceMatch? match,
  bool positioned = true,
  bool known = true,
  String iban = 'FR76 3000 1007 9412 3456 7890 185',
}) async {
  Uint8List? bytes;
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => TextButton(
        key: const ValueKey('go'),
        onPressed: () async {
          final pdf = await buildInvoicePdfFile(
            context,
            invoice,
            InvoicePdfFileOptions(
              reference: ActiveTaxReference.current,
              workspace: _workspace(positioned: positioned, iban: iban),
              copy: true,
              balance: invoiceBalanceOf(invoice, match),
              owed: known ? invoiceBalanceOf(invoice, match) : null,
            ),
          );
          bytes = Uint8List.fromList(pdf.bytes);
        },
        child: const Text('go'),
      ),
    ),
  ));
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const ValueKey('go')));
    await untilReal(() => bytes != null, what: 'the invoice PDF build');
  });
  return bytes!;
}

/// The app's own letter in [cut], from its file.
pw.Font _font(String cut) =>
    pw.Font.ttf(File('assets/fonts/Roboto-$cut.ttf').readAsBytesSync().buffer.asByteData());

/// The reminder letter the app sends, with [matches] as the read of the payments.
Future<Uint8List> _remind(WidgetTester tester, Future<Map<String, InvoiceMatch>> Function() matches) async {
  Uint8List? bytes;
  await tester.pumpWidget(ProviderScope(
    retry: (_, _) => null,
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), money: DemoMoney()),
      currentWorkspaceProvider.overrideWith((ref) async => _workspace()),
      invoicesProvider.overrideWith((ref) async => [_invoice()]),
      invoiceMatchesProvider.overrideWith((ref) => matches()),
      dunningRulesProvider.overrideWith((ref) async => const DunningRules()),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Consumer(
        builder: (context, ref, _) => TextButton(
          key: const ValueKey('go'),
          onPressed: () async {
            // asked for first and not awaited: it answers while the others are read, or it does not
            ref.read(invoiceMatchesProvider);
            await ref.read(currentWorkspaceProvider.future);
            await ref.read(invoicesProvider.future);
            await ref.read(invoicePdfTemplateProvider.future);
            await ref.read(dunningRulesProvider.future);
            await ref.read(documentPaymentTermProfilesProvider.future);
            await ref.read(workspaceMembersProvider.future);
            if (!context.mounted) return;
            final pdf = await buildReminderPdfFile(
                context, ref, _invoice(), level: 1, reference: ActiveTaxReference.current);
            bytes = Uint8List.fromList(pdf.bytes);
          },
          child: const Text('go'),
        ),
      ),
    ),
  ));
  await tester.tap(find.byKey(const ValueKey('go')));
  await untilRealAndPumped(tester, () => bytes != null, what: 'the reminder PDF build');
  return bytes!;
}

String _textOf(Uint8List pdf) => pdfPageLines(pdf).join(' ');

void main() {
  for (final positioned in [true, false]) {
    final how = positioned ? 'letter' : 'plain sheet';

    testWidgets('$how: the code with its words and what is left to pay, on one page', (tester) async {
      final pdf = await _print(tester, _invoice(), match: _part, positioned: positioned);
      expect(_textOf(pdf), contains(_scan));
      expect(RegExp(r'1,559\.20').allMatches(_textOf(pdf)).length, greaterThanOrEqualTo(2));
      expect(pdfPageLines(pdf), hasLength(1));
    });

    testWidgets('$how: no code in another currency, when paid or without an account', (tester) async {
      final paid = InvoiceMatch(
        invoiceId: 'i1', paidCents: 373680, resolution: 'exact', matchedAt: DateTime(2026, 8, 10));
      expect(_textOf(await _print(tester, _invoice(currency: 'CHF'), positioned: positioned)), isNot(contains(_scan)));
      expect(_textOf(await _print(tester, _invoice(), match: paid, positioned: positioned)), isNot(contains(_scan)));
      expect(_textOf(await _print(tester, _invoice(), iban: '', positioned: positioned)), isNot(contains(_scan)));
      expect(_textOf(await _print(tester, _invoice(), known: false, positioned: positioned)), isNot(contains(_scan)),
          reason: 'payments that were not read are not zero');
    });

    testWidgets('$how: the code never costs a page', (tester) async {
      for (final lines in [1, 6, 10, 14, 18, 22, 30]) {
        final invoice = _invoice(totalCents: 3000 * lines, lines: lines);
        final coded = await _print(tester, invoice, positioned: positioned);
        final plain = await _print(tester, invoice, iban: '', positioned: positioned);
        expect(pdfPageLines(coded).length, pdfPageLines(plain).length, reason: '$lines lines');
        expect(pdfPageCount(coded), pdfPageLines(coded).length, reason: 'the pages counted');
      }
    });
  }

  test('what is owed is unknown until both reads answered', () {
    const reading = AsyncLoading<Map<String, InvoiceMatch>>();
    final failed = AsyncError<Map<String, InvoiceMatch>>(StateError('no answer'), StackTrace.empty);
    final all = AsyncData([_invoice()]);
    expect(knownBalanceOf(_invoice(), all, reading), isNull);
    expect(knownBalanceOf(_invoice(), all, failed), isNull);
    expect(knownBalanceOf(_invoice(), const AsyncLoading(), const AsyncData({})), isNull);
    expect(knownBalanceOf(_invoice(), all, AsyncData({'i1': _part}))!.stillDueCents, 155920);
  });

  testWidgets('the reminder the app sends: the code once the payments are read, none when they were not', (tester) async {
    expect(_textOf(await _remind(tester, () async => {'i1': _part})), contains(_scan));
    await tester.pumpWidget(const SizedBox());
    expect(_textOf(await _remind(tester, () => Future.error(StateError('no answer')))), isNot(contains(_scan)));
    await tester.pumpWidget(const SizedBox());
    expect(_textOf(await _remind(tester, () => Completer<Map<String, InvoiceMatch>>().future)), isNot(contains(_scan)));
  });

  test('a reminder asks for what is left, beside its small print', () async {
    final l10n = AppLocalizationsEn();
    final report = renderReportBands(bands: defaultReminderBands(2, l10n), data: const {
      'member': 'Ana Martin', 'number': 'INV-2026-0042', 'issued': '31 Jul 2026',
      'workspace': 'Test Space', 'total': '€3,736.80', 'remaining_to_pay': '€1,559.20',
      'paid_so_far': '€2,177.60', 'credited': '', 'late_penalty': 'Late payment interest: 12 %',
      'days_open_text': 'open for 30 days', 'reminder_level': '2',
    })!;
    BandedLetter letter(InvoiceMatch? match) => BandedLetter(
      report: report, pageLabel: 'Page', documentTitle: 'Reminder',
      baseFont: _font('Regular'), boldFont: _font('Bold'),
      paymentCode: printedPaymentCode(
        paymentCodeOf(_invoice(), invoiceBalanceOf(_invoice(), match), _workspace()), 'EUR', l10n, 'en'),
    );
    final pdf = await letter(_part).toPdf();
    expect(_textOf(pdf), contains(_scan));
    expect(pdfPageLines(pdf), hasLength(1));
  });
}
