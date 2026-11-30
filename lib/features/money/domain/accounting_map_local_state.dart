// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What became of the record an accounting map stands for.
//
// Pure Dart.

/// What became of the record a map stands for, as the server says
/// (`accounting_map_local_state`).
enum AccountingMapLocalState {
  /// The record exists and is in use.
  ok('ok'),

  /// The record is still there but out of use: a rate switched off, a member
  /// who left. The map stays readable and is flagged until it is mapped again.
  retired('retired'),

  /// The record no longer exists.
  gone('gone'),

  /// A map made before maps pointed at records, or by a typed key no record
  /// could be matched to.
  unlinked('unlinked'),

  /// A state this build does not know: the map is neither flagged nor taken
  /// for in order, and nothing is offered on it.
  unknown('unknown');

  const AccountingMapLocalState(this.wire);
  final String wire;

  /// Whether the map needs to be mapped again.
  bool get needsRemap => this == retired || this == gone || this == unlinked;

  /// A server that does not say (before the column existed) links no map.
  static AccountingMapLocalState of(String? wire) => wire == null
      ? unlinked
      : values.firstWhere((v) => v.wire == wire, orElse: () => unknown);
}
