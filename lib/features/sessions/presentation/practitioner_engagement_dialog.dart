// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 -- one engagement a practitioner's sheet adds: how the person works here, from which day, and the member an
// employee is or the supplier a contractor or a supplied practitioner is. A kind that names a supplier needs the purchases:
// while they are off, it is offered greyed with the reason under it. The rules are engagementProblem's, said in the
// dialog; the server checks them again when the sheet saves (1184).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/customer_name_text.dart';
import '../../../core/parties/joined_records.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/text/collation.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../../money/providers/supplier_providers.dart' show suppliersProvider;
import '../../workspace/domain/member.dart';
import '../../workspace/domain/workspace_feature.dart';
import '../../workspace/providers/workspace_providers.dart'
    show JoinedBeside, enabledFeaturesSyncProvider, joinedRecordsProvider, memberNamesProvider, workspaceMembersProvider;
import '../domain/practitioner_engagements.dart';
import 'practitioner_engagement_words.dart';

/// Asks for one engagement of the business [workspaceId], starting [today] unless the person picks another day; [check]
/// says what is wrong with it against what the sheet holds. [services] are those the practitioner gives, as (id, name):
/// the engagement may name some of them, or none to cover them all. Null when the person closes the dialog.
Future<EngagementDraft?> showEngagementDialog(
  BuildContext context, {
  required String workspaceId,
  required DateTime today,
  required EngagementProblem? Function(EngagementDraft draft) check,
  List<(String, String)> services = const [],
}) => showAppDialog<EngagementDraft>(
  context: context,
  builder: (_) => _EngagementDialog(
    workspaceId: workspaceId,
    today: today,
    check: check,
    services: services,
  ),
);

class _EngagementDialog extends ConsumerStatefulWidget {
  const _EngagementDialog({
    required this.workspaceId,
    required this.today,
    required this.check,
    required this.services,
  });

  final String workspaceId;
  final DateTime today;
  final EngagementProblem? Function(EngagementDraft draft) check;
  final List<(String, String)> services;

  @override
  ConsumerState<_EngagementDialog> createState() => _EngagementDialogState();
}

class _EngagementDialogState extends ConsumerState<_EngagementDialog> {
  EngagementKind _kind = EngagementKind.owner;
  late DateTime? _from = widget.today;
  String? _member;
  String? _supplier;
  final Set<String> _services = {};
  EngagementProblem? _problem;

  EngagementDraft? get _draft => switch (_from) {
    final from? => EngagementDraft(
      kind: _kind,
      validFrom: from,
      memberId: _member,
      supplierId: _supplier,
      serviceIds: {..._services},
    ),
    null => null,
  };

  /// Applies a change the person made and clears the problem said about the previous state.
  void _change(void Function() change) => setState(() {
    change();
    _problem = null;
  });

  void _add() {
    final draft = _draft;
    if (draft == null) return;
    final problem = widget.check(draft);
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    Navigator.of(context).pop(draft);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final purchasesOn = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.purchases);
    final blocked = {
      for (final k in EngagementKind.choices)
        if (engagementKindBlock(k, purchasesOn: purchasesOn) != null) k,
    };
    return AlertDialog(
      key: const ValueKey('practitioner-engagement-dialog'),
      title: Text(l10n.sessionEngagementNew),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.sessionEngagementKind,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const FormGap.small(),
            AppChoiceChips<EngagementKind>(
              key: const ValueKey('practitioner-engagement-kind'),
              choices: [
                for (final k in EngagementKind.choices)
                  AppChoice(
                    value: k,
                    label: engagementKindWord(l10n, k),
                    key: ValueKey('practitioner-engagement-kind-${k.wire}'),
                    enabled: !blocked.contains(k),
                  ),
              ],
              selected: _kind,
              onSelected: (k) => _change(() => _kind = k),
            ),
            if (blocked.isNotEmpty)
              Text(
                l10n.sessionEngagementNeedsPurchases,
                key: const ValueKey('practitioner-engagement-blocked-reason'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const FormGap(),
            AppDateField(
              key: const ValueKey('practitioner-engagement-from'),
              label: l10n.sessionEngagementFrom,
              value: _from,
              isRequired: true,
              onChanged: (read) => _change(() => _from = read.date),
            ),
            if (_kind.namesMember) ...[const FormGap(), _memberField(context)],
            if (_kind.namesSupplier) ...[
              const FormGap(),
              _supplierField(context),
            ],
            if (widget.services.isNotEmpty) ...[
              const FormGap(),
              Text(
                l10n.sessionEngagementServices,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const FormGap.small(),
              AppFilterChips<String>(
                key: const ValueKey('practitioner-engagement-services'),
                choices: [
                  for (final (id, name) in widget.services)
                    AppChoice(
                      value: id,
                      label: name,
                      key: ValueKey('practitioner-engagement-service-$id'),
                    ),
                ],
                selected: _services,
                onToggled: (id) => _change(
                  () => _services.contains(id)
                      ? _services.remove(id)
                      : _services.add(id),
                ),
              ),
              Text(
                l10n.sessionEngagementServicesHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (_problem == EngagementProblem.overlap) ...[
              const FormGap.small(),
              Text(
                l10n.sessionEngagementOverlap,
                key: const ValueKey('practitioner-engagement-overlap'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('practitioner-engagement-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('practitioner-engagement-confirm'),
          onPressed: _from == null ? null : _add,
          child: Text(l10n.sessionEngagementAdd),
        ),
      ],
    );
  }

  String? get _linkError => _problem == EngagementProblem.linkMissing
      ? context.l10n.sessionEngagementLinkMissing
      : null;

  Widget _memberField(BuildContext context) {
    final names =
        ref.watch(memberNamesProvider).value ?? const <String, String>{}; // empty-ok: no name read offers no member to link, and the add is refused as unlinked
    final joined = ref.watch(joinedRecordsProvider).settled ?? JoinedRecords.none; // empty-ok: the server engages nobody under one
    final customers = {
      for (final m in ref.watch(workspaceMembersProvider).value?.onlyCustomers ?? const <Member>[]) m.id, // empty-ok: the server engages no customer
    };
    final members = names.entries.where((m) => !joined.isJoined(m.key) && !customers.contains(m.key)).toList()
      ..sort((a, b) => compareNames(a.value, b.value));
    return AppDropdownField<String>(
      key: const ValueKey('practitioner-engagement-member'),
      label: context.l10n.sessionEngagementMember,
      value: _member,
      error: _linkError,
      items: [for (final m in members) (m.key, customerNameText(context.l10n, m.value))],
      itemKey: (id) => ValueKey('practitioner-engagement-member-$id'),
      onChanged: (id) => _change(() => _member = id),
    );
  }

  Widget _supplierField(BuildContext context) {
    final suppliers =
        ref.watch(suppliersProvider(widget.workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ?? const []; // empty-ok: no supplier read offers none to link, and the add is refused as unlinked
    final active = [
      for (final s in suppliers)
        if (s.isActive) s,
    ]..sort((a, b) => compareNames(a.name, b.name));
    return AppDropdownField<String>(
      key: const ValueKey('practitioner-engagement-supplier'),
      label: context.l10n.purchasesSupplier,
      // the choice stays with the form while the suppliers are read again
      value: active.any((s) => s.id == _supplier) ? _supplier : null,
      error: _linkError,
      items: [for (final s in active) (s.id, s.name)],
      itemKey: (id) => ValueKey('practitioner-engagement-supplier-$id'),
      onChanged: (id) => _change(() => _supplier = id),
    );
  }
}
