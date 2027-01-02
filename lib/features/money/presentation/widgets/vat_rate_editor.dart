// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/vat_catalogue.dart';
import '../../domain/vat_exemption_reasons.dart';
import 'vat_exemption_field.dart';

/// One editable row of the VAT rate editor. The controllers live here so a
/// rename never rebuilds into a lost cursor.
class VatRateDraft {
  VatRateDraft(this.rate, {String locale = 'en'})
    : label = TextEditingController(text: rate.label),
      percent = TextEditingController(
        // only a row that was just added waits empty: a stored rate of zero is the rate the business wrote
        text: rate.percent == 0 && rate.id.isEmpty && rate.label.isEmpty ? '' : vatPercentText(rate.percent, locale: locale),
      ),
      group = rate.group,
      validFrom = rate.validFrom,
      validTo = rate.validTo,
      supersedesId = rate.supersedesId,
      exemption = TextEditingController(text: rate.exemptionReason);

  final VatRate rate;
  final TextEditingController label;
  final TextEditingController percent;

  /// The fiscal group; the category and the outside-base rule follow it at
  /// save time.
  VatGroup group;

  /// The version window and the family link; a change by law closes this
  /// one and opens the next.
  String validFrom;
  String? validTo;
  String supersedesId;
  final TextEditingController exemption;

  bool get isDated => validFrom != '1900-01-01' || validTo != null;

  /// The group where the app has a name for it; null for a stored key this build does not know and nobody has replaced.
  /// [group] falls back to the standard rate there, which is no name to put on the row.
  VatGroup? get knownGroup =>
      group != rate.group || VatGroup.values.any((g) => g.wire == rate.groupKey) ? group : null;

  /// #4659 -- why the last Save refused this rate's name or percent, said under the field; null when it holds.
  String? labelError;
  String? percentError;

  /// #4646 -- fires on every keystroke in the rate's fields.
  Listenable get changes => Listenable.merge([label, percent, exemption]);

  /// #4646 -- the rate as it stands, as one line: two drafts with the same line send the same rate.
  String get signature =>
      [rate.id, label.text, percent.text, group.wire, exemption.text, validFrom, validTo, supersedesId].join('|');

  void dispose() {
    label.dispose();
    percent.dispose();
    exemption.dispose();
  }
}

/// '20', '5.5' — what the owner typed, not '20.0'.
/// #4652 -- a rate's percent as the reader writes it (5,5 in French, 5.5 in English), without trailing zeros.
String vatPercentText(double percent, {String locale = 'en'}) =>
    AppFormat(locale: locale, currencyCode: '').number(percent);

/// The group's name in the reader's language.
String vatGroupName(AppLocalizations l10n, VatGroup g) => switch (g) {
  VatGroup.standard => l10n.vatGroupStandard,
  VatGroup.intermediate => l10n.vatGroupIntermediate,
  VatGroup.reduced => l10n.vatGroupReduced,
  VatGroup.superReduced => l10n.vatGroupSuperReduced,
  VatGroup.zero => l10n.vatGroupZero,
  VatGroup.exempt => l10n.vatGroupExempt,
  VatGroup.notSubject => l10n.vatGroupNotSubject,
  VatGroup.deposit => l10n.vatGroupDeposit,
  VatGroup.excise => l10n.vatGroupExcise,
};

/// What a rate row can do; the editor's state owns every effect.
class VatRateRowActions {
  const VatRateRowActions({
    required this.onGroup,
    required this.onChangeByLaw,
    required this.onDefault,
    required this.onRemove,
  });

  final ValueChanged<VatGroup?> onGroup;
  final VoidCallback onChangeByLaw;
  final VoidCallback onDefault;
  final VoidCallback onRemove;
}

/// One rate: its label, percent, group (when groups are on), the change by
/// law (when the history is on), the default star and the remove button.
class VatRateRow extends StatelessWidget {
  const VatRateRow({
    super.key,
    required this.index,
    required this.draft,
    required this.isDefault,
    required this.options,
    required this.actions,
  });

  final int index;
  final VatRateDraft draft;
  final bool isDefault;

  /// Whether the group picker and the change-by-law button show.
  final ({bool groupsOn, bool historyOn}) options;
  final VatRateRowActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = AppTextField(
      key: ValueKey('vat-rate-label-$index'),
      controller: draft.label,
      maxLength: TextLimits.vatRateLabel,
      counter: false,
      label: l10n.vatRateLabelField,
      error: draft.labelError,
      help: HelpDot(l10n.helpTopicVat, anchor: MoneyHelpAnchor.moneyVatRates),
    );
    final percent = SizedBox(
      width: _percentWidth,
      child: AppTextField(
        key: ValueKey('vat-rate-percent-$index'),
        controller: draft.percent,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        label: l10n.vatRatePercentField,
        error: draft.percentError,
      ),
    );
    final heading = _VatRateHeading(index: index, draft: draft, groupsOn: options.groupsOn);
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The new value from a date, as a new version.
        if (options.historyOn)
          IconButton(
            key: ValueKey('vat-rate-law-$index'),
            tooltip: l10n.vatChangeByLaw,
            icon: const Icon(Icons.update_outlined),
            onPressed: actions.onChangeByLaw,
          ),
        // A star rather than a radio: it reads as "this is the one" at a
        // glance and stays one tap either way.
        IconButton(
          key: ValueKey('vat-rate-default-$index'),
          tooltip: l10n.vatRateDefaultTooltip,
          icon: Icon(
            isDefault ? Icons.star : Icons.star_border,
            color: isDefault ? Theme.of(context).colorScheme.primary : null,
          ),
          onPressed: actions.onDefault,
        ),
        IconButton(
          key: ValueKey('vat-rate-remove-$index'),
          tooltip: l10n.vatRateRemoveTooltip,
          icon: const Icon(Icons.delete_outline),
          onPressed: actions.onRemove,
        ),
      ],
    );
    // A screen reader hears which rate a field or a button belongs to: the rate's name, else its place in the list.
    return ListenableBuilder(
      listenable: draft.label,
      builder: (context, row) => Semantics(
        container: true,
        explicitChildNodes: true,
        label: l10n.vatRateRowName(draft.label.text.trim().isEmpty ? '${index + 1}' : draft.label.text.trim()),
        child: row,
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: LayoutBuilder(
          builder: (context, box) {
            // One line where the room holds the name uncut beside the rest.
            if (box.maxWidth >= _oneLineMinWidth) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading,
                  Row(
                    children: [
                      Expanded(flex: 3, child: name),
                      const SizedBox(width: AppSpacing.sm),
                      percent,
                      if (options.groupsOn) ...[
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(flex: 2, child: _groupPicker(l10n)),
                      ],
                      const SizedBox(width: AppSpacing.xs),
                      buttons,
                    ],
                  ),
                ],
              );
            }
            // Otherwise the name has a line of its own; the rate and the
            // group share the next; the buttons end the block.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                name,
                const FormGap.small(),
                Row(
                  children: [
                    percent,
                    if (options.groupsOn) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: _groupPicker(l10n)),
                    ] else ...[
                      const Spacer(),
                      buttons,
                    ],
                  ],
                ),
                if (options.groupsOn)
                  Align(alignment: AlignmentDirectional.centerEnd, child: buttons),
              ],
            );
          },
        ),
      ),
    );
  }

  // content-fit: a rate's name of three words beside its percent, its group and its three buttons
  static const double _oneLineMinWidth = 560;

  /// The percent field: five digits, a separator and the label.
  static const double _percentWidth = 112;

  Widget _groupPicker(AppLocalizations l10n) =>
      AppDropdownField<VatGroup>(
        key: ValueKey('vat-rate-group-$index'),
        label: l10n.taxRefGroup,
        value: draft.group,
        // The group is its own documented object, and its own paragraph
        // in the guide.
        help: HelpDot(
          l10n.helpTopicVat,
          anchor: MoneyHelpAnchor.moneyVatGroups,
        ),
        items: [for (final g in VatGroup.values) (g, vatGroupName(l10n, g))],
        onChanged: actions.onGroup,
      );
}

/// What the row is called: its group in the reader's language with the percent, and below it the name as it is stored,
/// which is the one that documents print. It follows the fields while they are typed in. Without a known group there is
/// no heading: the stored name stands alone, in its field; so does a rate nobody has filled in yet.
class _VatRateHeading extends StatelessWidget {
  const _VatRateHeading({required this.index, required this.draft, required this.groupsOn});

  final int index;
  final VatRateDraft draft;

  /// Off, every stored rate carries the same group, so none is claimed here.
  final bool groupsOn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final texts = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: draft.changes,
      builder: (context, _) {
        final stored = draft.label.text.trim();
        final group = groupsOn ? draft.knownGroup : null;
        if (stored.isEmpty || group == null) return const SizedBox.shrink();
        final percent = format.parseNumber(draft.percent.text, grouping: false);
        final title = [vatGroupName(l10n, group), if (percent != null) format.ratePercent(percent)].join(' · ');
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, key: ValueKey('vat-rate-title-$index'), style: texts.titleSmall),
              Text(
                l10n.vatRateOnDocuments(stored),
                key: ValueKey('vat-rate-on-documents-$index'),
                style: texts.bodySmall,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The version windows, one line for each rate that has one.
class VatRateValidityLines extends StatelessWidget {
  const VatRateValidityLines({super.key, required this.drafts});

  final List<VatRateDraft> drafts;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, draft) in drafts.indexed)
          if (draft.isDated)
            Padding(
              key: ValueKey('vat-rate-validity-$index'),
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(
                [
                  draft.label.text,
                  if (draft.validFrom != '1900-01-01')
                    l10n.vatSinceDate(appFormatOf(context).isoDay(draft.validFrom)),
                  if (draft.validTo case final until?)
                    l10n.vatUntilDate(appFormatOf(context).isoDay(until)),
                ].join(' · '),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
      ],
    );
  }
}

/// With groups on: the exemption reason of every exempt or out-of-scope
/// rate.
class VatExemptionFields extends StatelessWidget {
  const VatExemptionFields({super.key, required this.drafts});

  final List<VatRateDraft> drafts;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, draft) in drafts.indexed)
          if (vatCategoryNamesExemption(draft.group.category))
            VatExemptionField(
              key: ValueKey('vat-rate-exemption-$index'),
              category: draft.group.category,
              value: draft.exemption.text,
              label: '${draft.label.text} · ${l10n.vatExemptionReasonField}',
              onChanged: (wording) => draft.exemption.text = wording,
            ),
      ],
    );
  }
}

/// The country's examples of each group, one line a group.
class VatGroupExamples extends StatelessWidget {
  const VatGroupExamples({super.key, required this.countryCode});

  final String countryCode;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      key: const ValueKey('vat-group-examples'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final e in vatGroupExamples(countryCode))
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: Text(
              '${vatGroupName(l10n, e.group)} — ${e.example}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
