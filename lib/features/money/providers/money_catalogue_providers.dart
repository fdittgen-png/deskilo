// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- what the workspace sells and taxes: its fee bands, subscription levels, services, packages and VAT rates.

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../workspace/providers/workspace_providers.dart';
import '../domain/fee_band.dart';
import '../domain/package.dart';
import '../domain/service_item.dart';
import '../domain/subscription_levels.dart';
import '../domain/vat_rates_in_force.dart';
import 'money_queries_providers.dart';

part 'money_catalogue_providers.g.dart';

/// Fee bands of the current workspace, ordered by from_pct (#128).
@Riverpod(keepAlive: true)
Future<List<FeeBand>> feeBands(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap: a bare `ref.watch`
  // after an await throws if the provider was disposed while in flight.
  final repository = ref.watch(commercialTermsProvider);
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (workspace == null) return const [];
  return repository.fetchFeeBands(workspace.id);
}

/// Offered subscription levels of the current workspace (#128).
@Riverpod(keepAlive: true)
Future<SubscriptionLevels> subscriptionLevels(Ref ref) async {
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (workspace == null) return const SubscriptionLevels();
  return ref
      .watch(commercialTermsProvider)
      .fetchSubscriptionLevels(workspace.id);
}

/// Active consumable services of the current workspace (#123).
@Riverpod(keepAlive: true)
Future<List<ServiceItem>> services(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap: a bare `ref.watch`
  // after an await throws if the provider was disposed while in flight.
  final repository = ref.watch(commercialTermsProvider);
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (workspace == null) return const [];
  return repository.fetchServices(workspace.id);
}

/// Every service incl. deactivated ones — the owner's catalog editor (#123).
@riverpod
Future<List<ServiceItem>> allServices(Ref ref) async {
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (workspace == null) return const [];
  return ref
      .watch(commercialTermsProvider)
      .fetchServices(workspace.id, includeInactive: true);
}

/// Active day packages of the current workspace — the member buy sheet
/// (migration 0042).
@riverpod
Future<List<Package>> packages(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap: a bare `ref.watch`
  // after an await throws if the provider was disposed while in flight.
  final repository = ref.watch(commercialTermsProvider);
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (workspace == null) return const [];
  return repository.fetchPackages(workspace.id);
}

/// Every package incl. deactivated ones — the owner's package editor.
@riverpod
Future<List<Package>> allPackages(Ref ref) async {
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (workspace == null) return const [];
  return ref
      .watch(commercialTermsProvider)
      .fetchPackages(workspace.id, includeInactive: true);
}

/// The workspace's VAT rates (0072). Member-readable: the rate is on the
/// bill and on every invoice, so it is not owner-only data.
///
/// Empty means VAT is off — every amount is then whatever the workspace's
/// regime says it is, and nothing about the bill changes.
@Riverpod(keepAlive: true)
Future<List<VatRate>> vatRates(Ref ref) async {
  // #1218 — the repository is watched BEFORE the gap: a bare `ref.watch`
  // after an await throws if the provider was disposed while in flight.
  final repository = ref.watch(taxReportingRepositoryProvider);
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (workspace == null) return const [];
  return repository.fetchVatRates(workspace.id);
}

/// #4658 -- the rates in force: what is counted and what tells a business it has a rate. [vatRatesProvider] keeps every
/// rate, for the documents that name one switched off since.
final vatRatesInForceProvider = Provider<AsyncValue<List<VatRate>>>(
  (ref) => ref.watch(vatRatesProvider).whenData((rates) => rates.inForce),
);
