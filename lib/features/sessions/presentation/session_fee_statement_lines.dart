// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a fee statement as they are read: each teacher's sessions with their rate and fee, what was written by hand,
// and the total.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/session_fee_statements.dart';
import 'session_fee_words.dart';

/// The [lines] of a statement in [currency], grouped by teacher, with their [totalMinor]. [onTakeBack] takes back a line
/// written by hand; null where nobody may.
class SessionFeeLines extends StatelessWidget {
  const SessionFeeLines({
    super.key,
    required this.lines,
    required this.currency,
    required this.totalMinor,
    this.onTakeBack,
  });

  final List<SessionFeeLine> lines;
  final String currency;
  final int totalMinor;
  final ValueChanged<SessionFeeLine>? onTakeBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final theme = Theme.of(context);
    final teachers = {
      for (final l in lines)
        if (l.practitionerId != null)
          l.practitionerId: l.practitionerName ?? '',
    };
    Widget group(String? id, String name) {
      final own = [
        for (final l in lines)
          if (l.practitionerId == id) l,
      ];
      return Column(
        key: ValueKey('fee-lines-${id ?? 'supplier'}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(name, style: theme.textTheme.titleSmall),
          for (final line in own)
            _FeeLineRow(
              key: ValueKey('fee-line-${line.id}'),
              line: line,
              currency: currency,
              onTakeBack:
                  onTakeBack == null ||
                      line.kind == FeeLineKind.session ||
                      line.kind == FeeLineKind.other
                  ? null
                  : () => onTakeBack!(line),
            ),
          const FormGap(),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: id, value: name) in teachers.entries)
          group(id, name),
        if (lines.any((l) => l.practitionerId == null))
          group(null, l10n.sessionFeeSupplierLines),
        const Divider(),
        _AmountRow(
          name: Text(l10n.sessionFeeTotal, style: theme.textTheme.titleMedium),
          amount: Text(
            format.money(totalMinor, currency: currency),
            key: const ValueKey('fee-total'),
            style: theme.textTheme.titleMedium,
          ),
        ),
      ],
    );
  }
}

/// What a line is beside its amount: they stand under one another when large text leaves no room for both.
class _AmountRow extends StatelessWidget {
  const _AmountRow({required this.name, required this.amount});

  final Widget name;
  final Widget amount;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [name, amount],
  );
}

/// One line: its name, what it says below, its fee, and taking it back.
class _FeeLineRow extends StatelessWidget {
  const _FeeLineRow({
    super.key,
    required this.line,
    required this.currency,
    this.onTakeBack,
  });

  final SessionFeeLine line;
  final String currency;
  final VoidCallback? onTakeBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final detail = feeLineDetail(l10n, format, line, currency);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: _AmountRow(
        name: Text(feeLineName(l10n, format, line)),
        amount: Text(format.money(line.feeMinor, currency: currency)),
      ),
      subtitle: detail.isEmpty ? null : Text(detail),
      trailing: onTakeBack == null
          ? null
          : IconButton(
              key: ValueKey('fee-line-remove-${line.id}'),
              tooltip: l10n.sessionFeeTakeBack,
              icon: const Icon(Icons.close),
              onPressed: onTakeBack,
            ),
    );
  }
}
