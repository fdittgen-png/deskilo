// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What changed on a fee statement since the person read it, on its page and in a sheet left open over it.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/inline_banner.dart';
import '../domain/session_fee_changes.dart';
import '../domain/session_fee_statements.dart' show SessionFeeLine;
import 'session_fee_words.dart';

/// The total before and after, and each line that came, left or says something else.
class FeeMovedBanner extends StatelessWidget {
  const FeeMovedBanner({
    super.key,
    required this.changes,
    required this.currency,
  });

  final FeeStatementChanges changes;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    String money(int minor) => format.money(minor, currency: currency);
    String line(SessionFeeLine l) =>
        [feeLineName(l10n, format, l), money(l.feeMinor)].join(' · ');
    return InlineBanner(
      icon: Icons.sync_problem_outlined,
      severity: InlineBannerSeverity.info,
      text: [
        l10n.sessionFeeMoved(
          money(changes.beforeMinor),
          money(changes.afterMinor),
        ),
        for (final l in changes.added) l10n.sessionFeeMovedAdded(line(l)),
        for (final l in changes.gone) l10n.sessionFeeMovedGone(line(l)),
        for (final l in changes.changed) l10n.sessionFeeMovedChanged(line(l)),
      ].join('\n'),
    );
  }
}
