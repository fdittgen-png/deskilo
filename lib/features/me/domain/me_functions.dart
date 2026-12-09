// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4758 -- the functions of the Me space a person may hide, for themself, in their own profile settings
// (my_me_functions_v1, 1136). Every Me function is always available; a hidden one leaves the person's Me menu and
// pages, and showing it again loses nothing. Home (with what the person has to pay), their spaces, My data (the invoices
// they received) and Me itself are always there and are not listed here. Pure Dart.

/// A function of the Me space that a person may hide.
enum MeFunction {
  calendar('calendar'),
  meetings('meetings'),
  calendarFeed('calendar_feed'),
  discover('discover'),
  messages('messages');

  const MeFunction(this.wire);

  final String wire;

  /// The function named [wire]; null for one this app does not know (it is left out, never read as another).
  static MeFunction? of(String wire) {
    for (final f in values) {
      if (f.wire == wire) return f;
    }
    return null;
  }

  /// Whether this function lives inside another the person may hide too: hidden with it.
  MeFunction? get within => switch (this) {
    meetings || calendarFeed => calendar,
    _ => null,
  };
}

/// Whether [function] shows, given the functions the person hides: never when it, or the function it lives in, is hidden.
bool meFunctionShown(Set<MeFunction> hidden, MeFunction function) =>
    !hidden.contains(function) &&
    (function.within == null || !hidden.contains(function.within));

/// The person's choice of what their Me space shows, read and changed for the person only.
abstract interface class MeFunctionsRepository {
  /// The functions the person hides.
  Future<Set<MeFunction>> hidden();

  /// Shows or hides [function]; answers the functions hidden after the change.
  Future<Set<MeFunction>> set(MeFunction function, {required bool shown});
}

/// The functions in [wires] this app knows.
Set<MeFunction> meFunctionsOf(Iterable<Object?> wires) => {
  for (final w in wires)
    if (w is String) ?MeFunction.of(w),
};
