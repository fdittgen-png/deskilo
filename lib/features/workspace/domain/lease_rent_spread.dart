// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What spreads the rent of a lease, as lease_rent_spread_v1 reads it from the newest approved bill of that rent.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// How the lines of a rent bill are spread; the names are the server's.
enum RentSpreadState {
  /// The rent has no approved bill yet.
  noBill('no_bill'),

  /// One rule spreads it.
  rule('rule'),

  /// It stands on the places the bill names.
  placed('placed'),

  /// It stands on the site the bill names.
  site('site'),

  /// Two rules claim it.
  conflict('conflict'),

  /// Nothing spreads it.
  none('none'),

  /// The lines of the bill are spread in different ways.
  mixed('mixed'),

  /// An answer this app does not know.
  unknown('');

  const RentSpreadState(this.wire);

  /// The word the server answers with.
  final String wire;
}

/// What spreads the rent of one lease; the bill and the rule are there only when the state has them.
class LeaseRentSpread {
  const LeaseRentSpread({required this.state, this.billedOn, this.category = '', this.ruleId, this.revision, this.basis = ''});

  /// Reads the server's answer.
  factory LeaseRentSpread.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'lease rent spread');
    final state = r.stringOr('state');
    return LeaseRentSpread(
      state: RentSpreadState.values.firstWhere((s) => s.wire == state, orElse: () => RentSpreadState.unknown),
      billedOn: DateTime.tryParse(r.stringOr('billed_on')),
      category: r.stringOr('category'),
      ruleId: r.stringOrNull('rule_id'),
      revision: r.intOrNull('revision'),
      basis: r.stringOr('basis'),
    );
  }

  final RentSpreadState state;

  /// The day of the bill the answer was read from.
  final DateTime? billedOn;

  /// The category of that bill, as it is filed.
  final String category;
  final String? ruleId;
  final int? revision;

  /// What the rule says it goes by.
  final String basis;
}
