// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace_permission.dart';
import '../data/supabase_till_bills.dart';
import '../domain/till_bill.dart';
import 'bank_statement_providers.dart'
    show WorkspaceFeature, enabledFeaturesSyncProvider, myPermissionsProvider, shownWithSupplierNames;
import 'credit_providers.dart' show moneyClientProvider;
import 'till_drawer_providers.dart' show tillSessionsEnabledProvider;

/// Where the bills paid from the drawer live: the server's; the Demo its own.
final tillBillsRepositoryProvider = Provider<TillBillsRepository>(
  (ref) => SupabaseTillBills(ref.watch(moneyClientProvider)),
  name: 'tillBillsRepositoryProvider',
);

/// Whether the person records the bills paid from the drawer: the business runs till sessions and keeps purchases, and
/// the person records outgoing payments.
final tillBillsOfferedProvider = Provider<bool>(
  (ref) =>
      ref.watch(tillSessionsEnabledProvider) &&
      ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.purchases) &&
      ref.watch(myPermissionsProvider).contains(WorkspacePermission.recordOutgoingPayments),
  name: 'tillBillsOfferedProvider',
);

/// The money that left the drawers of a business for a bill and is not recorded as its payment yet, the oldest first. The
/// suppliers are invented while the app is filmed.
final tillBillsWaitingProvider = FutureProvider.autoDispose.family<List<TillBillWaiting>, String>(
  (ref, workspaceId) => shownWithSupplierNames(
    ref,
    workspaceId,
    ref.watch(tillBillsRepositoryProvider).waiting(workspaceId),
    (sent, named) => [for (final b in sent) b.called(named(b.supplier))],
  ),
  retry: (_, _) => null,
  name: 'tillBillsWaitingProvider',
);
