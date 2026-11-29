// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4518 -- what a supplier gave once and a form reads: its preferred purchasing contact, the days its orders take, the currency they are
// placed in and the days its bills are due. What a purchase order does with them is `proposeOrder` (#4521); a read that fails leaves the
// draft as it was.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/time/clock.dart';
import '../../domain/payment_term_profile.dart';
import '../../domain/purchase_order_proposals.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import '../../providers/payment_term_profile_providers.dart';
import '../../providers/supplier_contact_providers.dart';

abstract final class SupplierOrderDefaults {
  /// Today on the business's calendar (not the device's).
  static DateTime today(WidgetRef ref) => ref.read(invoicingBusinessProvider).dayOf(ref.read(clockProvider).now());

  /// The day a bill from [supplierId] is due: [from] (the bill's date, or today) plus the days the supplier agreed; null where it agreed none.
  static Future<DateTime?> dueOn(WidgetRef ref, String workspaceId, String supplierId, {DateTime? from}) async {
    final terms = await ref.read(supplierTermsProvider((workspaceId: workspaceId, supplierId: supplierId)).future);
    // #4522 -- the supplier's profile first, where the business keeps profiles; then its days
    final profileId = ref.read(paymentTermProfilesOnProvider) ? terms.paymentTermProfileId : null;
    final profiles = profileId == null ? const <PaymentTermProfile>[] : await ref.read(paymentTermProfilesProvider(workspaceId).future);
    return billDueOn(from ?? today(ref), profileId: profileId, days: terms.paymentTermDays, profiles: profiles);
  }

  /// What [supplierId] gave once: its preferred purchasing contact, the days its orders take and the currency they are placed in.
  static Future<SupplierDefaults> read(WidgetRef ref, String workspaceId, String supplierId) async {
    final key = (workspaceId: workspaceId, supplierId: supplierId);
    final contacts = await ref.read(supplierContactsProvider(key).future);
    final terms = await ref.read(supplierTermsProvider(key).future);
    final preferred = contacts.where((c) => c.preferred && !c.retired && c.email.isNotEmpty).firstOrNull;
    return (email: preferred?.email, contactName: preferred?.name, leadDays: terms.orderLeadDays, orderCurrency: terms.orderCurrency);
  }
}
