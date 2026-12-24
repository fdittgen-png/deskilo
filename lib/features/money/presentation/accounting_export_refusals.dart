// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why an accounting file cannot be made, in plain words, and where the person
// puts it right: said beside the format before it is chosen, and with the
// refusal after. Every export takes its way out from here.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show PostingParty;
import 'package:flutter/material.dart';

import '../../../app/page_opening.dart';
import '../../../core/failure/problem_report.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/trace/refusal_action.dart';
import '../../../l10n/app_localizations.dart';
import '../application/generic_journal_export.dart';
import '../domain/accounting_export_formats.dart';
import '../domain/accounting_format.dart';
import '../domain/archive_bundle.dart';
import '../domain/book_chart.dart';
import '../domain/fr_ereporting_capacity.dart';
import 'books/book_chart_words.dart';

/// The steps of the books page, in their order.
enum BookStep { keeper, accounts, export }

/// The address of the books page opened at [step].
String booksStepPath(BookStep step) => '${Routes.bookChart}?step=${step.name}';

/// Where the person puts right what stopped an export: a page of the app, or
/// the questions the export itself asked.
enum ExportFix {
  /// The function that keeps the books, while it is switched off.
  bookFeature,

  /// Who keeps the books.
  bookKeeper,

  /// The account of each kind of entry.
  bookAccounts,

  /// The name, the address and the numbers of the business.
  legalIdentity,

  /// The bank account payments go to.
  paymentMethods,

  /// The suppliers, their numbers and addresses.
  suppliers,

  /// The purchases, with the exchange rate of each.
  purchases,

  /// The customers, with their capacity, country and VAT number.
  customers,

  /// The function that keeps the log of the exports.
  exportLog,

  /// The export's own questions, asked again.
  again;

  /// The step of the books page this is; null for every other place.
  BookStep? get step => switch (this) {
    bookKeeper => BookStep.keeper,
    bookAccounts => BookStep.accounts,
    _ => null,
  };

  /// The address of the page; null for [again], which opens none.
  String? get route => switch (this) {
    bookFeature => booksSwitchPage,
    bookKeeper || bookAccounts => booksStepPath(step!),
    legalIdentity => Routes.legalIdentity,
    paymentMethods => Routes.paymentMethods,
    suppliers => Routes.moneySuppliers,
    purchases => Routes.moneyPurchases,
    customers => Routes.moneyCustomers,
    exportLog => exportLogSwitchPage,
    again => null,
  };

  /// The words of the button that leads there.
  String label(AppLocalizations l10n) => switch (this) {
    bookFeature || exportLog => l10n.closedPageSwitchOn,
    bookKeeper => l10n.booksFixKeeper,
    bookAccounts => l10n.booksFixAccounts,
    legalIdentity => l10n.invoiceEInvoiceGapsOpenIdentity,
    paymentMethods => l10n.exportFixPaymentMethods,
    suppliers => l10n.exportFixSuppliers,
    purchases => l10n.exportFixPurchases,
    customers => l10n.exportFixCustomers,
    again => l10n.exportFixAgain,
  };
}

/// Why a format cannot be made, and where that is put right when it can be.
typedef FormatRefusal = ({String why, ExportFix? fix});

/// [fix] where the person of [context] may open its page, else null. While the
/// books are switched off, the switch stands in for the page that is closed.
ExportFix? openExportFix(BuildContext context, ExportFix fix) {
  final asked = fix == ExportFix.bookKeeper && booksSwitchedOff(context) ? ExportFix.bookFeature : fix;
  final route = asked.route;
  return route != null && pageOpens(context, route) ? asked : null;
}

/// The button a refusal of an export carries for [fix]: it opens the page, or
/// runs [again]; null when there is nothing the person can open.
RefusalAction? exportWayOut(BuildContext context, ExportFix? fix, {VoidCallback? again}) {
  if (fix == null) return null;
  if (fix == ExportFix.again) {
    return again == null ? null : RefusalAction.run(fix.label(context.l10n), again);
  }
  final open = openExportFix(context, fix);
  return open == null ? null : RefusalAction.open(open.label(context.l10n), open.route!);
}

/// Why an export was refused, as its notice says it: [why], and after it the
/// reason that no button follows. Either the page of [fix] is closed to this
/// person, or nothing entered in the app would change it ([forMakers]) and it
/// is reported. A refusal whose own words leave nothing open stands alone.
String exportRefusalText(BuildContext context, String why, {required ExportFix? fix, required bool forMakers}) {
  final l10n = context.l10n;
  return switch (fix) {
    null when forMakers => '$why ${l10n.exportFixNone(ProblemReport.issuesUrl, ProblemReport.contact)}',
    null || ExportFix.again => why,
    _ => openExportFix(context, fix) == null ? '$why ${l10n.exportFixClosed}' : why,
  };
}

/// Whether what stopped [journal] is for the makers of the app to put right:
/// books that contradict themselves, or a rate or a code its own tables miss.
bool journalForMakers(GenericJournal? journal) => switch (journal) {
  JournalBlocked(:final roles, :final documents) => roles.isEmpty && documents.isNotEmpty,
  JournalWithoutIssuer() || JournalTaxCodesMissing() || JournalContractBroken() => true,
  JournalOpeningRefused(:final cause) => journalForMakers(cause),
  JournalSafTRefused(:final gaps, :final standardsAsked) => gaps.any(
    (g) => switch (g.kind) {
      SafTGapKind.standardTaxCode || SafTGapKind.taxRate => true,
      SafTGapKind.standardAccount => !standardsAsked,
      _ => false,
    },
  ),
  JournalSageRefused(:final blockers) => blockers.any((b) => b.block == SageBlock.taxCode),
  JournalInterchangeRefused(:final problems) => problems.any(
    (p) => switch (p.block) {
      InterchangeBlock.missingRevision ||
      InterchangeBlock.unbalancedEntry ||
      InterchangeBlock.unknownDocument => true,
      _ => false,
    },
  ),
  _ => false,
};

/// Whether one of the DATEV [problems] is for the makers of the app: a tax key
/// its table misses, or books that [journalForMakers] says are.
bool datevForMakers(List<DatevProblem> problems, GenericJournal? posted) => problems.any(
  (p) => switch (p) {
    DatevTaxKeyMissing() => true,
    DatevBooksBlocked() => journalForMakers(posted),
    _ => false,
  },
);

/// The first place of [fixes]: a refusal that names several things leads to
/// the first one that can be put right.
ExportFix? _first(Iterable<ExportFix?> fixes) => fixes.nonNulls.firstOrNull;

/// Where what stopped [journal] is put right; null when nothing entered in the
/// app would change it. [parties] are those of its documents: a supplier is
/// told from a member there. [asked] says the export asked its own questions.
ExportFix? exportFixOf(
  GenericJournal? journal, {
  Map<String, PostingParty> parties = const {},
  bool asked = false,
}) => switch (journal) {
  JournalNeedsLocalBook() => ExportFix.bookKeeper,
  JournalBlocked(:final roles) => roles.isEmpty ? null : ExportFix.bookAccounts,
  JournalNothingPosted() => ExportFix.bookAccounts,
  JournalNeedsRates() => ExportFix.purchases,
  JournalOpeningRefused(:final cause) => cause == null ? ExportFix.bookAccounts : exportFixOf(cause),
  JournalRefused(:final blockers) => _fecFix(blockers, parties),
  JournalSafTRefused(:final gaps, :final standardsAsked) => _first([
    for (final g in gaps) _safTFix(g, parties, standardsAsked: standardsAsked),
  ]),
  JournalSageRefused(:final blockers) => _first([for (final b in blockers) _sageFix(b, parties, asked: asked)]),
  JournalInterchangeRefused(:final problems) => _first([
    for (final p in problems)
      switch (p.block) {
        InterchangeBlock.missingIssuer => ExportFix.bookKeeper,
        InterchangeBlock.unconvertedCurrency => ExportFix.purchases,
        InterchangeBlock.unusableAccount => ExportFix.bookAccounts,
        InterchangeBlock.missingRevision ||
        InterchangeBlock.unbalancedEntry ||
        InterchangeBlock.unknownDocument ||
        InterchangeBlock.sourceTooLong => null,
      },
  ]),
  _ => null,
};

/// The suppliers, when [subject] names one of [parties] by name or number. A
/// member's number is given by the app, so a member leads nowhere.
ExportFix? _supplierFix(String subject, Map<String, PostingParty> parties) {
  final named = parties.values.where(
    (p) => {p.name, p.number, '${p.name} (${p.number})', '${p.number} Address'}.contains(subject),
  );
  return named.isNotEmpty && named.every((p) => p.isSupplier) ? ExportFix.suppliers : null;
}

/// Where the reason the FEC refusal states is put right: it states one kind of
/// blocker at a time, the currency first, which nothing changes.
ExportFix? _fecFix(List<FecBlocker> blockers, Map<String, PostingParty> parties) {
  bool has(FecBlock block) => blockers.any((b) => b.block == block);
  if (has(FecBlock.currency)) return null;
  if (!has(FecBlock.partyCode)) return ExportFix.purchases;
  return _first([
    for (final b in blockers)
      if (b.block == FecBlock.partyCode) _supplierFix(b.subject, parties),
  ]);
}

/// Where the Sage 50 [blocker] is put right.
ExportFix? _sageFix(SageBlocker blocker, Map<String, PostingParty> parties, {required bool asked}) =>
    switch (blocker.block) {
      SageBlock.accountReference => _supplierFix(blocker.subject, parties),
      // A document's own reference keeps its length; a nominal code is chosen.
      SageBlock.fieldTooLong when blocker.subject.endsWith('(> $sageReferenceLength)') => null,
      SageBlock.fieldTooLong => asked ? ExportFix.again : ExportFix.bookAccounts,
      SageBlock.deferredTax || SageBlock.currency || SageBlock.taxCode => null,
    };

/// Where the SAF-T [gap] is put right; [standardsAsked] says the person
/// confirms the standard accounts in the export itself.
ExportFix? _safTFix(SafTGap gap, Map<String, PostingParty> parties, {required bool standardsAsked}) =>
    switch (gap.kind) {
      SafTGapKind.company => switch (gap.subject) {
        'TaxRegistration' ||
        'RegistrationNumber' ||
        'Name' ||
        'Address' ||
        'BuildingNumber' => ExportFix.legalIdentity,
        'BankAccount' => ExportFix.paymentMethods,
        'TaxAccountingBasis' ||
        'TaxEntity' ||
        'TaxRegistrationNumber' ||
        'Kleinunternehmer_AT' => ExportFix.again,
        // The country is fixed once documents are issued.
        _ => null,
      },
      SafTGapKind.contact => ExportFix.again,
      SafTGapKind.standardAccount => standardsAsked ? ExportFix.again : null,
      SafTGapKind.party => _supplierFix(gap.subject, parties),
      SafTGapKind.tooLong => switch (gap.subject.split(': ').first) {
        'RegistrationNumber' => ExportFix.legalIdentity,
        'FirstName' || 'LastName' || 'Telephone' => ExportFix.again,
        _ => null,
      },
      SafTGapKind.polishFact || SafTGapKind.standardTaxCode || SafTGapKind.taxRate => null,
    };

/// Where the first of the DATEV [problems] that can be put right is; [posted]
/// is the read of the books that stopped the purchases.
ExportFix? datevFixOf(List<DatevProblem> problems, GenericJournal? posted) => _first([
  for (final p in problems)
    switch (p) {
      DatevConsultantNumber() ||
      DatevClientNumber() ||
      DatevSachkontenlaenge() ||
      DatevAccountLength() ||
      DatevAutomaticClash() => ExportFix.again,
      // KOST1 is the cost centre typed for the export; Belegfeld 1 the document's number.
      DatevReferenceTooLong(:final field) => field == 'KOST1' ? ExportFix.again : null,
      DatevSupplierNumber() || DatevCreditorClash() => ExportFix.suppliers,
      DatevFiscalYearStarts() => ExportFix.bookKeeper,
      DatevBooksBlocked() => exportFixOf(posted),
      _ => null,
    },
]);

/// Where what kept the [unresolved] documents out of the France e-reporting is
/// recorded: the customer, before the invoice is issued anew.
ExportFix? eReportingFixOf(List<FrUnresolved> unresolved) => _first([
  for (final u in unresolved)
    switch (u.reasons.firstOrNull) {
      FrUnresolvedReason.noFrozenCapacity ||
      FrUnresolvedReason.capacityUnknown ||
      FrUnresolvedReason.buyerCountryMissing ||
      FrUnresolvedReason.buyerVatIdMissing => ExportFix.customers,
      _ => null,
    },
]);

/// The kind of entry [wire] in words; one this build has no words for as sent.
String _kind(AppLocalizations l10n, String wire) => switch (BookRole.values.where((r) => r.wire == wire).firstOrNull) {
  final role? => bookRoleLabel(l10n, role),
  null => wire,
};

/// The refusal of [journal] where the books themselves stop every posted
/// file; null for a journal that can be written.
FormatRefusal? journalRefusalOf(BuildContext context, GenericJournal? journal) {
  final l10n = context.l10n;
  final day = MaterialLocalizations.of(context).formatMediumDate;
  final why = switch (journal) {
    JournalNeedsLocalBook() => l10n.journalNeedsLocalBook,
    JournalBlocked(:final roles, :final documents) => [
      if (roles.isNotEmpty) l10n.journalBlocked(roles.map((r) => _kind(l10n, r)).join(', ')),
      if (documents.isNotEmpty) l10n.journalBlockedDocuments(documents.join(', ')),
    ].join(' '),
    JournalWithoutIssuer(:final count, :final first) => l10n.journalWithoutIssuer(count, first),
    JournalNothingPosted(:final count) => l10n.journalNothingPosted(count),
    JournalUnreadable(:final count) => l10n.journalUnreadableEntries(count),
    JournalNeedsRates(:final documents) => l10n.journalNeedsRates(documents.join(', ')),
    JournalOpeningRefused(:final period, :final subjects) => l10n.journalOpeningRefused(
      day(period.from), day(period.to), subjects.map((s) => _kind(l10n, s)).join(', ')),
    _ => null,
  };
  return why == null ? null : (why: why, fix: exportFixOf(journal));
}

/// [refusal] for each of [formats] written from the postings in [country];
/// the formats rebuilt from documents need no book and stay open. [opens]
/// answers the page the person may open for a fix, or null.
Map<String, FormatRefusal> formatRefusals(
  List<AccountingFormat> formats,
  FormatRefusal? refusal, {
  required String country,
  required bool hasLocalBook,
  required ExportFix? Function(ExportFix fix) opens,
}) => {
  if (refusal != null)
    for (final f in formats)
      if (sourcesOf(f.id) case final need
          when need.posting == ExportPosting.only ||
              (need.posting == ExportPosting.whenLocalBook &&
                  hasLocalBook &&
                  (!need.archive || archiveCarriesFec(country))))
        f.id: (why: refusal.why, fix: refusal.fix == null ? null : opens(refusal.fix!)),
};
