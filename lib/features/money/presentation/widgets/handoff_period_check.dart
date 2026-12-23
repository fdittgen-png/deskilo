// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The check of the period inside the hand-over to the accountant: it runs when the hand-over opens, and the file can be
// saved only once it says that the period adds up, or once the person has ticked what they send all the same.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../domain/period_check.dart';
import '../../domain/period_check_handover.dart';
import 'period_check_again.dart';
import 'period_check_result.dart';

/// After how many checks in a row without a complete answer the file may go out unchecked. A business too large to be
/// checked in time could otherwise never hand anything over.
const int _incompleteRunsBeforeTick = 2;

/// What one reading of the check brought: the check, and the issuer's name where the business has more than one site.
typedef HandoffCheckAnswer = ({PeriodCheck check, String? siteName});

/// The check of one hand-over: runs it, keeps what the person ticked, and reads it once more on Save so that a file
/// never goes out with a check older than the newest change.
class HandoffPeriodCheck extends ChangeNotifier {
  HandoffPeriodCheck({required this.read, required this.onOpen});

  /// Asks for the check of the period of the file.
  final Future<HandoffCheckAnswer> Function() read;

  /// Leaves the hand-over and opens the document at an address.
  final void Function(String path) onOpen;

  HandoffCheckAnswer? _answer;
  bool _running = false;
  bool _outdated = false;
  bool _accepted = false;
  bool _closed = false;

  /// How many checks in a row had no complete answer.
  int _incomplete = 0;

  /// True while an answer is awaited.
  bool get running => _running;

  /// True when the books changed after the shown check.
  bool get outdated => _outdated;

  /// True once the person ticked to send the file as it is.
  bool get accepted => _accepted;

  /// The last answer; null when there is none, or when it could not be read.
  HandoffCheckAnswer? get answer => _answer;

  /// The last answer as the hand-over weighs it.
  HandoverCheck get weighed => HandoverCheck(_answer?.check);

  /// Whether the person may send the file without a complete check.
  bool get mayGoUnchecked =>
      weighed.ask == HandoverCheckAsk.runAgain &&
      _incomplete >= _incompleteRunsBeforeTick;

  /// Whether nothing in the check stops the file.
  bool get ready =>
      !_running &&
      !_outdated &&
      switch (weighed.ask) {
        HandoverCheckAsk.nothing => true,
        HandoverCheckAsk.acceptDifferences => _accepted,
        HandoverCheckAsk.runAgain => mayGoUnchecked && _accepted,
      };

  /// The file about this check for the accountant's folder.
  String get file {
    final ask = weighed.ask;
    return periodCheckFile(
      weighed,
      sentWithDifferences:
          _accepted && ask == HandoverCheckAsk.acceptDifferences,
      sentWithoutCompleteCheck: _accepted && ask == HandoverCheckAsk.runAgain,
    );
  }

  /// The person ticked, or took the tick back.
  void accept({required bool accepted}) {
    _accepted = accepted;
    _changed();
  }

  /// Runs the check, or runs it again: what was ticked before was about the answer before.
  Future<void> run() async {
    if (_running) return;
    final answer = await _ask();
    if (_closed) return;
    _answer = answer;
    _outdated = false;
    _accepted = false;
    _incomplete = weighed.ask == HandoverCheckAsk.runAgain
        ? _incomplete + 1
        : 0;
    _changed();
  }

  /// Save was pressed: true when the file may go. The check is read once more; when the books have changed since the
  /// shown one, or when it can no longer be read, the person is asked to run it again. A file the person sends without
  /// a complete check has nothing to compare.
  Future<bool> confirm() async {
    if (!ready) return false;
    final shown = _answer;
    if (shown == null || mayGoUnchecked) return true;
    final fresh = await _ask();
    if (_closed) return false;
    if (fresh != null && fresh.check.digest == shown.check.digest) {
      _answer = fresh;
      _changed();
      return true;
    }
    _accepted = false;
    if (fresh == null) {
      _answer = null;
      _incomplete = 1;
    } else {
      _outdated = true;
    }
    _changed();
    return false;
  }

  /// One reading; null when it failed, which is traced.
  Future<HandoffCheckAnswer?> _ask() async {
    _running = true;
    _changed();
    try {
      return await read();
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'money',
        'the check before the hand-over could not be read',
        error: e,
        stackTrace: st,
      );
      return null;
    } finally {
      _running = false;
    }
  }

  void _changed() {
    if (!_closed) notifyListeners();
  }

  /// The hand-over closed: an answer that comes later changes nothing.
  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }
}

/// The check as the hand-over shows it: the wait, the result, and what the person has to do before Save.
class HandoffPeriodCheckSection extends StatelessWidget {
  const HandoffPeriodCheckSection({super.key, required this.check});

  final HandoffPeriodCheck check;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: check,
    builder: (context, _) {
      final l = context.l10n;
      return Column(
        key: const ValueKey('handoff-check'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: AppSpacing.lg),
          Semantics(
            header: true,
            child: Text(
              l.periodCheckTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (check.running)
            Semantics(
              liveRegion: true,
              child: Text(
                l.periodCheckRunning,
                key: const ValueKey('handoff-check-running'),
              ),
            )
          else ...[
            ?_again(context),
            if (check.answer case final answer?)
              PeriodCheckResult(
                check: answer.check,
                siteName: answer.siteName,
                handover: true,
                onOpen: check.onOpen,
              ),
            ?_tick(context),
          ],
        ],
      );
    },
  );

  /// Why the check has to run again, with the button; null when it stands.
  Widget? _again(BuildContext context) {
    final l = context.l10n;
    final (name, text) = switch (check) {
      HandoffPeriodCheck(outdated: true) => (
        'outdated',
        l.handoffCheckOutdated,
      ),
      HandoffPeriodCheck(answer: null) => ('failed', l.handoffCheckFailed),
      _ when check.weighed.ask == HandoverCheckAsk.runAgain => (
        'incomplete',
        l.handoffCheckAgain,
      ),
      _ => ('', ''),
    };
    if (name.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: PeriodCheckAgain(
        key: ValueKey('handoff-check-$name'),
        text: text,
        onRun: () => unawaited(check.run()),
      ),
    );
  }

  /// The tick that sends the file all the same; null when none is asked for or none is allowed yet.
  Widget? _tick(BuildContext context) {
    final l = context.l10n;
    if (check.outdated) return null;
    final title = switch (check.weighed.ask) {
      HandoverCheckAsk.acceptDifferences => l.handoffAcceptDifferences,
      HandoverCheckAsk.runAgain when check.mayGoUnchecked =>
        l.handoffAcceptUnchecked,
      _ => null,
    };
    if (title == null) return null;
    return AppCheckbox(
      key: const ValueKey('handoff-check-accept'),
      value: check.accepted,
      onChanged: (ticked) => check.accept(accepted: ticked),
      title: title,
    );
  }
}
