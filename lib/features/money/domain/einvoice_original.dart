// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The originals of the invoices a business received, as an archive of the business reads them: what there is, and each
// one's content.
import 'dart:typed_data';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'einvoice_delivery.dart';

/// One original the server holds: the table and the id it is read by, and what it is.
class EInvoiceOriginal {
  const EInvoiceOriginal({required this.table, required this.id, required this.kind});

  /// Reads a line of einvoice_originals_v1.
  factory EInvoiceOriginal.fromRow(Object? raw) {
    final r = JsonReader.of(raw, context: 'einvoice_originals_v1');
    return EInvoiceOriginal(
      table: r.string('record_table'),
      id: r.string('record_id'),
      kind: DeliveryFileKind.of(r.stringOrNull('kind')),
    );
  }

  /// The table of the documents that arrived, from the platform or as an uploaded PDF.
  static const deliveries = 'einvoice_deliveries';

  /// The table of the inbox.
  static const inbox = 'einvoice_inbox';

  final String table;
  final String id;
  final DeliveryFileKind kind;

  /// What the file is called in an archive: its table and its id, by which its line in the archive's workbook is found,
  /// and the ending of its kind. The name a sender chose has no say in it.
  String get fileName => '${_plain(table)}-${_plain(id)}.${kind.ending}';

  /// [word] with nothing in it that could be a path.
  static String _plain(String word) => word.replaceAll(RegExp('[^A-Za-z0-9_-]'), '');
}

/// The originals of a business, for whoever exports its data.
abstract interface class EInvoiceOriginalsRepository {
  /// The [limit] originals that follow [after] in the server's fixed order, from the beginning without it. A page
  /// shorter than [limit] is the last one.
  Future<List<EInvoiceOriginal>> fetchOriginals(String workspaceId, {EInvoiceOriginal? after, required int limit});

  /// The content of one original as the server holds it; null when it holds none.
  Future<Uint8List?> fetchOriginalBytes(EInvoiceOriginal original);
}
