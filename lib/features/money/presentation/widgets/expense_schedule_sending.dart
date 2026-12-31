// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person's own recurring expense on its way to the server. What it says goes under one request until its outcome is
// known: pressed again after a lost answer it is the same agreement, not a second one, and what became of it meanwhile is
// said. Until then its entries rest, also in a form that was closed and is opened again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart' show refusalLinkOf;
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/schedule_expense.dart';
import '../../domain/expense_schedule.dart';
import '../../domain/expense_schedule_draft.dart';
import '../../providers/expense_schedule_providers.dart';
import '../../providers/money_command_providers.dart';
import '../invoicing/credit_note_held.dart';
import '../unanswered_request_text.dart';
import 'expense_schedule_refresh.dart';

/// The sending of one form, open or closed without an answer.
class ExpenseScheduleSending {
  /// What was sent last and the id it went under: the same entries keep it, others are another request.
  ({String said, String requestId})? _sent;

  /// Whether the answer to [_sent] is missing: it may stand.
  bool _unanswered = false;

  /// The detail that was not taken of an agreement that is recorded.
  ScheduleDetail? _refused;

  /// Whether the answer to what was sent is missing.
  bool get isUnanswered => _unanswered;

  /// [entries], at rest while what was sent may stand or stands: other entries would be a second agreement. [detail] is
  /// the detail they are for; the one that was refused, and what is written after it, can then be chosen again.
  Widget entries(List<Widget> entries, {ScheduleDetail? detail}) => CreditNoteHeld(
    held: _unanswered || switch (_refused) {
      null => false,
      final refused => detail == null || detail.index < refused.index,
    },
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: entries),
  );

  /// What stands of what was sent, for the top of the form; nothing while nothing does.
  List<Widget> note(AppLocalizations l10n) => [
    if (_unanswered) ...[
      Text(l10n.requestUnanswered, key: const ValueKey('schedule-unanswered')),
      const FormGap(),
    ] else if (_refused case final detail?) ...[
      Text(l10n.scheduleDetailRefused(detail.name), key: const ValueKey('schedule-detail-refused')),
      const FormGap(),
    ],
  ];

  /// Sends [draft] for validation with its [details]; true once it is recorded and nothing is left to do about it.
  Future<bool> send(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    ExpenseScheduleDraft draft, {
    required ScheduleDetails details,
  }) async {
    final l10n = context.l10n;
    final again = _unanswered || _refused != null;
    final sent = _sent;
    final requestId = sent != null && (again || sent.said == draft.content) ? sent.requestId : newRequestId();
    _sent = (said: draft.content, requestId: requestId);
    ScheduleSent? came;
    Object? failure;
    // from here on it may stand, whatever becomes of the page behind the form
    _unanswered = true;
    final command = ref.read(expenseScheduleCommandProvider);
    final problem = await guardSave(
      domain: 'money',
      message: 'create expense schedule failed',
      requestId: requestId,
      action: () async => came = await command.schedule(
        workspaceId,
        draft,
        requestId: requestId,
        details: details,
        again: again,
      ),
      problem: (error) {
        failure = error;
        return requestFailureText(l10n, error);
      },
    );
    _unanswered = failure != null && requestMayStand(failure!);
    _refused = switch (came) {
      ScheduleDetailRefused(:final detail) => detail,
      null => _refused, // no news of an agreement that is recorded
      _ => null,
    };
    final fate = switch (came) {
      ScheduleRecorded(:final status) => _fateOf(status),
      _ => null,
    };
    if (fate == RequestFate.gone) _sent = null;
    if (!context.mounted) return problem == null;
    // Also without an answer: the lists then show whether it arrived.
    refreshExpenseDecisions(ref);
    ref.invalidate(expenseSchedulesProvider(workspaceId));
    if (failure case final error?) {
      if (!_unanswered) AppSnack.error(context, problem!, wayOut: refusalLinkOf(l10n, error));
      return false;
    }
    switch (came) {
      case ScheduleRecorded():
        final gone = sayRequestFate(context, fate!, waits: l10n.schedulePending);
        if (gone != null) AppSnack.error(context, gone);
        return gone == null;
      case ScheduleDetailRefused(:final detail, :final reason):
        AppSnack.error(
          context,
          requestRefusalText(l10n, reason, otherwise: l10n.scheduleDetailRefused(detail.name)),
          wayOut: refusalLinkOf(l10n, reason),
        );
        return false;
      case ScheduleIncomplete() || null:
        AppSnack.error(context, l10n.scheduleMissingFields);
        return false;
    }
  }
}

/// What became of an agreement that stands as [status].
RequestFate _fateOf(ScheduleStatus? status) => switch (status) {
  ScheduleStatus.pending => RequestFate.waits,
  ScheduleStatus.active => RequestFate.approved,
  ScheduleStatus.rejected || ScheduleStatus.ended => RequestFate.gone,
  null => RequestFate.unread,
};
