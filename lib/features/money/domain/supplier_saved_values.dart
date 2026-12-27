// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The values the terms and the contacts of a supplier are saved with, under the names of their columns, beside those of the
// supplier itself.
import '../../../core/failure/saved_as_seen.dart';
import '../../../core/parties/supplier_draft_values.dart';
import 'supplier_contact.dart';

export '../../../core/parties/supplier_draft_values.dart';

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
