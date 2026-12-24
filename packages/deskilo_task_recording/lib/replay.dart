// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A guide is never a permission. It names WHAT is done; whether it may be
// done now, by whom and where, is decided by the host at the moment of
// asking, and an earlier "yes" is never reused. The commands themselves stay
// the host's: nothing here starts one or confirms one.
//
// Credentials, account or workspace identifiers never enter the core: the
// scope is a token the host derives and compares. A delayed answer is never
// attributed to another scope than the one it was asked in.

/// An opaque name for the verified account, workspace and installation an
/// action is asked in. Equal tokens are the same scope; nothing else is
/// known about it.
final class ReplayScope {
  const ReplayScope(this.token);

  final String token;

  @override
  bool operator ==(Object other) =>
      other is ReplayScope && other.token == token;

  @override
  int get hashCode => token.hashCode;
}

/// What is asked: a registered action, optionally on a named control.
class ReplayRequest {
  const ReplayRequest({required this.action, this.target});

  final String action;
  final String? target;
}

/// Why a request does not run.
enum ReplayRefusal {
  /// The scope is not the one the request was started in.
  scopeChanged,

  /// The host refused it now: the role, the feature.
  notAllowed,
}

/// Whether a request may be carried out now.
enum ReplayVerdict { allowed, refused }

/// The host's answer to "may this be done now?".
class ReplayDecision {
  const ReplayDecision.allowed()
    : verdict = ReplayVerdict.allowed,
      reason = null;

  const ReplayDecision.refused([this.reason = ReplayRefusal.notAllowed])
    : verdict = ReplayVerdict.refused;

  final ReplayVerdict verdict;
  final ReplayRefusal? reason;
}

/// The host's authority over a replay: where we are and what is allowed now.
/// Asked every time; an earlier "yes" is never reused.
abstract interface class ReplayAuthorizer {
  /// The current qualified scope, or null when there is none.
  ReplayScope? currentScope();

  /// Whether [request] may be carried out in [scope] right now.
  ReplayDecision authorizeNow(ReplayRequest request, ReplayScope scope);
}
