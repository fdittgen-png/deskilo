// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/needed_function.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_date_picker.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/premises_lease.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/lease_site_names_provider.dart';
import '../../providers/money_providers.dart' show memberLabelsProvider;
import '../../providers/premises_lease_providers.dart';
import '../../providers/supplier_providers.dart';

/// A date to pick, shown under its label; [onPicked] hears the choice.
class LeaseDateButton extends StatelessWidget {
  const LeaseDateButton({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.onPicked,
    required this.first,
    required this.last,
    this.opensAt,
    super.key,
  });

  /// The key of the button, for the person recording the screen.
  final String fieldKey;
  final String label;
  final DateTime? value;
  final ValueChanged<DateTime> onPicked;
  final DateTime first;
  final DateTime last;

  /// The day the calendar opens on while nothing is picked; [first] when null. A range that begins decades back needs
  /// it, or the person starts a lifetime away from the date they came for.
  final DateTime? opensAt;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      key: ValueKey(fieldKey),
      onPressed: () async {
        final d = await showAppDatePicker(
          context: context,
          initialDate: value ?? opensAt ?? first,
          firstDate: first,
          lastDate: last,
        );
        if (d == null || !context.mounted) return;
        TaskSession.maybeOf(context)?.markChanged();
        onPicked(d);
      },
      child: Text(
        context.l10n.labelWithValue(label, value == null ? '–' : appFormatOf(context).dates(DateShape.date).format(value!)),
      ),
    );
  }
}

/// The most characters the covered levels of a lease take (the column's own limit).
const _levelsMax = 300;

/// Records a new lease, or amends [lease] while it is a draft or running.
/// True once the server has it; a refusal keeps the dialog and every entry,
/// and a retry of the same entries sends the same request id.
Future<bool?> showLeaseDialog(
  BuildContext context,
  String workspaceId, {
  PremisesLease? lease,
}) => showTask<bool>(
  context,
  size: TaskSize.standard,
  builder: (_) => _LeaseDialog(workspaceId: workspaceId, lease: lease),
);

class _LeaseDialog extends ConsumerStatefulWidget {
  const _LeaseDialog({required this.workspaceId, this.lease});

  final String workspaceId;
  final PremisesLease? lease;

  @override
  ConsumerState<_LeaseDialog> createState() => _LeaseDialogState();
}

class _LeaseDialogState extends ConsumerState<_LeaseDialog> {
  late final _premises = TextEditingController(text: widget.lease?.premises);
  late final _months = TextEditingController(
    text: '${widget.lease?.noticeMonths ?? 3}',
  );
  late final _deposit = TextEditingController(
    text: centsToMajor(widget.lease?.depositCents ?? 0),
  );
  late final _indexation = TextEditingController(
    text: widget.lease?.indexationNote,
  );
  // #4498 -- what the lease holds that the form must not drop: its area and the levels it covers
  late final _area = TextEditingController(text: widget.lease?.areaM2 == null ? '' : '${widget.lease!.areaM2}');
  late final _levels = TextEditingController(text: widget.lease?.coveredLevels);
  late String? _supplierId = widget.lease?.supplierId;
  late DateTime? _starts = widget.lease?.startsOn;
  late DateTime? _until = widget.lease?.fixedUntil;
  var _invalid = false;
  var _requestId = newRequestId();
  LeaseDraft? _attempted;

  @override
  void dispose() {
    _premises.dispose();
    _months.dispose();
    _deposit.dispose();
    _indexation.dispose();
    _area.dispose();
    _levels.dispose();
    super.dispose();
  }

  LeaseDraft? _draft() {
    final deposit = appFormatOf(context).parseMinor(_deposit.text.isEmpty ? '0' : _deposit.text,);
    final months = int.tryParse(_months.text.trim());
    final starts = _starts;
    final supplier = _supplierId;
    if (deposit == null ||
        months == null ||
        starts == null ||
        supplier == null ||
        _premises.text.trim().isEmpty) {
      return null;
    }
    return LeaseDraft(
      leaseId: widget.lease?.id,
      revision: widget.lease?.revision ?? 0,
      supplierId: supplier,
      premises: _premises.text.trim(),
      startsOn: starts,
      fixedUntil: _until,
      noticeMonths: months,
      depositCents: deposit,
      indexationNote: _indexation.text.trim(),
      areaM2: parseDecimalInput(_area.text, locale: appFormatOf(context).locale, grouping: false, allowNegative: false)?.toDouble(),
      coveredLevels: _levels.text.trim(),
      responsibleMemberId: widget.lease?.responsibleMemberId,
      contractDocumentId: widget.lease?.contractDocumentId,
      requestId: _requestId,
    );
  }

  Future<void> _save() async {
    final draft = _draft();
    if (draft == null) {
      setState(() => _invalid = true);
      return;
    }
    // Same entries: same id (a lost answer is replayed, not doubled).
    if (_attempted != null &&
        _attempted!.toPayload().toString() != draft.toPayload().toString()) {
      _requestId = newRequestId();
    }
    final sent = LeaseDraft(
      leaseId: draft.leaseId,
      revision: draft.revision,
      supplierId: draft.supplierId,
      premises: draft.premises,
      startsOn: draft.startsOn,
      fixedUntil: draft.fixedUntil,
      noticeMonths: draft.noticeMonths,
      depositCents: draft.depositCents,
      indexationNote: draft.indexationNote,
      areaM2: draft.areaM2,
      coveredLevels: draft.coveredLevels,
      responsibleMemberId: draft.responsibleMemberId,
      contractDocumentId: draft.contractDocumentId,
      requestId: _requestId,
    );
    _attempted = sent;
    final navigator = Navigator.of(context);
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'lease save failed',
      requestId: _requestId,
      errorText: context.l10n.leaseRefused,
      action: () => writeNeeding(ref, NeededFunction.expenses, () async {
        await ref.read(leaseCommandProvider).save(widget.workspaceId, sent);
      }),
    );
    if (ok && mounted) navigator.pop(true);
  }

  /// What the lease refers to, said as it is kept and sent back as it is: its site, who is responsible for it, its contract document.
  List<Widget> _references(AppLocalizations l10n) {
    final lease = widget.lease;
    if (lease == null) return const [];
    final site = lease.siteId == null ? null : ref.watch(leaseSiteNamesProvider)[lease.siteId];
    final who = lease.responsibleMemberId == null ? null : ref.watch(memberLabelsProvider)[lease.responsibleMemberId];
    final lines = [
      if (lease.siteId != null) ('lease-site', l10n.leaseRefSite(site ?? lease.siteId!)),
      if (lease.responsibleMemberId != null) ('lease-responsible', l10n.leaseRefResponsible(who ?? lease.responsibleMemberId!)),
      if (lease.contractDocumentId != null) ('lease-document', l10n.leaseRefDocument),
    ];
    return [
      for (final (key, text) in lines)
        Padding(padding: const EdgeInsets.only(top: AppSpacing.sm), child: Text(text, key: ValueKey(key), style: Theme.of(context).textTheme.bodySmall)),
      if (lines.isNotEmpty) const SizedBox(height: AppSpacing.sm),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    final suppliers = ref.watch(suppliersProvider(widget.workspaceId)).settledRead;
    // #3680 — the lessor is chosen from the suppliers as read; an unread
    // list is not "no supplier yet".
    final standIn = ReadsAnswer.of([suppliers]).standIn(
      onRetry: () => ref.invalidate(suppliersProvider(widget.workspaceId)),
    );
    final cancel = TextButton(
      key: const ValueKey('lease-cancel'),
      onPressed: () => Navigator.of(context).maybePop(false),
      child: Text(material.cancelButtonLabel),
    );
    if (standIn != null) {
      return TaskChoice(title: l10n.leaseFormTitle, content: standIn, actions: [cancel]);
    }
    final locked =
        widget.lease != null && widget.lease!.status != LeaseStatus.draft;
    final now = ref.read(clockProvider).now();
    final today = ref.read(businessDayProvider);
    return TaskChoice(
      title: l10n.leaseFormTitle,
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppDropdownField<String>(
              key: const ValueKey('lease-lessor'),
              value: _supplierId,
              label: l10n.leaseFieldLessor,
              items: [
                for (final s in suppliers.requireValue)
                  if (s.isActive || s.id == _supplierId) (s.id, s.name),
              ],
              onChanged: locked
                  ? null
                  : (v) => setState(() {
                      TaskSession.maybeOf(context)?.markChanged();
                      _supplierId = v;
                    }),
            ),
            if (suppliers.requireValue.isEmpty)
              Text(
                l10n.leaseNeedSupplier,
                key: const ValueKey('lease-need-supplier'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            AppTextField(
              key: const ValueKey('lease-premises'),
              controller: _premises,
              label: l10n.leaseFieldPremises,
              maxLength: TextLimits.leasePremises,
            ),
            const SizedBox(height: AppSpacing.sm),
            LeaseDateButton(
              fieldKey: 'lease-starts',
              label: l10n.leaseFieldStarts,
              value: _starts,
              first: DateTime(now.year - 30),
              last: DateTime(now.year + 30),
              opensAt: today,
              onPicked: locked ? (_) {} : (d) => setState(() => _starts = d),
            ),
            LeaseDateButton(
              fieldKey: 'lease-until',
              label: l10n.leaseFieldFixedUntil,
              value: _until,
              first: _starts ?? DateTime(now.year - 30),
              last: DateTime(now.year + 40),
              // without a start the range begins decades back; with one the lease's own start is the nearest day
              opensAt: _starts ?? today,
              onPicked: (d) => setState(() => _until = d),
            ),
            AppTextField(
              key: const ValueKey('lease-notice-months'),
              controller: _months,
              label: l10n.leaseFieldNoticeMonths,
              keyboardType: TextInputType.number,
            ),
            AppTextField(
              key: const ValueKey('lease-deposit'),
              controller: _deposit,
              label: l10n.leaseFieldDeposit,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            AppTextField(
              key: const ValueKey('lease-area'),
              controller: _area,
              label: l10n.leaseFieldArea,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            ),
            const FormGap.small(),
            AppTextField(
              key: const ValueKey('lease-levels'),
              controller: _levels,
              label: l10n.leaseFieldLevels,
              maxLength: _levelsMax,
            ),
            ..._references(l10n),
            AppTextField(
              key: const ValueKey('lease-indexation'),
              controller: _indexation,
              label: l10n.leaseFieldIndexation,
              maxLength: TextLimits.leaseIndexationNote,
            ),
            if (_invalid)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Text(
                  l10n.leaseInvalid,
                  key: const ValueKey('lease-invalid'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      actions: [
        cancel,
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
    );
  }
}
