// SPDX-License-Identifier: AGPL-3.0-or-later
import 'member.dart';

/// The Users sheet's columns on how a customer is billed, in the order of [memberBillingCells].
const memberBillingColumns = [
  'default_payment_method', 'one_time', 'customer_capacity', 'einvoice_endpoint_id', 'einvoice_endpoint_scheme',
  'vies_vat_id', 'vies_status', 'vies_consultation', 'vies_checked_at', 'vies_detail',
];

/// How [m] is billed and what the last check of its VAT number said, each as its stored word; a fact that is not stated
/// leaves its cell empty. [checkedAt] is the moment of that check as the sheets write one. Nothing reads these cells back: a check result comes from the check alone.
List<Object?> memberBillingCells(Member m, {required DateTime? checkedAt}) {
  String? stated(String? v) => v == null || v.isEmpty ? null : v;
  final check = m.vatCheck;
  return [
    stated(m.defaultPaymentMethod), m.oneTime, stated(m.customerCapacity),
    stated(m.einvoiceEndpointId), stated(m.einvoiceEndpointScheme),
    stated(check?.vatId), check?.status, stated(check?.consultation), checkedAt, stated(check?.detail),
  ];
}
