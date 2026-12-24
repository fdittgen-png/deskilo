// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4518 -- what a supplier gave once and a form reads: its preferred purchasing contact, the days its orders take, the currency they are
// placed in and the days its bills are due. What a purchase order does with them is `proposeOrder` (#4521); a read that fails leaves the
// draft as it was.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/time/clock.dart';
import '../../domain/payment_term_profile.dart';
import '../../domain/purchase_bill_due.dart';
import '../../domain/purchase_order_proposals.dart';
import '../../domain/supplier_contact.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import '../../providers/payment_term_profile_providers.dart';
import '../../providers/supplier_contact_providers.dart';

abstract final class SupplierOrderDefaults {
  /// Today on the business's calendar (not the device's).
  static DateTime today(WidgetRef ref) => ref.read(invoicingBusinessProvider).dayOf(ref.read(clockProvider).now());

  /// The day a bill from [supplierId] is due: [from] (the bill's date, or today) plus the days the supplier agreed, else after the
  /// business's default term; null where neither says one.
  static Future<DateTime?> dueOn(WidgetRef ref, String workspaceId, String supplierId, {DateTime? from}) async {
    final terms = await ref.read(supplierTermsProvider((workspaceId: workspaceId, supplierId: supplierId)).future);
    // #4522 -- the profiles count only where the business keeps them
    final profilesOn = ref.read(paymentTermProfilesOnProvider);
    final profiles = profilesOn ? await ref.read(paymentTermProfilesProvider(workspaceId).future) : const <PaymentTermProfile>[];
    return proposeBillDue(
      from ?? today(ref),
      supplierProfileId: profilesOn ? terms.paymentTermProfileId : null,
      supplierDays: terms.paymentTermDays,
      profiles: profiles,
    );
  }

  /// What [supplierId] gave once: its preferred purchasing contact, the days its orders take and the currency they are placed in.
  static Future<SupplierDefaults> read(WidgetRef ref, String workspaceId, String supplierId) async {
    final key = (workspaceId: workspaceId, supplierId: supplierId);
    // the order is saved with this address: it is the true one while the app is being filmed too
    final preferred = _preferred(await ref.read(supplierContactsAsSentProvider(key).future));
    final terms = await ref.read(supplierTermsProvider(key).future);
    return (email: preferred?.email, contactName: preferred?.name, leadDays: terms.orderLeadDays, orderCurrency: terms.orderCurrency);
  }

  /// The preferred purchasing contact of [supplierId] as a page shows it: an invented person while the app is being filmed.
  static Future<SupplierContact?> shownContact(WidgetRef ref, String workspaceId, String supplierId) async =>
      _preferred(await ref.read(supplierContactsProvider((workspaceId: workspaceId, supplierId: supplierId)).future));

  /// The contact among [contacts] a new order is addressed to.
  static SupplierContact? _preferred(List<SupplierContact> contacts) =>
      contacts.where((c) => c.preferred && !c.retired && c.email.isNotEmpty).firstOrNull;
}
