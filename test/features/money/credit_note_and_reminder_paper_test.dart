// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A credit note says which invoice it corrects and why, and asks for nothing; a
// reminder says since when a payment is late, until when it is awaited now, and
// where it goes.
import 'dart:typed_data';

import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/invoice_actions.dart' show requireWorkspaceTaxReference;
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/money/presentation/invoice_pdf_actions.dart' show invoiceShareOptions;
import 'package:deskilo/features/money/presentation/paper_file_name.dart';
import 'package:deskilo/features/money/presentation/report_defaults_reminder.dart';
import 'package:deskilo/features/money/presentation/report_preset_style.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';

import '../../helpers/business_letters.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pdf_text.dart';

/// [text] without blanks and capitals: a PDF breaks a line where it has to.
String _bare(String text) => text.replaceAll(RegExp(r'\s+'), '').toLowerCase();

/// The day [days] from the day of the tests, as a French letter writes it.
String _day(int days) => DateFormat.yMMMd('fr').format(DateTime(kTestNow.year, kTestNow.month, kTestNow.day + days));

/// The invoice F-2026-1, due twelve days ago, and the credit note on it.
final _invoice = Invoice(
  id: 'i1', workspaceId: 'ws-1', memberId: 'c-1', number: 'F-2026-1',
  issuedAt: DateTime(kTestNow.year, kTestNow.month, kTestNow.day - 42),
  dueOn: DateTime(kTestNow.year, kTestNow.month, kTestNow.day - 12),
  title: '2026-09', period: '2026-09',
  lines: const [InvoiceLine(kind: 'adjustment', label: 'Bureau', amountCents: 6000)],
  totalCents: 6000, currency: 'EUR', memberName: 'Zoé Lumière', memberAddress: '3 rue des Arts, 34120 Pezenas',
  workspaceName: 'Atelier du Port', workspaceAddress: '2 Place du Marche, 34120 Pezenas', issuerName: 'Flo',
  signature: 'f' * 64, documentLanguage: 'fr', formatLocale: 'fr',
);
final _credit = _invoice.copyWith(
  id: 'a1', number: 'A-2026-1', creditOfInvoiceId: 'i1', correctionReason: 'Bureau jamais occupé', issuedAt: kTestNow,
  lines: const [InvoiceLine(kind: 'adjustment', label: 'Bureau', amountCents: -6000)], totalCents: -6000,
);

/// The French business with an account to be paid into, and the page its papers are made from. Its papers are the
/// letter of the [standard], drawn to the millimetre, or the shipped bands.
Future<(BuildContext, WidgetRef)> _business(WidgetTester tester, {required bool standard}) async {
  final page = await pumpLetterBusiness(tester,
      standard: standard, invoices: [_credit, _invoice], payment: const {'iban': 'FR7630006000011234567890189', 'bic': 'AGRIFRPP'});
  await page.ref.read(invoicesProvider.future);
  return (page.context, page.ref);
}

/// The text of the PDF [bytes], and its name.
(String, String) _read(({List<int> bytes, String fileName}) file) =>
    (_bare(pdfPageLines(Uint8List.fromList(file.bytes)).join(' ')), file.fileName);

void main() {
  for (final standard in [false, true]) {
    final drawn = standard ? 'as the standard letter' : 'as the shipped bands';
    testWidgets('a credit note $drawn names the invoice it corrects, its day and the reason, and asks for no payment', (tester) async {
      final (context, ref) = await _business(tester, standard: standard);
      late (String, String) read;
      await tester.runAsync(() async {
        final words = await l10nForLanguage('fr');
        if (!context.mounted) return;
        final made = await buildInvoicePdfFile(context, _credit, invoiceShareOptions(context, ref, _credit, const [], words: words));
        read = _read((bytes: made.bytes, fileName: await invoiceFileName(ref, _credit)));
      });
      final (paper, name) = read;
      for (final said in ['Avoir', 'A-2026-1', 'Avoir sur la facture F-2026-1 du ${_day(-42)}', 'Bureau jamais occupé']) {
        expect(paper, contains(_bare(said)), reason: said);
      }
      for (final gone in ['Échéance', 'Règlement à réception', 'Pénalités de retard', 'Indemnité forfaitaire', 'escompte', 'IBAN']) {
        expect(paper, isNot(contains(_bare(gone))), reason: gone);
      }
      expect(name, matches(r'^avoir-a-2026-1-zoe-lumiere-\d{4}-\d\d-\d\d\.pdf$'));
    });

    testWidgets('a reminder $drawn says the due day, the days late, the new deadline and the account', (tester) async {
      final (context, ref) = await _business(tester, standard: standard);
      late (String, String) read;
      await tester.runAsync(() async {
        final made = await buildReminderPdfFile(context, ref, _invoice, level: 2, reference: requireWorkspaceTaxReference(ref));
        read = _read((bytes: made.bytes, fileName: made.fileName));
      });
      final (paper, name) = read;
      for (final said in [
        'Échéance ${_day(-12)}', 'En retard de 12 jours', 'Merci de régler au plus tard le ${_day(14)}.',
        'IBAN FR7630006000011234567890189', 'BIC AGRIFRPP', '60,00 €',
      ]) {
        expect(paper, contains(_bare(said)), reason: said);
      }
      expect(name, matches(r'^relance-2-f-2026-1-zoe-lumiere-\d{4}-\d\d-\d\d\.pdf$'));
    });
  }

  test('every form of the reminder asks for the same: the due day, the delay, the deadline and the account', () async {
    final words = await l10nForLanguage('fr');
    for (final style in ReportPresetStyle.values) {
      final ReportBands(:body) = reminderPresetBands(1, words, style);
      for (final key in ['due_date', 'days_late_text', 'new_deadline', 'iban']) {
        expect(body, contains('{{ $key }}'), reason: '${style.name}: $key');
      }
    }
  });
}
