// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/domain/tax_reporting_repository.dart';
import 'package:deskilo/features/money/domain/vat_period_lock.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show bookPeriodIsOver;
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';

import '../book_period_repository.dart' show demoPeriodNotOver;
import '../book_profile_repository.dart' show demoDayOf, demoTaxReference;
import '../demo_money.dart';
import '../demo_workspace_domain.dart';
import 'demo_book_matches.dart';
import 'demo_invoice_standing.dart' show demoPaidAnswer;
import 'demo_payment_apply.dart' show demoSettledCents;
import 'standalone/demo_deposit_rate_pairs.dart';

/// #2591 — the demo's VAT rates and returns, answered from one space's
/// in-memory money store ([DemoMoney]); every other port of that
/// space reads and writes the same store.
class DemoTaxReporting implements TaxReportingRepository {
  DemoTaxReporting(this._m);

  final DemoMoney _m;

  @override
  Future<List<VatDeclaration>> fetchVatDeclarations(String workspaceId) async =>
      List.of(_m.vatDeclarations);

  /// The return of [start]..[end], filed periods locked (`vat_return_lines`).
  List<VatReturnAmount> _vatReturn(DateTime start, DateTime end) {
    final books = demoBooksOf(_m);
    return vatReturnAmountsOf(
      [
        ...vatTaxPointLedger(
          books.invoices,
          matches: books.matches,
          instalments: books.instalments,
          basis: _m.vatReturnBasis,
          reference: demoTaxReference(),
          dayOf: demoDayOf,
        ),
        ...?_m.till()?.taxPoints,
      ],
      start: start,
      end: end,
      locks: vatPeriodLocksOf(_m.vatDeclarations),
      declared: _m.vatDeclared,
      input: _m.inputVat(),
    );
  }

  /// Prepares the period like `save_vat_declaration` (0402/0406) with
  /// the Dart engine the SQL is the twin of.
  @override
  Future<String> saveVatDeclaration({
    required String workspaceId,
    required DateTime periodStart,
    required DateTime periodEnd,
  }) async {
    _m.functions?.require(WorkspaceFeature.vatDeclarations, workspaceId, ownerOnly: true);
    final existing = _m.vatDeclarations.indexWhere(
      (d) => d.periodStart == periodStart && d.periodEnd == periodEnd,
    );
    if (existing != -1 && _m.vatDeclarations[existing].isFiled) {
      throw StateError('declaration already filed for this period');
    }
    if (vatPeriodLocksOf(
      _m.vatDeclarations,
    ).any((l) => !l.start.isAfter(periodEnd) && !l.end.isBefore(periodStart))) {
      throw StateError('this period overlaps a filed return');
    }
    final amounts = _vatReturn(periodStart, periodEnd);
    final lines = vatReturnLinesOf(amounts, declarations: _m.vatDeclarations);
    final documents = vatDocumentsOf(amounts);
    final totals = vatReturnTotalsOf(lines);
    final declaration = VatDeclaration(
      id: existing != -1
          ? _m.vatDeclarations[existing].id
          : 'decl-${_m.vatDeclarations.length + 1}',
      workspaceId: workspaceId,
      periodStart: periodStart,
      periodEnd: periodEnd,
      status: 'prepared',
      lines: lines,
      totalNetCents: totals.netCents,
      totalVatCents: totals.vatCents,
      // The currency the space's invoices are in (a UK space bills in pounds).
      currency: _m.invoices.firstOrNull?.currency ?? 'EUR',
      invoiceCount: documents.length,
      createdAt: existing != -1
          ? _m.vatDeclarations[existing].createdAt
          : _m.clock(),
    );
    if (existing != -1) {
      _m.vatDeclarations[existing] = declaration;
    } else {
      _m.vatDeclarations.add(declaration);
    }
    return declaration.id;
  }

  /// #2470 — the lines the period would be prepared with RIGHT NOW, without
  /// saving them: the Demo's HMRC compares them with the prepared return to
  /// refuse a submission whose figures changed after the preparation.
  List<VatDeclarationLine> preparedLinesNow(DateTime start, DateTime end) =>
      vatReturnLinesOf(_vatReturn(start, end), declarations: _m.vatDeclarations);

  /// #2470 — files the prepared return as the Demo's simulated HMRC did: the
  /// channel `hmrc_mtd` and a receipt that says it is simulated. Not part of
  /// the repository port: only the Demo's HMRC adapter calls it, after its
  /// own checks.
  void fileAsHmrcDemo(String declarationId, String receipt, {required DateTime at}) {
    final index = _m.vatDeclarations.indexWhere((d) => d.id == declarationId);
    if (index == -1) throw StateError('unknown declaration');
    final d = _m.vatDeclarations[index];
    if (d.isFiled) throw StateError('declaration already filed');
    if (!d.isPrepared) throw StateError('prepare the return before filing it');
    _m.vatDeclared.addAll(vatDeclaredBy(_vatReturn(d.periodStart, d.periodEnd)));
    _m.vatDeclarations[index] = VatDeclaration(
      id: d.id,
      workspaceId: d.workspaceId,
      periodStart: d.periodStart,
      periodEnd: d.periodEnd,
      status: 'filed',
      lines: d.lines,
      totalNetCents: d.totalNetCents,
      totalVatCents: d.totalVatCents,
      currency: d.currency,
      invoiceCount: d.invoiceCount,
      createdAt: d.createdAt,
      submittedAt: at,
      submittedChannel: 'hmrc_mtd',
      submittedReceipt: receipt,
      number: demoDrawNumber(_m, 'vat_declaration'), // #4859 the space's one series
    );
  }

  @override
  Future<void> markVatDeclarationSubmitted({
    required String declarationId,
    required String channel,
    required String receipt,
  }) async {
    final index = _m.vatDeclarations.indexWhere((d) => d.id == declarationId);
    if (index == -1) throw StateError('unknown declaration');
    final d = _m.vatDeclarations[index];
    if (d.isFiled) throw StateError('declaration already filed');
    if (channel != 'manual' && channel != 'export') {
      throw StateError('unknown channel');
    }
    if (receipt.trim().isEmpty) {
      throw StateError('the receipt reference is required');
    }
    if (!d.isPrepared) throw StateError('prepare the return before filing it');
    // filing closes the period where the business keeps periods, so it waits until the period is over
    if ((_m.functions?.isOn(WorkspaceFeature.accountingPeriods, d.workspaceId) ?? false) &&
        !bookPeriodIsOver(d.periodEnd, demoDayOf(_m.clock()))) {
      demoPeriodNotOver(d.periodEnd, ofReturn: true);
    }
    _m.vatDeclared.addAll(
      vatDeclaredBy(_vatReturn(d.periodStart, d.periodEnd)),
    );
    _m.vatDeclarations[index] = VatDeclaration(
      id: d.id,
      workspaceId: d.workspaceId,
      periodStart: d.periodStart,
      periodEnd: d.periodEnd,
      status: 'filed',
      lines: d.lines,
      totalNetCents: d.totalNetCents,
      totalVatCents: d.totalVatCents,
      currency: d.currency,
      invoiceCount: d.invoiceCount,
      createdAt: d.createdAt,
      submittedAt: _m.clock(),
      submittedChannel: channel,
      submittedReceipt: receipt.trim(),
      number: demoDrawNumber(_m, 'vat_declaration'), // #4859 the space's one series
    );
  }

  @override
  Future<List<VatRate>> fetchVatRates(String workspaceId) async =>
      (_m.vatRatesOfCreated[workspaceId] ?? _m.vatRates).where((r) => r.active).toList()
        ..sort((a, b) => b.percent.compareTo(a.percent));

  @override
  Future<void> setVatRates(String workspaceId, List<VatRate> rates) async {
    // the first rates of a business, and the end of every rate, go on whatever is off
    if (rates.isNotEmpty && (_m.vatRatesOfCreated[workspaceId] ?? _m.vatRates).isNotEmpty) {
      _m.functions?.require(WorkspaceFeature.vatManagement, workspaceId,
          oneOf: const [WorkspacePermission.manageBilling]);
    }
    // Mirror set_vat_rates' precondition rather than accepting a set the
    // server would reject. An EMPTY set is allowed: that is how VAT is
    // turned back off.
    if (rates.isNotEmpty &&
        rates.where((r) => r.active && r.isDefault).length != 1) {
      throw StateError('exactly one default rate is required');
    }
    final stored = [
      for (var i = 0; i < rates.length; i++)
        if (rates[i].id.isEmpty)
          VatRate(
            id: 'vat-${i + 1}',
            label: rates[i].label,
            percent: rates[i].percent,
            category: rates[i].category,
            isDefault: rates[i].isDefault,
            active: rates[i].active,
            groupKey: rates[i].groupKey,
            outsideBase: rates[i].outsideBase,
            exemptionReason: rates[i].exemptionReason,
            validFrom: rates[i].validFrom,
            validTo: rates[i].validTo,
            supersedesId: rates[i].supersedesId,
          )
        else
          rates[i],
    ];
    if (_m.vatRatesOfCreated.containsKey(workspaceId)) {
      _m.vatRatesOfCreated[workspaceId] = stored;
    } else {
      final paid = {
        for (final i in _m.invoices)
          if (_m.invoiceMatchesStore.containsKey(i.id)
              ? demoSettledCents(_m, i) >= i.totalCents
              : demoPaidAnswer(_m, i).completedAt != null)
            i.id,
      };
      _m.formerVatPercents.addAll(demoFormerPercents(_m.vatRates, stored, List.of(_m.formerVatPercents), paid));
      _m.vatRates = stored;
    }
  }
}
