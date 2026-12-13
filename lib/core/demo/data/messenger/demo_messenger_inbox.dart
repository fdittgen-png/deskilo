// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the inbox: its rows as the signed-in person sees them, a conversation's flags and unread mark, the message
// requests waiting for an answer (0388), and a workspace's hosts.
import 'demo_messenger_book.dart';
import 'demo_messenger_domain.dart';
import 'demo_messenger_rules.dart';

class DemoMessengerInbox {
  DemoMessengerInbox(this._b);

  final DemoMessengerBook _b;

  List<Map<String, Object?>> rows() {
    _b.guard();
    final visible = _b.inboxVisible;
    final all = [..._b.inboxRows, ...?_b.liveInboxRows?.call()];
    return visible == null ? all : all.where(visible).toList();
  }

  void setFlags(
    String conversation, {
    bool? pinned,
    bool? muted,
    bool? archived,
  }) {
    _b.guard();
    for (final row in _b.inboxRows) {
      if (row['context_id'] == conversation) {
        demoApplyFlags(row, pinned: pinned, muted: muted, archived: archived);
      }
    }
    _b.flagLog.add('flags:$conversation');
  }

  void markUnread(String conversation) {
    _b.guard();
    for (final row in _b.inboxRows) {
      if (row['context_id'] == conversation && (row['unread'] ?? 0) == 0) {
        row['unread'] = 1;
      }
    }
    _b.flagLog.add('unread:$conversation');
  }

  List<MessageRequest> requests() {
    _b.guard();
    // #4845 -- a request is for the hosts, who answer it; a member decides nothing.
    if (_b.seesRequests?.call() == false) return const [];
    return List.of(_b.requests);
  }

  void respond(String conversation, {required bool accept}) {
    _b.guard();
    _b.requests.removeWhere((r) => r.conversationId == conversation);
    _b.requestLog.add('$conversation:${accept ? 'accept' : 'ignore'}');
  }

  List<HostRosterEntry> hostRoster(String workspace) {
    _b.guard();
    return _b.roster[workspace] ?? const [];
  }
}
