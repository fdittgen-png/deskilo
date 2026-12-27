// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One check of a period as a person reads it: first whether it adds up, then its five parts, each with its state, its
// table or its differences, and what is known and correct apart from them. The accounting page and the hand-over to the
// accountant show the same.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../domain/period_check.dart';
import '../../domain/period_check_handover.dart';
import 'period_check_words.dart';

/// How many lines of a list are shown before the button that shows them all.
const int _shownLines = 5;

/// The widest the table of a currency is drawn, so an amount stays near its label.
const double _tableWidth = 480;

/// The result of [check].
class PeriodCheckResult extends StatelessWidget {
  const PeriodCheckResult({
    super.key,
    required this.check,
    required this.onOpen,
    this.siteName,
    this.handover = false,
  });

  final PeriodCheck check;

  /// Opens the document, customer or page at an address.
  final void Function(String path) onOpen;

  /// The issuer's name where the business has more than one site: the result then says which parts cover only it.
  final String? siteName;

  /// In the hand-over a document that never went out is no difference: only their number is said.
  final bool handover;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final weighed = HandoverCheck(check);
    List<PeriodCheckFinding> differencesOf(PeriodCheckSection s) =>
        handover ? weighed.differencesOf(s.part) : s.differences;
    final count = check.sections.fold(
      0,
      (sum, s) => sum + differencesOf(s).length,
    );
    final verdict =
        check.verdict == PeriodCheckVerdict.differences && count == 0
        ? PeriodCheckVerdict.clean
        : check.verdict;
    final (icon, colour, text) = switch (verdict) {
      PeriodCheckVerdict.clean => (
        Icons.check_circle_outline,
        theme.colorScheme.primary,
        l.periodCheckClean,
      ),
      PeriodCheckVerdict.cleanExportsNotLogged => (
        Icons.check_circle_outline,
        theme.colorScheme.primary,
        l.periodCheckCleanNotLogged,
      ),
      PeriodCheckVerdict.differences => (
        Icons.error_outline,
        theme.colorScheme.error,
        l.periodCheckDifferences(count),
      ),
      PeriodCheckVerdict.notChecked => (
        Icons.help_outline,
        theme.colorScheme.error,
        l.periodCheckNotChecked,
      ),
    };
    return Column(
      key: ValueKey('period-check-${verdict.name}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Row(
            children: [
              Icon(icon, color: colour),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  text,
                  key: const ValueKey('period-check-verdict'),
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l.periodCheckReadAt(appFormatOf(context).dateTime(check.readAt)),
          key: const ValueKey('period-check-read-at'),
          style: theme.textTheme.bodySmall,
        ),
        if (siteName case final site?)
          Text(
            l.periodCheckScope(site),
            key: const ValueKey('period-check-scope'),
            style: theme.textTheme.bodySmall,
          ),
        if (handover && weighed.firstTime > 0)
          Text(
            l.handoffFirstTime(weighed.firstTime),
            key: const ValueKey('period-check-first-time'),
          ),
        for (final section in check.sections)
          _Part(
            section: section,
            differences: differencesOf(section),
            onOpen: onOpen,
          ),
      ],
    );
  }
}

/// One part of the check: its name, its state, and what it found.
class _Part extends StatelessWidget {
  const _Part({
    required this.section,
    required this.differences,
    required this.onOpen,
  });

  final PeriodCheckSection section;
  final List<PeriodCheckFinding> differences;
  final void Function(String path) onOpen;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final id = section.part.name;
    final state = periodCheckStateWords(
      l,
      section,
      differences: differences.length,
    );
    final checked = section.state != PeriodCheckState.unknown;
    return Column(
      key: ValueKey('period-check-part-$id'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text(
                periodCheckPartLabel(l, section.part),
                style: theme.textTheme.titleSmall,
              ),
            ),
            StatusChip(
              key: ValueKey('period-check-state-$id'),
              label: state.label,
              tone: state.tone,
              whole: true,
            ),
          ],
        ),
        if (section.notLogged)
          Text(
            l.periodCheckNotLogged,
            key: const ValueKey('period-check-not-logged'),
          )
        else if (!checked &&
            section.differences.isEmpty &&
            section.known.isEmpty)
          Text(
            l.periodCheckPartFailed,
            key: ValueKey('period-check-failed-$id'),
          ),
        if (section.part == PeriodCheckPart.receivables &&
            checked &&
            section.currencies.isEmpty)
          Text(
            l.periodCheckNothing,
            key: const ValueKey('period-check-nothing'),
          ),
        for (final currency in section.currencies) _CurrencyTable(currency),
        if (section.reconstructedBefore)
          Text(
            l.periodCheckReconstructed,
            key: const ValueKey('period-check-reconstructed'),
            style: theme.textTheme.bodySmall,
          ),
        if (section.shownUnderProvider > 0)
          Text(
            l.periodCheckSeeProvider(section.shownUnderProvider),
            key: const ValueKey('period-check-see-provider'),
          ),
        if (differences.isNotEmpty)
          _Lines(id: '$id-difference', lines: differences, onOpen: onOpen),
        if (section.known.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            l.periodCheckKnown,
            key: ValueKey('period-check-known-$id'),
            style: theme.textTheme.labelLarge,
          ),
          _Lines(id: '$id-known', lines: section.known, onOpen: onOpen),
        ],
        if (section.toClear.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            l.periodCheckToClear,
            key: ValueKey('period-check-to-clear-$id'),
            style: theme.textTheme.labelLarge,
          ),
          _Lines(id: '$id-to-clear', lines: section.toClear, onOpen: onOpen),
        ],
      ],
    );
  }
}

/// The table of one currency: the start, each movement that is not 0, the end; then the money not used yet on a line of
/// its own, because it is no debt.
class _CurrencyTable extends StatelessWidget {
  const _CurrencyTable(this.table);

  final PeriodCheckCurrency table;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final code = table.currency;
    final money = appFormatOf(context).moneyIn(code);
    Widget row(String id, String label, int cents, {bool total = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: total ? theme.textTheme.titleSmall : null,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                money.formatMinor(cents),
                key: ValueKey('period-check-$code-$id'),
                style: total ? theme.textTheme.titleSmall : null,
              ),
            ],
          ),
        );
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        // content-fit: a movement's name and an amount with its currency
        constraints: const BoxConstraints(maxWidth: _tableWidth),
        child: Column(
          key: ValueKey('period-check-table-$code'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpacing.sm),
            Text(code, style: theme.textTheme.labelLarge),
            row(
              'opening',
              l.periodCheckOpening,
              table.owed.openingCents,
              total: true,
            ),
            for (final (i, m) in table.owed.movements.indexed)
              row(
                '$i-${m.move.name}',
                periodCheckMoveLabel(l, m.move),
                m.cents,
              ),
            const Divider(height: AppSpacing.sm),
            row(
              'closing',
              l.periodCheckClosing,
              table.owed.closingCents,
              total: true,
            ),
            if (table.unspent case final unspent? when !unspent.isEmpty)
              Text(
                l.periodCheckUnspent(
                  money.formatMinor(unspent.openingCents),
                  money.formatMinor(unspent.closingCents),
                ),
                key: ValueKey('period-check-unspent-$code'),
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}

/// The lines of a part, the first few until all are asked for; a line that knows its document opens it.
class _Lines extends StatefulWidget {
  const _Lines({required this.id, required this.lines, required this.onOpen});

  final String id;
  final List<PeriodCheckFinding> lines;
  final void Function(String path) onOpen;

  @override
  State<_Lines> createState() => _LinesState();
}

class _LinesState extends State<_Lines> {
  bool _all = false;

  @override
  void didUpdateWidget(_Lines old) {
    super.didUpdateWidget(old);
    // another check: its list starts short again
    if (!identical(old.lines, widget.lines) &&
        old.lines.length != widget.lines.length) {
      _all = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final shown = _all ? widget.lines : widget.lines.take(_shownLines);
    // its own surface: a card's colour would hide the ink of a tapped line
    return Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, finding) in shown.indexed)
            if (periodCheckLine(l, format, finding) case (
              :final text,
              :final why,
              :final path,
            ))
              ListTile(
                key: ValueKey('period-check-${widget.id}-$i'),
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(text),
                subtitle: why == null ? null : Text(why),
                trailing: path == null ? null : const Icon(Icons.chevron_right),
                onTap: path == null ? null : () => widget.onOpen(path),
              ),
          if (!_all && widget.lines.length > _shownLines)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: ValueKey('period-check-${widget.id}-all'),
                onPressed: () => setState(() => _all = true),
                child: Text(l.periodCheckShowAll(widget.lines.length)),
              ),
            ),
        ],
      ),
    );
  }
}
