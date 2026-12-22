// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a quantity of a server answer is read: exactly, whether it came as a text or as a JSON number.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// The one reading of a quantity in a stock answer.
extension ExactQuantityRead on JsonReader {
  /// The quantity at [key], exactly. Some functions of the server send a text, others a number, and an answer kept from
  /// before a function changed stays as it was. A number is read by its shortest text, which is the text it was sent
  /// as, so nothing is rounded here: one that is no quantity of the ledger is refused.
  ExactQuantity exactQuantity(String key) {
    final sent = raw(key);
    final text = sent is num ? '$sent' : string(key);
    return ExactQuantity.tryParse(text).value ?? (throw JsonShapeException(context, key, 'quantity', text));
  }
}
