// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One movement in the list of a statement: its amount and day, what the bank
// wrote, and where it stands or which invoice it most likely settles.

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/bank/bank_match.dart';
import '../../providers/recorded_bank_lines.dart' show BankMovementWords;
import '../bank_labels.dart';

/// The movement of [item] as a row; pressing it opens what can be decided.
class BankLineTile extends StatelessWidget {
  const BankLineTile({
    required this.item,
    required this.onTap,
    this.selected = false,
    this.names = const {},
    super.key,
  });

  final BankWorkItem item;
  final Map<String, String> names;

  /// Chosen on the left at the desk.
  final bool selected;

  /// Null when the movement waits for nobody, or for someone else.
  final VoidCallback? onTap;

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
    return ListTile(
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
  }
}
