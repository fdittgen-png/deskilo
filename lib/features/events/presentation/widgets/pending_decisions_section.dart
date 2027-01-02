// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/event_sources.dart';
import '../../../../core/observe/task_observer.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/time/clock.dart' show clockProvider;
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/decision_tasks.dart';
import '../../domain/event_decision.dart';
import '../../domain/left_out_invoice.dart';
import '../../domain/validation_policy.dart';
import '../../domain/workspace_event.dart';
import '../../providers/event_providers.dart';
import '../event_destination.dart';
import '../event_lines.dart';
import '../event_when.dart';
import '../left_out_words.dart';
import 'decline_reason_form.dart';
import 'validation_trail.dart';
import 'waiting_request.dart';

/// "To decide": the decisions pinned for this member, one compact row each,
/// deciding in one tap.
///
/// #1306 — extracted from the events face so the calendar can carry the
/// same section when a workspace switches the events bell off: the
/// decision signal must survive the bell, and one row layout means one
/// wording and one decide path wherever the question is asked.
class PendingDecisionsSection extends ConsumerStatefulWidget {
  const PendingDecisionsSection({
    super.key,
    required this.pending,
    this.recorded = false,
  });

  /// The events this member is asked to decide, in the caller's order.
  final List<WorkspaceEvent> pending;

  /// #1881 B — whether a decision is a task-recorder step here: on the
  /// calendar, yes; inside the inbox, whose feed is protected, never.
  final bool recorded;

  @override
  ConsumerState<PendingDecisionsSection> createState() => _PendingDecisionsSectionState();
}

class _PendingDecisionsSectionState extends ConsumerState<PendingDecisionsSection> {
  /// The requests whose decision is on its way: their buttons wait for the answer, so one tap is one decision.
  final _sent = <String>{};

  /// The request that is being declined: its row asks why before it sends the answer.
  String? _declining;

  /// Sends the decision on [event] and says what became of it. The row is gone by then when the server took it, so the
  /// page says it. A decline carries its [reason], if any.
  Future<void> _decide(WorkspaceEvent event, String line, {required bool accept, String reason = ''}) async {
    if (!_sent.add(event.id)) return;
    setState(() {});
    final l10n = context.l10n;
    final page = AppSnack.pageOf(context);
    final attempt = widget.recorded
        ? taskObserver.attempt(EventActions.decide,
            payload: {'decision': accept ? 'accept' : 'decline'})
        : null;
    // A refusal the app knows is said in its own sentence, such as the invoice that already uses a payment's credit.
    String? sentence;
    var before = false;
    // taken now: the page may be gone once the answer is there
    final events = ref.read(eventRepositoryProvider);
    final refusal = await decideEvent(
      ref,
      event.id,
      accept: accept,
      reason: reason,
      onRefused: (e) =>
          sentence = declineWordsUnknown(e) ? l10n.declineReasonUnknown : guardedFailureText(l10n, e, otherwise: ''),
      onDecidedBefore: () => before = true,
    );
    final left = refusal == null && accept && !before ? await invoicesLeftOut(events, event) : const <LeftOutInvoice>[];
    _sent.remove(event.id);
    // after a refusal the words stay where they were written
    if (refusal == null && _declining == event.id) _declining = null;
    if (mounted) setState(() {});
    attempt?.resolve(refusal == null
        ? EventOutcomes.decided
        : EventOutcomes.notConfirmed);
    if (!page.mounted) return;
    if (before) {
      // done, though perhaps not by this person or not this way: what was asked for is not claimed
      AppSnack.info(page, l10n.refusalAlreadyDecided);
      return;
    }
    if (refusal == null) {
      // a decision says what it did, naming the request, and which invoice its payment did not reach
      if (leftOutAfterApproval(l10n, left) case final words?) {
        AppSnack.info(page, '${l10n.eventDecidedAccepted(line)}\n$words');
        return;
      }
      AppSnack.success(page, accept ? l10n.eventDecidedAccepted(line) : l10n.eventDecidedDeclined(line));
      return;
    }
    final base = l10n.workspaceGenericError;
    final known = sentence ?? '';
    AppSnack.error(page, known.isNotEmpty ? known : (refusal.isEmpty ? base : '$base\n$refusal'));
  }

  /// #2573 — the record the request was filed as (an expense's purchase
  /// document), read only; a request filed as nothing the reader may see
  /// says so.
  Future<void> _openSource(BuildContext context, EventSourceOpener opener,
      String workspaceId, WorkspaceEvent event) async {
    final l10n = context.l10n;
    final opened = await opener.open(context, workspaceId, event.id);
    if (!opened && context.mounted) {
      AppSnack.info(context, l10n.eventSourceNotFound);
    }
  }

  /// Decline and Accept for [event], which [line] names; both rest while a decision on it is on its way.
  List<Widget> _answers(BuildContext context, WorkspaceEvent event, String line) {
    final l10n = context.l10n;
    final sent = _sent.contains(event.id);
    return [
      IconButton(
        key: ValueKey('pending-decisions-section-event-reject-${event.id}'),
        tooltip: l10n.eventReject,
        color: Theme.of(context).colorScheme.error,
        onPressed: sent
            ? null
            : () => setState(() => _declining = event.id),
        icon: const Icon(Icons.close),
      ),
      FilledButton.icon(
        key: ValueKey('pending-decisions-section-event-accept-${event.id}'),
        style: FilledButton.styleFrom(
          // The desk's compact density is for the desk window; on
          // a touch-sized one the button keeps its 48 dp (#4036).
          visualDensity:
              WindowClass.of(context).atLeast(WindowClass.expanded)
              ? VisualDensity.compact
              : VisualDensity.standard,
          minimumSize: Size(
            64,
            WindowClass.of(context).atLeast(WindowClass.expanded)
                ? 0
                : kMinInteractiveDimension,
          ),
          backgroundColor: AppStatusColors.successOf(
            Theme.of(context).brightness,
          ),
          foregroundColor:
              AppStatusColors.onSuccessOf(
            Theme.of(context).brightness,
          ),
        ),
        onPressed: sent
            ? null
            : () => _decide(event, line, accept: true),
        icon: const Icon(Icons.check, size: 18),
        label: Text(l10n.eventAccept),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final openers = ref.watch(eventSourceOpenersProvider);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    final names = ref.watch(memberNamesProvider).value ?? const {};
    final targets = ref.watch(targetNamesProvider).value ?? const {};
    final decisions = ref.watch(eventDecisionsProvider).value ??
        const <String, List<EventDecision>>{};
    final policies =
        ref.watch(validationPoliciesProvider).value ?? const <ValidationPolicy>[];
    final currency = appFormatOf(context).moneyIn(ref.watch(currentWorkspaceProvider).value?.currencyCode);
    final format = ref.watch(appFormatProvider);
    return Column(
      key: const ValueKey('pending-decisions'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xs,
        ),
        // #3286: a named section of its own, so a screen reader can jump to
        // the approvals apart from the calendar's filters.
        child: Semantics(
          header: true,
          child: Text(
            l10n.eventsPendingHeader,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      ),
      // #440: one COMPACT row per pending decision — message,
      // one metadata line (time · quorum), actions inline on
      // the trailing edge. The old layout spent ~300px per
      // card on a full-width button row of dead space.
      for (final (event, line) in [
        for (final e in widget.pending) (e, eventLine(l10n, e, names, targets, currency, format: format)),
      ])
        Card(
          margin: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.sm, AppSpacing.xs,
              AppSpacing.sm,
            ),
            child: _DecisionRow(
              text: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.start,
                    children: [
                      // #4055 — the whole sentence, wrapped, never cut.
                      Text(line),
                      Text(
                        switch (eventQuorumProgress(
                          l10n,
                          event,
                          decisions[event.id] ?? const [],
                          policies,
                        )) {
                          final progress? =>
                            '${eventWhen(event, format, now: ref.read(clockProvider).now())} · $progress',
                          null => eventWhen(event, format, now: ref.read(clockProvider).now()),
                        },
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall,
                      ),
                      // #841 — one ordered, numbered trail
                      // everywhere the question is asked.
                      // The quorum line still says how many
                      // are owed, so the trail does not
                      // repeat it here.
                      ValidationTrail(
                        decisions:
                            decisions[event.id] ?? const [],
                        names: names,
                        sequential: policyFor(
                                event.type.dbName, policies)
                            .sequential,
                      ),
                      // whoever decides sees what the absence touches before the answer
                      if (event.type == EventType.memberAbsence)
                        if (eventTap(context, event) case final open?)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton(
                              key: ValueKey('pending-absence-${event.id}'),
                              onPressed: open,
                              child: Text(l10n.absenceDecideFirst),
                            ),
                          ),
                      WaitingRequest(
                        event: event,
                        line: line,
                        decidedHere: true,
                      ),
                    ],
                  ),
              buttons: [
                // #196 semantic colors kept: decline red,
                // accept green. Decline is an icon (48dp,
                // tooltip); Accept keeps its word — a money
                // decision deserves a labeled button.
                if ((openers[event.type.dbName], workspaceId)
                    case (final opener?, final ws?))
                  IconButton(
                    key: ValueKey('pending-decisions-section-event-source-${event.id}'),
                    tooltip: l10n.eventOpenSource,
                    onPressed: () => _openSource(context, opener, ws, event),
                    icon: const Icon(Icons.receipt_long_outlined),
                  ),
                ..._answers(context, event, line),
              ],
              below: _declining != event.id
                  ? null
                  : DeclineReasonForm(
                      busy: _sent.contains(event.id),
                      onDecline: (reason) => _decide(event, line, accept: false, reason: reason),
                      onCancel: () => setState(() => _declining = null),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One request and its buttons: at the end of the row where the row is wide enough, under the text on a phone, so the
/// sentence keeps the whole width. The room of the row decides, not the window: the calendar shows it in a column.
class _DecisionRow extends StatelessWidget {
  const _DecisionRow({required this.text, required this.buttons, this.below});

  final Widget text;
  final List<Widget> buttons;

  /// Stands under the text in place of the buttons, while the request is being declined.
  final Widget? below;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => below != null
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              text,
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm, right: AppSpacing.sm),
                child: below,
              ),
            ],
          )
        : WindowClass.ofWidth(box.maxWidth) == WindowClass.compact
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              text,
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: buttons,
              ),
            ],
          )
        : Row(children: [Expanded(child: text), ...buttons]),
  );
}
