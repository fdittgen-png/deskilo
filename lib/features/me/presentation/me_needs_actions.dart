// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 -- what a Needs-you row of Me › Today offers beside its text: its verb, and Remind me tomorrow with Undo.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/personal_theme.dart';
import '../../../core/ui/app_snack.dart';
import '../providers/me_snooze_provider.dart';

/// The verb of a Needs-you row: a quiet tonal pill, the same way in as the row itself.
class MeNeedsVerb extends StatelessWidget {
  const MeNeedsVerb({super.key, required this.buttonKey, required this.label, required this.onPressed});

  final Key buttonKey;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.tonal(
        key: buttonKey,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, PersonalShellMetrics.minTarget),
          shape: const StadiumBorder(),
        ),
        onPressed: onPressed,
        child: Text(label),
      );
}

/// Remind me tomorrow: the row leaves Today for a day, with Undo.
class MeSnoozeButton extends ConsumerWidget {
  const MeSnoozeButton({super.key, required this.itemKey});

  final String itemKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
        key: ValueKey('me-overview-snooze-$itemKey'),
        tooltip: context.l10n.meSnoozeTomorrow,
        icon: const Icon(Icons.snooze_outlined),
        onPressed: () => snooze(context, ref, itemKey),
      );

  /// Reminds of [itemKey] tomorrow, with Undo: the button, and S on the row (#4921 S8).
  static void snooze(BuildContext context, WidgetRef ref, String itemKey) {
    final snooze = ref.read(meSnoozeProvider.notifier);
    unawaited(snooze.snooze(itemKey));
    AppSnack.info(
      context,
      context.l10n.meSnoozed,
      replace: true,
      action: SnackBarAction(
        key: const ValueKey('me-overview-snooze-undo'),
        label: context.l10n.meSnoozeUndo,
        onPressed: () => unawaited(snooze.wake(itemKey)),
      ),
    );
  }
}
