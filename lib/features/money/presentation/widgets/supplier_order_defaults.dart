// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4518 -- what a new purchase order starts from when its supplier is chosen: the e-mail of the supplier's preferred purchasing contact as its
// recipient, and the day its goods are expected, the supplier's lead time after today. Each fills only an entry that is still empty, so
// what the person typed stays; and a read that fails leaves the draft as it was.
import 'package:flutter/material.dart' show DateUtils;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/time/clock.dart';
import '../../domain/payment_term_profile.dart';
import '../../providers/money_providers.dart' show invoicingBusinessProvider;
import '../../providers/payment_term_profile_providers.dart';
import '../../providers/supplier_contact_providers.dart';

/// What the supplier gave the order.
typedef SupplierOrderStart = ({String? email, String? contactName, DateTime? expectedOn});

abstract final class SupplierOrderDefaults {
  /// Today on the business's calendar (not the device's).
  static DateTime _today(WidgetRef ref) => ref.read(invoicingBusinessProvider).dayOf(ref.read(clockProvider).now());

  /// The day a bill from [supplierId] is due: [from] (the bill's date, or today) plus the days the supplier agreed; null where it agreed none.
  static Future<DateTime?> dueOn(WidgetRef ref, String workspaceId, String supplierId, {DateTime? from}) async {
    final terms = await ref.read(supplierTermsProvider((workspaceId: workspaceId, supplierId: supplierId)).future);
    // #4522 -- the supplier's profile first, where the business keeps profiles; then its days
    final profileId = ref.read(paymentTermProfilesOnProvider) ? terms.paymentTermProfileId : null;
    final profiles = profileId == null ? const <PaymentTermProfile>[] : await ref.read(paymentTermProfilesProvider(workspaceId).future);
    return billDueOn(from ?? _today(ref), profileId: profileId, days: terms.paymentTermDays, profiles: profiles);
  }

  /// The recipient and the expected day of a new order to [supplierId]; null parts where the supplier states none.
  static Future<SupplierOrderStart> of(WidgetRef ref, String workspaceId, String supplierId) async {
    final key = (workspaceId: workspaceId, supplierId: supplierId);
    final contacts = await ref.read(supplierContactsProvider(key).future);
    final terms = await ref.read(supplierTermsProvider(key).future);
    final preferred = contacts.where((c) => c.preferred && !c.retired && c.email.isNotEmpty).firstOrNull;
    final lead = terms.orderLeadDays;
    return (
      email: preferred?.email,
      contactName: preferred?.name,
      expectedOn: lead == null ? null : DateUtils.addDaysToDate(_today(ref), lead),
    );
  }
}
