// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads what the server named when it refused a purchase order.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/purchase_order_refusal.dart';

/// The field, the line it stands on (from 0; null for a field of the order) and why.
typedef PurchaseOrderRefused = ({PurchaseOrderRefusedField field, int? line, PurchaseOrderRefusalReason reason});

/// The field of a line as the server names it: `lines[0].unit`.
final _lineField = RegExp(r'^lines\[(\d+)\]\.([a-z_]+)$');

/// What the server's details of [error] name; null when they name nothing.
PurchaseOrderRefused? purchaseOrderRefusedOf(Object error) {
  final raw = serverErrorDetails(error);
  if (raw == null) return null;
  try {
    final r = JsonReader.of(jsonDecode(raw), context: 'purchase order refusal');
    final field = r.stringOrNull('field');
    final line = _lineField.firstMatch(field ?? '');
    return (
      field: PurchaseOrderRefusedField.of(line?.group(2) ?? field),
      line: line == null ? null : int.parse(line.group(1)!),
      reason: PurchaseOrderRefusalReason.of(r.stringOrNull('reason')),
    );
  } on Object catch (e, st) {
    // a detail that is not this JSON names no field: the general words stand
    TraceLogger.instance.log(TraceLevel.debug, 'money', 'refusal detail unread', error: e, stackTrace: st);
    return null;
  }
}
