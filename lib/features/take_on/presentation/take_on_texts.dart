// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Courtesy;

import '../../../core/codes/dk_code.dart';
import '../../../core/country/postal_geography.dart';
import '../../../core/failure/app_failure.dart';
import '../../../core/parties/customer_capacity.dart';
import '../../../core/people/person_hit_text.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../l10n/app_localizations.dart';
import '../../profile/presentation/courtesy_words.dart';
import '../../stock/domain/stock_config.dart';
import '../../stock/domain/workspace_units.dart';
import '../../stock/presentation/measure_unit_text.dart';
import '../../stock/presentation/stock_config_text.dart';
import '../../workspace/presentation/member_customer_capacity.dart';
import '../domain/take_on_batch.dart';
import '../domain/take_on_failure.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_words.dart';
import '../domain/take_on_workbook.dart';

/// What the app calls [kind].
String takeOnKindText(AppLocalizations l10n, TakeOnKind kind) => switch (kind) {
  TakeOnKind.customers => l10n.fecAccountCustomers,
  TakeOnKind.suppliers => l10n.bookRoleSuppliers,
  TakeOnKind.items => l10n.takeOnKindItems,
  TakeOnKind.stock => l10n.takeOnKindStock,
};

/// The title of every column by its machine name.
Map<String, String> _titles(AppLocalizations l10n) => {
  'key': l10n.takeOnColumnKey,
  'company': l10n.exportColumnNameCompany,
  'courtesy': l10n.courtesyLabel,
  'first_name': l10n.personalInfoFirstName,
  'last_name': l10n.billingCustomerLastName,
  'vat_id': l10n.exportColumnNameVatId,
  'legal_id': l10n.exportColumnNameLegalId,
  'email': l10n.exportColumnNameEmail,
  'phone': l10n.billingCustomerPhone,
  'street': l10n.siteStreet,
  'postal_code': l10n.exportColumnNamePostalCode,
  'city': l10n.personalInfoCity,
  'subdivision': l10n.takeOnColumnSubdivision,
  'country_code': l10n.organisationOverviewCountry,
  'capacity': l10n.customerCapacityLabel,
  'name': l10n.exportColumnNameName,
  'number': l10n.suppliersFieldNumber,
  'contact': l10n.suppliersFieldContact,
  'unit': l10n.standaloneInvoiceLineUnit,
  'price': l10n.servicesPrice,
  'vat_rate': l10n.standaloneInvoiceLineRate,
  'barcode': l10n.stockItemFactBarcode,
  'home_place': l10n.stockRegistryHomePlace,
  'item': l10n.takeOnColumnKey,
  'place': l10n.masterListPlace,
  'quantity': l10n.standaloneInvoiceLineQuantity,
  'unit_cost': l10n.takeOnColumnUnitCost,
  'lot': l10n.stockLotTitle,
  TakeOnKind.refusedRow: l10n.takeOnColumnRow,
  TakeOnKind.refusedReason: l10n.takeOnColumnReason,
};

/// The words a file is read and written with: the one place that fills them. [locale] is the person's format, [units]
/// are the units of the business.
Future<TakeOnWords> takeOnWords(
  AppLocalizations l10n, {
  required String locale,
  required List<WorkspaceUnit> units,
}) async {
  // the names of the countries are read on demand: without them a file would keep every country as it was typed
  await PostalGeography.ensureLoaded();
  return TakeOnWords(
    locale: locale,
    titles: _titles(l10n),
    codes: {
      'country_code': PostalGeography.namesIn(l10n.localeName),
      'unit': {
        for (final unit in units)
          if (!unit.archived) unit.code: measureUnitName(l10n, unit),
      },
      'capacity': {
        for (final capacity in CustomerCapacity.values) capacity.name: customerCapacityName(l10n, capacity.name),
      },
      'courtesy': {
        for (final courtesy in Courtesy.values)
          if (courtesy != Courtesy.none) courtesy.name: courtesyWord(l10n, courtesy),
      },
    },
  );
}

/// The words of the files a person keeps of [kind], with [columns] from [takeOnWords].
TakeOnFileWords takeOnFileWords(AppLocalizations l10n, TakeOnKind kind, TakeOnWords columns) => TakeOnFileWords(
  columns: columns,
  sheet: takeOnKindText(l10n, kind),
  exampleItem: l10n.takeOnExampleItem,
  valuesGone: l10n.takeOnValuesGoneNote,
  newNumber: l10n.takeOnColumnNewNumber,
  remark: l10n.takeOnColumnRemark,
  wasThere: l10n.takeOnWasThere,
  alike: (remark) => switch (takeOnRemarkText(l10n, remark)) {
    (sure: final sure?, :final text) => l10n.dotPair(sure, text),
    (:final text, sure: _) => text,
  },
);

/// What is said of [remark]: how sure it is, null for a name alone, and who it is. While its name is not known, or not
/// [named] because the app is being filmed, the fact that agrees is said instead.
({String? sure, String text}) takeOnRemarkText(AppLocalizations l10n, TakeOnRemark remark, {bool named = true}) => (
  sure: personHitSureness(l10n, remark),
  text: named && remark.name.isNotEmpty ? personHitText(l10n, remark) : l10n.takeOnAlikeUnnamed(remark.reason),
);

/// Why a line or a file is refused, by the field and the reason and never by the words of the server. A refusal of the
/// writer a line met takes the sentence the app has for its code. A reason nobody knows is said to be unknown, with the
/// column it is about.
String takeOnReasonText(AppLocalizations l10n, TakeOnLineRefusal refusal) =>
    _fileText(l10n, refusal) ??
    _columnText(l10n, refusal) ??
    _writerText(l10n, refusal) ??
    switch (_titles(l10n)[refusal.field]) {
      final title? => l10n.takeOnReasonOtherColumn(title),
      null => l10n.takeOnReasonOtherLine,
    };

/// The sentence for a refusal of the whole file, or null when it is about a line.
String? _fileText(AppLocalizations l10n, TakeOnLineRefusal refusal) =>
    switch (TakeOnRefusal.of(refusal.field, refusal.reason)) {
      TakeOnRefusal.kindUnknown => l10n.takeOnFileKindUnknown,
      TakeOnRefusal.rowsMalformed => l10n.takeOnFileLinesMalformed,
      TakeOnRefusal.rowsEmpty => l10n.takeOnFileEmpty,
      TakeOnRefusal.rowsTooMany => l10n.takeOnFileTooMany,
      TakeOnRefusal.rowsUnknownColumns => l10n.takeOnFileUnknownColumns,
      TakeOnRefusal.rowsOtherFile => l10n.takeOnFileOther,
      TakeOnRefusal.fingerprintMalformed => l10n.takeOnFileFingerprint,
      TakeOnRefusal.fileNameMalformed => l10n.takeOnFileName,
      TakeOnRefusal.batchUnknown => l10n.takeOnFileUnknown,
      TakeOnRefusal.batchUndone => l10n.takeOnFileUndone,
      TakeOnRefusal.batchValuesGone => l10n.takeOnFileValuesGone,
      TakeOnRefusal.batchUnchecked => l10n.takeOnFileUnchecked,
      TakeOnRefusal.batchNothingWritten => l10n.takeOnFileNothingWritten,
      null => null,
    };

/// The sentence for what is wrong with a column of the line itself, or null when a writer refused it.
String? _columnText(AppLocalizations l10n, TakeOnLineRefusal refusal) {
  final title = _titles(l10n)[refusal.field];
  if (title == null || refusal.code != DkCode.dkg11) return null;
  return switch ((refusal.field, refusal.reason)) {
    (_, 'missing') => l10n.takeOnReasonMissing(title),
    (_, 'too_long') => l10n.takeOnReasonTooLong(title),
    ('number' || 'vat_id', 'taken') => l10n.takeOnReasonTaken(title),
    (_, 'repeated') when refusal.otherLine != null => l10n.takeOnReasonRepeated(title, '${refusal.otherLine}'),
    (final field, 'malformed') when TakeOnKind.numbers.contains(field) => l10n.takeOnReasonNotANumber(title),
    ('item', 'unknown') => l10n.takeOnReasonItemUnknown,
    ('place' || 'home_place', 'unknown') => l10n.takeOnReasonPlaceUnknown(title),
    ('place' || 'home_place', 'ambiguous') => l10n.takeOnReasonPlaceAmbiguous(title),
    ('vat_rate', 'unknown') => l10n.takeOnReasonRateUnknown,
    ('vat_rate', 'ambiguous') => l10n.takeOnReasonRateAmbiguous,
    ('place', 'opening_exists') => l10n.takeOnReasonOpeningExists,
    _ => null,
  };
}

/// The sentence the app has for a refusal of the writer the line met, or null when it has none.
String? _writerText(AppLocalizations l10n, TakeOnLineRefusal refusal) {
  final reason = StockRefusal.fromWire(refusal.reason ?? '');
  if (refusal.code == DkCode.dkg11) {
    // the code alone only says that something is not valid: without a reason this build knows it names nothing
    if (reason == StockRefusal.other || reason == StockRefusal.unknown) return null;
    return stockProblemText(l10n, StockConfigRefused(refusal.field ?? '', reason));
  }
  return knownRefusalText(l10n, Refusal(code: refusal.code));
}
