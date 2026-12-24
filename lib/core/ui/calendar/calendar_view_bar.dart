// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../l10n/context_l10n.dart';

/// The alerts' icon, named with how many are new. [count] is null while it
/// cannot be known.
class CalendarAlertsIcon extends StatelessWidget {
  const CalendarAlertsIcon({super.key, required this.count, required this.icon});

  final int? count;
  final Widget icon;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return switch (count) {
      null => Semantics(
        key: const ValueKey('calendar-alerts-unknown'),
        label: l10n.calendarAlertsCountUnknown,
        child: Badge(child: icon),
      ),
      final n when n > 0 => Semantics(
        key: const ValueKey('calendar-alerts-count'),
        label: l10n.calendarAlertsNew(n),
        child: Badge.count(count: n, child: icon),
      ),
      _ => icon,
    };
  }
}
