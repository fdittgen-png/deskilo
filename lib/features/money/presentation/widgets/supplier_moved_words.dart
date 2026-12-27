// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the note about a value of a supplier, its terms or a contact that somebody else changed: the same in the three
// forms.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/widgets.dart';

import '../../../../core/failure/moved_value.dart';
import '../../../../core/i18n/country_names.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/moved_value_words.dart';
import '../../../../core/ui/moved_values.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/supplier_saved_values.dart';

/// The words for [value] of a form that showed [seen]. [names] says what the ids of a role or of payment terms are called.
MovedValueWords supplierMovedWords(
  BuildContext context,
  MovedValue value, {
  required Map<String, Object?> seen,
  Map<String, String> names = const {},
}) {
  final l10n = context.l10n;
  return itemMovedValueWords(
    l10n,
    appFormatOf(context),
    value,
    labels: (
      field: _field(l10n, value.column),
      seen: _said(l10n, value.column, seen[value.column], seen, names),
      now: _said(l10n, value.column, value.now, value.also, names),
    ),
  );
}

/// The label the field of [column] has; a column only a newer server knows is named as it is.
String _field(AppLocalizations l10n, String column) => switch (column) {
  SupplierColumn.taxId => l10n.billingCustomerVatId,
  SupplierColumn.street => l10n.billingCustomerStreet,
  SupplierColumn.postalCode => l10n.personalInfoPostalCode,
  SupplierColumn.city => l10n.billingCustomerCity,
  SupplierColumn.country => l10n.workspaceCountryLabel,
  SupplierColumn.contact => l10n.suppliersFieldContact,
  SupplierColumn.number => l10n.suppliersFieldNumber,
  SupplierColumn.orderCurrency => l10n.supplierTermsCurrency,
  SupplierColumn.termProfile => l10n.paymentTermProfileField,
  SupplierColumn.termDays => l10n.supplierTermsPaymentDays,
  SupplierColumn.leadDays => l10n.supplierTermsLeadDays,
  SupplierColumn.role => l10n.supplierContactRole,
  SupplierColumn.email => l10n.supplierContactEmail,
  SupplierColumn.phone => l10n.billingCustomerPhone,
  SupplierColumn.note => l10n.supplierContactNote,
  SupplierColumn.preferred => l10n.supplierContactPreferred,
  _ => column,
};

/// What [stored] says where that is a code, an id, or a value that counts with another one of [row]; null where it says it itself.
String? _said(AppLocalizations l10n, String column, Object? stored, Map<String, Object?> row, Map<String, String> names) => switch (column) {
  SupplierColumn.taxId when supplierIdKindOf(row[SupplierColumn.taxIdKind]) == SupplierIdKind.vatGroup => [
    if ('${stored ?? ''}'.isNotEmpty) '$stored',
    l10n.suppliersFieldGroup,
  ].join(' · '),
  SupplierColumn.country when '${stored ?? ''}'.isNotEmpty => [
    localizedCountryName(l10n, '$stored'),
    if (row[SupplierColumn.subdivision] case final String region when region.isNotEmpty) region,
  ].join(' · '),
  SupplierColumn.role || SupplierColumn.termProfile => names[stored],
  _ => null,
};
