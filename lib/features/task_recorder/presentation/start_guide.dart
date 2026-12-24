// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Starting a guide on the live app: the one way in for the list of guides
// and for the editor.

import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../../core/ui/unsaved_changes_guard.dart';
import '../guide/guide_codec.dart';
import '../guide/guide_destination.dart';
import '../guide/guide_session.dart';

/// Starts [guide] at [at] (its first step when null) and opens that step's
/// page, or says why it cannot. While another guide runs the person chooses
/// which one goes on. [beforeLeaving] runs once the guide has started and
/// before the page is left. True when the guide started.
Future<bool> startGuide(
  BuildContext context,
  WidgetRef ref,
  TaskGuide guide, {
  GuideStep? at,
  VoidCallback? beforeLeaving,
}) async {
  final l10n = context.l10n;
  final decoded = decodeGuideText(encodeGuideText(guide));
  if (!decoded.runnable) {
    AppSnack.error(context, l10n.guideStartNotRunnable);
    return false;
  }
  if (guide.steps.any((s) => guideStepRoute(guide.steps, s) == null)) {
    AppSnack.error(context, l10n.guideHostDestinationMissing);
    return false;
  }
  final session = ref.read(guideSessionProvider);
  if (session.active) {
    final second = await showAppDialog<bool>(
      context: context,
      builder: (_) => SecondGuideDialog(
        running: session.guide?.title ?? l10n.guideHostTitle,
        next: guide.title ?? l10n.guideHostTitle,
      ),
    );
    // Closing the question leaves the running guide as it is.
    if (second != true || !context.mounted) return false;
  }
  final notifier = ref.read(guideSessionProvider.notifier);
  if (!notifier.start(decoded.guide!)) {
    AppSnack.error(context, l10n.guideStartRefused);
    return false;
  }
  if (at != null) notifier.visit(at.id);
  final route = guideStepRoute(guide.steps, at ?? guide.steps.first);
  // Of a record page the list opens: the reader chooses the record.
  final entry = route == null ? null : pageCatalogue.entryOf(route);
  final router = GoRouter.maybeOf(context);
  final navigator = Navigator.of(context);
  beforeLeaving?.call();
  await LeaveGuards.leave(() {
    navigator.popUntil((route) => route.isFirst);
    if (router != null && entry != null) router.go(entry);
  });
  return true;
}

/// Asks which guide goes on, the one that is running or the next one. Answers
/// true for the next one.
@visibleForTesting
class SecondGuideDialog extends StatelessWidget {
  const SecondGuideDialog({super.key, required this.running, required this.next});

  /// The names of the two guides.
  final String running;
  final String next;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.guideSecondTitle),
      content: Text(l10n.guideSecondBody(running)),
      actions: [
        TextButton(
          key: const ValueKey('guide-second-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.guideSecondKeep(running)),
        ),
        FilledButton(
          key: const ValueKey('guide-second-start'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.guideSecondStart(next)),
        ),
      ],
    );
  }
}
