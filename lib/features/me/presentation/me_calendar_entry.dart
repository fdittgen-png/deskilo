// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/row_sign.dart';
import '../providers/me_calendar_providers.dart';

/// #4735 — the way to the person's own calendar, from the Me layer's menu and from Me › Me; nothing while the
/// installation does not offer it.
class MeCalendarEntry extends ConsumerWidget {
  const MeCalendarEntry({super.key, required this.entryKey, this.closesDrawer = false, this.chevron = false});

  /// The row's own key, which the recorder and the tests name it by.
  final String entryKey;

  /// Whether opening the calendar first closes the drawer the row sits in.
  final bool closesDrawer;

  /// Whether the row ends with a chevron, as a door to another page does.
  final bool chevron;

  /// Where the calendar opens.
  static const path = '/me/calendar';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(meCalendarEnabledProvider)) return const SizedBox.shrink();
    return ListTile(
      key: ValueKey(entryKey),
      leading: const RowSign(Icons.calendar_month_outlined),
      title: Text(context.l10n.meCalendarTitle),
      trailing: chevron ? const Icon(Icons.chevron_right) : null,
      onTap: () {
        if (closesDrawer) Navigator.of(context).pop();
        unawaited(context.push(path));
      },
    );
  }
}
