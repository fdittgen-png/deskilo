// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk's four tasks on a customer, each a short form: sell a pass (a sheet of its own), grant one for free (saying why), freeze one for
// dates, give a session back (saying why). Opened from a row of the customers table or from the customer's pane. What
// a task offers is read before it opens (the products on sale, what the customer holds), so its choices hold still
// while it is open. The commands keep one request id per intent: the same content sent again after a lost answer is
// answered once, and a changed form is a new intent. The server checks the right again on confirming: a right taken away meanwhile is
// refused there and said in its own words, with nothing written.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/server_answer_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/business_date_provider.dart';
import '../application/desk_task_commands.dart';
import '../domain/session_desk_customers.dart';
import '../domain/session_desk_tasks.dart';
import '../providers/session_desk_customer_providers.dart';
import '../providers/session_holding_providers.dart';
import '../providers/session_product_providers.dart';
import 'session_sell_pass_sheet.dart';

/// The words of a task's name: its menu entry, its sheet's title and its button.
String deskTaskLabel(AppLocalizations l10n, DeskTask task) => switch (task) {
  DeskTask.sell => l10n.deskTaskSell,
  DeskTask.grant => l10n.deskTaskGrant,
  DeskTask.freeze => l10n.deskTaskFreeze,
  DeskTask.giveBack => l10n.deskTaskGiveBack,
};

/// The words under a field for what keeps a task's form from being sent.
String _problemText(AppLocalizations l10n, DeskTaskProblem problem) => switch (problem) {
  DeskTaskProblem.productMissing => l10n.deskTaskProductMissing,
  DeskTaskProblem.reasonMissing => l10n.deskTaskReasonMissing,
  DeskTaskProblem.reasonTooLong => l10n.deskTaskReasonTooLong(deskTaskReasonMax),
  DeskTaskProblem.datesMissing => l10n.deskTaskDatesMissing,
  DeskTaskProblem.datesPast => l10n.deskTaskDatesPast,
  DeskTaskProblem.useMissing => l10n.deskTaskUseMissing,
};

/// One choice of a task's form: its id and the words it is shown in.
typedef _Choice = (String, String);

/// The fields of a task's form, by the key its problems are shown under.
const _choiceField = 'choice';
const _reasonField = 'reason';
const _toField = 'to';

/// The desk's tasks on a customer, opened from a row of the customers table or from the customer's pane.
abstract final class DeskTaskSheet {
  /// Runs [task] on [customer] in [workspaceId]: reads what the task offers, opens its form, and when it was done says so
  /// and reads the customers and what the customer holds again. [entitlementId] preselects the held pass a freeze or a
  /// give-back is about when it was opened from that pass. Answers whether the task was done.
  static Future<bool> open(
    BuildContext context,
    WidgetRef ref, {
    required DeskTask task,
    required String workspaceId,
    required DeskCustomer customer,
    String? entitlementId,
  }) async {
    // a sale has a form of its own, the same whether it starts from a client or from the page
    if (task == DeskTask.sell) return showSellPassSheet(context, workspaceId: workspaceId, customer: customer);
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    final today = ref.read(businessDateOfProvider)(ref.read(clockProvider).now());
    final held = (workspaceId: workspaceId, memberId: customer.memberId);
    final List<_Choice> choices;
    try {
      choices = await _choicesOf(ref, task, held, today, format, only: entitlementId);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('sessions', 'what a desk task offers could not be read', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, knownRefusalText(l10n, e) ?? l10n.sessionSaveFailed);
      return false;
    }
    if (!context.mounted) return false;
    final preselected = task == DeskTask.freeze ? entitlementId : null;
    final form = _DeskTaskForm(task, workspaceId, customer.memberId, today);
    final done = await showScopedFormSheet(
      context,
      (ref) => form.sheet(
        ref.read(deskTaskCommandsProvider),
        l10n,
        choices,
        preselected: choices.any((c) => c.$1 == preselected) ? preselected : null,
      ),
    );
    if (!done || !context.mounted) return false;
    ref
      ..invalidate(deskCustomersProvider(workspaceId))
      ..invalidate(memberSessionHoldingsProvider(held));
    // a task's outcome replaces the notice of the one before: each says what was just done
    AppSnack.success(context, switch (task) {
      DeskTask.sell => l10n.deskTaskSold(customer.name),
      DeskTask.grant => l10n.deskTaskGranted(customer.name),
      DeskTask.freeze => l10n.deskTaskFrozen,
      DeskTask.giveBack => l10n.deskTaskRestored,
    }, replace: true);
    return true;
  }
}

/// What [task] offers: the active products for a grant; the passes held now for a freeze; each session a
/// held pass paid for and still counts, the latest first, for a give-back (a revoked one gets nothing back), only those
/// of the pass [only] when the give-back was opened from it.
Future<List<_Choice>> _choicesOf(
  WidgetRef ref,
  DeskTask task,
  ({String workspaceId, String memberId}) held,
  DateTime today,
  AppFormat format, {
  String? only,
}) async {
  if (task == DeskTask.grant) {
    final products = await ref.read(sessionProductsProvider(held.workspaceId).future);
    return [
      for (final p in products)
        if (p.active) (p.id, p.name),
    ];
  }
  final holdings = await ref.read(memberSessionHoldingsProvider(held).future);
  if (task == DeskTask.freeze) {
    return [
      for (final e in holdings.heldOn(today))
        if (e.currentOn(today)) (e.id, e.name),
    ];
  }
  return [
    for (final e in holdings.entitlements)
      if (e.state != HeldState.revoked && (only == null || e.id == only))
        for (final u in e.uses) (u.id, '${e.name} · ${format.calendarDay(u.day)}'),
  ];
}

/// The state of one task's form while it is open: the choice, the reason, the dates, and the intent's request id.
class _DeskTaskForm {
  _DeskTaskForm(this.task, this.workspaceId, this.memberId, this.today);

  final DeskTask task;
  final String workspaceId;
  final String memberId;
  final DateTime today;
  final _fields = FormControllers({_reasonField: ''});
  String? _choice;
  DateTime? _from;
  DateTime? _to;

  bool get _asksReason => task == DeskTask.grant || task == DeskTask.giveBack;

  /// What keeps the form from being sent, by field; empty when it may be sent.
  Map<String, DeskTaskProblem> problems() => {
    if (_choice == null)
      _choiceField: task == DeskTask.giveBack ? DeskTaskProblem.useMissing : DeskTaskProblem.productMissing,
    if (_asksReason) _reasonField: ?deskReasonProblem(_fields[_reasonField].text),
    if (task == DeskTask.freeze) _toField: ?deskFreezeProblem(_from, _to, today),
  };

  /// The sheet of the task, its fields read from [choices]; [preselected] is the choice it opens on.
  /// The task is sent through [commands], read by the sheet's own scope.
  AppFormSheet sheet(DeskTaskCommands commands, AppLocalizations l10n, List<_Choice> choices, {String? preselected}) {
    _choice ??= preselected ?? (choices.length == 1 ? choices.single.$1 : null);
    _from ??= today;
    final label = deskTaskLabel(l10n, task);
    return AppFormSheet(
      title: label,
      submitLabel: label,
      submitKey: ValueKey('desk-task-${task.name}-submit'),
      onDispose: _fields.dispose,
      validate: () => {for (final e in problems().entries) e.key: _problemText(l10n, e.value)},
      onSubmit: () => _send(commands, l10n),
      builder: (context, refresh) => [
        if (task == DeskTask.giveBack) Text(l10n.deskTaskGiveBackNote),
        const FormGap(),
        AppDropdownField<String>(
          key: ValueKey('desk-task-${task.name}-choice'),
          fieldKey: _choiceField,
          label: switch (task) {
            DeskTask.freeze => l10n.deskTaskHeld,
            DeskTask.giveBack => l10n.deskTaskSession,
            _ => l10n.deskTaskProduct,
          },
          value: _choice,
          items: choices,
          itemKey: (id) => ValueKey('desk-task-choice-$id'),
          onChanged: (id) {
            _choice = id;
            refresh();
          },
        ),
        if (task == DeskTask.freeze) ...[
          const FormGap(),
          AppDateField(
            key: const ValueKey('desk-task-freeze-from'),
            label: l10n.deskTaskFrom,
            value: _from,
            isRequired: true,
            onChanged: (read) => _from = read.date,
          ),
          const FormGap(),
          AppDateField(
            key: const ValueKey('desk-task-freeze-to'),
            fieldKey: _toField,
            label: l10n.deskTaskTo,
            value: _to,
            isRequired: true,
            onChanged: (read) => _to = read.date,
          ),
        ],
        if (_asksReason) ...[
          const FormGap(),
          AppTextField(
            key: ValueKey('desk-task-${task.name}-reason'),
            controller: _fields[_reasonField],
            fieldKey: _reasonField,
            label: l10n.deskTaskReason,
            maxLength: deskTaskReasonMax,
            textCapitalization: TextCapitalization.sentences,
          ),
        ],
      ],
    );
  }

  /// Sends the task; null when done, else the server's refusal (or the lost answer) in its words.
  Future<String?> _send(DeskTaskCommands commands, AppLocalizations l10n) async {
    final refused = await commands.send(workspaceId, (
      task: task,
      memberId: memberId,
      choice: _choice!,
      reason: _fields[_reasonField].text,
      from: _from,
      to: _to,
    ));
    if (refused == null) return null;
    return serverAnswerText(l10n, refused) ?? knownRefusalText(l10n, refused) ?? l10n.sessionSaveFailed;
  }
}
