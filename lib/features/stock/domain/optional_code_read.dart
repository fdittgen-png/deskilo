// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a code the goods may not have (a lot, the tag of a piece, a label) is read from a server answer: a code that is
// absent, empty or blank is no code, so a page asks one question and never writes "Lot" with nothing behind it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// The one reading of an optional code in a stock answer.
extension OptionalCodeRead on JsonReader {
  /// The code at [key] as it was given; null where there is none. The server keeps goods without a lot under an empty
  /// code and answers null for goods that never had one: both are the same thing.
  String? codeOrNull(String key) {
    final sent = stringOrNull(key);
    return sent == null || sent.trim().isEmpty ? null : sent;
  }
}
