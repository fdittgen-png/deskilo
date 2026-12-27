// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Records a lease in three steps: the premises and the lessor, the places, the start with the first amount. It ends in a
// running lease or in a draft, and opens a draft again with all that was typed.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/needed_function.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/lease_place_refused.dart';
import '../../application/lease_sending.dart';
import '../../domain/lease_entries.dart';
import '../../domain/premises_lease.dart';
import '../../providers/premises_lease_providers.dart';
import 'premises_lease_fields.dart';
import 'premises_lease_places.dart';
import 'wizard_scaffold.dart';

/// Records a new lease, or goes on with the draft [lease], from the step [at] on. Gives the lease as it was left: running, or
/// a draft; null when nothing was finished. A new lease covers [place] from the start, where one is given.
Future<PremisesLease?> showLeaseFlow(
  BuildContext context,
  String workspaceId, {
  required String currencyCode,
  PremisesLease? lease,
  LeaseStep at = LeaseStep.premises,
  LeasePlace? place,
}) => showTask<PremisesLease>(
  context,
  size: TaskSize.review,
  builder: (_) => _LeaseFlow(workspaceId: workspaceId, currencyCode: currencyCode, lease: lease, at: at, place: place),
);

/// The three steps, with what was typed kept while they change.
class _LeaseFlow extends ConsumerStatefulWidget {
  const _LeaseFlow({required this.workspaceId, required this.currencyCode, required this.at, this.lease, this.place});

  final String workspaceId;
  final String currencyCode;
  final PremisesLease? lease;
  final LeaseStep at;

  /// The place a new lease opens with.
  final LeasePlace? place;

  @override
  ConsumerState<_LeaseFlow> createState() => _LeaseFlowState();
}

class _LeaseFlowState extends ConsumerState<_LeaseFlow> {
  late final _fields = LeaseFormFields(widget.lease, covers: widget.place);
  late final _sending = LeaseSending(ref.read(leaseCommandProvider), widget.workspaceId, lease: widget.lease);
  late LeaseStep _step = widget.at;
  FieldErrors _errors = const {};

  /// What the last try came to, when it did not finish.
  String? _notice;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // what can be saved and the first periods follow what is typed
    for (final c in [_fields.premises, _fields.amount]) {
      c.addListener(_typed);
    }
  }

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  void _typed() => setState(() {});

  LeaseEntries get _entries => _fields.read(appFormatOf(context));

  /// Shows [problems] at their fields and opens the step of the first; false when there are none.
  bool _stopped(List<LeaseProblem> problems) {
    if (problems.isEmpty) return false;
    setState(() {
      _errors = {for (final p in problems.reversed) p.field: leaseProblemText(context.l10n, p)};
      _step = problems.first.step;
    });
    return true;
  }

  /// Opens the step [index]; going on checks the steps on the way.
  void _go(int index) {
    final open = _entries.problems(activating: false).where((p) => p.step.index < index).toList();
    if (index > _step.index && _stopped(open)) return;
    setState(() => _step = LeaseStep.values[index]);
  }

  /// Saves the lease, and lets it run when [activate]. What was refused is said where it can be put right.
  Future<void> _send({required bool activate}) async {
    if (_busy || _stopped(_entries.problems(activating: activate))) return;
    final draft = _entries.draft(_sending.lease);
    final had = _sending.lease;
    setState(() {
      _busy = true;
      _notice = null;
      _errors = const {};
    });
    PremisesLease? done;
    Object? failure;
    await runGuarded(
      context,
      domain: 'money',
      message: activate ? 'lease activate failed' : 'lease save failed',
      action: () => writeNeeding(ref, NeededFunction.expenses, () async {
        try {
          done = activate ? await _sending.activate(draft) : await _sending.save(draft);
        } on Object catch (e, st) {
          failure = e;
          Error.throwWithStackTrace(e, st);
        }
      }),
    );
    if (!mounted) return;
    if (!identical(had, _sending.lease)) ref.invalidate(premisesLeasesProvider(widget.workspaceId));
    if (done case final lease?) {
      TaskSession.maybeOf(context)?.completed();
      Navigator.of(context).pop(lease);
      return;
    }
    setState(() {
      _busy = false;
      if (failure case final error?) _say(error, saved: activate && _sending.holds(draft));
    });
  }

  /// Puts [error] into words: at the places when one of them was refused, else over the step. [saved] tells that the draft
  /// stands although the lease does not run.
  void _say(Object error, {required bool saved}) {
    final l10n = context.l10n;
    final place = leasePlaceRefused(error);
    if (place != null) {
      _errors = {leasePlacesField: leasePlaceRefusalText(context, place)};
      _step = LeaseStep.places;
    }
    final why = place == null ? guardedFailureText(l10n, error, otherwise: saved ? l10n.leaseAmountNotAdded : l10n.leaseRefused) : null;
    _notice = [if (saved) l10n.leaseSavedNotRunning, ?why].join(' ');
    if (_notice!.isEmpty) _notice = null;
  }

  /// The fields of the step that is open.
  Widget _fieldsOfStep() => switch (_step) {
    LeaseStep.premises => LeasePremisesFields(fields: _fields, workspaceId: widget.workspaceId, onChoice: _typed),
    LeaseStep.places => LeasePlacesFields(fields: _fields, onChoice: _typed),
    LeaseStep.start => LeaseStartFields(fields: _fields, currencyCode: widget.currencyCode, onChoice: _typed),
  };

  /// The ends of the flow: a draft as soon as the server would take one, a running lease at the last step.
  Widget _ends() {
    final l10n = context.l10n;
    final last = _step == LeaseStep.start;
    final savable = _entries.problems(activating: false).isEmpty;
    if (!last && !savable) return const SizedBox.shrink();
    return NeedsFunction(
      function: NeededFunction.expenses,
      button: (context, {required ready}) => Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          if (last)
            FilledButton(
              key: const ValueKey('lease-activate'),
              onPressed: ready && !_busy ? () => _send(activate: true) : null,
              child: Text(l10n.leaseActivate),
            ),
          if (savable)
            OutlinedButton(
              key: const ValueKey('lease-save-draft'),
              onPressed: ready && !_busy ? () => _send(activate: false) : null,
              child: Text(l10n.purchasesSave),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FormErrorsScope(
      errors: _errors,
      onEdit: (field) {
        _errors = {..._errors}..remove(field);
        _typed();
      },
      // a page inside the task keeps Escape to itself while a field has the focus: hand it to the task, which asks
      child: CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).maybePop()},
        child: _steps(context),
      ),
    );
  }

  /// The steps in their frame, with the way back and on.
  Widget _steps(BuildContext context) {
    final l10n = context.l10n;
    return WizardScaffold(
      title: l10n.leaseFormTitle,
      leading: CloseButton(key: const ValueKey('lease-cancel'), onPressed: () => Navigator.of(context).maybePop()),
      scrollForm: true,
      steps: [
        (name: LeaseStep.premises.name, label: l10n.leaseStepPremises),
        (name: LeaseStep.places.name, label: l10n.leaseStepPlaces),
        (name: LeaseStep.start.name, label: l10n.leaseStepStart),
      ],
      index: _step.index,
      onStepTap: _go,
      onBack: () => _go(_step.index - 1),
      onNext: () => _go(_step.index + 1),
      status: _notice == null
          ? null
          : KeyedSubtree(key: const ValueKey('lease-notice-text'), child: FieldProblem(text: _notice)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_fieldsOfStep(), const FormGap.large(), _ends()],
      ),
    );
  }
}
