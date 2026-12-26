// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Start, Stop and every other change of the timer, and what is said when the device did not do it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../application/time_draft_keeper.dart';
import '../providers/time_draft_providers.dart';

/// Why the timer was not read or changed, for [error].
String timerFailureText(AppLocalizations l10n, Object error) => switch (error) {
  TimeDraftsNotKept() => l10n.memberTimerNotKept,
  TimeDraftsUnreadable() => l10n.memberTimerUnreadable,
  _ => l10n.memberTimerSilent,
};

/// Runs the change [act], called [what] in the trace, and says a failure. [act] answers false when another window changed
/// the timer since: that is said, and what is there now is shown.
Future<void> changeTimer(BuildContext context, String what, Future<bool> Function() act) async {
  final l10n = context.l10n;
  var done = true;
  final problem = await guardSave(
    domain: 'projects',
    message: 'timer $what failed',
    action: () async => done = await act(),
    problem: (e) => timerFailureText(l10n, e),
  );
  if (!context.mounted) return;
  if (problem != null) {
    AppSnack.error(context, problem);
  } else if (!done) {
    AppSnack.info(context, l10n.memberTimerElsewhere);
  }
}

/// What a press on the timer of a business does.
class TimerPresses {
  const TimerPresses(this._context, this._ref, this._workspaceId);

  final BuildContext _context;
  final WidgetRef _ref;
  final String _workspaceId;

  TimeDraftsNotifier get _timer => _ref.read(timeDraftsProvider(_workspaceId).notifier);

  /// Starts it now, for [project] and with the words [label] where they are known. One that runs ends at this moment.
  Future<void> start({String? project, String label = ''}) {
    final now = _ref.read(clockProvider).now(), timer = _timer;
    return changeTimer(
      _context,
      'start',
      () => timer.change((d) => d.start(newRequestId(), now, project: project, label: label)),
    );
  }

  /// Ends the one that runs now.
  Future<void> stop() {
    final now = _ref.read(clockProvider).now(), timer = _timer;
    return changeTimer(_context, 'stop', () => timer.change((d) => d.stop(now)));
  }
}

/// Asks [title] with its reason [why]; true for the button [yes], which carries the key [name].
Future<bool> askAboutTimer(
  BuildContext context, {
  required String title,
  required String why,
  required String yes,
  required String name,
}) async {
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(why),
      actions: [
        TextButton(
          key: const ValueKey('member-timer-keep'),
          onPressed: () => Navigator.pop(c, false),
          child: Text(c.l10n.commonCancel),
        ),
        TextButton(key: ValueKey(name), onPressed: () => Navigator.pop(c, true), child: Text(yes)),
      ],
    ),
  );
  return sure ?? false;
}
