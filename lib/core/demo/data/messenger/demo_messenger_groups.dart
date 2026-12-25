// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the groups of people (0384): a group created with its roster, its members and admins changed, its details
// set, and its messages.
import 'demo_messenger_book.dart';
import 'demo_messenger_domain.dart';
import 'demo_messenger_rules.dart';

class DemoMessengerGroups {
  DemoMessengerGroups(this._b);

  final DemoMessengerBook _b;

  String create(String title, List<String> users) {
    _b.guard();
    final id = 'g-${_b.groups.length + 1}';
    _b.groups[id] = AccountGroupInfo(
      id: id,
      title: title,
      memberCount: users.length + 1,
      iAmAdmin: true,
    );
    _b.groupRoster[id] = [
      GroupMember(userId: 'me', name: _b.me, isAdmin: true),
      for (final u in users) GroupMember(userId: u, name: u),
    ];
    _b.groupLog.add('create:$title');
    return id;
  }

  AccountGroupInfo info(String group) {
    _b.guard();
    return _b.groups[group] ?? AccountGroupInfo(id: group, title: '');
  }

  List<GroupMember> members(String group) {
    _b.guard();
    return _b.groupRoster[group] ?? const [];
  }

  void add(String group, String user) {
    _b.guard();
    _b.groupLog.add('add:$user');
    _b.groupRoster[group] = [
      ...?_b.groupRoster[group],
      GroupMember(userId: user, name: user),
    ];
  }

  void remove(String group, String user) {
    _b.guard();
    _b.groupLog.add('remove:$user');
    _b.groupRoster[group] = [
      for (final m in _b.groupRoster[group] ?? <GroupMember>[])
        if (m.userId != user) m,
    ];
  }

  void leave(String group) {
    _b.guard();
    _b.groupLog.add('leave');
  }

  void setMeta(
    String group, {
    String? title,
    String? description,
    bool? announceOnly,
  }) {
    _b.guard();
    final g = _b.groups[group] ?? AccountGroupInfo(id: group, title: '');
    _b.groups[group] = demoGroupWithMeta(
      group,
      g,
      title: title,
      description: description,
      announceOnly: announceOnly,
    );
    _b.groupLog.add('meta');
  }

  void setAdmin(String group, String user, {required bool admin}) {
    _b.guard();
    _b.groupLog.add('admin:$user:$admin');
  }

  List<ContextMessage> messages(String group) {
    _b.guard();
    return _b.thread(MessageContextKind.accountGroup, group);
  }

  /// A message into [group], once for each [request]: the group.
  String send(String group, String body, String request) {
    _b.guard();
    if (_b.sentBefore(request, group, body)) return group;
    final key = demoThreadKey(MessageContextKind.accountGroup, group);
    _b.threads[key] = [
      _b.message(body, kind: MessageKind.groupMessage),
      ...?_b.threads[key],
    ];
    return group;
  }

  void markRead(String group) {
    _b.guard();
    _b.reads.add(group);
  }

  void deleteMessage(String message) {
    _b.guard();
    _b.deleted.add(message);
  }

  GroupReach reach(String message) {
    _b.guard();
    return _b.groupReachResult ?? const GroupReach();
  }

  List<({String id, String name})> sharedWorkspaces(String group) {
    _b.guard();
    return _b.groupSharedIn[group] ?? const [];
  }
}
