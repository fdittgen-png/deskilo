// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of a lease, shared by the steps that record one and by the form that amends a running one.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/lease_entries.dart';
import '../../domain/lease_places.dart';
import '../../domain/premises_lease.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/lease_site_names_provider.dart';
import '../../providers/money_providers.dart' show memberLabelsProvider;
import '../../providers/supplier_providers.dart';
import 'lease_date_button.dart';

/// What a person types and chooses of a lease, filled from the one that is there.
class LeaseFormFields {
  /// The entries of [lease], or of a new one over the place [covers].
  LeaseFormFields(this.lease, {LeasePlace? covers})
    : premises = TextEditingController(text: lease?.premises),
      months = TextEditingController(text: '${lease?.noticeMonths ?? 3}'),
      deposit = TextEditingController(text: centsToMajor(lease?.depositCents ?? 0)),
      indexation = TextEditingController(text: lease?.indexationNote),
      area = TextEditingController(text: lease?.areaM2 == null ? '' : '${lease!.areaM2}'),
      amount = TextEditingController(text: lease?.firstAmountCents == null ? '' : centsToMajor(lease!.firstAmountCents!)),
      supplierId = lease?.supplierId,
      startsOn = lease?.startsOn,
      fixedUntil = lease?.fixedUntil,
      everyMonths = lease?.firstEveryMonths ?? 1,
      places = [
        if (lease == null) ?covers,
        for (final p in lease?.places ?? const <LeasePlace>[])
          if (lease!.status == LeaseStatus.draft && p.from == lease.startsOn) p.fromTheStart() else p,
      ];

  /// The lease the form was opened on; null for a new one.
  final PremisesLease? lease;
  final TextEditingController premises;
  final TextEditingController months;
  final TextEditingController deposit;
  final TextEditingController indexation;
  final TextEditingController area;
  final TextEditingController amount;
  String? supplierId;
  DateTime? startsOn;
  DateTime? fixedUntil;
  int everyMonths;
  List<LeasePlace> places;

  /// The entries as they stand, their numbers read as [format] writes them.
  LeaseEntries read(AppFormat format) {
    final areaM2 = parseDecimalInput(area.text, locale: format.locale, grouping: false, allowNegative: false)?.toDouble();
    return LeaseEntries(
      supplierId: supplierId,
      premises: premises.text.trim(),
      noticeMonths: int.tryParse(months.text.trim()),
      depositCents: format.parseMinor(deposit.text.trim().isEmpty ? '0' : deposit.text),
      areaM2: areaM2,
      areaReadable: areaM2 != null || area.text.trim().isEmpty,
      indexationNote: indexation.text.trim(),
      startsOn: startsOn,
      fixedUntil: fixedUntil,
      places: places,
      amountTyped: amount.text.trim().isNotEmpty,
      amountCents: format.parseMinor(amount.text),
      everyMonths: everyMonths,
    );
  }

  void dispose() {
    for (final c in [premises, months, deposit, indexation, area, amount]) {
      c.dispose();
    }
  }
}

/// The words for [problem], as they stand at its field.
String leaseProblemText(AppLocalizations l10n, LeaseProblem problem) => switch (problem) {
  LeaseProblem.noLessor => l10n.leaseProblemLessor,
  LeaseProblem.noPremises => l10n.leaseProblemPremises,
  LeaseProblem.noticeMonths => l10n.leaseProblemMonths,
  LeaseProblem.deposit => l10n.leaseProblemDeposit,
  LeaseProblem.area => l10n.leaseProblemArea,
  LeaseProblem.noStart => l10n.leaseProblemStart,
  LeaseProblem.endsBeforeStart => l10n.leaseProblemEndsBeforeStart,
  LeaseProblem.amount => l10n.leaseProblemAmount,
};

/// Takes the problems with the two days away once one of them is chosen anew.
void _daysChanged(BuildContext context) {
  final form = FormErrorsScope.maybeOf(context);
  form?.onEdit(LeaseProblem.noStart.field);
  form?.onEdit(LeaseProblem.endsBeforeStart.field);
}

/// The lessor, the premises and the terms of the contract. A running lease keeps its lessor.
class LeasePremisesFields extends ConsumerWidget {
  const LeasePremisesFields({required this.fields, required this.workspaceId, required this.onChoice, super.key});

  final LeaseFormFields fields;
  final String workspaceId;

  /// Called after a choice, for the form to draw itself again.
  final VoidCallback onChoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final suppliers = ref.watch(suppliersProvider(workspaceId)).settledRead;
    // an unread list of suppliers is not "no supplier yet"
    final standIn = ReadsAnswer.of([suppliers]).standIn(onRetry: () => ref.invalidate(suppliersProvider(workspaceId)));
    if (standIn != null) return standIn;
    final today = ref.read(businessDayProvider);
    final running = fields.lease != null && fields.lease!.status != LeaseStatus.draft;
    final folded = FormErrorsScope.maybeOf(context)?.errors[LeaseProblem.area.field] != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppDropdownField<String>(
          key: const ValueKey('lease-lessor'),
          fieldKey: LeaseProblem.noLessor.field,
          value: fields.supplierId,
          label: l10n.leaseFieldLessor,
          items: [
            for (final s in suppliers.requireValue)
              if (s.isActive || s.id == fields.supplierId) (s.id, s.name),
          ],
          onChanged: running
              ? null
              : (v) {
                  TaskSession.maybeOf(context)?.markChanged();
                  fields.supplierId = v;
                  onChoice();
                },
        ),
        if (suppliers.requireValue.isEmpty)
          Text(
            l10n.leaseNeedSupplier,
            key: const ValueKey('lease-need-supplier'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('lease-premises'),
          fieldKey: LeaseProblem.noPremises.field,
          controller: fields.premises,
          label: l10n.leaseFieldPremises,
          maxLength: TextLimits.leasePremises,
        ),
        const FormGap.small(),
        LeaseDateButton(
          fieldKey: 'lease-until',
          label: l10n.leaseFieldFixedUntil,
          value: fields.fixedUntil,
          first: fields.startsOn ?? DateTime(today.year - 30),
          last: DateTime(today.year + 40),
          // without a start the range begins decades back; with one the lease's own start is the nearest day
          opensAt: fields.startsOn ?? today,
          onPicked: (d) {
            fields.fixedUntil = d;
            _daysChanged(context);
            onChoice();
          },
        ),
        FieldProblem(fieldKey: LeaseProblem.endsBeforeStart.field),
        const FormGap(),
        AppTextField(
          key: const ValueKey('lease-notice-months'),
          fieldKey: LeaseProblem.noticeMonths.field,
          controller: fields.months,
          label: l10n.leaseFieldNoticeMonths,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('lease-deposit'),
          fieldKey: LeaseProblem.deposit.field,
          controller: fields.deposit,
          label: l10n.leaseFieldDeposit,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        ),
        ExpansionTile(
          // a problem inside opens it
          key: ValueKey('lease-more${folded ? '-problem' : ''}'),
          initiallyExpanded: folded || fields.area.text.isNotEmpty || fields.indexation.text.isNotEmpty,
          maintainState: true,
          tilePadding: EdgeInsets.zero,
          title: Text(l10n.leaseMoreFields),
          children: [
            const FormGap.small(),
            AppTextField(
              key: const ValueKey('lease-area'),
              fieldKey: LeaseProblem.area.field,
              controller: fields.area,
              label: l10n.leaseFieldArea,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
            ),
            const FormGap(),
            AppTextField(
              key: const ValueKey('lease-indexation'),
              controller: fields.indexation,
              label: l10n.leaseFieldIndexation,
              maxLength: TextLimits.leaseIndexationNote,
            ),
          ],
        ),
        if (fields.lease case final lease?) _LeaseReferences(lease),
      ],
    );
  }
}

/// What the lease refers to, said as it is kept and sent back as it is: its site, who is responsible for it, its contract
/// document.
class _LeaseReferences extends ConsumerWidget {
  const _LeaseReferences(this.lease);

  final PremisesLease lease;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final lines = [
      if (lease.siteId case final site?)
        ('lease-site', l10n.leaseRefSite(ref.watch(leaseSiteNamesProvider)[site] ?? site)),
      if (lease.responsibleMemberId case final who?)
        ('lease-responsible', l10n.leaseRefResponsible(ref.watch(memberLabelsProvider)[who] ?? who)),
      if (lease.contractDocumentId != null) ('lease-document', l10n.leaseRefDocument),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (key, text) in lines)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(text, key: ValueKey(key), style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }
}

/// The day a lease starts, its first amount and how often that is paid, with the first periods it comes to.
class LeaseStartFields extends ConsumerWidget {
  const LeaseStartFields({required this.fields, required this.currencyCode, required this.onChoice, super.key});

  final LeaseFormFields fields;
  final String currencyCode;
  final VoidCallback onChoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final today = ref.read(businessDayProvider);
    final entries = fields.read(format);
    final days = format.dates(DateShape.date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LeaseDateButton(
          fieldKey: 'lease-starts',
          label: l10n.leaseFieldStarts,
          value: fields.startsOn,
          first: DateTime(today.year - 30),
          last: DateTime(today.year + 30),
          opensAt: today,
          onPicked: (d) {
            fields.startsOn = d;
            _daysChanged(context);
            onChoice();
          },
        ),
        FieldProblem(fieldKey: LeaseProblem.noStart.field),
        FieldProblem(fieldKey: LeaseProblem.endsBeforeStart.field),
        const FormGap(),
        AppTextField(
          key: const ValueKey('lease-amount'),
          fieldKey: LeaseProblem.amount.field,
          controller: fields.amount,
          label: l10n.leaseFirstAmount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        ),
        const FormGap(),
        AppDropdownField<int>(
          key: const ValueKey('lease-every'),
          value: fields.everyMonths,
          label: l10n.leaseTermEvery,
          items: leaseEveryChoices(l10n),
          onChanged: (v) {
            TaskSession.maybeOf(context)?.markChanged();
            fields.everyMonths = v ?? fields.everyMonths;
            onChoice();
          },
        ),
        if ((entries.startsOn, entries.amountCents) case (final start?, final cents?) when cents > 0) ...[
          const FormGap(),
          Text(l10n.leaseFirstPeriods, style: Theme.of(context).textTheme.labelLarge),
          for (final (n, p) in firstLeasePeriods(start, fields.everyMonths).indexed)
            Text(
              l10n.leasePeriodLine(days.format(p.from), days.format(p.to), format.moneyIn(currencyCode).formatMinor(cents)),
              key: ValueKey('lease-period-$n'),
            ),
        ],
      ],
    );
  }
}

/// How often an amount of a lease can be paid.
List<(int, String)> leaseEveryChoices(AppLocalizations l10n) => [
  (1, l10n.leaseEveryMonth),
  (3, l10n.leaseEveryQuarter),
  (6, l10n.leaseEveryHalfYear),
  (12, l10n.leaseEveryYear),
];
