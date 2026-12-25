// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business made in the Demo was created with, kept where the Demo reads it. Composed here, where the stores of the
// settings and of the setup are known.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart';

import '../core/settings/settings.dart';
import '../features/workspace/domain/business_profile.dart';
import '../features/workspace/domain/business_start.dart';
import '../features/workspace/domain/local_setup.dart';
import '../features/workspace/providers/local_setup_providers.dart';
import '../features/workspace/providers/settings_providers.dart';

/// Writes the usual rates of a new business.
typedef KeepRates = Future<void> Function(String workspaceId, List<VatRate> rates);

/// Keeps the kind and the type of shop of [start] in [settings], its answers in [setup] and its rates with [keepRates],
/// for the business [workspaceId] that request [requestId] made; the functions and the place in VAT are on the business
/// itself.
@visibleForTesting
Future<void> keepDemoBusinessStart(
  SettingsStore settings,
  LocalSetupRepository setup,
  String workspaceId,
  BusinessStart start,
  String requestId, {
  required KeepRates keepRates,
}) async {
  final kept = {
    businessKindKey: start.kind.kind,
    businessMoreKindsKey: start.kind.moreKinds.join(','),
    'business.shop_type': ?start.shopType,
  };
  for (final MapEntry(:key, :value) in kept.entries) {
    await settings.setValue(workspaceId: workspaceId, key: key, value: value);
  }
  if (start.tax case BusinessStartTax(:final rates) when rates.isNotEmpty) await keepRates(workspaceId, rates);
  final answers = start.setup;
  if (answers == null) return;
  await setup.saveSetupJourney(
    workspaceId,
    answers: answers.answers,
    levels: answers.levels,
    expectedVersion: null,
    requestId: requestId,
    provenance: answers.provenance,
  );
}

/// What the Demo does with the start of a new business; [keepRates] writes its rates. The stores are read through [ref] when that happens: they are not
/// there yet when the workspaces are.
Future<void> Function(String workspaceId, BusinessStart start, String requestId) demoStartKeeper(
  Ref ref, {
  required KeepRates keepRates,
}) =>
    (id, start, request) => keepDemoBusinessStart(
      ref.read(settingsRepositoryProvider),
      ref.read(localSetupRepositoryProvider),
      id,
      start,
      request,
      keepRates: keepRates,
    );
