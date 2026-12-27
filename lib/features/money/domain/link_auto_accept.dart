// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// That a business takes over by itself what a linked business sends about orders, switched on at its own link.
/// A link where it is off has none.
class LinkAutoAccept {
  /// On since [since], switched on by [by].
  const LinkAutoAccept({required this.since, this.by = ''});

  /// Reads the setting of one link; null when it is off, also on a server that does not know it.
  static LinkAutoAccept? of(JsonReader r) {
    final since = r.dateTimeOrNull('auto_accept_since');
    if (since == null || !r.isTrue('auto_accept')) return null;
    return LinkAutoAccept(since: since, by: r.stringOr('auto_accept_by'));
  }

  /// When it was switched on: what waited before stays for a person.
  final DateTime since;

  /// The name of whoever switched it on, in whose name it answers; empty when nobody of that name is left.
  final String by;
}
