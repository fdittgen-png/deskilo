// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1834 A, #2562 C1b, #4746 -- what a connection to another installation checks the person and the target against:
// the person's identity at the authority and the sign-in a flow was begun in, read from this app's server; and the
// pure checks a browser's return must pass (the same authority, a binding that names it) with what a connection the
// registry did not keep means. The flow itself is secondary_federation.dart.
import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/server_names.dart';
import 'connected_installations.dart';
import 'federation_authority.dart';
import 'federation_handoff.dart';
import 'identity_connect.dart';

/// The person's identity at the authority, read from this app's server.
/// Null when this server does not say (an anonymous or federated account
/// without a provider subject): connecting by identity is then refused.
Future<CanonicalIdentity?> canonicalIdentityOf(SupabaseClient active) async {
  final user = active.auth.currentUser;
  if (user == null) return null;
  final authority = FederationAuthority.parse(
    await active.rpc<Object?>(ServerRpc.publicIdentityAuthority),
  );
  if (authority != null) {
    // A federated server: the person's subject is their Deskilo identity.
    final sub = deskiloSubjectOf(user);
    return sub == null ? null : CanonicalIdentity(authority.issuer, sub);
  }
  // This server is its own identity authority: other servers that accept
  // it as their Deskilo provider see this account's id as the subject.
  return CanonicalIdentity(
    '${Uri.parse(active.rest.url).origin}/auth/v1',
    user.id,
  );
}

/// #2562 C1b -- the personal session a flow was started in: the account
/// AND its sign-in. Signing out and in again (even as the same person)
/// starts another epoch, and a browser return of the earlier one is
/// refused before anything is exchanged. A token refresh is the same epoch.
String? personalEpochOf(SupabaseClient active) {
  final user = active.auth.currentUser;
  if (user == null) return null;
  return '${user.id}\n${user.lastSignInAt ?? ''}';
}

/// The target answered with the authority the flow was begun for: the same issuer and the same installation.
bool sameFederationAuthority(
  FederationAuthority? answered,
  FederationAuthority begun,
) =>
    answered?.issuer == begun.issuer &&
    answered?.installationId == begun.installationId;

/// The binding the target finalised names [authority]: its issuer and its installation.
bool bindingNamesAuthority(Object? binding, FederationAuthority authority) =>
    binding is Map &&
    binding['issuer'] == authority.issuer &&
    binding['installation_id'] == authority.installationId;

/// What a connection the registry did not keep means to the person: a target that refused or ended the session is a
/// refusal with its own next step; null when this device failed to keep it (not saved).
FederationFailure? federationFailureOfConnection(
  ConnectionFailureReason reason,
) => switch (reason) {
  ConnectionFailureReason.expired => FederationFailure.expired,
  ConnectionFailureReason.changedIdentity ||
  ConnectionFailureReason.unsupported => FederationFailure.incompatibleServer,
  ConnectionFailureReason.denied => FederationFailure.refused,
  ConnectionFailureReason.cancelled => FederationFailure.wrongAccount,
  _ => null,
};
