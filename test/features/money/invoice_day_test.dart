// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: an invoice has the day of the business that issued it. The server keeps the moment; every paper, e-invoice
// and export that is made from it names the day of that moment where the business is, whatever zone the device is in.
// The same holds for the moment it was cancelled.
//
// Each business here is read at a moment where its day is not the day in UTC, one on either side of it, so a read of the
// calendar of the device, or a day compared with a moment, fails here wherever the test runs.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show WorkspaceCalendarUnavailable;
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/data/supabase_invoice_queries.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/invoice_day_files.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';
import '../../helpers/tool_process.dart';

/// How the server answers for the business itself: its row; no row; or a refusal.
enum _BusinessRead { told, missing, refused }

/// The server: each business with its zone and its one invoice.
SupabaseClient _server({bool cancelled = false, _BusinessRead business = _BusinessRead.told}) => SupabaseClient(
  'https://money.example',
  'sb_publishable_money',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
  httpClient: MockClient((request) async {
    final query = request.url.queryParameters;
    if (business == _BusinessRead.refused && request.url.path.endsWith('/workspaces')) {
      return http.Response(jsonEncode({'code': PgCode.insufficientPrivilege, 'message': 'permission denied'}), 403, request: request);
    }
    final Object body = switch (request.url.path.split('/').last) {
      'workspaces' => [
        for (final c in invoiceDayCases)
          if (business == _BusinessRead.told && query['id'] == 'eq.${c.business}') {'timezone': c.zone},
      ],
      'invoices' => [
        for (final c in invoiceDayCases)
          if (query['workspace_id'] == 'eq.${c.business}') invoiceDayRow(c, cancelled: cancelled),
      ],
      final other => throw StateError('no $other here'),
    };
    return http.Response(
      jsonEncode(body),
      200,
      headers: {'content-type': 'application/json; charset=utf-8', 'content-range': '0-0/1'},
      request: request,
    );
  }),
);

Future<Invoice> _invoiceOf(InvoiceDayCase c, {bool cancelled = false}) async =>
    (await SupabaseInvoiceQueries(_server(cancelled: cancelled)).fetchInvoices(c.business)).single;

/// The days [daysInFilesOf] has to name for [c].
Map<String, String> _expected(InvoiceDayCase c) => {
  'ubl': c.day,
  'cii': c.day.replaceAll('-', ''),
  'accountant list': c.day,
  'register': c.day,
  'years': c.day.substring(0, 4),
};

/// The days the files name on a device in [zone]: a process of its own, because none can change the zone it runs in.
Map<String, dynamic> _daysOnDeviceIn(String zone) {
  final run = runToolSync('test/helpers/invoice_day_files.dart', const [], environment: {'TZ': zone});
  expect(run.exitCode, 0, reason: '${run.stderr}');
  return jsonDecode(const LineSplitter().convert('${run.stdout}').last) as Map<String, dynamic>;
}

/// [invoice] as the app prints it, in English.
Future<String> _printed(WidgetTester tester, Invoice invoice, InvoiceDayCase c) async {
  List<int>? bytes;
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async => bytes = (await buildInvoicePdfFile(
          context,
          invoice,
          InvoicePdfFileOptions(
            reference: ActiveTaxReference.current,
            workspace: Workspace(
              id: c.business, name: 'Atelier du Port', countryCode: 'FR', currencyCode: 'EUR', timezone: c.zone,
              inviteCode: '', defaultLocale: 'en', environment: 'prod',
            ),
          ),
        )).bytes,
        child: const Text('go'),
      ),
    ),
  ));
  await tester.runAsync(() async {
    await tester.tap(find.text('go'));
    await untilReal(() => bytes != null, what: 'the invoice PDF build');
  });
  return pdfPageLines(Uint8List.fromList(bytes!)).join(' ');
}

void main() {
  tearDown(WorkspaceTime.reset);

  for (final c in invoiceDayCases) {
    group('issued by a business in ${c.zone} on ${c.day}', () {
      test('the invoice, the e-invoices, the lists and the year say that day', () async {
        final invoice = await _invoiceOf(c);
        expect(invoice.issuedAt.isAtSameMomentAs(DateTime.parse(c.issuedAt)), isTrue, reason: 'the moment is kept');
        expect(daysInFilesOf(invoice), _expected(c));
      });

      testWidgets('the paper prints that day', (tester) async {
        final invoice = (await tester.runAsync(() => _invoiceOf(c)))!;
        expect(await _printed(tester, invoice, c), contains(c.printed));
      });

      test('cancelled at that moment: the list names the same day', () async {
        final invoice = await _invoiceOf(c, cancelled: true);
        expect(cancelledDayInListOf(invoice), c.day);
      });

      testWidgets('cancelled at that moment: the paper prints the same day', (tester) async {
        final invoice = (await tester.runAsync(() => _invoiceOf(c, cancelled: true)))!;
        final words = lookupAppLocalizations(const Locale('en'));
        expect(await _printed(tester, invoice, c), contains(words.invoicePdfVoidedOn(c.printed)));
      });
    });
  }

  for (final (zone, noon) in [('America/Los_Angeles', 4), ('Europe/London', 12), ('Asia/Tokyo', 21)]) {
    test('on a device in $zone the files name the same days', () {
      final days = _daysOnDeviceIn(zone);
      expect(days['noon'], noon, reason: 'the device is in the zone asked for');
      for (final c in invoiceDayCases) {
        expect(days[c.business], {..._expected(c), 'cancelled': c.day}, reason: c.zone);
      }
    });
  }

  // Every business has a zone: an answer without it is not one, and the day of an invoice is never read on another clock.
  for (final (business, failure) in [
    (_BusinessRead.refused, isA<PostgrestException>()),
    (_BusinessRead.missing, isA<WorkspaceCalendarUnavailable>()),
  ]) {
    test('the zone of the business is ${business.name}: its invoices are not read, with no day of another clock', () {
      final queries = SupabaseInvoiceQueries(_server(business: business));
      final [paris, _] = invoiceDayCases;
      expect(queries.fetchInvoices(paris.business), throwsA(failure));
      expect(queries.fetchInvoice(paris.business, 'i-paris'), throwsA(failure));
    });
  }

  test('one business read after the other, without a restart: each keeps its own day', () async {
    final queries = SupabaseInvoiceQueries(_server(cancelled: true));
    final [paris, newYork] = invoiceDayCases;
    for (final c in [paris, newYork, paris]) {
      final listed = (await queries.fetchInvoices(c.business)).single;
      final opened = (await queries.fetchInvoice(c.business, 'i-${c.business}'))!;
      for (final invoice in [listed, opened]) {
        expect(invoice.issuedOn, DateTime.parse(c.day), reason: c.zone);
        expect(isoDay(invoice.voidedAt!), c.day, reason: c.zone);
      }
    }
  });
}
