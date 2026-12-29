// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'link_auto_limit.dart';

export 'link_auto_limit.dart';

/// That a business takes over by itself what a linked business sends about orders, switched on at its own link.
/// A link where it is off has none.
class LinkAutoAccept {
  /// On since [since], switched on by [by], for changes up to [limit]; [notice] says that the limit is still to be confirmed.
  const LinkAutoAccept({required this.since, this.by = '', this.limit = const LinkAutoLimit(), this.notice = false});

  /// Reads the setting of one link; null when it is off, also on a server that does not know it.
  static LinkAutoAccept? of(JsonReader r) {
    final since = r.dateTimeOrNull('auto_accept_since');
    if (since == null || !r.isTrue('auto_accept')) return null;
    return LinkAutoAccept(
      since: since,
      by: r.stringOr('auto_accept_by'),
      limit: LinkAutoLimit.of(r, percent: 'auto_limit_percent', cents: 'auto_limit_cents'),
      notice: r.isTrue('auto_limit_notice'),
    );
  }

  /// When it was switched on: what waited before stays for a person.
  final DateTime since;

  /// The name of whoever switched it on, in whose name it answers; empty when nobody of that name is left.
  final String by;

  /// Up to where a change is taken over; beyond it a person is asked.
  final LinkAutoLimit limit;

  /// Whether it was on before there was a limit, and nobody confirmed yet that changes ask since.
  final bool notice;
}
