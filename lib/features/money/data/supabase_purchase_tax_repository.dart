// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/purchase_tax_points.dart';
import '../domain/purchase_tax_repository.dart';

/// The tax of approved bills, stated and listed by the server.
class SupabasePurchaseTaxRepository implements PurchaseTaxRepository {
  const SupabasePurchaseTaxRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<PurchaseTaxStated> stateTax(
    String workspaceId,
    String purchaseId, {
    required List<PurchaseTaxStatement> lines,
    required String requestId,
    DateTime? originalDate,
  }) => _refusing(() async {
    final json = await _client.rpc<Object?>(
      'qualify_purchase_tax_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_purchase_id': purchaseId,
        'p_lines': [
          for (final l in lines)
            {
              'line_no': l.lineNo,
              'tax_rate_percent': l.ratePercent,
              'tax_cents': l.taxCents,
              'recoverable_tax_cents': l.deductibleCents,
              'is_service': ?l.isService,
            },
        ],
        'p_original_date': originalDate == null ? null : _day(originalDate),
      },
    );
    final r = JsonReader.of(json, context: 'qualify_purchase_tax_v1');
    return (
      purchaseId: r.string('purchase_id'),
      eventId: r.string('event_id'),
      originalDate: DateTime.tryParse(r.stringOr('original_date')),
      lines: r.objects(
        'lines',
        (l) => (
          lineNo: l.integer('line_no'),
          ratePercent: l.doubleOrNull('tax_rate_percent') ?? 0,
          taxCents: l.intOrNull('tax_cents') ?? 0,
          deductibleCents: l.intOrNull('recoverable_tax_cents') ?? 0,
          isService: l.boolOr('is_service', fallback: false),
        ),
      ),
    );
  });

  @override
  Future<List<VatLeftOut>> leftOut(String workspaceId, DateTime start, DateTime end) => _refusing(() async {
    final rows = await _client.rpc<List<dynamic>>(
      'vat_input_left_out_v1',
      params: {'p_workspace_id': workspaceId, 'p_start': _day(start), 'p_end': _day(end)},
    );
    return [
      for (final row in rows)
        if (JsonReader.of(row, context: 'vat_input_left_out_v1') case final r)
          // A reason a newer server knows and this app does not: the bill is still out for want of its tax.
          (
            purchaseId: r.string('purchase_id'),
            reason: VatLeftOutReason.fromWire(r.string('reason')) ?? VatLeftOutReason.noShare,
            creditNote: r.string('kind') == 'credit_note',
            number: r.stringOr('number'),
            supplier: r.stringOr('supplier'),
            day: DateTime.parse(r.string('day')),
            taxCents: r.integer('tax_cents'),
            currency: r.string('currency'),
          ),
    ];
  });

  /// Runs [call]; a refusal the port knows is thrown as its typed form, everything else as it came.
  static Future<T> _refusing<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PostgrestException catch (e, st) {
      final refused = PurchaseTaxRefused.read(e.code, e.details is String ? e.details as String : null);
      if (refused == null) rethrow;
      Error.throwWithStackTrace(refused, st);
    }
  }

  /// [day] as the server reads a date.
  static String _day(DateTime day) => DateTime.utc(day.year, day.month, day.day).toIso8601String().substring(0, 10);
}
