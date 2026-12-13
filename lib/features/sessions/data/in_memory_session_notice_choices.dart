// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 (studio S10) -- the session notice choices kept in memory, as the server keeps them: every optional kind is yes
// until the person says no. The Demo and the tests use it.
import '../domain/session_notice_choices.dart';

class InMemorySessionNoticeChoices implements SessionNoticeChoicesPort {
  InMemorySessionNoticeChoices({Map<SessionNoticeKind, bool>? chosen})
    : _chosen = {...?chosen};

  final Map<SessionNoticeKind, bool> _chosen;

  /// What [choose] was asked, in order.
  final List<(SessionNoticeKind, bool)> writes = [];

  List<SessionNoticeChoice> _answer() => [
    for (final k in SessionNoticeKind.values)
      if (k != SessionNoticeKind.unknown)
        SessionNoticeChoice(kind: k, enabled: _chosen[k] ?? true, raw: k.wire),
  ];

  @override
  Future<List<SessionNoticeChoice>> choices(String workspaceId) async =>
      _answer();

  @override
  Future<List<SessionNoticeChoice>> choose(
    String workspaceId,
    SessionNoticeKind kind, {
    required bool enabled,
  }) async {
    writes.add((kind, enabled));
    _chosen[kind] = enabled;
    return _answer();
  }
}
