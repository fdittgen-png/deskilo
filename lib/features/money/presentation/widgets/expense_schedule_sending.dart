// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person's own recurring expense on its way to the server. What it says goes under one request until it is answered,
// also from a form opened anew: pressed again after a lost answer it is the same agreement, not a second one.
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
import '../../domain/expense_schedule_draft.dart';
import '../../providers/expense_schedule_providers.dart';
import '../../providers/money_command_providers.dart';
import '../../providers/outstanding_requests.dart';
import '../unanswered_request_text.dart';
import 'expense_schedule_refresh.dart';

/// The sending of one open form.
class ExpenseScheduleSending {
  /// Whether the answer to the last request did not come: it may stand, and the same entries are sent under it again.
  bool _unanswered = false;

  /// That what was sent may stand, for the top of the form; nothing while no answer is missing.
  List<Widget> note(AppLocalizations l10n) => [
    if (_unanswered) ...[
      Text(l10n.requestUnanswered, key: const ValueKey('schedule-unanswered')),
      const FormGap(),
    ],
  ];

  /// Sends [draft] for validation with its [details]; true once it is recorded.
  Future<bool> send(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    ExpenseScheduleDraft draft, {
    required ScheduleDetails details,
  }) async {
    final l10n = context.l10n;
    // What the server knows one agreement by: its VAT and its supplier are written on it afterwards.
    final said = '$workspaceId|${draft.content}';
    final outstanding = ref.read(outstandingSchedulesProvider);
    final requestId = outstanding[said] ??= newRequestId();
    Object? failure;
    final problem = await guardSave(
      domain: 'money',
      message: 'create expense schedule failed',
      requestId: requestId,
      action: () => ref
          .read(expenseScheduleCommandProvider)
          .schedule(workspaceId, draft, requestId: requestId, details: details),
      problem: (error) {
        failure = error;
        return requestFailureText(l10n, error);
      },
    );
    _unanswered = failure != null && requestMayStand(failure!);
    if (problem == null) outstanding.remove(said);
    if (!context.mounted) return problem == null;
    if (problem == null) {
      AppSnack.success(context, l10n.schedulePending);
    } else if (!_unanswered) {
      AppSnack.error(context, problem, wayOut: refusalLinkOf(l10n, failure!));
    }
    // Also without an answer: the lists then show whether it arrived.
    refreshExpenseDecisions(ref);
    ref.invalidate(expenseSchedulesProvider(workspaceId));
    return problem == null;
  }
}
