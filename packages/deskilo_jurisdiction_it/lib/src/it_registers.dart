// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Italian files beside the return behind the registers contract: the takings of the till (corrispettivi) by day and rate.
// The register of issued invoices (art. 23) stays without them.
import 'dart:convert';

import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_jurisdiction_standards/deskilo_jurisdiction_standards.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show minorToText;

import 'sdi_natura.dart';

/// Bumped in the same commit as any change of what a file WRITES.
const String itRegistersImplementationVersion = '1';

/// The columns of the takings, in the words of the register beside it.
const _header = [
  'data',
  'primo_numero',
  'ultimo_numero',
  'imponibile',
  'aliquota',
  'imposta',
  'natura',
  'totale',
  'valuta',
  'numero_rettificato',
];

/// The takings of [documents] as a CSV: one line for each run of receipts, or correction, and rate, `;`-separated, the tax as
/// the receipts froze it. A 0 % line names its Natura, as a sale in Italy.
String corrispettiviCsv(Iterable<RegisterDocument> documents) {
  final rows = [_header.join(';')];
  for (final d in documents) {
    final receipts = d.receipts!;
    final parts = [
      for (final t in d.vatTotals) (percent: t.percent, category: t.category, nature: t.nature, net: t.netCents, vat: t.vatCents),
    ];
    for (final t in sdiVatTotals(parts, buyerCountry: 'IT')) {
      rows.add(
        [
          ymd(d.issuedAt, separator: '-'),
          csvCell(d.number, quoteEmpty: true),
          csvCell(receipts.last, quoteEmpty: true),
          minorToText(t.net, d.currency),
          t.percent.toStringAsFixed(2),
          minorToText(t.vat, d.currency),
          t.natura ?? '',
          minorToText(t.net + t.vat, d.currency),
          d.currency,
          csvCell(receipts.corrects, quoteEmpty: true),
        ].join(';'),
      );
    }
  }
  return '${rows.join('\r\n')}\r\n';
}

/// The Italian files beside the return.
class ItRegisters extends RegisterContribution {
  const ItRegisters();

  @override
  CapabilityDescriptor get descriptor => const CapabilityDescriptor(
    moduleId: 'it.registers',
    implementationVersion: itRegistersImplementationVersion,
    contractVersion: registersContractVersion,
    formatVersion: 'corrispettivi-csv',
    capabilityId: 'registers.IT',
  );

  @override
  Set<String> get kinds => const {'itCorrispettivi'};

  @override
  bool takesReceipts(String kind) => kind == 'itCorrispettivi';

  @override
  GeneratedArtifact? generate(String kind, RegisterContext context) {
    if (kind != 'itCorrispettivi') return null;
    final takings = [
      for (final d in context.documents)
        if (d.receipts != null && !d.periodDay.isBefore(context.from) && d.periodDay.isBefore(context.to)) d,
    ];
    if (takings.isEmpty) return null;
    return GeneratedArtifact(
      bytes: utf8.encode(corrispettiviCsv(takings)),
      mediaType: 'text/csv',
      fileName: 'corrispettivi-${ymd(context.from, separator: '-')}.csv',
      provenance: descriptor.toProvenance(),
    );
  }
}
