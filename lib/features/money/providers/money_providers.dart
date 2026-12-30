// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/read_to_end.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/state/policy_read.dart';
import '../../../core/trace/traced.dart';
import '../domain/price_negotiation.dart';
import '../domain/workspace_status.dart';
import 'money_queries_providers.dart';
import 'money_workspace_seam.dart';

export '../domain/bill_sections.dart' show currentPeriod;
export 'credit_providers.dart' show InvoicingBusiness, invoicingBusinessProvider;
export 'customer_item_code_providers.dart' show customerItemCodesOnProvider, customerItemCodesPortProvider;
export 'invoice_book_providers.dart';
export 'invoice_by_id_provider.dart'; // an invoice the list does not have
export 'invoicing_overview_providers.dart';
export 'late_deposit_providers.dart'; // #3637 the deposits paid after their hold ended
export 'member_account_providers.dart';
export 'money_catalogue_providers.dart';
export 'money_command_providers.dart';
export 'money_queries_providers.dart';
export 'month_settlement_provider.dart'; // what a month still asks, one read for every page
export 'payment_term_profile_providers.dart' show paymentTermProfileRepositoryProvider;
export 'recorded_invoices.dart' show shownInvoiceByIdProvider, shownInvoicesProvider, shownInvoicesReadProvider; // the invoices as the pages show them
export 'remote_link_providers.dart'; // with a business on another server
export 'remote_order_providers.dart';
export 'rental_charge_providers.dart' show rentalChargeRepositoryProvider;
export 'small_business_providers.dart' show smallBusinessTurnoverReaderProvider;
export 'withdrawal_providers.dart';

part 'money_providers.g.dart';

/// #739 — a member's deal (default, active, pending). The server logs
/// a read by anyone but the member; the provider is per member so the
/// admin's sheet and the member's own card never share a cache entry.
@riverpod
Future<PriceNegotiation> priceNegotiation(Ref ref, String memberId) =>
    traced(
      'money',
      'price negotiation',
      () => ref.read(commercialTermsProvider).fetchPriceNegotiation(memberId),
      source: priceNegotiationProvider.name,
    );

/// #870 — is the seller a non-profit association? It decides what the
/// recurring position is CALLED on every surface (a participation, not a
/// subscription); one place, because the wording has tax consequences.
@Riverpod(keepAlive: true)
bool sellerIsAssociation(Ref ref) => InvoiceLegal.fromJson(
      ref.watch(currentWorkspaceProvider).value?.invoiceLegal ?? const {},
    ).isAssociation;

/// #925 — every number series of the active workspace, one per journal.
@riverpod
Future<List<NumberSequence>> numberSequences(Ref ref) async {
  final numbering = ref.watch(documentNumberingProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) return const [];
  return numbering.fetchNumberSequences(workspaceId);
}

/// #934 — the workspace's status over a range of months. The names are asked
/// for only where the status leaves one out, so it is held until it is there.
@riverpod
Future<WorkspaceStatus> workspaceStatus(Ref ref, String from, String to) => readToEnd(ref, () async {
  final rules = ref.watch(billingRulesRepositoryProvider);
  final workspaceId = await currentWorkspaceId(ref);
  if (workspaceId == null) {
    throw const CurrencyUnavailable('workspace status');
  }
  final status = await rules.fetchWorkspaceStatus(workspaceId, from, to);
  if (!status.hasUnnamedMember) return status;
  // #4864 -- a member the status leaves unnamed is named as the member lists name them.
  return status.namedFrom(await ref.read(memberNamesProvider.future));
});

/// #934 — the remembered repartition rule.
@Riverpod(retry: noPolicyRetry)
Future<RepartitionRule> repartitionRule(Ref ref) async {
  final rules = ref.watch(billingRulesRepositoryProvider);
  final workspaceId = await currentWorkspaceRowId(ref);
  if (workspaceId == null) return const RepartitionRule();
  return rules.fetchRepartitionRule(workspaceId);
}

/// member id -> name, for the lists that name a member (the To-pay claims).
///
/// When recording is switched on, the names read before it stay until the new ones are there: each is shown as the
/// invented one at once, which is the same one the read then brings.
@riverpod
Map<String, String> memberLabels(Ref ref) {
  final names = ref.watch(memberNamesProvider).value ?? const {}; // empty-ok: names are labels; an unread one is left blank, never a figure
  if (!ref.watch(recordingPrivacyProvider)) return names;
  return {for (final MapEntry(key: id, value: name) in names.entries) id: recordingName(id, name)};
}

/// #4561 -- whether the business delivers its goods apart from its invoices (`goodsDelivery`): an issue then takes
/// nothing out of the store.
final goodsOnDeliveryProvider = Provider<bool>(
  (ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.goodsDelivery),
);

/// #5248 -- whether Price negotiations is on: off, a member's deal is kept but not applied, and the catalogue price
/// is the price shown and filed (negotiated_item_price reads the same switch).
final priceNegotiationsOnProvider = Provider<bool>(
  (ref) => ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.priceNegotiations),
);
