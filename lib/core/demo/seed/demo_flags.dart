// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2313 — the demo shows what the product can do. The space a visitor
// lands in (ws-1) therefore has EVERY feature of the registry switched on,
// derived from `featureManifest` so a feature added later is on in the
// demo the day it ships — and `demo_scenarios_test.dart` then asks for the
// scenario that demonstrates it.
//
// Left off, each for a reason a visitor could not work around:
//   * `mcpAccess` (and `webMcp` under it) — an assistant connects to a
//     server's MCP endpoint over OAuth; the demo has no server, no
//     endpoint and no account to authorise.
//   * `recordingPrivacy` — filming mode replaces every member by an
//     invented person at the data seam; the demo's people are invented
//     already, and the substitution would hide the cast the guides and
//     the scenarios are written about.
//
// #2566 — every key is stored explicitly: a key absent from the map is
// off for a platform feature.
//
// The second space (ws-2, Leipzig) starts the way a NEW space starts —
// core features on, every platform feature off — so it has no VAT, no
// accounting book and no purchases: a basic space beside a complete one.
import 'package:meta/meta.dart';

import '../../../features/workspace/domain/workspace_feature.dart';

/// The features the demo's main space keeps off, and why.
@visibleForTesting
const Map<WorkspaceFeature, String> demoFeaturesLeftOff = {
  WorkspaceFeature.performanceTraces:
      '#4731: form timings leave only for a real installation, and only its operator reads them; the Demo has no '
      'installation to send to and its visitor is no operator',
  WorkspaceFeature.stockTagReads:
      '#4364: the server side is delivered first; its Demo scenario arrives with the screens, '
      'which turn the feature on and add it',
  WorkspaceFeature.businessesOnOtherServers:
      'the server side is delivered first, and it needs two servers; its Demo scenario arrives with the pages of the '
      'connections, which turn the feature on and add it',
  WorkspaceFeature.clientRecords:
      '#4182: a business that advises its clients keeps them: off in the head, on in the Berlin practice, where its '
      'scenario is performed (demo_client_records_journey_test); left off in the other houses',
  WorkspaceFeature.mtdSubmission:
      'UK only: off in the head, on in the London house (ws-3), where its '
      'scenario is performed (#4009); left off in the other houses',
  WorkspaceFeature.counterTseDe:
      'Germany only: off in the head (FR), on in the Leipzig house (ws-2), '
      'where its scenario is performed (#4369); left off in the other houses',
  WorkspaceFeature.recordingPrivacy:
      'recording privacy is the mode itself, not a switch beside it: on, '
      'every name the Demo prints is replaced by an invented one from the '
      'first screen, so the Demo keeps it off and the owner can turn it on '
      'from Features for a session, the cast returning when it is turned off',
};

/// ws-1: every feature on, except [demoFeaturesLeftOff] and anything whose
/// prerequisite chain runs through one of them.
final Map<String, dynamic> demoFeatureFlags = {
  for (final feature in featureManifest.keys)
    feature.dbKey:
        !demoFeaturesLeftOff.containsKey(feature) &&
        !requirementChain(feature).any(demoFeaturesLeftOff.containsKey),
};

/// #3962 — the other Demo businesses (London, New York, the trade cities)
/// hold the main space's features but no assistant: the one connected
/// assistant and its requests belong to the reference business.
final Map<String, Object?> demoOtherSpacesFeatureFlags = {
  ...demoFeatureFlags,
  WorkspaceFeature.mcpAccess.dbKey: false,
  WorkspaceFeature.webMcp.dbKey: false,
};

/// #4369 -- whether the Demo gives a till in [country] its TSE: where the feature's countries offer it.
bool demoTseOffered(String? country) {
  final where = featureManifest[WorkspaceFeature.counterTseDe]?.availableIn;
  return where != null && (country ?? '').trim().isNotEmpty && featureAvailableIn(where, country);
}

/// #4833 -- whether a business with [featureFlags] issues invoices, the feature resolved as the app resolves it.
bool demoIssuesInvoices(Map<String, Object?> featureFlags) =>
    resolveEnabledFeatures(featureFlags).contains(WorkspaceFeature.invoicing);

/// Which invoices a business with [featureFlags] lets the run issue by itself: the subscription before the month, the use
/// of the month after it.
({bool subscriptions, bool usage}) demoInvoicesByItself(Map<String, Object?> featureFlags) {
  final on = effectiveFeatures(resolveEnabledFeatures(featureFlags));
  return (
    subscriptions: on.contains(WorkspaceFeature.invoicing) && on.contains(WorkspaceFeature.subscriptionInvoices),
    usage: on.contains(WorkspaceFeature.invoicing) && on.contains(WorkspaceFeature.usageInvoices),
  );
}

/// Whether a business with [featureFlags] keeps purchases, the features that need another one switched off with it.
bool demoKeepsPurchases(Map<String, Object?> featureFlags) =>
    effectiveFeatures(resolveEnabledFeatures(featureFlags)).contains(WorkspaceFeature.purchases);

/// Whether a business with [featureFlags] deducts the VAT of its purchases in the return.
bool demoDeductsVat(Map<String, Object?> featureFlags) =>
    effectiveFeatures(resolveEnabledFeatures(featureFlags)).contains(WorkspaceFeature.inputVat);

/// ws-2: exactly what a space created today is given, and the German TSE at its till with what that needs (#4369): the
/// organisation's one house in Germany, where the TSE's scenario is performed.
final Map<String, bool> demoSecondSpaceFeatureFlags = {
  ...defaultFeatureFlagsForNewWorkspace(),
  for (final f in [WorkspaceFeature.counterTseDe, ...requirementChain(WorkspaceFeature.counterTseDe)]) f.dbKey: true,
};
