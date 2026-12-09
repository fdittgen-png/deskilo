// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #780, #4746 -- which Supabase instance this device talks to: the endpoint, the rules a typed URL and key must
// meet before anything is sent, and the record a switch keeps until the restart that makes it real. Pure.

import 'package:meta/meta.dart';

import 'backend_config.dart';
import 'backend_key.dart';

/// #780 — WHICH Supabase instance this device talks to.
///
/// The compiled defaults ([BackendConfig]) point at the author's hosted
/// reference deployment and stay the default for everyone who just
/// installs the app. A community running its OWN Supabase project — the
/// schema, RLS policies and edge functions ship in this repository —
/// used to need a rebuild with `--dart-define`; now they type the two
/// values into Settings instead, which is also what F-Droid's reviewers
/// look for (fdroiddata!42093 on the sibling app).
///
/// Deliberately NOT behind a `WorkspaceFeature` flag, for the same
/// reason the GDPR consent gate (#751) is not: the flags live in a
/// workspace, and this setting decides which server the workspace is
/// even read from. It is a device setting, like the scan lens.
///
/// Only Supabase is accepted — this is a *which instance* switch, not a
/// pluggable-backend abstraction: everything above it (RLS, RPCs, edge
/// functions, realtime) is Supabase's contract.
class BackendEndpoint {
  const BackendEndpoint(this.url, this.key);

  final String url;
  final String key;

  /// The host shown in Settings ("zwzbynivewivvjmripeb.supabase.co").
  String get host => Uri.tryParse(url)?.host ?? url;

  /// #1651 — what a probe result is bound to: this exact pair. A result
  /// captured for one candidate says nothing about an edited one.
  String get fingerprint => '${url.trim()}\u0000${key.trim()}';
}

/// Why a typed endpoint was refused. The UI maps these to sentences —
/// a refusal has to say which of the two fields is wrong and why, and
/// never repeats the value (#1651: a pasted secret must not be echoed).
enum BackendEndpointError {
  urlEmpty,
  urlNotHttps,
  urlNoHost,

  /// #1651 — userinfo, a query, a fragment or a path: not a bare origin.
  urlNotCanonical,
  keyEmpty,
  keyNotSupabase,

  /// #1651 — `sb_secret_…` or a service-role JWT.
  keySecret,

  /// #1651 — `sbp_…`, the Management API token.
  keyPersonalToken,

  /// #1651 — a session, refresh-bearing or OIDC id token.
  keyUserToken,

  /// #1651 — `postgres://…`.
  keyConnectionString,
}

/// The maximum length of a project URL; longer is refused unparsed.
@visibleForTesting
const int backendUrlMaxLength = 512;

/// #1651 — the canonical `https://host[:port]` origin of [url], or null
/// when it is not one: userinfo, a query, a fragment or a path would
/// ride along into every request the client makes.
String? canonicalBackendUrl(String url) {
  final u = url.trim();
  if (u.isEmpty || u.length > backendUrlMaxLength) return null;
  final uri = Uri.tryParse(u);
  if (uri == null || uri.scheme.toLowerCase() != 'https') return null;
  if (uri.host.isEmpty || !uri.host.contains('.')) return null;
  if (uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment) return null;
  if (uri.path.isNotEmpty && uri.path != '/') return null;
  return uri.hasPort && uri.port != 443
      ? 'https://${uri.host.toLowerCase()}:${uri.port}'
      : 'https://${uri.host.toLowerCase()}';
}

/// Validates a hand-typed endpoint. Accepts any HTTPS host, because a
/// self-hosted Supabase lives on its owner's own domain — but the KEY
/// must be a public client key: `sb_publishable_…` or the legacy anon
/// JWT. Everything else names a person, an operator or the database
/// itself, and is refused before it is sent, stored or drawn as a QR.
BackendEndpointError? validateBackendEndpoint(String url, String key) {
  final u = url.trim();
  final k = key.trim();
  if (u.isEmpty) return BackendEndpointError.urlEmpty;
  final uri = Uri.tryParse(u);
  if (uri == null || uri.scheme.toLowerCase() != 'https') {
    return BackendEndpointError.urlNotHttps;
  }
  if (uri.host.isEmpty || !uri.host.contains('.')) {
    return BackendEndpointError.urlNoHost;
  }
  if (canonicalBackendUrl(u) == null) {
    return BackendEndpointError.urlNotCanonical;
  }
  if (k.isEmpty) return BackendEndpointError.keyEmpty;
  return switch (classifyBackendKey(k)) {
    BackendKeyKind.publishable || BackendKeyKind.legacyAnon => null,
    BackendKeyKind.secret => BackendEndpointError.keySecret,
    BackendKeyKind.personalAccessToken => BackendEndpointError.keyPersonalToken,
    BackendKeyKind.userToken => BackendEndpointError.keyUserToken,
    BackendKeyKind.connectionString => BackendEndpointError.keyConnectionString,
    BackendKeyKind.malformed => BackendEndpointError.keyNotSupabase,
  };
}

/// #1651 — the endpoint a switch replaced, so the switch can be undone
/// before the restart that would make it real. `previous == null` means
/// the compiled default was in force.
class BackendSwitchRecord {
  const BackendSwitchRecord({required this.previous});
  final BackendEndpoint? previous;
}
