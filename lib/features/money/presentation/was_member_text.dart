// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a customer who left as a member is told apart: until when they were one.
import 'package:flutter/widgets.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';

/// "Was a member until March 2026", "Was a member" where the day is not known, and null for who never left.
String? wasMemberText(BuildContext context, ({DateTime? until})? wasMember) {
  if (wasMember == null) return null;
  final l10n = context.l10n;
  final until = wasMember.until;
  if (until == null) return l10n.billingCustomerWasMember;
  return l10n.billingCustomerWasMemberUntil(lastMonthText(context, until));
}

/// The month of the last day somebody was a member, "March 2026".
String lastMonthText(BuildContext context, DateTime until) =>
    personalFormatOf(context).dates(DateShape.monthYear).format(until);

/// [name] of a customer in a choice of one line, with until when they were a member.
String nameWithWasMember(BuildContext context, String name, ({DateTime? until})? wasMember) =>
    [name, ?wasMemberText(context, wasMember)].join(' · ');
