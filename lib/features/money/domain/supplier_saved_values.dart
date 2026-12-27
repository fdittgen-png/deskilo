// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The values a supplier, its terms and its contacts are saved with, under the names of their columns, and when two of them are
// the same: as save_supplier_v2, save_supplier_terms_v2 and supplier_contact_save_v2 compare them.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import '../../../core/failure/saved_as_seen.dart';
import 'supplier_contact.dart';

/// The columns of a supplier, its terms and its contacts that a form saves.
abstract final class SupplierColumn {
  static const name = 'name';
  static const taxId = 'tax_id_entered';
  static const taxIdKind = 'tax_id_kind';
  static const street = 'street';
  static const postalCode = 'postal_code';
  static const city = 'city';
  static const country = 'country_code';
  static const subdivision = 'subdivision';
  static const contact = 'contact';
  static const number = 'supplier_number';
  static const orderCurrency = 'order_currency';
  static const termProfile = 'payment_term_profile_id';
  static const termDays = 'payment_term_days';
  static const leadDays = 'order_lead_days';
  static const role = 'role_id';
  static const email = 'email';
  static const phone = 'phone';
  static const note = 'note';
  static const preferred = 'preferred';
}

/// A tax number counts with its kind and a country with its region: one without the other names something nobody meant.
const ValueGroups supplierValueGroups = {
  SupplierColumn.taxIdKind: SupplierColumn.taxId,
  SupplierColumn.subdivision: SupplierColumn.country,
};

/// The values [draft] is saved with.
Map<String, Object?> supplierSavedValues(SupplierDraft draft) => {
  SupplierColumn.name: draft.name,
  SupplierColumn.taxId: draft.taxId,
  SupplierColumn.taxIdKind: draft.taxIdKind.wire,
  SupplierColumn.street: draft.street,
  SupplierColumn.postalCode: draft.postalCode,
  SupplierColumn.city: draft.city,
  SupplierColumn.country: draft.countryCode,
  SupplierColumn.subdivision: draft.subdivision,
  SupplierColumn.contact: draft.contact,
  SupplierColumn.number: draft.number,
};

/// What [draft] changes of the supplier its form showed; everything it holds for a new one. An emptied number is no change: the
/// supplier keeps the one it has.
SeenChanges supplierChanges(SupplierDraft draft) {
  final now = supplierSavedValues(draft);
  final seen = draft.seen;
  if (draft.id == null || seen == null) return SeenChanges(seen: const {}, changed: now);
  if (draft.number.trim().isEmpty) now.remove(SupplierColumn.number);
  return SeenChanges.between(seen, now, groups: supplierValueGroups);
}

/// The values [terms] are saved with.
Map<String, Object?> supplierTermValues(SupplierTerms terms) => {
  SupplierColumn.orderCurrency: terms.orderCurrency,
  SupplierColumn.termProfile: terms.paymentTermProfileId,
  SupplierColumn.termDays: terms.paymentTermDays,
  SupplierColumn.leadDays: terms.orderLeadDays,
};

/// The values [contact] is saved with.
Map<String, Object?> supplierContactValues(SupplierContactDraft contact) => {
  SupplierColumn.name: contact.name,
  SupplierColumn.role: contact.roleId,
  SupplierColumn.email: contact.email,
  SupplierColumn.phone: contact.phone,
  SupplierColumn.note: contact.note,
  SupplierColumn.preferred: contact.preferred,
};

/// What [contact] changes of the one its form showed; everything it holds for a new one, with the supplier it belongs to.
SeenChanges supplierContactChanges(SupplierContactDraft contact) {
  final now = supplierContactValues(contact);
  final seen = contact.seen;
  return contact.id == null || seen == null
      ? SeenChanges(seen: const {}, changed: {'supplier_id': contact.supplierId, ...now})
      : SeenChanges.between(seen, now);
}

/// [value] of [column] as the server compares it: a tax number without its spaces, a country and a currency in capitals.
Object? supplierValueCompared(String column, Object? value) => switch (value) {
  null || '' => null,
  final String text => switch (column) {
    SupplierColumn.taxId => text.toUpperCase().replaceAll(RegExp(r'[ .\-]'), ''),
    SupplierColumn.country || SupplierColumn.subdivision || SupplierColumn.orderCurrency => text.trim().toUpperCase(),
    _ => text.trim(),
  },
  _ => value,
};

/// [draft] with [values] in their columns, for a store kept in memory.
SupplierDraft supplierDraftWith(SupplierDraft draft, Map<String, Object?> values) {
  final all = {...supplierSavedValues(draft), ...values};
  String of(String column) => all[column] as String? ?? '';
  return SupplierDraft(
    id: draft.id,
    name: of(SupplierColumn.name),
    number: of(SupplierColumn.number),
    taxId: of(SupplierColumn.taxId),
    taxIdKind: supplierIdKindOf(all[SupplierColumn.taxIdKind]),
    street: of(SupplierColumn.street),
    postalCode: of(SupplierColumn.postalCode),
    city: of(SupplierColumn.city),
    countryCode: of(SupplierColumn.country),
    subdivision: of(SupplierColumn.subdivision),
    contact: of(SupplierColumn.contact),
  );
}

/// The kind of tax number stored as [wire].
SupplierIdKind supplierIdKindOf(Object? wire) => SupplierIdKind.values.firstWhere((k) => k.wire == wire, orElse: () => SupplierIdKind.vat);

/// The terms [values] say.
SupplierTerms supplierTermsWith(Map<String, Object?> values) => SupplierTerms(
  orderCurrency: values[SupplierColumn.orderCurrency] as String?,
  paymentTermDays: values[SupplierColumn.termDays] as int?,
  orderLeadDays: values[SupplierColumn.leadDays] as int?,
  paymentTermProfileId: values[SupplierColumn.termProfile] as String?,
);

/// [draft] with [values] in their columns, for a store kept in memory.
SupplierContactDraft supplierContactWith(SupplierContactDraft draft, Map<String, Object?> values) {
  final all = {...supplierContactValues(draft), ...values};
  String of(String column) => all[column] as String? ?? '';
  return SupplierContactDraft(
    id: draft.id,
    supplierId: draft.supplierId,
    name: of(SupplierColumn.name),
    roleId: of(SupplierColumn.role),
    email: of(SupplierColumn.email),
    phone: of(SupplierColumn.phone),
    note: of(SupplierColumn.note),
    preferred: all[SupplierColumn.preferred] == true,
  );
}

/// What a form shows of [contact], as it is saved.
SupplierContactDraft supplierContactDraftOf(SupplierContact contact) => SupplierContactDraft(
  id: contact.id,
  supplierId: contact.supplierId,
  name: contact.name,
  roleId: contact.roleId,
  email: contact.email,
  phone: contact.phone,
  note: contact.note,
  preferred: contact.preferred,
);
