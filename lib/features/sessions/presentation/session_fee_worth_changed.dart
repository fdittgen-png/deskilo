// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The confirmed classes whose worth changed since, on the open statement: then and now, and the correction that takes the
// difference over. Nothing is corrected without a person.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_fee_worth.dart';

/// The class [change] is about: its day, its name and who gave it.
String feeWorthClassName(AppFormat format, FeeWorthChange change) => [
  if (change.day case final day?) format.calendarDay(day),
  ?change.serviceName,
  ?change.practitionerName,
].join(' · ');

/// Both worths and both fees of [change], in [currency].
String feeWorthThenNow(AppLocalizations l10n, AppFormat format, FeeWorthChange change, String currency) {
  String amount(int minor) => format.money(minor, currency: currency);
  return l10n.sessionFeeWorthThenNow(
    amount(change.worthThen),
    amount(change.worthNow),
    amount(change.feePaid),
    amount(change.feeNow),
  );
}

/// The [changes] of an open statement, each with the button that opens its correction ([onTake], null while busy).
class SessionFeeWorthChanged extends StatelessWidget {
  const SessionFeeWorthChanged({super.key, required this.changes, required this.currency, required this.onTake});

  final List<FeeWorthChange> changes;
  final String currency;
  final ValueChanged<FeeWorthChange>? onTake;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('fee-worth-changed'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.sessionFeeWorthTitle, style: theme.textTheme.titleMedium),
        Text(l10n.sessionFeeWorthHint, style: theme.textTheme.bodySmall),
        for (final change in changes) ...[
          const FormGap(),
          Text(feeWorthClassName(format, change)),
          Text(feeWorthThenNow(l10n, format, change, currency), key: ValueKey('fee-worth-${change.lineId}')),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              key: ValueKey('fee-worth-take-${change.lineId}'),
              onPressed: onTake == null ? null : () => onTake!(change),
              child: Text(l10n.sessionFeeWorthTake),
            ),
          ),
        ],
      ],
    );
  }
}
