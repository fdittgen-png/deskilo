// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3587 R1-e -- what stops each listed customer from being invoiced, read
// BEFORE the person ticks and issues: the existing per-member dry run of the
// very same issue (`invoice_issue_readiness`, 0365/0416), never a second rule.
// A customer's own missing details are named on their row; what is missing on
// the BUSINESS side is the same for everyone and is said once.
//
// A read that fails is "unknown", never "ready" and never "blocked": the row
// stays visible with a way to check again, and is left out of the run until
// a check answers ready (#4948); the server still refuses at issue time.

import '../../../core/trace/trace_logger.dart';
import '../domain/einvoice_channel_check.dart';
import '../domain/invoice_issue_draft.dart';
import '../domain/invoice_missing.dart';

/// How many customers are read at once: a courtesy to the server, not a
/// setting.
const int _monthReadinessConcurrency = 4;

/// What is known of one customer.
sealed class LineReadiness {
  const LineReadiness();
}

/// Nothing stops the invoice; [gaps] is what its e-invoice will still need
/// (#4105), a warning only.
final class ReadinessReady extends LineReadiness {
  const ReadinessReady([this.gaps = const []]);
  final List<ChannelGap> gaps;
}

/// The read failed: not known, so not blocked.
final class ReadinessUnknown extends LineReadiness {
  const ReadinessUnknown();
}

/// The essentials still missing, as the server's stable keys.
final class ReadinessMissing extends LineReadiness {
  const ReadinessMissing(this.keys);
  final List<String> keys;
}

/// Whether the essential [key] is the business's own (its address, its tax
/// identity, its VAT treatment, the invoicing feature) and so the same for
/// every customer.
bool isBusinessEssential(String key) =>
    key.startsWith('seller_') ||
    key.startsWith('vat_') ||
    switch (InvoiceMissing.fromWire(key)) {
      InvoiceMissing.exemptionReason ||
      InvoiceMissing.invoiceFeatureDisabled => true,
      _ => false,
    };

/// What the review list knows of its customers.
class MonthReadiness {
  const MonthReadiness(this.lines);

  /// member id -> what is known; a customer not read yet is absent.
  final Map<String, LineReadiness> lines;

  /// The business-side essentials missing for EVERY customer that could be
  /// read; empty as soon as one customer is ready or none could be read.
  List<String> get businessMissing {
    final read = [
      for (final l in lines.values)
        if (l is! ReadinessUnknown) l,
    ];
    if (read.isEmpty || read.any((l) => l is! ReadinessMissing)) {
      return const [];
    }
    final sets = [
      for (final l in read.cast<ReadinessMissing>())
        {
          for (final k in l.keys)
            if (isBusinessEssential(k)) k,
        },
    ];
    return sets.reduce((a, b) => a.intersection(b)).toList()..sort();
  }

  /// What is missing for [memberId] that only they can supply.
  List<String> customerMissing(String memberId) {
    final l = lines[memberId];
    if (l is! ReadinessMissing) return const [];
    final shared = businessMissing.toSet();
    return [
      for (final k in l.keys)
        if (!shared.contains(k)) k,
    ];
  }

  /// #4105 -- what the e-invoices of the month will need from the space
  /// itself: said once, as it is the same for every customer.
  List<ChannelGap> get businessGaps => {
    for (final l in lines.values)
      if (l is ReadinessReady)
        for (final g in l.gaps)
          if (isSellerGap(g)) g,
  }.toList();

  /// #4105 -- what [memberId]'s e-invoice will need from that customer.
  List<ChannelGap> customerGaps(String memberId) => switch (lines[memberId]) {
    ReadinessReady(:final gaps) => [
      for (final g in gaps)
        if (!isSellerGap(g)) g,
    ],
    _ => const [],
  };

  /// Whether [memberId] cannot be issued until something is fixed.
  bool needsFix(String memberId) => customerMissing(memberId).isNotEmpty;

  /// How many customers cannot be issued yet.
  int get needsFixCount => [
    for (final id in lines.keys)
      if (needsFix(id)) id,
  ].length;

  MonthReadiness with_(String memberId, LineReadiness readiness) =>
      MonthReadiness({...lines, memberId: readiness});
}

/// Reads [memberIds]' readiness, [concurrency] at a time, telling [onEach] as
/// every answer arrives (so rows fill in as they come). [judge] is the dry
/// run of one customer's issue (#4105: with what its e-invoice will need).
Future<void> readMonthReadiness({
  required Future<IssueJudgement> Function(String memberId) judge,
  required List<String> memberIds,
  required void Function(String memberId, LineReadiness readiness) onEach,
  int concurrency = _monthReadinessConcurrency,
}) async {
  final queue = List.of(memberIds);
  Future<void> worker() async {
    while (queue.isNotEmpty) {
      final id = queue.removeAt(0);
      LineReadiness readiness;
      try {
        final judged = await judge(id);
        readiness = judged.missing.isEmpty
            ? ReadinessReady(judged.gaps)
            : ReadinessMissing(judged.missing);
      } on Object catch (e, st) {
        TraceLogger.instance.log(TraceLevel.debug, 'money', 'issue_month_readiness: Object handled', error: e, stackTrace: st);
        readiness = const ReadinessUnknown();
      }
      onEach(id, readiness);
    }
  }

  await Future.wait([for (var i = 0; i < concurrency; i++) worker()]);
}
