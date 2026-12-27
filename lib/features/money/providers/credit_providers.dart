// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRegime, vatRegimeFromWire;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/jurisdiction/installed_invoice_rules.dart';
import '../../../core/time/business_day_providers.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/guarded.dart';
import '../data/supabase_credit_repository.dart';
import '../domain/credit_product.dart';
import '../domain/member_price_list.dart' show openDaysIn;
import '../domain/purchase.dart' show purchaseDecidePermission;
import 'money_workspace_seam.dart';

part 'credit_providers.g.dart';

/// #2564 O3 -- where every money source runs: the verified host of the
/// selected workspace, never the personal home and never the process-wide
/// client. Money factories take this one provider.
final moneyClientProvider = Provider<SupabaseClient>(
  (ref) => ref.watch(selectedWorkspaceClientProvider),
);

/// #1279 — carnets.
@Riverpod(keepAlive: true)
CreditRepository creditRepository(Ref ref) =>
    SupabaseCreditRepository(ref.watch(moneyClientProvider));

/// The current workspace's carnet catalogue, active and not.
@riverpod
Future<List<CreditProduct>> creditProducts(Ref ref) async {
  final repository = ref.watch(creditRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const <CreditProduct>[];
  return repository.fetchCreditProducts(workspaceId);
}

/// Half-days [memberId] can still spend.
@riverpod
Future<int> memberCreditBalance(Ref ref, String memberId) =>
    ref.watch(creditRepositoryProvider).memberCreditBalance(memberId);

/// What the carnets of a member hold at an instant, as far as they alone decide whether a half-day beyond the plan is
/// covered. Null when they may not or cannot be read, and under the one catalogue: there a pass that is no carnet covers
/// a half-day too, and no read says how many are left.
final carnetsLeftProvider = FutureProvider.autoDispose.family<int?, ({String memberId, DateTime at})>((ref, ask) async {
  if (ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.useCatalogue)) return null;
  return guardRead<int?>(
    domain: 'money',
    message: 'the carnets of the person booked could not be read',
    read: () => ref.watch(creditRepositoryProvider).memberCreditBalance(ask.memberId, at: ask.at),
    fallback: (_) => null,
  );
}, retry: (_, _) => null, name: 'carnetsLeftProvider');

/// The space's currency, which its books are kept in; null until the space
/// is read.
final spaceCurrencyProvider = Provider.autoDispose<String?>(
  (ref) => ref.watch(currentWorkspaceProvider).value?.currencyCode,
);

/// Whether the space charges VAT, so that its prices include it; false until the space is read.
final spaceChargesVatProvider = Provider.autoDispose<bool>((ref) {
  final workspace = ref.watch(currentWorkspaceProvider).value;
  return workspace != null && vatRegimeFromWire(workspace.vatRegime) == VatRegime.vatRegistered;
});

/// Fail closed while identity/workspace is uncertain or the approval grant is gone.
final purchaseApprovalAccessProvider = Provider.family<bool, String>((
  ref,
  workspaceId,
) {
  final workspace = ref.watch(currentWorkspaceProvider);
  final member = ref.watch(myMemberProvider);
  final permissions = ref.watch(myPermissionsProvider);
  final features = ref.watch(enabledFeaturesSyncProvider);
  if (workspace.isLoading ||
      workspace.hasError ||
      member.isLoading ||
      member.hasError) {
    return false;
  }
  return workspace.value?.id == workspaceId &&
      member.value?.status.name == 'active' &&
      features.any((feature) => feature.name == 'purchases') &&
      permissions.any(
        (permission) => permission.wireName == purchaseDecidePermission,
      );
});

/// Whether it is still open if the person decides on purchases: the business or
/// the membership has not answered yet. [purchaseApprovalAccessProvider] says no
/// meanwhile; whoever would report that no as a refusal waits instead.
final purchaseApprovalAccessPendingProvider = Provider<bool>(
  (ref) => ref.watch(currentWorkspaceProvider).isLoading || ref.watch(myMemberProvider).isLoading,
);

/// #3587 — the open business as the invoicing screens need it: its id, its
/// currency, its country, and its calendar day of an instant (the
/// workspace's own context; the plain calendar day while it is not ready).
typedef InvoicingBusiness = ({
  String id,
  String currency,
  String country,
  DateTime Function(DateTime instant) dayOf,
});

/// Whether the open business charges VAT, so a line has a rate to pick; true while the business is not read yet.
final businessChargesVatProvider = Provider.autoDispose<bool>((ref) => ref.watch(businessNoVatProvider) == null);

/// Why the open business charges no VAT: whether it is exempt (else it is not subject to it) and its own legal wording,
/// empty for none. Null when it charges VAT, or is not read yet.
final businessNoVatProvider = Provider.autoDispose<({bool exempt, String wording})?>((ref) {
  final workspace = ref.watch(currentWorkspaceProvider).value;
  if (workspace == null) return null;
  final regime = vatRegimeFromWire(workspace.vatRegime);
  if (regime == VatRegime.vatRegistered) return null;
  return (exempt: regime == VatRegime.exempt, wording: workspace.taxExemptionReason.trim());
});

/// Whether a line typed freely is asked if it sells goods or a service: the open business charges VAT, and the invoices of
/// its country state it. False while the business is not read yet.
final asksGoodsOrServiceProvider = Provider.autoDispose<bool>((ref) {
  final workspace = ref.watch(currentWorkspaceProvider).value;
  return workspace != null && ref.watch(businessChargesVatProvider) && statesGoodsOrServices(workspace.countryCode);
});

/// The business that is open, as far as it is known now; a provider that asks does not run again when it changes.
String? openBusinessId(Ref ref) => ref.read(currentWorkspaceProvider).value?.id;

/// #3587 — the [InvoicingBusiness] in scope.
final invoicingBusinessProvider = Provider.autoDispose<InvoicingBusiness>((
  ref,
) {
  final workspace = ref.watch(currentWorkspaceProvider).value;
  // #3659 — renewed at the business's midnight, so an open page's "today"
  // (due, late, this month) moves with no data change.
  final calendar = ref.watch(readyWorkspaceContextProvider)?.calendar;
  if (calendar != null) ref.watch(businessTodayProvider(calendar.timezone));
  return (
    id: workspace?.id ?? '',
    currency: workspace?.currencyCode ?? '',
    country: workspace?.countryCode ?? '',
    dayOf:
        calendar?.dateOf ??
        (DateTime d) => DateTime(d.year, d.month, d.day),
  );
});

/// #3283 — the days this month the workspace is open (its open weekdays
/// less its closures), the basis a percentage level is explained on.
@riverpod
Future<int> monthOpenDays(Ref ref) async {
  final now = ref.watch(clockProvider).now();
  final weekdays = ref.watch(openWeekdaysProvider.future);
  final closures = ref.watch(closureDaysProvider.future);
  return openDaysIn(
    DateTime(now.year, now.month),
    await weekdays,
    [for (final c in await closures) c.day],
  );
}
