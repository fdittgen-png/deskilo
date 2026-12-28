// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups in memory, for the Demo and the tests: the server's rules over a list, and nothing that opens outside.
import '../domain/whatsapp_group.dart';
import 'whatsapp_group_rows.dart';

/// Keeps the groups of one business in memory.
class InMemoryWhatsappGroups implements WhatsappGroupRepository {
  InMemoryWhatsappGroups(List<ManagedWhatsappGroup> groups, {required this.me, required this.isMeant, required this.manages, this.onOlderLink})
    : _groups = [...groups];

  /// The caller's membership while it is active.
  final String? Function() me;

  /// Whether a group is for the caller now.
  final bool Function(WhatsappAudience audience) isMeant;

  /// Whether the caller manages the groups.
  final bool Function() manages;

  /// Told what older apps see after a change: the link of the marked group, or nothing.
  final Future<void> Function(String workspaceId, String link)? onOlderLink;

  final List<ManagedWhatsappGroup> _groups;
  final Set<(String, String)> _joined = {};
  final Set<(String, String, int)> _broken = {};
  final Map<String, WhatsappGroupSaved> _done = {};

  /// The groups the caller may see and open.
  Iterable<ManagedWhatsappGroup> get _mine =>
      me() == null ? const [] : _groups.where((group) => group.inUse && group.link.isNotEmpty && isMeant(group.audience));

  @override
  Future<List<MyWhatsappGroup>> mine(String workspaceId) async => [
    for (final group in _mine)
      MyWhatsappGroup(
        id: group.id,
        name: group.name,
        purpose: group.purpose,
        link: group.link,
        linkVersion: group.linkVersion,
        openToEverybody: group.audience.kind == WhatsappAudienceKind.everybody,
        joined: _joined.contains((group.id, me()!)),
        broken: _broken.contains((group.id, me()!, group.linkVersion)),
      ),
  ];

  /// The group [groupId] when it is meant for the caller; one refusal for every other case.
  ManagedWhatsappGroup _meant(String groupId) {
    final group = _mine.where((group) => group.id == groupId).firstOrNull;
    if (group == null) throw StateError('there is no such group for you');
    return group;
  }

  @override
  Future<String> open(String workspaceId, String groupId) async => _meant(groupId).link;

  @override
  Future<void> markJoined(String workspaceId, String groupId, {required String requestId, required bool joined}) async {
    final mark = (_meant(groupId).id, me()!);
    joined ? _joined.add(mark) : _joined.remove(mark);
  }

  @override
  Future<bool> markBroken(String workspaceId, String groupId, {required String requestId, required bool broken, required int linkVersion}) async {
    if (broken && _meant(groupId).linkVersion != linkVersion) return false;
    final mark = (_meant(groupId).id, me()!, linkVersion);
    broken ? _broken.add(mark) : _broken.remove(mark);
    return true;
  }

  /// Refuses whoever does not manage the groups.
  void _guard() {
    if (!manages()) throw StateError('not allowed to manage the WhatsApp groups');
  }

  @override
  Future<List<ManagedWhatsappGroup>> all(String workspaceId) async {
    _guard();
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
    _guard();
    if (_done[requestId] case final done?) return done;
    final at = _groups.indexWhere((group) => group.id == groupId);
    if (groupId != null && at < 0) throw StateError('there is no such group');
    final was = at < 0 ? ManagedWhatsappGroup(id: 'whatsapp-group-${_done.length + 1}-${_groups.length + 1}', name: '', link: '') : _groups[at];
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
  Future<void> order(String workspaceId, List<String> groupIds) async {
    _guard();
    if (groupIds.length != _groups.length || !groupIds.toSet().containsAll(_groups.map((group) => group.id))) {
      throw StateError('the WhatsApp groups changed meanwhile');
    }
    _groups.sort((a, b) => groupIds.indexOf(a.id).compareTo(groupIds.indexOf(b.id)));
  }

  @override
  Future<void> chooseForOlderApps(String workspaceId, String? groupId) async {
    _guard();
    for (final (i, group) in _groups.indexed) {
      _groups[i] = _with(group, olderApps: group.id == groupId);
    }
    await _tellOlderApps(workspaceId);
  }

  @override
  Future<void> delete(String workspaceId, String groupId) async {
    _guard();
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
}
