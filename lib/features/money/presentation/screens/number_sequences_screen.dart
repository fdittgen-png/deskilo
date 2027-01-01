// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #925 — every number series of the workspace, on one screen.
//
// The point of ONE screen is that the owner sees invoices and credit
// notes side by side and can tell at a glance that they are — or are
// not — sharing a series. Each row edits a format and previews the next
// number; the numbers themselves are drawn in the database when a
// document is issued, so nothing here can ever take one.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show scorReferenceOf;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/number_journal_labels.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/form_scroll.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/unsaved_changes_guard.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../providers/money_providers.dart';
import 'money_view_data.dart';

/// #4996 — the series of quotations and of sales orders are listed while the
/// business makes those documents; every other series always.
bool _shown(NumberJournal journal, MoneyViewData gates) => switch (journal) {
  NumberJournal.quote => gates.customerQuotesOn,
  NumberJournal.order => gates.salesOrdersOn,
  NumberJournal.purchaseOrder => gates.purchaseOrdersOn,
  _ => true,
};

class NumberSequencesScreen extends ConsumerWidget {
  const NumberSequencesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final sequences = ref.watch(numberSequencesProvider);
    final gates = MoneyViewData.gates(ref);
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.numberSequencesTitle,
      ),
      body: switch (sequences) {
        AsyncData(value: final rows) => FormScroll(
          padding: AppSpacing.lgAll,
          children: [
            Text(
              l10n.numberSequencesIntro,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.lg),
            for (final s in rows)
              if (_shown(s.kind, gates)) NumberSequenceCard(sequence: s),
          ],
        ),
        AsyncError(:final error) => ReadFailureBanner(
          error: error,
          onRetry: () => ref.invalidate(numberSequencesProvider),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

/// One series: its format, the next number it would draw, and its own
/// Save. The setup guide's numbering step shows the invoice series' card.
class NumberSequenceCard extends ConsumerStatefulWidget {
  const NumberSequenceCard({super.key, required this.sequence, this.confirmSave});
  final NumberSequence sequence;

  /// Asked with the series about to be saved; false saves nothing.
  final Future<bool> Function(NumberSequence draft)? confirmSave;
  @override
  ConsumerState<NumberSequenceCard> createState() => _SequenceCardState();
}

class _SequenceCardState extends ConsumerState<NumberSequenceCard> {
  // #1320 — a stored pair that restarts more often than it prints its date
  // opens as the finest restart the date can carry; Save repairs it.
  late NumberSequence _draft = widget.sequence.copyWith(
    reset: NumberSequence.effectiveReset(
      widget.sequence.datePart,
      widget.sequence.reset,
    ),
  );
  late final _prefix = TextEditingController(text: widget.sequence.prefix);
  late final _suffix = TextEditingController(text: widget.sequence.suffix);
  bool _saving = false;

  /// #4877 -- the series as last stored: leaving with anything else asks.
  late NumberSequence _stored = _draft;

  bool _dirty() =>
      _draft.copyWith(prefix: _prefix.text.trim(), suffix: _suffix.text.trim()) != _stored;

  @override
  void dispose() {
    _prefix.dispose();
    _suffix.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final draft = _draft.copyWith(
      prefix: _prefix.text.trim(),
      suffix: _suffix.text.trim(),
    );
    if (widget.confirmSave case final confirm? when !await confirm(draft)) {
      return;
    }
    if (!mounted) return;
    setState(() => _saving = true);
    final saved = await runGuarded(
      context,
      domain: 'money',
      message: 'number sequence save failed',
      errorText:
          l10n.workspaceGenericError,
      action: () => ref
          .read(documentNumberingProvider)
          .setNumberSequence(workspace.id, draft),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ref.invalidate(numberSequencesProvider);
    if (saved) {
      _stored = draft;
      AppSnack.success(context, l10n.numberSequenceSaved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final preview = _draft
        .copyWith(prefix: _prefix.text, suffix: _suffix.text)
        .format(widget.sequence.nextValue, ref.watch(businessDateOfProvider)(ref.watch(clockProvider).now()));
    // #1320 — the two refusals of set_number_sequence, shown before Save.
    final removalBlocked = _draft
        .copyWith(prefix: _prefix.text.trim(), suffix: _suffix.text.trim())
        .removesDateFrom(widget.sequence);
    final repairedPair = !widget.sequence.isValidPair;
    return UnsavedChangesGuard(
      isDirty: _dirty,
      refreshOn: Listenable.merge([_prefix, _suffix]),
      child: Card(
      key: ValueKey('number-sequence-${_draft.journal}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ..._heading(l10n, theme, preview),
            const SizedBox(height: AppSpacing.md),
            _affixRow(l10n),
            const SizedBox(height: AppSpacing.md),
            _dateAndDigitsRow(l10n, removalBlocked: removalBlocked),
            const SizedBox(height: AppSpacing.md),
            _resetField(l10n, repairedPair: repairedPair),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              key: ValueKey('number-sequence-save-${_draft.journal}'),
              onPressed: _saving || removalBlocked ? null : _save,
              child: Text(l10n.commonSave),
            ),
          ],
        ),
      ),
      ),
    );
  }

  /// The series' name, its next number and the credit-note caveat.
  List<Widget> _heading(
    AppLocalizations l10n,
    ThemeData theme,
    String preview,
  ) => [
      Wrap(
        spacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(numberJournalLabel(l10n, _draft.kind), style: theme.textTheme.titleMedium),
          // #4859 -- a statement about the series, never a control: a Chip
          // reads as an unticked box to a screen reader on the web.
          StatusChip(
            key: ValueKey('number-sequence-gapless-${_draft.journal}'),
            label: l10n.numberSequenceGapless,
            tone: StatusTone.ok,
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.sm),
      // The live preview is the reason the screen exists. #4859 -- a
      // credit-note series not saved yet numbers nothing: its preview is
      // the number it starts at once saved.
      Text(
        '${_creditNoteUnsaved ? l10n.numberSequenceNextOnceSaved : l10n.numberSequenceNext} · $preview',
        key: ValueKey('number-sequence-preview-${_draft.journal}'),
        style: theme.textTheme.titleLarge?.copyWith(
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      // #5209 — an invoice's payment reference is its number's letters and
      // digits, at most 21: a longer number leaves its invoices without one.
      if (_draft.kind == NumberJournal.invoice && preview.trim().isNotEmpty &&
          scorReferenceOf(preview) == null)
        Padding(
          key: const ValueKey('number-sequence-no-reference'),
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Text(
            l10n.numberSequenceNoReference,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
          ),
        ),
      // Beforehand, so that nobody takes the longer number for a mistake.
      if (_draft.longerFrom case final from?)
        Padding(
          key: ValueKey('number-sequence-longer-${_draft.journal}'),
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Text(l10n.numberSequenceLonger('$from'), style: theme.textTheme.bodySmall),
        ),
      // #2356 — a credit note draws from its own series only once
      // the series was saved; until then it takes an invoice number.
      if (_creditNoteUnsaved)
        Padding(
          key: const ValueKey('number-sequence-credit-note-unsaved'),
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Text(
            l10n.numberSequenceCreditNoteUnsaved,
            style: theme.textTheme.bodySmall,
          ),
        ),
    ];

  bool get _creditNoteUnsaved =>
      _draft.kind == NumberJournal.creditNote && !widget.sequence.stored;

  Widget _affixRow(AppLocalizations l10n) {
    return Row(
      children: [
        Expanded(
          child: AppTextField(
            key: ValueKey('number-sequence-prefix-${_draft.journal}'),
            controller: _prefix,
            label: l10n.numberSequencePrefix,
            enabled: !_saving,
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: AppTextField(
            key: ValueKey('number-sequence-suffix-${_draft.journal}'),
            controller: _suffix,
            label: l10n.numberSequenceSuffix,
            enabled: !_saving,
            onChanged: (_) => setState(() {}),
          ),
        ),
      ],
    );
  }

  Widget _dateAndDigitsRow(
    AppLocalizations l10n, {
    required bool removalBlocked,
  }) {
    return Row(
      children: [
        Expanded(
          child: AppDropdownField<NumberDatePart>(
            key: ValueKey('number-sequence-date-${_draft.journal}'),
            value: _draft.datePart,
            label: l10n.numberSequenceDatePart,
            error: removalBlocked
                ? l10n.numberSequenceDateRemovalBlocked
                : null,
            items: [
              (NumberDatePart.none, l10n.numberSequenceDateNone),
              (NumberDatePart.year, l10n.numberSequenceDateYear),
              (NumberDatePart.yearMonth, l10n.numberSequenceDateYearMonth),
            ],
            onChanged: _saving
                ? null
                : (v) => setState(
                    () => _draft = v == null
                        ? _draft
                        : _draft.copyWith(
                            datePart: v,
                            // #1320 — a restart the new date cannot
                            // carry becomes the finest one it can.
                            reset: NumberSequence.effectiveReset(
                              v,
                              _draft.reset,
                            ),
                          ),
                  ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: AppDropdownField<int>(
            key: ValueKey('number-sequence-digits-${_draft.journal}'),
            value: _draft.digits,
            label: l10n.numberSequenceDigits,
            items: [for (var d = 1; d <= 9; d++) (d, d.toString())],
            onChanged: _saving
                ? null
                : (v) => setState(
                    () => _draft = _draft.copyWith(digits: v),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _resetField(AppLocalizations l10n, {required bool repairedPair}) {
    return AppDropdownField<NumberReset>(
      // Keyed by the date part: the restarts on offer change with
      // it, and a form field keeps its initial value otherwise.
      key: ValueKey(
        'number-sequence-reset-${_draft.journal}-${_draft.datePart.name}',
      ),
      value: _draft.reset,
      label: l10n.numberSequenceReset,
      helper: _draft.datePart == NumberDatePart.yearMonth
          ? null
          : l10n.numberSequenceResetLimited,
      error: repairedPair
          ? l10n.numberSequenceResetWasInvalid
          : null,
      items: [
        for (final reset in NumberSequence.resetsFor(_draft.datePart))
          (reset, switch (reset) {
            NumberReset.never => l10n.numberSequenceResetNever,
            NumberReset.yearly => l10n.numberSequenceResetYearly,
            NumberReset.monthly => l10n.numberSequenceResetMonthly,
          }),
      ],
      onChanged: _saving
          ? null
          : (v) => setState(() => _draft = _draft.copyWith(reset: v)),
    );
  }
}
