// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What becomes of "the preferred one" when a row of a customer goes to another record and comes back.

/// Remembers which rows gave up being the preferred one of their customer because the record they went to had one, so that a
/// row that comes back untouched is the preferred one again.
class DemoPreferredOnMove {
  /// The revision each of those rows had when it gave it up: one changed since keeps what was last said about it.
  final _gaveUp = <String, int>{};

  /// Whether the row [id] at [revision] is the preferred one of the record it goes to; [taken] says that record has one.
  bool after(String id, int revision, {required bool preferred, required bool taken}) {
    final gaveUpAt = _gaveUp.remove(id);
    final wants = preferred || gaveUpAt == revision;
    if (wants && taken) _gaveUp[id] = revision;
    return wants && !taken;
  }
}
