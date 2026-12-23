// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The documents that leave the app while it is being filmed, each made by the action a person taps: the printed
// invoice, the e-invoice, the reminder by mail, the accounting files and the settings of the business. The files are
// read back as they were saved: the true customer and member stand in them, and no invented name does.
import 'dart:convert';

import 'package:deskilo/features/money/domain/accounting_format.dart';
import 'package:deskilo/features/money/domain/reminder_mail.dart';
import 'package:deskilo/features/money/presentation/accounting_export.dart';
import 'package:deskilo/features/money/presentation/accounting_export_fec.dart';
import 'package:deskilo/features/money/presentation/invoice_einvoice_actions.dart';
import 'package:deskilo/features/money/presentation/invoice_followup_actions.dart';
import 'package:deskilo/features/money/presentation/invoice_pdf_actions.dart';
import 'package:deskilo/features/money/providers/recorded_invoices.dart';
import 'package:deskilo/features/money/providers/reminder_mail_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_xml.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_settings_host.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_settings_reports.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_tax_reference.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/filmed_documents.dart';

/// The button that saves the file, for each format that asks something first.
const _confirms = {
  'fec': 'fec-accounts-confirm',
  'saft': 'saft-ledger-confirm',
  'accountant_csv': 'handoff-save',
};

/// The mail server: it knows the address, and keeps the letters it is given.
class _Mail implements ReminderMail {
  /// The invoice and the letter of each mail.
  final sent = <({String invoiceId, ReminderMailLetter letter})>[];

  @override
  Future<ReminderMailTarget> target(String workspaceId, String invoiceId) async =>
      const ReminderMailTarget(available: true, recipient: 'colette@marchand.example');

  @override
  Future<Map<String, ReminderMailLine>> lines(String workspaceId, List<String> invoiceIds) async => const {};

  @override
  Future<List<ReminderMailSend>> awaiting(String workspaceId, String invoiceId) async => const [];

  @override
  Future<ReminderMailSend> send({
    required String workspaceId,
    required String invoiceId,
    required int level,
    required String attemptId,
    required ReminderMailLetter letter,
  }) async {
    sent.add((invoiceId: invoiceId, letter: letter));
    return ReminderMailSend(
      id: attemptId,
      invoiceId: invoiceId,
      level: level,
      state: ReminderMailState.accepted,
      recipient: 'colette@marchand.example',
    );
  }

  @override
  Future<ReminderMailSend> resolve(String workspaceId, String attemptId, {required bool delivered}) =>
      throw StateError('no mail waits for a decision here');
}

/// The settings screen as far as its reports use it: they run at once and hold nothing back.
class _Settings implements WorkspaceSettingsHost {
  _Settings(this.context, this.ref);

  @override
  final BuildContext context;
  @override
  final WidgetRef ref;
  @override
  bool get mounted => context.mounted;
  @override
  bool get busy => false;
  @override
  Future<void> whileBusy(Future<void> Function() action) => action();
  @override
  Future<void> runTool(String message, Future<void> Function() action) => action();
  @override
  void reseed() {}
  @override
  Future<({String brandRefused, bool whole})> applyImportedSettings(
    Workspace workspace,
    WorkspaceXmlData data,
    XmlImportProgress progress, {
    required bool switchTransferOn,
    String? profileXml,
  }) => throw StateError('a report imports nothing');
}

/// Runs [action] on the invoice as the filmed page shows it, whose customer is the invented one.
Future<void> Function(BuildContext, WidgetRef) _onShownInvoice(
  Future<void> Function(BuildContext context, WidgetRef ref, Invoice shown) action,
) => (context, ref) async {
  final shown = (await ref.read(shownInvoicesReadProvider)).single;
  expect(shown.memberName, inventedColette);
  if (context.mounted) await action(context, ref, shown);
};

void main() {
  testWidgets('the printed invoice names the true customer', (tester) async {
    final saved = await filmed(tester, _onShownInvoice(downloadInvoicePdf));
    final words = wordsOf(saved.single.name, saved.single.bytes);
    expect(words.values.single, contains(colette));
    nothingInvented(words);
  });

  testWidgets('the e-invoice names the true buyer', (tester) async {
    final saved = await filmed(
      tester,
      _onShownInvoice((context, ref, shown) => exportEInvoice(context, ref, shown, countryCode: 'FR')),
      then: ['invoice-einvoice-download'],
    );
    final words = wordsOf(saved.single.name, saved.single.bytes);
    expect(words.values.single, allOf(contains('<cbc:RegistrationName>$colette<'), contains('1 rue du Port')));
    nothingInvented(words);
  });

  testWidgets('a reminder by mail goes out for the invoice itself, with a letter to the true customer', (tester) async {
    final mail = _Mail();
    await filmed(
      tester,
      _onShownInvoice(remindInvoice),
      then: ['reminder-channel-email'],
      features: {reminderEmailKey},
      overrides: [reminderMailProvider.overrideWithValue(mail)],
    );
    final (:invoiceId, :letter) = mail.sent.single;
    // the server holds the address of the customer by the invoice, so the invoice says where the mail goes
    expect(invoiceId, 'inv-1');
    final words = {
      'subject': letter.subject,
      'text': letter.text,
      ...wordsOf('letter.pdf', base64Decode(letter.pdfBase64)),
    };
    expect(words['letter.pdf'], contains(colette));
    nothingInvented(words);
  });

  // the files of two countries, and which of them write the customer out by name; one that asks for account numbers or
  // for books kept here first saves nothing in this test and is not listed
  for (final (country, naming) in [
    ('FR', ['fec', 'saft', 'accountant_csv', 'audit_trail', 'bundle']),
    ('DE', ['gobd']),
  ]) {
    testWidgets('every accounting file of $country names the true customer', (tester) async {
      late List<AccountingFormat> formats;

      /// The files saved for [format]; without one the page only says which formats [country] has.
      Future<List<SavedDocument>> export(AccountingFormat? format) async {
        await tester.pumpWidget(const SizedBox());
        return filmed(
          tester,
          country: country,
          then: [?_confirms[format?.id]],
          (context, ref) async {
            final invoices = await ref.read(shownInvoicesReadProvider);
            if (!context.mounted) return;
            if (format == null) {
              formats = exportFormatsOf(ref, country, reference: requireWorkspaceTaxReference(ref));
              return;
            }
            await exportAccountingFile(context, ref, invoices, label: '2026', format: format);
          },
        );
      }

      await export(null);
      final named = <String>{};
      for (final format in formats) {
        final files = await export(format);
        for (final file in files) {
          final words = wordsOf(file.name, file.bytes);
          nothingInvented(words);
          if (words.values.any((text) => text.contains(colette))) named.add(format.id);
        }
      }
      expect(named, containsAll(naming));
    });
  }

  testWidgets('the settings of the business name its true members', (tester) async {
    final saved = await filmed(
      tester,
      (context, ref) => WorkspaceSettingsReports(_Settings(context, ref))
          .exportConfigPdf(ref.read(currentWorkspaceProvider).requireValue!),
    );
    final words = wordsOf(saved.single.name, saved.single.bytes);
    expect(words.values.single, contains(colette));
    nothingInvented(words);
  });
}
