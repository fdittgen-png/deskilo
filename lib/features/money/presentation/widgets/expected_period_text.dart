// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a period a contract expects: "Rent of January", with its year when that is not the current one.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../domain/bank/bank_expected.dart';
import '../../domain/premises_lease.dart' show LeaseTermKind;
import '../../providers/credit_providers.dart' show invoicingBusinessProvider;
import 'premises_lease_term_dialogs.dart' show leaseTermKindLabel;

/// What [e] is for its month: "Rent of January", or "Rent of January 2025" when it is of another year than today is in the
/// business.
String expectedPeriodText(BuildContext context, ExpectedOccurrence e) {
  final l10n = context.l10n;
  final kind = e.termKind;
  final what = kind == null || (kind == LeaseTermKind.other && e.label.isNotEmpty)
      ? e.label
      : leaseTermKindLabel(l10n, kind);
  final scope = ProviderScope.containerOf(context, listen: false);
  final today = scope.read(invoicingBusinessProvider).dayOf(scope.read(clockProvider).now());
  final shape = e.dueOn.year == today.year ? DateShape.month : DateShape.monthYear;
  return l10n.bankOutExpectedPeriod(what, appFormatOf(context).dates(shape).format(e.dueOn));
}

/// What one bill for all of [periods] is called: "Rent of January, Service charge advance of January".
String expectedPeriodsText(BuildContext context, List<ExpectedOccurrence> periods) =>
    [for (final o in periods) expectedPeriodText(context, o)].join(', ');
