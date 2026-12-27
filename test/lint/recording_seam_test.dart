// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1514 — the seam is CLOSED, and this is what keeps it closed.
//
// Filming mode substitutes invented people at the data seam (ADR 0032).
// Adding a screen cannot leak, because a screen reads a provider and the
// provider has already been through the seam. Adding a PROVIDER could —
// a new one that fetches people straight from a repository would render
// the real thing and nothing would say so.
//
// So the reads that carry people are enumerated here, and every file in
// `lib/` that performs one must either go through the seam or be named
// below with the reason it does not. A new call site in a file that does
// neither fails this test, which is the difference between this and the
// mechanism it replaces: the blur's correctness depended on a dozen
// providers remembering something, and nothing checked.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'recorded_reads.dart';

/// A file has been through the seam when it names it. The seam is a
/// handful of pure functions, so naming one is naming the thing.
const List<String> _seamMarkers = [
  'recordingName',
  'recordingIdentity',
  'recordingProfile',
  'recordingPractitioner',
  'recordingPrivacyProvider',
  '_recordingOn',
  'shownWithSuppliers',
  'shownWithSupplierNames',
];

/// Files that read a person and deliberately do NOT substitute.
///
/// Each one is a deliberate answer, not an oversight. An export
/// writes a FILE rather than a frame, and an export taken while filming
/// mode is on must carry the truth: an accounting export or a data
/// portability answer made of invented people would be a data bug
/// wearing a privacy feature.
const Map<String, String> _exempt = {
  'lib/app/finance_hosts_wiring.dart':
      'captures only the member id for an owned command; renders no personal fields',
  'lib/core/demo/demo_city_commerce_overrides.dart':
      'counts the leases, assets and orders of the Demo; answers with numbers, no name',
  'lib/core/demo/seed/demo_counterpart_seed.dart':
      'keeps who switched a link on, as the server does; the switch shows the name through filmedName',
  'lib/core/demo/demo_finance_commands.dart':
      'captures only the synthetic member id for a Demo command; renders no personal fields',
  'lib/features/money/application/einvoice_purchase_draft.dart':
      'a command: the draft it saves carries the true supplier',
  'lib/features/money/application/expected_bill_match.dart':
      'compares the lines of a bill with a payment; shows no name',
  'lib/features/workspace/providers/data_report_sources.dart':
      'fills a workbook that is saved, not a frame',
  'lib/features/workspace/presentation/excel_export.dart':
      'writes a spreadsheet, not a frame — an export must be true',
};

/// The files of the pages' folders that read the invoices as the server sent them, each with what it makes of them.
const Map<String, String> _trueInvoices = {
  'note_money_records_of_money.dart': 'the customer a stored note names',
  'sent_invoice.dart': 'the start of every action: finds the true invoice behind the shown one',
  'recapitulative_actions.dart': 'the statement to the tax office',
  'document_policies.dart': 'waits for the archive a document is made from',
  'invoice_original_document.dart': 'keeps the originals',
  'invoice_payment_code.dart': 'what a document drawn now still asks for; it shows no name',
  'vat_report_actions.dart': 'the VAT report',
  'invoice_factur_x_xml.dart': 'an e-invoice',
  'invoice_einvoice_actions.dart': 'an e-invoice',
  'invoice_channel_xml.dart': 'an e-invoice',
  'report_facts_of.dart': 'the facts of a printed document',
  'customer_statement_period_print.dart': 'a printed statement',
  'customer_statement_print.dart': 'a printed statement',
  'invoice_documents.dart': 'a printed invoice',
  'invoice_pdf_actions.dart': 'a printed invoice',
  'invoice_followup_actions.dart': 'reminders and payments: works on the true invoice',
  'invoice_email_actions.dart': 'an e-mail',
  'screens/money_member_documents.dart': 'a printed document of a member',
  'invoicing/invoice_payment_sheet.dart': 'what is still due on the invoice being paid; it shows no name',
  'invoicing/reminder_queue_screen.dart': 'the letters of the queue; its list is drawn from the receivables',
  'invoicing/reminder_queue_mail.dart': 'the e-mails of the queue',
  'widgets/template_live_data.dart': 'the printed example of a template',
  'widgets/report_draft_documents.dart': 'the printed example of a template',
  'widgets/bank_import_preview_flow.dart': 'matches the words of the bank with the true names',
};

/// A read of the archive itself; asking for it again ([invalidate]) shows nobody.
final RegExp _archiveRead = RegExp(r'(read|watch|listen|listenManual|readPolicy)\(\s*(_?ref,\s*)?invoicesProvider\b');

Iterable<File> _sources() => handWrittenDartFiles('lib')
    // The in-memory repositories ARE the reads; they implement them.
    .where((f) => !f.path.startsWith('lib/core/demo/data/'))
    // And the Supabase implementations, for the same reason.
    .where((f) => !f.path.contains('/data/supabase_'))
    .where((f) => !f.path.contains('/domain/'));

void main() {
  test('every read that answers with a person goes through the recording '
      'seam (#1514)', () {
    final unguarded = <String>[];
    for (final file in _sources()) {
      final path = file.path;
      final text = file.readAsStringSync();
      final reads = [
        for (final entry in personalReads.entries)
          if (text.contains('.${entry.key}(')) entry.key,
      ];
      if (reads.isEmpty) continue;
      if (_exempt.containsKey(path)) continue;
      if (_seamMarkers.any(text.contains)) continue;
      unguarded.add('$path: ${reads.join(', ')}');
    }
    expect(
      unguarded,
      isEmpty,
      reason: 'these read a person from a repository without passing the '
          'result through lib/core/privacy/recording_privacy.dart. While '
          'filming mode is on they would render somebody real. Either '
          'substitute (recordingName / recordingIdentity / '
          'recordingProfile), or add the file to _exempt with the reason '
          'a recording may carry the truth there:\n${unguarded.join('\n')}',
    );
  });

  test('the exemptions still exist and still read a person', () {
    for (final entry in _exempt.entries) {
      final file = File(entry.key);
      expect(file.existsSync(), isTrue,
          reason: '${entry.key} is exempt but gone — delete the exemption');
      final text = file.readAsStringSync();
      expect(
        personalReads.keys.any((r) => text.contains('.$r(')),
        isTrue,
        reason: '${entry.key} no longer reads a person: an exemption that '
            'cannot fire is a gate nothing can trip',
      );
    }
  });

  test('a page reads the shown invoices; only the named files read the archive', () {
    const money = 'lib/features/money/presentation/';
    final reading = {
      for (final file in handWrittenDartFiles('lib'))
        if (file.path.contains('/presentation/') && _archiveRead.hasMatch(file.readAsStringSync()))
          if (file.path.startsWith(money)) file.path.substring(money.length) else file.path,
    };
    expect(reading.difference(_trueInvoices.keys.toSet()), isEmpty,
        reason: 'a page reads shownInvoicesProvider; what prints, sends or exports is named in _trueInvoices');
    expect(_trueInvoices.keys.toSet().difference(reading), isEmpty, reason: 'named, but reads the archive no more');
    expect(_archiveRead.hasMatch('ref.watch(\n  invoicesProvider)'), isTrue);
    expect(_archiveRead.hasMatch('ref.invalidate(invoicesProvider)'), isFalse);
  });

  test('a page shows a message in the words of recording mode; only the named files take the stored ones', () {
    const stored = {
      'message_actions_sheet.dart': 'the clipboard: a copy leaves the app',
      'conversation_thread.dart': 'the quote sent with a reply',
    };
    // a call and its arguments, up to two brackets deep
    final call = RegExp(r'note(?:PlainText|Preview)\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)');
    final unmasked = {
      for (final file in handWrittenDartFiles('lib'))
        if (file.path.contains('/presentation/') &&
            call.allMatches(file.readAsStringSync()).any((m) => !m.group(0)!.contains('words:')))
          file.path.split('/').last,
    };
    expect(unmasked, stored.keys.toSet());
  });

  test('the rule is capable of failing', () {
    // The check applied to a file that reads a person and names no seam.
    const sample = 'final names = await repo.fetchMemberNames(id);';
    final reads = [
      for (final read in personalReads.keys)
        if (sample.contains('.$read(')) read,
    ];
    expect(reads, isNotEmpty);
    expect(_seamMarkers.any(sample.contains), isFalse);
  });

  test('the seam itself is where the ADR says it is', () {
    expect(File('lib/core/privacy/recording_privacy.dart').existsSync(), isTrue);
    expect(
      File('docs/decisions/0032-recording-privacy-substitutes-people-at-the-'
              'data-seam.md')
          .existsSync(),
      isTrue,
    );
  });
}
