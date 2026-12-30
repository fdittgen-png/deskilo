// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the save of the designs sends: only the changed parts with what the page showed, the same request after a lost
// answer, and to a server of the last release the whole designs as before.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/failure/saved_as_seen.dart';
import 'package:deskilo/features/money/application/save_designs.dart';
import 'package:deskilo/features/money/data/supabase_report_template_repository.dart';
import 'package:deskilo/features/money/domain/design_part.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const invoice = DesignPart.document('', 'invoice');
  const shown = InvoicePdfTemplate(header: 'Old', statement: ReportBands(body: 'S'));
  late List<(String, Map<String, Object?>)> sent;

  /// An answer of the server.
  http.Response said(http.Request request, int status, Object? body) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: request);

  /// Saves another header of the invoice on a server that keeps [shown] and gives [answers] to the saves.
  SaveDesigns saver(List<http.Response Function(http.Request)> answers) {
    sent = [];
    return SaveDesigns(SupabaseReportTemplateRepository(SupabaseClient('http://localhost', 'key', httpClient: MockClient((request) async {
      if (request.method == 'GET') return said(request, 200, {'invoice_pdf_template': shown.toJson()});
      sent.add((request.url.pathSegments.last, (jsonDecode(request.body) as Map).cast<String, Object?>()));
      return answers.removeAt(0)(request);
    }))));
  }

  Future<void> save(SaveDesigns designs) => designs(
      'ws-1', DesignEdit(opened: shown, parts: {invoice}, change: (d) => d.copyWith(invoice: const ReportBands(header: 'New'))));

  test('the changed part alone is sent, and the same save after a lost answer is the same request', () async {
    final designs = saver([(_) => throw http.ClientException('lost'), (r) => said(r, 200, {'changed': <String, Object?>{}})]);
    await expectLater(save(designs), throwsA(anything));
    await save(designs);
    expect(sent.map((s) => s.$1), everyElement('set_invoice_pdf_template_v2'));
    expect(sent.last.$2, containsPair('p_seen', {invoice.id: {'header': 'Old'}}));
    expect(sent.last.$2, containsPair('p_changes', {invoice.id: {'header': 'New'}}));
    expect(sent.last.$2['p_request_id'], sent.first.$2['p_request_id']);
  });

  test('a refusal names the document that moved', () async {
    final detail = jsonEncode({
      'reason': 'changed_meanwhile',
      'fields': [{'field': invoice.id, 'now': {'header': 'Theirs'}}],
    });
    final designs = saver([(r) => said(r, 409, {'code': DkCode.dk409, 'message': 'changed', 'details': detail})]);
    await expectLater(
        save(designs),
        throwsA(isA<ValuesChangedMeanwhile>()
            .having((e) => e.values.single.column, 'the document', invoice.id)
            .having((e) => e.values.single.now, 'what is stored', {'header': 'Theirs'})));
  });

  test('a server of the last release gets the whole designs with the change', () async {
    final designs = saver([
      (r) => said(r, 404, {'code': PgCode.pgrstFunctionNotFound, 'message': 'no function'}),
      (r) => said(r, 200, null),
    ]);
    await save(designs);
    expect(sent.last.$1, 'set_invoice_pdf_template');
    final whole = jsonEncode(sent.last.$2);
    expect(whole, allOf(contains('New'), contains('"body":"S"')));
  });
}
