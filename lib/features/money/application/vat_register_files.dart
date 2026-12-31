// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The registers and the annual summary a Spanish or an Italian space saves
// beside its returns, as files: the libro registro de facturas expedidas
// (AEAT XLSX), the SII message, the registro fatture emesse (CSV), the
// Modelo 390 / dichiarazione IVA annuale as a sheet. Each answers null when
// the period holds nothing to write; nothing here transmits.
import 'dart:convert' show utf8;
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';

import 'package:deskilo_xlsx/deskilo_xlsx.dart';

import '../../../core/jurisdiction/installed_registers.dart';
import '../domain/till_issued.dart';
import '../domain/vat_annual_summary.dart';
import '../domain/vat_filing_files.dart';
import '../domain/vat_register_it.dart';
import 'jurisdiction/register_context_builder.dart';

typedef VatRegisterFile = ({String fileName, Uint8List bytes});

/// The till of the space [workspaceId]: who reads its receipts of a period, and whether the space sells at one today.
typedef VatRegisterTill = ({String workspaceId, Future<TillIssued> Function(DateTime from, DateTime to) read, bool inUse});

/// Writes the registers of the space from what it issued. A file that takes the till is never written without it: it reads
/// the till itself where nobody hands it one, and a reading that fails ends in that failure.
class VatRegisterFiles {
  const VatRegisterFiles({
    required this.party,
    required this.invoices,
    required this.declarations,
    required this.reference,
    this.taxPoints,
    this.till,
    this.monthly = false,
  });

  /// The space that keeps the registers, or null before it is loaded.
  final VatFilingParty? party;

  /// Reads the issued documents and the returns when a file is asked for.
  final Future<List<Invoice>> Function() invoices;
  final Future<List<VatDeclaration>> Function() declarations;

  /// Reads what the return states of the issued documents, for the day of a deposit; null where the space has none to ask.
  final Future<List<VatTaxPointAmount>> Function()? taxPoints;

  /// The till of the space; null for a space that never had one.
  final VatRegisterTill? till;

  /// The workspace's tax reference, or null before its context is ready.
  final TaxReferenceSet? reference;

  /// Whether the space files monthly (a REDEME filer): the libro's period
  /// is then the month, else the quarter.
  final bool monthly;

  VatFilingParty get _party =>
      party ?? (throw StateError('no workspace loaded'));

  /// Whether [raw] is an activity code the space's country writes into its
  /// libro (empty is allowed); true where the country has no register.
  bool acceptsActivity(String raw) =>
      registersOf(_party.countryCode)?.acceptsActivity(raw) ?? true;

  /// Whether the receipts of a till stand in the register [kind] of the space's country.
  bool takesTill(String kind) => registersOf(_party.countryCode)?.takesReceipts(kind) ?? false;

  /// The receipts the register [kind] holds for the period `[start, end]` of a return; none for a register without a till.
  /// The libro is that of the year so far, and so is its till.
  Future<TillIssued> tillOf(String kind, {required DateTime start, required DateTime end}) async {
    final till = this.till;
    if (till == null || !takesTill(kind)) return const TillIssued();
    return till.read(kind == _esLibro ? DateTime(end.year) : start, end);
  }

  /// The libro of the year up to [end] (its last day included): Pre303
  /// reads the book of the year so far, never one quarter. [activity] is
  /// the AEAT's code, type and IAE heading of the lines. [sold] is the till as [tillOf] read it for the same days.
  Future<VatRegisterFile?> esLibro({
    required DateTime end,
    required String activity,
    TillIssued? sold,
  }) => _register(
    _esLibro,
    start: DateTime(end.year),
    end: end,
    activity: activity,
    sold: sold,
  );

  /// The SII message of the documents of `[start, end]`. Throws
  /// [VatFilingFileException] when the space's NIF is not one. [sold] is the till as [tillOf] read it for the same days.
  Future<VatRegisterFile?> esSii({
    required DateTime start,
    required DateTime end,
    TillIssued? sold,
  }) => _register('esSii', start: start, end: end, sold: sold);

  /// The takings of the till of `[start, end]` by day and rate. [sold] is the till as [tillOf] read it for the same days.
  Future<VatRegisterFile?> itCorrispettivi({
    required DateTime start,
    required DateTime end,
    TillIssued? sold,
  }) => _register('itCorrispettivi', start: start, end: end, sold: sold);

  /// The modelo 347 list of [year]: the customers above the line. Throws
  /// [VatFilingFileException] for a space in SII ([immediateSupply]).
  Future<VatRegisterFile?> es347({
    required int year,
    required bool immediateSupply,
  }) => _register(
    'es347',
    start: DateTime(year),
    end: DateTime(year, 12, 31),
    immediateSupply: immediateSupply,
  );

  /// One register of the space's country, written by its registers add-on from
  /// a neutral context; a refusal of the add-on is the filing file's own.
  Future<VatRegisterFile?> _register(
    String kind, {
    required DateTime start,
    required DateTime end,
    String activity = '',
    bool immediateSupply = false,
    TillIssued? sold,
  }) async {
    final data = reference;
    if (data == null) return null;
    final party = _party;
    final add = registersOf(party.countryCode);
    if (add == null || !add.kinds.contains(kind)) return null;
    final receipts = sold ?? await tillOf(kind, start: start, end: end);
    final issued = await invoices();
    final context = registerContextOf(
      issued,
      reference: data,
      party: party,
      from: start,
      to: _after(end),
      thresholdKey: add.thresholdKey(kind),
      activity: activity,
      monthly: monthly,
      immediateSupply: immediateSupply,
    ).withDocuments([
      ...registerDocumentsOf(issued, await taxPoints?.call() ?? const []),
      ...registerReceiptsOf(receipts),
    ]);
    try {
      final file = add.generate(kind, context);
      return file == null ? null : (fileName: file.fileName, bytes: file.bytes);
    } on RegisterRefusal catch (e, st) {
      Error.throwWithStackTrace(
        VatFilingFileException(switch (e.problem) {
          RegisterProblem.vatNumber => VatFilingFileProblem.vatNumber,
          RegisterProblem.unmappedAmount => VatFilingFileProblem.unmappedBox,
          RegisterProblem.exoneratedByImmediateSupply =>
            VatFilingFileProblem.exoneratedBySii,
          RegisterProblem.currency => VatFilingFileProblem.currency, // #4938
        }),
        st,
      );
    }
  }

  /// The registro fatture emesse of `[start, end]`.
  Future<VatRegisterFile?> itRegistro({
    required DateTime start,
    required DateTime end,
  }) async {
    final all = await invoices();
    final to = _after(end);
    if (registeredInvoices(all, from: start, to: to).isEmpty) return null;
    return (
      fileName: 'registro-fatture-emesse-${isoDay(start)}.csv',
      bytes: Uint8List.fromList(
        utf8.encode(registroFattureEmesseCsv(all, from: start, to: to)),
      ),
    );
  }

  /// The annual summary of [year] as a sheet, its columns named [header].
  Future<VatRegisterFile?> annualSummary({
    required int year,
    required List<String> header,
  }) async {
    final data = reference;
    if (data == null) return null;
    final party = _party;
    final returns = await declarations();
    final summary = vatAnnualSummary(
      party.countryCode,
      year,
      returns,
      reference: data,
    );
    if (summary == null) return null;
    return (
      fileName: 'vat-annual-summary-$year.xlsx',
      bytes: buildXlsx(
        vatAnnualSummarySheets(
          title: summary.title,
          boxes: summary.boxes,
          currency: summary.currency,
          header: header,
        ),
      ),
    );
  }
}

/// The register that is a book of the year so far, whatever period is asked for.
const _esLibro = 'esLibro';

/// The day after [end]: registers read `[from, to)`.
DateTime _after(DateTime end) => DateTime(end.year, end.month, end.day + 1);
