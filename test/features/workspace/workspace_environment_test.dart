// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #917 — a workspace says whether it is real.
//
// The same app, the same numbering, the same documents: nothing told a
// space used for trying things out apart from one billing real people.
// So a workspace carries its environment, development by default and for
// every space that predates the column, the app says so on every screen,
// and every document it prints carries the word across the page.
import 'dart:io';

import 'package:deskilo/features/money/domain/invoice_pdf.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo_document_pdf/report_watermark.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../helpers/source_of.dart';

InvoicePdfStrings _strings({
  String development = '',
  String settledIn = '',
}) =>
    InvoicePdfStrings(
      invoiceTitle: 'Invoice',
      issuedOn: 'Issued on',
      issuedBy: 'Issued by',
      billedTo: 'Billed to',
      total: 'Balance due',
      signature: 'Digital signature',
      voided: 'ERRONEOUS — voided on',
      voidedWatermark: 'Erroneous',
      proforma: 'Proforma',
      copy: 'Copy',
      settledIn: settledIn,
      development: development,
      replaces: 'Replaces',
      description: 'Description',
      charges: 'Charges',
      payments: 'Payments',
      net: 'Net',
      annex: 'Annex',
      attendance: 'Attendance',
      activity: 'Activity',
      reserved: 'Reserved',
      page: 'Page',
    );

void main() {
  group('the flag', () {
    test('a workspace that never chose is a DEVELOPMENT one — the safe '
        'answer to "is this real?" is no', () {
      expect(WorkspaceEnvironment.development.wire, 'dev');
      expect(WorkspaceEnvironment.fromWire(null),
          WorkspaceEnvironment.development);
      expect(WorkspaceEnvironment.fromWire(''),
          WorkspaceEnvironment.development);
      expect(WorkspaceEnvironment.fromWire('staging'),
          WorkspaceEnvironment.development,
          reason: 'an unknown value must never read as production');
      expect(WorkspaceEnvironment.fromWire('prod'),
          WorkspaceEnvironment.production);
    });

    test('the extension reads the stored wire value', () {
      const dev = Workspace(
        id: 'ws-1',
        name: 'Demo',
        countryCode: 'FR',
        currencyCode: 'EUR',
        timezone: 'Europe/Paris',
        inviteCode: 'CODE',
      );
      expect(dev.environment, 'dev', reason: 'the model default');
      expect(dev.isDevelopment, isTrue);
      expect(dev.copyWith(environment: 'prod').isDevelopment, isFalse);
      expect(dev.copyWith(environment: 'nonsense').isDevelopment, isTrue);
    });
  });

  group('the watermark', () {
    test('a development workspace stamps every document, whatever else '
        'the page is', () {
      for (final (proforma, voided, copy) in [
        (false, false, false),
        (true, false, false),
        (false, true, false),
        (false, false, true),
        (true, true, true),
      ]) {
        expect(
          invoiceWatermark(
            _strings(development: 'DEVELOPMENT'),
            proforma: proforma,
            voided: voided,
            copy: copy,
          ),
          'DEVELOPMENT',
          reason: 'not real outranks proforma=$proforma voided=$voided '
              'copy=$copy',
        );
      }
    });

    test('and it outranks the regrouped stamp too', () {
      expect(
        invoiceWatermark(
          _strings(development: 'DEVELOPMENT', settledIn: 'REGROUPED IN X'),
          proforma: false,
          voided: false,
          copy: false,
        ),
        'DEVELOPMENT',
      );
    });

    test('a production workspace leaves the existing precedence alone — '
        'the absence of the word is what makes it mean something', () {
      expect(
        invoiceWatermark(_strings(),
            proforma: true, voided: false, copy: false),
        'PROFORMA',
      );
      expect(
        invoiceWatermark(_strings(settledIn: 'REGROUPED IN X'),
            proforma: false, voided: false, copy: false),
        'REGROUPED IN X',
      );
      expect(
        invoiceWatermark(_strings(),
            proforma: false, voided: true, copy: false),
        'ERRONEOUS',
      );
      expect(
        invoiceWatermark(_strings(),
            proforma: false, voided: false, copy: true),
        'COPY',
      );
      expect(
        invoiceWatermark(_strings(),
            proforma: false, voided: false, copy: false),
        '',
      );
    });

    test('the word is always upper-cased, whatever the language gives', () {
      expect(
        invoiceWatermark(_strings(development: 'Développement'),
            proforma: false, voided: false, copy: false),
        'DÉVELOPPEMENT',
      );
    });
  });

  group('every document, not only the invoice', () {
    test('the shared foreground painter is used, or absent for a real '
        'workspace', () {
      expect(reportWatermarkForeground(''), isNull,
          reason: 'a production document carries nothing');
      expect(reportWatermarkForeground('DEVELOPMENT'), isNotNull);
    });

    test('every builder the app has takes the mark — a statement, an '
        'agreement, a VAT report and a declaration are as mistakable as '
        'an invoice', () {
      final pdf = sourceOf('lib/features/money/domain/invoice_pdf.dart');
      // The banded letter builder is the funnel for every non-invoice
      // report, including declarations: it hands the mark on to the letter,
      // which draws it on each page.
      expect(pdf, contains('Future<Uint8List> buildBandedLetterPdf('));
      expect(
        pdf.substring(pdf.indexOf('buildBandedLetterPdf(')),
        contains('watermark: watermark,'),
      );
      expect(
        sourceOf('lib/features/money/domain/banded_letter_pdf.dart'),
        contains('buildForeground: reportWatermarkForeground(watermark)'),
      );
      final decl = sourceOf('lib/features/money/presentation/screens/vat_declarations_screen.dart');
      expect(decl, contains('prepareLetter(context, ref,'));
      expect(sourceOf('lib/features/money/presentation/prepared_letter.dart'),
          contains('watermark: developmentMark(context, ref),'));
      // #1061 — document generation left invoice_actions.dart for
      // invoice_documents.dart; the mark went with it.
      final documents =
          sourceOf('lib/features/money/presentation/invoice_documents.dart');
      expect(documents, contains('String developmentMark('),
          reason: 'one source for the word, read where the workspace is');
    });
  });

  group('a development workspace does not reach the outside world', () {
    test('it files nothing with a government platform, nor with a '
        "customer's service", () {
      // #3335 — the decisions live in handler.ts, the read in store.ts.
      final fn = File('supabase/functions/send-e-invoice/handler.ts')
          .readAsStringSync();
      final store = File('supabase/functions/send-e-invoice/store.ts')
          .readAsStringSync();
      expect(fn, contains('development_workspace'));
      expect(fn, contains('(await store.workspaceEnvironment(workspaceId)) !== "prod"'));
      expect(store, contains('data?.environment ?? "dev"'),
          reason: 'an unreadable environment must refuse, not send');
    });

    test('and it takes no money', () {
      final fn = File('supabase/functions/create-payment-order/index.ts')
          .readAsStringSync();
      expect(fn, contains('development_workspace'));
      expect(fn, contains("(ws?.environment ?? \"dev\") !== \"prod\""));
    });

    test('reading the CONFIGURATION stays allowed — a rehearsal space is '
        'set up exactly like the real one; only the sending is refused',
        () {
      final fn = File('supabase/functions/send-e-invoice/handler.ts')
          .readAsStringSync();
      // The refusal sits after the config branch returns.
      expect(fn.indexOf('payload.action === "config"'),
          lessThan(fn.indexOf('development_workspace')));
    });
  });

  group('the SQL twin (migration 0160)', () {
    final sql = File('supabase/migrations/0160_workspace_environment.sql')
        .readAsStringSync();

    test('the column defaults to dev, so every workspace that predates it '
        'became a development one', () {
      expect(sql, contains("add column if not exists environment text not null default 'dev'"));
      expect(sql, contains("check (environment in ('dev', 'prod'))"));
    });

    test('creation takes the environment and defaults it to dev', () {
      expect(sql, contains("p_environment text default 'dev'"));
      expect(sql, contains('drop function if exists public.create_workspace(text, text, text, text)'),
          reason: 'two overloads make a four-argument call ambiguous');
    });

    test('only an OWNER may declare a space real — an admin cannot take '
        'the mark off the documents they issue', () {
      expect(sql, contains('create or replace function public.set_workspace_environment'));
      expect(sql, contains('is_owner_of(p_workspace_id)'));
      expect(sql, contains('only owners may change the environment'));
      expect(sql, contains('revoke execute on function public.set_workspace_environment(uuid, text) from public, anon'));
    });

    test('an unknown environment is refused on both paths', () {
      expect("unknown environment %".allMatches(sql).length, 2);
    });
  });
}
