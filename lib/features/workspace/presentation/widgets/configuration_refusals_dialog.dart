// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a restored file or an applied template left out, said where the result is shown: one group per reason with the
// names of the rows, then what is still to be done here, each with the way to its page.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/configuration_refusal.dart';
import '../../domain/local_setup.dart';
import '../../domain/setup_first_goal.dart';
import '../../domain/setup_goal_answer.dart';
import '../setup_step_words.dart';
import 'configuration_left_list.dart';

export 'configuration_left_list.dart' show ConfigurationOrigin;

/// Says what [refused] left out and which [needs] are still to be done here, and waits for the person to read it;
/// with neither, that the business can do its first goal, [ready]; nothing when that is not known either. Returns the page
/// the person chose to go to, or null.
Future<String?> showConfigurationRefusals(
  BuildContext context,
  List<ConfigurationRefusal> refused,
  ConfigurationOrigin origin, {
  List<LocalSlot> needs = const [],
  SetupGoal? ready,
}) async {
  if (refused.isEmpty && needs.isEmpty && ready == null) return null;
  return showAppDialog<String>(
    context: context,
    builder: (_) => _ConfigurationResultDialog(refused: refused, origin: origin, needs: needs, ready: ready),
  );
}

/// The answer after a configuration arrived: what stayed out by reason, and what is still to be done.
class _ConfigurationResultDialog extends StatelessWidget {
  const _ConfigurationResultDialog({required this.refused, required this.origin, required this.needs, this.ready});

  final List<ConfigurationRefusal> refused;
  final ConfigurationOrigin origin;
  final List<LocalSlot> needs;

  /// The goal the business is ready for; only without anything [refused] or left in [needs].
  final SetupGoal? ready;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final nothingRefused = refused.every((r) => r.isToDo);
    final done = refused.isEmpty && needs.isEmpty ? ready : null;
    return AlertDialog(
      key: const Key('configurationRefusals'),
      scrollable: true,
      title: Text(done != null ? l10n.setupGoalReady : nothingRefused ? l10n.configurationStillToDo : l10n.configurationRefusedTitle),
      content: done != null
          ? Text(setupGoalAnswerWords(l10n, done, const SetupGoalCan()))
          : ConfigurationLeftList(
              refused: refused,
              origin: origin,
              needs: needs,
              onOpen: (route) => Navigator.of(context).pop(route),
            ),
      actions: [
        TextButton(
          key: const Key('configurationRefusalsOk'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    );
  }
}
