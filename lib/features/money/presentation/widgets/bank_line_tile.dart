// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One movement in the list of a statement: its amount and day, what the bank
// wrote, and where it stands or which invoice it most likely settles.

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../providers/recorded_bank_lines.dart' show BankMovementWords;
import '../bank_labels.dart';
import 'bank_last_time.dart';

/// Over the movements nobody can explain yet, in the list of a statement: how many they are and what they come to.
class BankToClarifyHeading extends StatelessWidget {
  const BankToClarifyHeading(this.lines) : super(key: const ValueKey('bank-lines-to-clarify'));

  final List<StoredBankLine> lines;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleSmall;
    final total = lines.fold(0, (sum, l) => sum + l.amountCents);
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: AppSpacing.md,
      children: [
        Text(context.l10n.bankReportToClarify(lines.length), style: style),
        Text(appFormatOf(context).moneyIn(lines.first.currency).formatMinor(total), style: style),
      ],
    );
  }
}

/// The movement of [item] as a row; pressing it opens what can be decided.
class BankLineTile extends StatelessWidget {
  const BankLineTile({
    required this.item,
    required this.onTap,
    this.selected = false,
    this.names = const {},
    this.last,
    this.onRepeat,
    super.key,
  });

  final BankWorkItem item;
  final Map<String, String> names;

  /// Chosen on the left at the desk.
  final bool selected;

  /// Null when the movement waits for nobody, or for someone else.
  final VoidCallback? onTap;

  /// What an equal movement ended as last time, for a person who may decide this one; null when nothing is offered.
  final BankLastTime? last;

  /// Does the same with this movement; null while something else is sent.
  final VoidCallback? onRepeat;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final line = item.line;
    final money = appFormatOf(context).moneyIn(line.currency);
    final day = appFormatOf(context).dates(DateShape.date);
    final what = [
      // What the bank's label named the movement, as the preview said it.
      if (line.kind case final k?) bankLineKindLabel(l10n, k),
      ...BankMovementWords.of(line),
    ].join(' · ');
    final best = item.suggestions.firstOrNull;
    final waits = bankToClarifyLabel(l10n, line);
    final status = waits ?? (best == null || !line.status.isOpen
        ? bankLineStatusLabel(l10n, line, names: names, money: money.formatMinor, date: day.format)
        : l10n.bankLineSuggested(
            best.invoice.number,
            bankMatchBasisLabel(l10n, best.basis),
          ));
    final tile = ListTile(
      key: ValueKey('bank-line-tile-${line.id}'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(line.isMoneyIn ? Icons.south_west : Icons.north_east),
      title: Text(
        '${money.formatMinor(line.amountCents)} · ${day.format(line.valueDate)}',
      ),
      subtitle: Text(what.isEmpty ? status : '$what\n$status'),
      isThreeLine: what.isNotEmpty,
      trailing: onTap == null ? null : const Icon(Icons.chevron_right),
      selected: selected,
      onTap: onTap,
    );
    final before = last;
    if (before == null) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        BankLastTimeOffer(line: line, last: before, onRepeat: onRepeat, buttonKey: ValueKey('bank-last-time-${line.id}')),
      ],
    );
  }
}
