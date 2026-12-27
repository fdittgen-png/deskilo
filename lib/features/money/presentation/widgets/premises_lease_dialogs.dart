// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form that amends a running lease: the fields its steps ask for, on one page.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/needed_function.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/lease_place_refused.dart';
import '../../application/lease_sending.dart';
import '../../domain/lease_places.dart';
import '../../domain/lease_use.dart';
import '../../domain/premises_lease.dart';
import '../../providers/premises_lease_providers.dart';
import 'premises_lease_fields.dart';
import 'premises_lease_places.dart';

export 'lease_date_button.dart';

/// Amends the running [lease]. Answers what ends with it once the server has it; a refusal keeps the dialog and every entry, and a retry of the
/// same entries sends the same request id.
Future<LeaseEnding?> showLeaseDialog(
  BuildContext context,
  String workspaceId, {
  required PremisesLease lease,
}) => showTask<LeaseEnding>(
  context,
  size: TaskSize.standard,
  builder: (_) => _LeaseDialog(workspaceId: workspaceId, lease: lease),
);

/// The form of a running lease; its lessor, its start and its amounts are not changed here.
class _LeaseDialog extends ConsumerStatefulWidget {
  const _LeaseDialog({required this.workspaceId, required this.lease});

  final String workspaceId;
  final PremisesLease lease;

  @override
  ConsumerState<_LeaseDialog> createState() => _LeaseDialogState();
}

class _LeaseDialogState extends ConsumerState<_LeaseDialog> {
  late final _fields = LeaseFormFields(widget.lease);
  late final _sending = LeaseSending(ref.read(leaseCommandProvider), widget.workspaceId, lease: widget.lease);
  FieldErrors _errors = const {};

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  /// Sends the lease; what is wrong or refused is said at its field and nothing closes.
  Future<void> _save() async {
    final entries = _fields.read(appFormatOf(context));
    final problems = entries.problems(activating: false);
    setState(() => _errors = {for (final p in problems) p.field: leaseProblemText(context.l10n, p)});
    if (problems.isNotEmpty) return;
    LeasePlaceRefusal? refused;
    LeaseAfter? after;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'lease save failed',
      errorText: context.l10n.leaseRefused,
      action: () => writeNeeding(ref, NeededFunction.expenses, () async {
        try {
          after = (await _sending.save(entries.draft(_sending.lease))).after;
        } on Object catch (e, st) {
          refused = leasePlaceRefused(e);
          Error.throwWithStackTrace(e, st);
        }
      }),
    );
    if (!mounted) return;
    if (ok) return Navigator.of(context).pop((after: after, held: false));
    if (refused case final place?) setState(() => _errors = {leasePlacesField: leasePlaceRefusalText(context, place)});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FormErrorsScope(
      errors: _errors,
      onEdit: (field) => setState(() => _errors = {..._errors}..remove(field)),
      child: TaskChoice(
        title: l10n.leaseFormTitle,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LeasePremisesFields(fields: _fields, workspaceId: widget.workspaceId, onChoice: () => setState(() {})),
            const FormGap.large(),
            LeasePlacesFields(fields: _fields, onChoice: () => setState(() {})),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('lease-cancel'),
            onPressed: () => Navigator.of(context).maybePop(),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          NeedsFunction(
            function: NeededFunction.expenses,
            align: CrossAxisAlignment.end,
            button: (context, {required ready}) => FilledButton(
              key: const ValueKey('lease-save'),
              onPressed: ready ? _save : null,
              child: Text(l10n.commonSave),
            ),
          ),
        ],
      ),
    );
  }
}
