// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheets that place a hold on client records, release one, and name the policy of a record. Each keeps one attempt, so
// that a send repeated after a lost answer is the same request. A refusal the person can answer stays in the sheet; one
// that leaves nothing to do there closes it and is handed to the page, which reads anew and says it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/client_record_commands.dart';
import '../../application/client_record_hold_commands.dart';
import '../../domain/client_record.dart';
import '../../domain/client_record_disposal.dart';
import '../../domain/client_record_holds.dart';
import '../../providers/client_record_hold_providers.dart';
import 'client_record_hold_facts.dart';
import 'client_record_hold_words.dart';

/// What one sheet came to: the refusal that closed it, if any.
class _Ending {
  HoldRefusal? refusal;

  /// Reads the page anew after [outcome], and answers what the sheet still has to say; null closes it.
  Future<String?> of(AppLocalizations l10n, CommandOutcome<Object?> outcome, SavedTables saved) async {
    // also after a refusal or a lost answer: the page may show what is no longer so
    await saved.readAgain();
    switch (ClientRecordHoldCommands.refusalOf(outcome)) {
      case final HoldRefusal ended && (HoldRefusal.recordGone ||
            HoldRefusal.inPlace ||
            HoldRefusal.released ||
            HoldRefusal.changed ||
            HoldRefusal.erasing):
        refusal = ended;
        return null;
      case _:
        return holdOutcomeText(l10n, outcome);
    }
  }
}

/// The field for the reason of placing or releasing a hold, empty until the person writes one.
const _reason = 'holdReason';

/// A sheet that asks a reason under [facts], and sends it with [send].
Future<HoldRefusal?> _askReason(
  BuildContext context, {
  required String title,
  required String submitLabel,
  required Key submitKey,
  required List<Widget> facts,
  required Future<CommandOutcome<void>> Function(ClientRecordHoldCommands commands, String reason) send,
}) async {
  final l10n = context.l10n;
  final ending = _Ending();
  await showScopedFormSheet(context, (ref) {
    final fields = FormControllers({_reason: ''});
    return AppFormSheet(
      title: title,
      submitLabel: submitLabel,
      submitKey: submitKey,
      onDispose: fields.dispose,
      validate: () => {
        if (fields.text(_reason).isEmpty || fields.text(_reason).length > ClientRecordLimits.holdReason)
          _reason: l10n.clientRecordExportReasonRequired,
      },
      onSubmit: () async {
        final saved = SavedTables(ref, const ['client_record_holds']);
        final outcome = await send(ref.read(clientRecordHoldCommandsProvider), fields.text(_reason));
        return ending.of(l10n, outcome, saved);
      },
      builder: (context, _) => [
        ...facts,
        const FormGap(),
        AppTextField(
          key: const ValueKey('record-hold-reason'),
          controller: fields[_reason],
          fieldKey: _reason,
          label: l10n.clientRecordExportReason,
          maxLines: 3,
          maxLength: ClientRecordLimits.holdReason,
        ),
      ],
    );
  });
  return ending.refusal;
}

/// Places a hold on [record], or on the whole business without one. Answers the refusal that closed the sheet, if any.
Future<HoldRefusal?> showHoldPlace(
  BuildContext context,
  String workspaceId, {
  required HeldRecord? record,
  required String? timezone,
}) {
  final l10n = context.l10n;
  final attempt = ClientRecordAttempt();
  return _askReason(
    context,
    title: record == null ? l10n.recordHoldPlaceBusiness : l10n.recordHoldPlace,
    submitLabel: l10n.recordHoldPlace,
    submitKey: const ValueKey('record-hold-place-send'),
    facts: [
      if (record != null) HeldRecordFacts(record: record, timezone: timezone),
      Text(record == null ? l10n.recordHoldPlaceBusinessSays : l10n.recordHoldPlaceSays),
    ],
    send: (commands, reason) => commands.place(workspaceId, recordId: record?.recordId, reason: reason, attempt: attempt),
  );
}

/// Releases [hold], which the sheet names. Answers the refusal that closed the sheet, if any.
Future<HoldRefusal?> showHoldRelease(
  BuildContext context,
  String workspaceId,
  ClientRecordHold hold, {
  required String? timezone,
}) {
  final l10n = context.l10n;
  final attempt = ClientRecordAttempt();
  return _askReason(
    context,
    title: l10n.recordHoldRelease,
    submitLabel: l10n.recordHoldRelease,
    submitKey: const ValueKey('record-hold-release-send'),
    facts: [HoldFacts(hold: hold, timezone: timezone), Text(l10n.recordHoldReleaseSays)],
    send: (commands, reason) => commands.release(workspaceId, hold.id, reason: reason, attempt: attempt),
  );
}

/// Names the policy of [record], which is to review. [onPolicies] leads whoever may set policies to where they are set;
/// null for everybody else. Answers the refusal that closed the sheet, if any.
Future<HoldRefusal?> showPolicyNaming(
  BuildContext context,
  String workspaceId,
  DisposalRecord record, {
  required String? timezone,
  required VoidCallback? onPolicies,
}) async {
  final ending = _Ending();
  await showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (_) => _PolicySheet(
      workspaceId: workspaceId,
      record: record,
      timezone: timezone,
      onPolicies: onPolicies,
      ending: ending,
    ),
  );
  return ending.refusal;
}

/// The sheet of [showPolicyNaming]: the policies are read when it opens, and none is chosen beforehand.
class _PolicySheet extends ConsumerStatefulWidget {
  const _PolicySheet({
    required this.workspaceId,
    required this.record,
    required this.timezone,
    required this.onPolicies,
    required this.ending,
  });

  final String workspaceId;
  final DisposalRecord record;
  final String? timezone;
  final VoidCallback? onPolicies;
  final _Ending ending;

  @override
  ConsumerState<_PolicySheet> createState() => _PolicySheetState();
}

class _PolicySheetState extends ConsumerState<_PolicySheet> {
  final _attempt = ClientRecordAttempt();

  /// The id of the policy chosen; null until the person chooses.
  String? _chosen;

  /// Sends the choice, with the revision of the record the page showed.
  Future<String?> _send() async {
    final saved = SavedTables(ref, const ['client_records']);
    final l10n = context.l10n;
    final outcome = await ref.read(clientRecordHoldCommandsProvider).namePolicy(
      widget.workspaceId,
      widget.record.recordId,
      revision: widget.record.revision,
      policyId: _chosen!,
      attempt: _attempt,
    );
    return widget.ending.of(l10n, outcome, saved);
  }

  /// Leaves the sheet for the page where policies are set.
  void _openPolicies() {
    Navigator.of(context).pop(false);
    widget.onPolicies?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = ref.watch(clientRecordPoliciesProvider(widget.workspaceId));
    final fitting = switch (read) {
      AsyncData(:final value) => [...value.where((p) => p.fits(widget.record.category))],
      _ => null,
    };
    return AppFormSheet(
      title: l10n.recordPolicyName,
      submitLabel: fitting == null || fitting.isEmpty ? null : l10n.recordPolicyName,
      submitKey: const ValueKey('record-policy-send'),
      validate: () => {
        if (fitting == null || !fitting.any((p) => p.id == _chosen)) 'recordPolicy': l10n.recordPolicyNeeded,
      },
      onSubmit: _send,
      builder: (context, refresh) => [
        HeldRecordFacts(record: HeldRecord.of(widget.record), timezone: widget.timezone),
        const FormGap(),
        Text(l10n.recordPolicySays),
        const FormGap(),
        ...switch (read) {
          AsyncError(:final error, isLoading: false) => [
            ReadFailureBanner(
              error: error,
              onRetry: () => ref.invalidate(clientRecordPoliciesProvider(widget.workspaceId)),
            ),
          ],
          _ when fitting == null => const [LoadingView()],
          _ when fitting.isEmpty => _none(l10n),
          _ => [
            RadioGroup<String>(
              key: const ValueKey('record-policy-choice'),
              groupValue: _chosen,
              onChanged: (id) {
                _chosen = id;
                refresh();
              },
              child: Column(
                children: [
                  for (final policy in fitting)
                    RadioRow<String>(
                      key: ValueKey('record-policy-${policy.id}'),
                      value: policy.id,
                      title: Text(policy.name),
                      subtitle: Text(policyTermsText(l10n, policy)),
                    ),
                ],
              ),
            ),
            const FieldProblem(fieldKey: 'recordPolicy'),
          ],
        },
      ],
    );
  }

  /// What is said when no policy keeps records of this kind: the way to the policies, or who has it.
  List<Widget> _none(AppLocalizations l10n) => [
    Text(l10n.recordPolicyNone, key: const ValueKey('record-policy-none')),
    if (widget.onPolicies == null)
      Text(l10n.recordPolicyNoneWho)
    else
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('record-policy-open'),
          onPressed: _openPolicies,
          child: Text(l10n.recordPolicyNoneOpen),
        ),
      ),
  ];
}
