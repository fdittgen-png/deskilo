// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What makes a line of a quote or an order a delivery charge: the code of the business it was made from, whether it came
// by itself, and the group that holds the parts of one charge together.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'charge_code.dart' show ChargeGoesWith;

export 'charge_code.dart' show ChargeGoesWith;

/// The `charge` key of a line. The server splits one charge over the VAT rates of the goods; its lines share [group].
@immutable
class DocumentCharge {
  const DocumentCharge({required this.code, required this.auto, required this.group, this.goesWith});

  /// Reads the `charge` of a line; null for a line that is no charge.
  static DocumentCharge? of(Object? raw) {
    if (raw is! Map) return null;
    final r = JsonReader.orEmpty(raw, context: key);
    return DocumentCharge(
      code: r.stringOr('code'),
      auto: r.boolOr('auto', fallback: false),
      group: r.stringOr('group'),
      goesWith: ChargeGoesWith.of(r.stringOrNull('with')),
    );
  }

  /// The key a line holds its charge under.
  static const key = 'charge';

  /// The header key of the codes a person removed from the document, which stay away until it no longer names them.
  static const declinedKey = 'charges_declined';

  /// The codes [raw], a header's `charges_declined`, names; null when the header does not say.
  static List<String>? declinedOf(Object? raw) => raw is List ? [for (final code in raw) if (code is String) code] : null;

  final String code;

  /// Whether the server made it when the document was saved, rather than a person.
  final bool auto;
  final String group;

  /// What its code said it goes with; null on a line of a code without the choice and on one saved before there was one: it
  /// belongs to the goods.
  final ChargeGoesWith? goesWith;

  /// The charge as a save sends it.
  Map<String, Object?> toWire() => {'code': code, 'auto': auto, 'group': group, 'with': ?goesWith?.wire};

  @override
  bool operator ==(Object other) =>
      other is DocumentCharge && other.code == code && other.auto == auto && other.group == group && other.goesWith == goesWith;

  @override
  int get hashCode => Object.hash(code, auto, group, goesWith);
}
