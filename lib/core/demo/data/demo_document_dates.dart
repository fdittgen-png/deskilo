// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The days wanted of a Demo quote's or order's lines, by the server's rules: the document's day replaces its lines'
// days, a line's day before the document's date is refused, and an order made from a quote takes no day already past.
import 'package:deskilo/features/money/domain/standalone_invoice.dart';

/// [lines] under the document's day [wanted]: each line takes it while it is set, else keeps its own.
List<StandaloneLine> demoLinesUnderDay(List<StandaloneLine> lines, DateTime? wanted) => [
  for (final l in lines) l.withRequestedOn(wanted ?? l.requestedOn),
];

/// The lines wanted before [from], the document's date, as the server names them (`line_<n>_requested_on`).
List<String> demoLinesTooEarly(List<StandaloneLine> lines, DateTime from) => [
  for (final (i, l) in lines.indexed)
    if (l.requestedOn case final day? when day.isBefore(from)) 'line_${i + 1}_requested_on',
];

/// [day] as an order dated [from] takes it from its quote: none when it is already past, since an order is never
/// wanted before its own date.
DateTime? demoDayNotPast(DateTime? day, DateTime from) => day == null || day.isBefore(from) ? null : day;
