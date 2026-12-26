// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4156, #4841 — the values a booking refusal names, read from the server's
// DETAIL (a JSON object): the reader of that wire shape, apart from the
// meaning (`reservation_refusal.dart`) it feeds. Never throws.
import 'dart:convert';

/// The values a refusal's DETAIL names: a duration in minutes, a number of
/// days, the simultaneous-bookings limit, each absent unless whole; and
/// whether the place taken is one the booked place belongs to (#5158: a taken
/// place's `{"taken": "parent"}`).
typedef RefusalDetail = ({
  int? minutes,
  int? days,
  int? limit,
  bool parentTaken,
  bool businessChanges,
});

/// The values of [details] (an already decoded map, or a JSON string).
RefusalDetail refusalDetailFromJson(Object? details) {
  final values = _detail(details);
  return (
    minutes: wholeDetailValue(values['minutes']),
    days: wholeDetailValue(values['days']),
    limit: wholeDetailValue(values['limit']),
    parentTaken: values['taken'] == 'parent',
    businessChanges: values['reason'] == 'business_changes',
  );
}

/// A whole, non-negative number from a detail value (an integer, or a double
/// with no fraction); anything else — a string, a list, an object, a boolean,
/// null, a negative or a huge number — is absent.
int? wholeDetailValue(Object? value) {
  final n = switch (value) {
    final int i => i,
    final double d when d.isFinite && d == d.truncateToDouble() => d.toInt(),
    _ => null,
  };
  return n == null || n < 0 || n > 1000000 ? null : n;
}

/// The refusal's values: DETAIL read as a JSON object (or one already
/// decoded), or none.
Map<String, Object?> _detail(Object? details) {
  if (details is Map) {
    return {for (final e in details.entries) '${e.key}': e.value};
  }
  if (details is! String || details.isEmpty) return const {};
  try {
    final decoded = jsonDecode(details);
    return decoded is Map
        ? {for (final e in decoded.entries) '${e.key}': e.value}
        : const {};
  } on FormatException {
    // trace-exempt: a DETAIL that is not JSON names no value.
    return const {};
  }
}
