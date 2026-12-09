// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1651, #4746 -- what the Server screen says: a probe's finding in one sentence and its facets in one line, and one
// sentence per refused URL or key.

import '../../l10n/app_localizations.dart';
import '../instance/schema_compatibility.dart';
import 'backend_endpoint.dart';
import 'backend_probe.dart';

/// What a connection test found, as the one sentence the Server screen shows.
String backendProbeText(AppLocalizations l10n, BackendProbeResult result) =>
    switch (result) {
      BackendProbeResult.ok => l10n.backendTestOk,
      BackendProbeResult.unreachable => l10n.backendTestUnreachable,
      BackendProbeResult.badKey => l10n.backendTestBadKey,
      BackendProbeResult.schemaMissing => l10n.backendTestSchemaMissing,
      BackendProbeResult.behind => l10n.backendTestBehind,
      BackendProbeResult.ahead => l10n.backendTestAhead,
      BackendProbeResult.attention => l10n.backendTestAttention,
    };

/// #1651 — the facets, as one short line under the sentence.
String backendProbeFacetsText(AppLocalizations l10n, BackendProbeReport r) {
  String facet(ProbeFacet f) => switch (f) {
    ProbeFacet.yes => l10n.backendFacetYes,
    ProbeFacet.no => l10n.backendFacetNo,
    ProbeFacet.unknown => l10n.biPrintUnknown,
  };
  final version = switch (r.compatibility) {
    SchemaCompatibility.current => l10n.backendVersionShortCurrent,
    SchemaCompatibility.behind => l10n.backendVersionShortBehind,
    SchemaCompatibility.ahead => l10n.backendVersionShortAhead,
    SchemaCompatibility.unknown || null => l10n.biPrintUnknown,
  };
  return l10n.backendFacets(
    facet(r.reachable),
    facet(r.keyAccepted),
    facet(r.schemaRecognised),
    version,
  );
}

/// One sentence per refusal — the UI never says "invalid input", and
/// never repeats what was pasted.
String backendErrorText(AppLocalizations l10n, BackendEndpointError error) =>
    switch (error) {
      BackendEndpointError.urlEmpty => l10n.backendErrorUrlEmpty,
      BackendEndpointError.urlNotHttps => l10n.backendErrorUrlNotHttps,
      BackendEndpointError.urlNoHost => l10n.backendErrorUrlNoHost,
      BackendEndpointError.urlNotCanonical => l10n.backendErrorUrlNotCanonical,
      BackendEndpointError.keyEmpty => l10n.backendErrorKeyEmpty,
      BackendEndpointError.keyNotSupabase => l10n.backendErrorKeyNotSupabase,
      BackendEndpointError.keySecret => l10n.backendErrorKeySecret,
      BackendEndpointError.keyPersonalToken =>
        l10n.backendErrorKeyPersonalToken,
      BackendEndpointError.keyUserToken => l10n.backendErrorKeyUserToken,
      BackendEndpointError.keyConnectionString =>
        l10n.backendErrorKeyConnectionString,
    };
