// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day a supplier's bill is due, as the form keeps it: worked out from the bill's date until a person types another.
import 'payment_term_profile.dart';

/// The day a bill dated [date] is due: after what its supplier agreed (its profile [supplierProfileId], else its [supplierDays]),
/// else after the business's default among [profiles]. Null without a date, or where neither says a term.
DateTime? proposeBillDue(
  DateTime? date, {
  String? supplierProfileId,
  int? supplierDays,
  List<PaymentTermProfile> profiles = const [],
}) {
  if (date == null) return null;
  return billDueOn(date, profileId: supplierProfileId, days: supplierDays, profiles: profiles) ??
      profiles.where((p) => p.isDefault && !p.retired).firstOrNull?.dueOn(date);
}

/// The due day of a bill in the form, and whether a person chose it.
class BillDue {
  /// A day the form worked out, or none yet.
  const BillDue.proposed(this.day) : isTyped = false;

  /// The day a person typed, or the one a draft was saved with. An emptied field is nobody's choice: it is proposed again.
  const BillDue.typed(this.day) : isTyped = day != null;

  final DateTime? day;
  final bool isTyped;

  /// This due day once [proposal] was worked out, because the date or the supplier changed: a typed one stays.
  BillDue follow(DateTime? proposal) => isTyped ? this : BillDue.proposed(proposal);
}
