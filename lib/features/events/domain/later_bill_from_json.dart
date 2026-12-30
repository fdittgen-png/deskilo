// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a service event says when its charge went onto the bill of a later month than the one it was filed for.

/// The day a service was taken on and the month of the bill that takes it.
typedef LaterBill = ({DateTime day, DateTime month});

/// Reads [LaterBill] from the payload of a service event; null while the charge stands on the bill of its own month, and
/// for a payload without a readable day or month.
LaterBill? laterBillFromJson(Map<String, Object?> payload) {
  if (payload['wanted_period'] == null) return null;
  final day = DateTime.tryParse('${payload['day']}');
  final month = DateTime.tryParse('${payload['period']}-01');
  return day == null || month == null ? null : (day: day, month: month);
}
