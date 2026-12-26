// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The header store of a quote revision: the fields of a quote's header that are keys of one object on the server
// rather than columns: the day the customer wants the goods by, how the goods change hands and where they go. The order
// made from the quote takes them over.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, isoDay;
import 'package:meta/meta.dart';

import 'document_charge.dart';
import 'document_handover.dart';

/// The header of a quote revision, as it is read and as a save names it. The server merges what is sent key by key
/// into the stored header, so a key this app does not know is kept without being sent back.
@immutable
class QuoteHeader {
  const QuoteHeader({this.requestedOn, this.handover = const DocumentHandover(), this.chargesDeclined});

  /// Reads the `header` of a revision; none (a server before the header store) is the empty header.
  factory QuoteHeader.fromJson(Object? raw) => QuoteHeader(
    requestedOn: switch (JsonReader.orEmpty(raw, context: 'quote header').stringOrNull(requestedOnKey)) {
      final day? => DateTime.tryParse(day),
      null => null,
    },
    handover: DocumentHandover.of(JsonReader.orEmpty(raw, context: 'quote header').json),
    chargesDeclined: DocumentCharge.declinedOf(JsonReader.orEmpty(raw, context: 'quote header').raw(DocumentCharge.declinedKey)),
  );

  /// The header key of the day wanted, as the server names it (also in what it refuses).
  static const requestedOnKey = 'requested_on';

  /// The day the customer wants the goods by; null: none, and each line may have its own.
  final DateTime? requestedOn;

  /// How the goods change hands and where they go.
  final DocumentHandover handover;

  /// The codes of the charges somebody removed; null: the header does not say, and the server keeps what it has.
  final List<String>? chargesDeclined;

  /// The header as `save_customer_quote_draft_v1` takes it as `p_header`. The day is always named: the server keeps
  /// the stored day when the key is absent, and only a null takes it away.
  Map<String, Object?> toWire() => {
    ...handover.toWire(),
    requestedOnKey: switch (requestedOn) {
      final day? => isoDay(day),
      null => null,
    },
    DocumentCharge.declinedKey: ?chargesDeclined,
  };
}
