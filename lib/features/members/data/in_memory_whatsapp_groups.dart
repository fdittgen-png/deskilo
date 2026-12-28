// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups in memory, for the Demo and the tests: the server's rules over a list, and nothing that opens outside.
import '../../../core/failure/saved_as_seen.dart';
import '../domain/whatsapp_group.dart';
import '../domain/whatsapp_group_draft.dart';
import '../domain/whatsapp_group_refusal.dart';

/// Keeps the groups of one business in memory.
class InMemoryWhatsappGroups implements WhatsappGroupRepository {
  InMemoryWhatsappGroups(List<ManagedWhatsappGroup> groups, {required this.me, required this.isMeant, required this.manages, this.ready, this.onOlderLink,
    bool Function(String conversationId)? administers, this.words, List<WhatsappLeaver> leavers = const [], Map<String, String> tied = const {}})
    : administers = administers ?? ((_) => true), _groups = [...groups], _leavers = [...leavers], _tied = {...tied};

  /// The caller's membership while it is active.
  final String? Function() me;

  /// Whether a group is for the caller now.
  final bool Function(WhatsappAudience audience) isMeant;

  /// Whether the caller manages the groups.
  final bool Function() manages;

  /// Ends when it is known who the caller is; [me], [isMeant] and [manages] are asked after it.
  final Future<void> Function()? ready;

  /// Told what older apps see after a change: the link of the marked group, or nothing.
  final Future<void> Function(String workspaceId, String link)? onOlderLink;

  /// Whether the caller administers a conversation.
  final bool Function(String conversationId) administers;

  /// The words of the messages of a conversation that may go along, by their id.
  final Future<Map<String, String>> Function(String conversationId, List<String> messageIds)? words;

  final List<ManagedWhatsappGroup> _groups;
  final List<WhatsappLeaver> _leavers;

  /// The group each tied conversation goes on in.
  final Map<String, String> _tied;
  final Set<(String, String)> _joined = {};
  final Set<(String, String, int)> _broken = {};
  final Map<String, WhatsappGroupSaved> _done = {};

  /// The groups the caller may see and open.
  Future<List<ManagedWhatsappGroup>> _mine() async {
    await ready?.call();
    if (me() == null) return const [];
    return [for (final group in _groups) if (group.inUse && group.link.isNotEmpty && isMeant(group.audience)) group];
  }

  @override
  Future<List<MyWhatsappGroup>> mine(String workspaceId) async => [
    for (final group in await _mine())
      MyWhatsappGroup(
        id: group.id,
        name: group.name,
        purpose: group.purpose,
        link: group.link,
        linkVersion: group.linkVersion,
        openToEverybody: group.audience.kind == WhatsappAudienceKind.everybody,
        audience: group.audience.id == null ? null : group.audience,
        joined: _joined.contains((group.id, me()!)),
        broken: _broken.contains((group.id, me()!, group.linkVersion)),
      ),
  ];

  /// The group [groupId] when it is meant for the caller; one refusal for every other case.
  Future<ManagedWhatsappGroup> _meant(String groupId) async {
    final group = (await _mine()).where((group) => group.id == groupId).firstOrNull;
    if (group == null) throw const WhatsappGroupRefused(WhatsappGroupProblem.unknownGroup);
    return group;
  }

  @override
  Future<OpenedWhatsappGroup> open(String workspaceId, String groupId) async {
    final group = await _meant(groupId);
    return (id: group.id, name: group.name, purpose: group.purpose, link: group.link, linkVersion: group.linkVersion);
  }

  @override
  Future<void> markJoined(String workspaceId, String groupId, {required String requestId, required bool joined}) async {
    final mark = ((await _meant(groupId)).id, me()!);
    joined ? _joined.add(mark) : _joined.remove(mark);
  }

  @override
  Future<bool> markBroken(String workspaceId, String groupId, {required String requestId, required bool broken, required int linkVersion}) async {
    final group = await _meant(groupId);
    if (broken && group.linkVersion != linkVersion) return false;
    final mark = (group.id, me()!, linkVersion);
    broken ? _broken.add(mark) : _broken.remove(mark);
    return true;
  }

  /// Refuses whoever does not manage the groups.
  Future<void> _guard() async {
    await ready?.call();
    if (!manages()) throw const WhatsappGroupRefused(WhatsappGroupProblem.notAllowed);
  }

  @override
  Future<List<ManagedWhatsappGroup>> all(String workspaceId) async {
    await _guard();
    return [
      for (final group in _groups)
        _with(group, reports: _broken.where((mark) => mark.$1 == group.id && mark.$3 == group.linkVersion).length),
    ];
  }

  @override
  Future<WhatsappGroupSaved> save(
    String workspaceId, {
    required String? groupId,
    required String requestId,
    required Map<String, Object?> seen,
    required Map<String, Object?> changes,
  }) async {
    await _guard();
    if (_done[requestId] case final done?) return done;
    final at = _groups.indexWhere((group) => group.id == groupId);
    if (groupId != null && at < 0) throw const WhatsappGroupRefused(WhatsappGroupProblem.unknownGroup);
    final was = at < 0 ? ManagedWhatsappGroup(id: 'whatsapp-group-${_done.length + 1}-${_groups.length + 1}', name: '', link: '') : _groups[at];
    if (at >= 0) {
      SeenChanges(seen: seen, changed: changes).refuseMoved(WhatsappGroupDraft.of(was).toColumns(), compared: whatsappColumnText);
    }
    final link = changes['link'] as String? ?? was.link;
    final now = ManagedWhatsappGroup(
      id: was.id,
      name: changes['name'] as String? ?? was.name,
      purpose: changes['purpose'] as String? ?? was.purpose,
      link: link,
      audience: changes['audience'] == null ? was.audience : whatsappAudienceOf(changes['audience']),
      inUse: changes['in_use'] as bool? ?? was.inUse,
      olderApps: was.olderApps,
      linkVersion: at >= 0 && link != was.link ? was.linkVersion + 1 : was.linkVersion,
    );
    at < 0 ? _groups.add(now) : _groups[at] = now;
    await _tellOlderApps(workspaceId);
    return _done[requestId] = (
      id: now.id,
      becameRestricted:
          at >= 0 && was.audience.kind == WhatsappAudienceKind.everybody && was.link.isNotEmpty && now.audience.kind != WhatsappAudienceKind.everybody,
    );
  }

  @override
  Future<void> arrange(String workspaceId, List<String> groupIds) async {
    await _guard();
    if (groupIds.length != _groups.length || !groupIds.toSet().containsAll(_groups.map((group) => group.id))) {
      throw const WhatsappGroupRefused(WhatsappGroupProblem.listChanged);
    }
    _groups.sort((a, b) => groupIds.indexOf(a.id).compareTo(groupIds.indexOf(b.id)));
  }

  @override
  Future<void> chooseForOlderApps(String workspaceId, String? groupId) async {
    await _guard();
    for (final (i, group) in _groups.indexed) {
      _groups[i] = _with(group, olderApps: group.id == groupId);
    }
    await _tellOlderApps(workspaceId);
  }

  @override
  Future<void> delete(String workspaceId, String groupId) async {
    await _guard();
    _groups.removeWhere((group) => group.id == groupId);
    await _tellOlderApps(workspaceId);
  }

  /// Older apps see the marked group while it is in use and for everybody; no other group takes its place.
  Future<void> _tellOlderApps(String workspaceId) async {
    final shown = _groups.where((g) => g.olderApps && g.inUse && g.audience.kind == WhatsappAudienceKind.everybody).firstOrNull;
    await onOlderLink?.call(workspaceId, shown?.link ?? '');
  }

  /// [group] with another mark for older apps, or with the number of its [reports].
  static ManagedWhatsappGroup _with(ManagedWhatsappGroup group, {bool? olderApps, int? reports}) => ManagedWhatsappGroup(
    id: group.id,
    name: group.name,
    purpose: group.purpose,
    link: group.link,
    audience: group.audience,
    inUse: group.inUse,
    olderApps: olderApps ?? group.olderApps,
    linkVersion: group.linkVersion,
    linkOk: group.linkOk,
    reports: reports ?? group.reports,
  );

  @override
  Future<ConversationWhatsapp> ofConversation(String conversationId) async {
    final mine = {for (final group in await _mine()) group.id};
    final tied = _groups.where((group) => group.id == _tied[conversationId]).firstOrNull;
    final choices = [
      if (me() != null && administers(conversationId))
        for (final group in _groups)
          if (group.inUse && group.link.isNotEmpty && (manages() || mine.contains(group.id))) (id: group.id, name: group.name),
    ];
    final mayTie = choices.isNotEmpty && (tied == null || manages() || mine.contains(tied.id));
    return ConversationWhatsapp(
      group: tied != null && mine.contains(tied.id) ? (id: tied.id, name: tied.name) : null,
      mayTie: mayTie,
      tied: mayTie && tied != null ? (id: tied.id, name: tied.name, inUse: tied.inUse) : null,
      choices: mayTie ? choices : const [],
    );
  }

  @override
  Future<void> tieConversation(String conversationId, {required String? groupId, required String? seen}) async {
    final now = await ofConversation(conversationId);
    if (!now.mayTie || (groupId != null && !now.choices.any((choice) => choice.id == groupId))) {
      throw const WhatsappGroupRefused(WhatsappGroupProblem.unknownGroup);
    }
    if (now.tied?.id != seen) throw const WhatsappGroupRefused(WhatsappGroupProblem.listChanged);
    groupId == null ? _tied.remove(conversationId) : _tied[conversationId] = groupId;
  }

  @override
  Future<Map<String, String>> wordsAlong(String conversationId, List<String> messageIds) async => await words?.call(conversationId, messageIds) ?? const {};

  @override
  Future<List<WhatsappLeaver>> toTakeOut(String workspaceId) async {
    await ready?.call();
    if (!manages()) throw const WhatsappGroupRefused(WhatsappGroupProblem.notAllowed);
    return [..._leavers];
  }

  @override
  Future<void> takenOut(String workspaceId, String leaverId) async {
    if (!manages()) throw const WhatsappGroupRefused(WhatsappGroupProblem.notAllowed);
    _leavers.removeWhere((leaver) => leaver.id == leaverId);
  }
}
