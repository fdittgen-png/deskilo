// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A kind of delivery charge the business keeps: freight, packing, handling. Whoever may change the settings makes and
// changes it; its word is fixed once made, and it is switched off, never deleted.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// What a delivery charge is for the VAT: part of the price of the goods it goes with, or a service of its own.
enum ChargeGoesWith {
  goods('goods'),
  service('service');

  const ChargeGoesWith(this.wire);

  /// The word the server keeps it by.
  final String wire;

  /// The one [word] names; null for any other word and for none.
  static ChargeGoesWith? of(Object? word) => values.where((v) => v.wire == word).firstOrNull;
}

/// One charge code, as `charge_codes_v1` reads it and `save_charge_code_v1` takes it.
@immutable
class ChargeCode {
  const ChargeCode({
    required this.code,
    required this.label,
    this.id,
    this.revision,
    this.vatRateId,
    this.goesWith = ChargeGoesWith.goods,
    this.auto = false,
    this.amountMinor,
    this.freeFromMinor,
    this.active = true,
  });

  factory ChargeCode.fromJson(JsonReader r) => ChargeCode(
    id: r.stringOrNull('id'),
    revision: r.intOrNull('revision'),
    code: r.stringOr('code'),
    label: r.stringOr('label'),
    vatRateId: r.stringOrNull('vat_rate_id'),
    goesWith: ChargeGoesWith.of(r.stringOrNull('vat_with')) ?? ChargeGoesWith.goods,
    auto: r.stringOr('auto') == _perOrder,
    amountMinor: r.intOrNull('amount_minor'),
    freeFromMinor: r.intOrNull('free_from_minor'),
    active: r.boolOr('active', fallback: true),
  );

  static const _perOrder = 'per_order';

  /// Null on a code that is not saved yet.
  final String? id;

  /// The revision it was read at; a save names it, so that nobody's change is written over.
  final int? revision;
  final String code;
  final String label;

  /// The VAT rate of its own; null: it follows the rates of the goods it goes with.
  final String? vatRateId;

  /// What the charge is where it has a rate of its own; one that follows the goods always belongs to them.
  final ChargeGoesWith goesWith;

  /// What a line made from this code says it goes with; null where the code has no choice. The twin of `document_charge_choice`.
  ChargeGoesWith? get lineGoesWith => vatRateId == null ? null : goesWith;

  /// Whether every delivered quote and order gets it when it is saved.
  final bool auto;
  final int? amountMinor;

  /// The net of the goods from which a charge that comes by itself is not made; null: always made.
  final int? freeFromMinor;
  final bool active;

  /// The code as a save sends it.
  Map<String, Object?> toWire() => {
    if (id != null) 'id': id,
    if (revision != null) 'revision': revision,
    'code': code,
    'label': label,
    'vat_mode': vatRateId == null ? 'follow' : 'own_rate',
    'vat_rate_id': vatRateId,
    // the choice stands only beside a rate of its own
    'vat_with': ?lineGoesWith?.wire,
    'auto': auto ? _perOrder : 'none',
    'amount_minor': amountMinor,
    'free_from_minor': freeFromMinor,
    'active': active,
  };
}

/// The fields of a charge code's form, as its problems name them.
abstract final class ChargeCodeFields {
  static const code = 'code', label = 'label', rate = 'vat_rate_id', amount = 'amount_minor', freeFrom = 'free_from_minor';
  static const goesWith = 'vat_with';
}

/// How long the word and the name of a charge code may be, as the server takes them.
abstract final class ChargeCodeLimits {
  static const code = 20, label = 80;
}

/// Why a charge code was not saved, and the field it is about; null: the whole code.
enum ChargeCodeProblem {
  codeInvalid(ChargeCodeFields.code),
  codeTaken(ChargeCodeFields.code),
  labelInvalid(ChargeCodeFields.label),
  rateMissing(ChargeCodeFields.rate),
  goesWithInvalid(ChargeCodeFields.goesWith),
  amountInvalid(ChargeCodeFields.amount),
  freeFromInvalid(ChargeCodeFields.freeFrom),

  /// Somebody else changed it since it was read, or it is no longer there.
  stale(null),
  failed(null);

  const ChargeCodeProblem(this.field);

  final String? field;
}

/// The server's list of the charge codes of a business, and the one command that writes one.
abstract interface class ChargeCodeRepository {
  /// Every code of the business, the active ones first.
  Future<List<ChargeCode>> list(String workspaceId);

  /// Makes or changes [code] under the request [requestId].
  Future<ChargeCode> save(String workspaceId, ChargeCode code, {required String requestId});
}
