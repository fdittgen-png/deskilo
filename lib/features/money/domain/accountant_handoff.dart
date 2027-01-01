// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1640 — what goes to the accountant beside the plain CSV: a small
// report of what the file holds, what it left out and why, the totals
// per currency and lifecycle, confirmed against pending payments, and
// what disagrees in the source. It describes the documents as issued;
// it reconstructs no journal and invents no opening balance.
//
// Every amount is an integer in the document's own minor unit, and each
// currency keeps its own totals: two currencies are never added into
// one number.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/trace/trace_logger.dart';
import 'accountant_csv.dart';
import 'accountant_csv_rows.dart';
import 'accountant_till_lines.dart';
import 'accounting_connection.dart';
import 'archive_bundle.dart' show kZipEntryTime;
import 'billing_rules.dart';

/// A sum of documents in one currency and one lifecycle.
class HandoffTotals {
  static const issued = 'issued', voided = 'voided', till = accountantTillStatus; // #4418: the sides a currency's totals are kept under
  int count = 0;
  int netMinor = 0;
  int vatMinor = 0;
  int grossMinor = 0;

  Map<String, int> toJson() => {
    'count': count,
    'net_minor': netMinor,
    'vat_minor': vatMinor,
    'gross_minor': grossMinor,
  };
}

/// Payments in one currency, confirmed apart from pending.
class HandoffPayments {
  int confirmedMinor = 0;
  int pendingMinor = 0;
  int confirmedCount = 0;
  int pendingCount = 0;

  Map<String, int> toJson() => {
    'confirmed_minor': confirmedMinor,
    'confirmed_count': confirmedCount,
    'pending_minor': pendingMinor,
    'pending_count': pendingCount,
  };
}

enum HandoffFindingKind {
  /// A document with no currency: its amounts mean nothing. Blocking.
  missingCurrency,

  /// The same document (id or number) twice in the source. Blocking.
  duplicateDocument,

  /// A payment match for no document of this export, or filed under
  /// another document's id — another space's data, or a broken read.
  /// Blocking.
  orphanMatch,

  /// The file's rows are not the documents the report counted. Blocking.
  rowCountMismatch,

  /// Confirmed payment above what the document charges. Shown, not
  /// repaired.
  overpaid,

  /// #1870 — a currency with no reviewed exponent: its minor units
  /// cannot be read without guessing. Blocking.
  unsupportedCurrency,

  /// #1870 — a total that would pass ±(2^53 − 1) minor units, the most
  /// a JSON reader keeps exactly. Blocking.
  amountOutOfRange,
}

class HandoffFinding {
  const HandoffFinding(this.kind, this.subject);
  final HandoffFindingKind kind;

  /// The document number (or match key) the finding is about.
  final String subject;

  bool get blocking => kind != HandoffFindingKind.overpaid;

  Map<String, Object> toJson() => {
    'kind': kind.name,
    'subject': subject,
    'blocking': blocking,
  };
}

class AccountantHandoff {
  AccountantHandoff._({
    required this.generatedAt,
    required this.included,
    required this.excluded,
    required this.totals,
    required this.payments,
    required this.findings,
    required this.csvSha256,
    required this.csvBytes,
    required this.csvRows,
    required this.columns,
    this.tillLines = 0,
    this.transfers,
  });

  final DateTime generatedAt;

  /// Documents written as rows.
  final int included;

  /// Lines of the till written beside the documents.
  final int tillLines;

  /// Documents loaded but not written, by reason.
  final Map<String, int> excluded;

  /// currency → lifecycle (`issued` / `voided`) → totals.
  final Map<String, Map<String, HandoffTotals>> totals;

  /// currency → payments of the included documents.
  final Map<String, HandoffPayments> payments;

  final List<HandoffFinding> findings;
  final String csvSha256;
  final int csvBytes;

  /// Data rows the emitted file actually holds, parsed back.
  final int csvRows;

  /// #2378 — the header of the emitted file: the fixed columns and the tax
  /// key columns of the period, as written.
  final List<String> columns;

  /// #2378 — what the Transfers list holds for the period: every file handed
  /// out with its digest and the documents it carried, and every document
  /// delivered to a connection. Null when the space keeps no Transfers list
  /// (the accounting systems are off); the report then quotes none.
  final AccountingTransfers? transfers;

  /// This report quoting [transfers], the Transfers list of the period;
  /// null quotes none.
  AccountantHandoff quoting(AccountingTransfers? transfers) => _copy(transfers: transfers);

  /// This report with the [lines] of the till that the file holds beside the documents: a side of its own in the totals, and
  /// the same count in the file.
  AccountantHandoff withTill(List<AccountantTillLine> lines) {
    final held = csvRows - included;
    final sums = {for (final MapEntry(:key, :value) in totals.entries) key: {...value}};
    for (final line in lines) {
      sums.putIfAbsent(line.currency, () => {}).putIfAbsent(HandoffTotals.till, HandoffTotals.new)
        ..count += 1
        ..netMinor += line.netCents
        ..vatMinor += line.vatCents
        ..grossMinor += line.grossCents;
    }
    return _copy(
      totals: sums,
      tillLines: lines.length,
      findings: [
        ...findings,
        // a report with documents missing says so already
        if (held != lines.length && !findings.any((f) => f.kind == HandoffFindingKind.rowCountMismatch))
          HandoffFinding(HandoffFindingKind.rowCountMismatch, '$held != ${lines.length}'),
      ],
      transfers: transfers,
    );
  }

  /// This report with what is given changed; [transfers] is what the copy quotes, none included.
  AccountantHandoff _copy({
    required AccountingTransfers? transfers,
    Map<String, Map<String, HandoffTotals>>? totals,
    int? tillLines,
    List<HandoffFinding>? findings,
  }) => AccountantHandoff._(
    generatedAt: generatedAt,
    included: included,
    tillLines: tillLines ?? this.tillLines,
    excluded: excluded,
    totals: totals ?? this.totals,
    payments: payments,
    findings: findings ?? this.findings,
    csvSha256: csvSha256,
    csvBytes: csvBytes,
    csvRows: csvRows,
    columns: columns,
    transfers: transfers,
  );

  /// Nothing blocking: the file may be handed over as it is.
  bool get clean => !findings.any((f) => f.blocking);

  Map<String, Object?> toJson() => {
    'format': 'deskilo-accountant-csv',
    'format_version': accountantCsvFormatVersion,
    'encoding': 'UTF-8',
    'delimiter': ',',
    'columns': columns,
    'generated_at': generatedAt.toUtc().toIso8601String(),
    'included': included,
    if (tillLines > 0) 'till_lines': tillLines,
    // #1885 — keys in a fixed order, so the same books read in another
    // order give the same bytes (the CSV is ordered; its report must be).
    'excluded': {for (final k in excluded.keys.toList()..sort()) k: excluded[k]},
    'totals': {
      for (final c in totals.keys.toList()..sort())
        c: {
          for (final l in totals[c]!.keys.toList()..sort())
            l: totals[c]![l]!.toJson(),
        },
    },
    'payments': {
      for (final c in payments.keys.toList()..sort()) c: payments[c]!.toJson(),
    },
    'findings': [for (final f in findings) f.toJson()],
    'clean': clean,
    'file': {'sha256': csvSha256, 'bytes': csvBytes, 'rows': csvRows},
    if (transfers case final t?) 'transfers': _transfersJson(t),
    'note':
        'Documents as issued; not a journal, no account mapping, no '
        'opening balance. Totals are per currency and never added across '
        'currencies.',
  };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());
}

/// One document event as the report quotes it.
Map<String, Object> _deliveryJson(AccountingDelivery d) => {
  'document_kind': d.documentKind,
  'document_number': d.documentNumber,
  'event_date': isoDay(d.eventDate),
  'sha256': d.payloadSha256,
};

/// [t] in a fixed order, so the same transfers give the same bytes: files
/// by when they were made, deliveries by day and document.
Map<String, Object> _transfersJson(AccountingTransfers t) {
  int byDocument(AccountingDelivery a, AccountingDelivery b) {
    final day = a.eventDate.compareTo(b.eventDate);
    if (day != 0) return day;
    final number = compareDocumentNumbers(a.documentNumber, b.documentNumber);
    return number != 0 ? number : a.id.compareTo(b.id);
  }

  final files = [...t.files]..sort((a, b) {
    final at = a.exportedAt.compareTo(b.exportedAt);
    return at != 0 ? at : a.id.compareTo(b.id);
  });
  return {
    'files': [
      for (final f in files)
        {
          'format_id': f.formatId,
          'period_from': isoDay(f.from),
          'period_to': isoDay(f.to),
          'exported_at': f.exportedAt.toUtc().toIso8601String(),
          'sha256': f.sha256,
          'document_count': f.documentCount,
          'documents': [
            for (final d in [...f.deliveries]..sort(byDocument)) _deliveryJson(d),
          ],
        },
    ],
    'deliveries': [
      for (final d in [...t.deliveries]..sort(byDocument))
        {
          'target_id': d.targetId,
          ..._deliveryJson(d),
          'status': d.status.wire,
          'remote_number': d.remoteNumber.isNotEmpty ? d.remoteNumber : d.remoteId,
        },
    ],
  };
}

/// The report for [csv], which [buildAccountantCsv] made from the same
/// [invoices] and [matches]. Lines of the till in it are added with [AccountantHandoff.withTill].
AccountantHandoff buildAccountantHandoff({
  required List<Invoice> invoices,
  required Map<String, InvoiceMatch> matches,
  required String csv,
  required DateTime generatedAt,
}) {
  final findings = <HandoffFinding>[];
  final excluded = <String, int>{};
  final totals = <String, Map<String, HandoffTotals>>{};
  final payments = <String, HandoffPayments>{};
  final seenIds = <String>{};
  final seenNumbers = <String>{};
  final byId = {for (final i in invoices) i.id: i};
  var included = 0;

  for (final invoice in invoices) {
    if (!seenIds.add(invoice.id)) {
      findings.add(
        HandoffFinding(HandoffFindingKind.duplicateDocument, invoice.number),
      );
      continue;
    }
    if (invoice.kind == InvoiceKind.settlement) {
      excluded.update('settlement_summary', (n) => n + 1, ifAbsent: () => 1);
      continue;
    }
    if (!seenNumbers.add(invoice.number)) {
      findings.add(
        HandoffFinding(HandoffFindingKind.duplicateDocument, invoice.number),
      );
    }
    included++;
    final currency = invoice.currency.trim();
    if (currency.isEmpty) {
      findings.add(
        HandoffFinding(HandoffFindingKind.missingCurrency, invoice.number),
      );
      continue;
    }
    // #1870 — the totals add through the exact amount: an unreviewed
    // currency is refused rather than read as two decimals, and a sum
    // that leaves the exact range is refused rather than wrapped.
    int add(int a, int b) =>
        (AccountingAmount(currency, a) + AccountingAmount(currency, b)).minor;
    try {
      exponentOf(currency);
    } on AccountingException catch (e, st) { TraceLogger.instance.log(TraceLevel.debug, 'money', 'accountant_handoff: AccountingException handled', error: e, stackTrace: st);
      findings.add(
        HandoffFinding(HandoffFindingKind.unsupportedCurrency, invoice.number),
      );
      continue;
    }
    final t = totals
        .putIfAbsent(currency, () => {})
        .putIfAbsent(invoice.isVoided ? HandoffTotals.voided : HandoffTotals.issued, HandoffTotals.new);
    try {
      final net = add(t.netMinor, invoice.netCents);
      final vat = add(t.vatMinor, invoice.vatCents);
      final gross = add(t.grossMinor, accountantGrossCents(invoice));
      t
        ..count += 1
        ..netMinor = net
        ..vatMinor = vat
        ..grossMinor = gross;
    } on AccountingException catch (e, st) { TraceLogger.instance.log(TraceLevel.debug, 'money', 'accountant_handoff: AccountingException handled', error: e, stackTrace: st);
      findings.add(
        HandoffFinding(HandoffFindingKind.amountOutOfRange, invoice.number),
      );
      continue;
    }

    final match = matches[invoice.id];
    if (match == null) continue;
    final p = payments.putIfAbsent(currency, HandoffPayments.new);
    try {
      if (match.pending) {
        p.pendingMinor = add(p.pendingMinor, match.paidCents);
      } else {
        p.confirmedMinor = add(p.confirmedMinor, match.paidCents);
      }
    } on AccountingException catch (e, st) { TraceLogger.instance.log(TraceLevel.debug, 'money', 'accountant_handoff: AccountingException handled', error: e, stackTrace: st);
      findings.add(
        HandoffFinding(HandoffFindingKind.amountOutOfRange, invoice.number),
      );
      continue;
    }
    if (match.pending) {
      p.pendingCount++;
    } else {
      p.confirmedCount++;
      if (invoice.chargesCents > 0 && match.paidCents > invoice.chargesCents) {
        findings.add(
          HandoffFinding(HandoffFindingKind.overpaid, invoice.number),
        );
      }
    }
  }

  for (final entry in matches.entries) {
    if (!byId.containsKey(entry.key) || entry.value.invoiceId != entry.key) {
      findings.add(HandoffFinding(HandoffFindingKind.orphanMatch, entry.key));
    }
  }

  final documents = accountantCsvDocuments(csv);
  if (documents != included) {
    findings.add(HandoffFinding(
        HandoffFindingKind.rowCountMismatch, '$documents != $included'));
  }
  final bytes = utf8.encode(csv);
  return AccountantHandoff._(
    generatedAt: generatedAt,
    included: included,
    excluded: excluded,
    totals: totals,
    payments: payments,
    findings: findings,
    csvSha256: sha256.convert(bytes).toString(),
    csvBytes: bytes.length,
    csvRows: accountantCsvRowsOf(csv).length,
    columns: accountantCsvHeaderOf(csv),
  );
}

/// #2365 — [accountantSourceDigest] of the documents in [kept] only: an
/// export's matches are its one source's, so another year's never count on
/// either side of the recheck.
String accountantScopeDigest(
  Iterable<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
  Set<String> kept,
) => accountantSourceDigest(
  [
    for (final i in invoices)
      if (kept.contains(i.id)) i,
  ],
  {
    for (final e in matches.entries)
      if (kept.contains(e.key)) e.key: e.value,
  },
);

/// #1640 — a fingerprint of what the export was built from: each
/// document's identity, amounts, currency, lifecycle and settlement, and
/// each payment match's amount, status and date, independent of order.
/// Read again just before saving; a different fingerprint means the
/// source changed while the owner was reviewing, and nothing is saved.
@visibleForTesting
String accountantSourceDigest(
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
) {
  final rows = [
    for (final i in invoices)
      [
        'i',
        i.id,
        i.number,
        i.currency,
        i.kind.name,
        i.totalCents,
        i.chargesCents,
        i.vatCents,
        i.voidedAt?.toUtc().toIso8601String() ?? '',
        i.settledByInvoiceId ?? '',
      ].join('|'),
    for (final e in matches.entries)
      [
        'm',
        e.key,
        e.value.invoiceId,
        e.value.paidCents,
        e.value.status,
        e.value.matchedAt.toUtc().toIso8601String(),
        e.value.writeoffAt?.toUtc().toIso8601String() ?? '', '${e.value.writeoffCents} ${e.value.keptCreditCents} ${[for (final r in e.value.refunds) '${r.paidAt.toUtc()} ${r.amountCents} ${r.way?.wire}']}${e.value.receipts == null ? '' : ' ${[for (final r in e.value.receipts!) '${r.invoiceId} ${r.day} ${r.cents} ${r.part} ${r.receivedOn}']}'}',
      ].join('|'),
  ]..sort();
  return sha256.convert(utf8.encode(rows.join('\n'))).toString();
}

/// #1640 — the file and its report as ONE archive, so they cannot be
/// separated on the way to the accountant: [csvName] and `report.json`,
/// whose `file.sha256` names the CSV's bytes exactly, and the texts [beside] them by file name.
Uint8List accountantHandoffArchive({
  required String csv,
  required String csvName,
  required AccountantHandoff report, Map<String, String> beside = const {},
}) {
  final archive = Archive();
  void add(String path, List<int> bytes) =>
      archive.addFile(ArchiveFile(path, bytes.length, bytes)..lastModTime = kZipEntryTime);
  add(csvName, utf8.encode(csv));
  add('report.json', utf8.encode(report.toPrettyJson()));
  beside.forEach((name, text) => add(name, utf8.encode(text)));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
