// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the Demo messenger's one in-memory server: the threads, the inbox rows, what each act recorded, and the
// switches a test turns. The repository extends it, so a test reads and sets these on the repository as before; the
// units under messenger/ act on it.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../codes/dk_code.dart';
import 'demo_messenger_domain.dart';
import 'demo_messenger_rules.dart';

class DemoMessengerBook {
  DemoMessengerBook({
    DateTime? now,
    String me = 'Me',
    String Function()? actingName,
  }) : now = now ?? DateTime.utc(2026, 7, 15, 9),
       _me = actingName ?? (() => me);
  final DateTime now;
  final String Function() _me;
  String get me => _me(); // #3293: messages are signed with the persona's name

  /// `my_inbox` rows.
  final inboxRows = <Map<String, dynamic>>[];

  /// #2405 -- which rows the signed-in person's inbox answers with, as the server answers `my_inbox` per account;
  /// null shows every row.
  bool Function(Map<String, dynamic> row)? inboxVisible;

  /// #4845 -- the spaces' names by id, as `my_inbox` titles an inquiry (0572: the space's name).
  final spaceNames = <String, String>{};

  /// #4845 -- the hosts' answer to a first inquiry, by space: the Demo answers, as its guide says.
  final inquiryAnswers = <String, ({String host, String body})>{};

  /// Refuses a message into a conversation of the space while its members do not write to each other; null: never.
  void Function()? requireSpaceMessages;

  /// #4845 -- whether the person looking may answer message requests (the hosts); null: everyone.
  bool Function()? seesRequests;

  /// #4839 -- rows read from a space's conversations at each call, as the signed-in person sees them now.
  List<Map<String, Object?>> Function()? liveInboxRows;

  // ── groups of people (0384) ──
  final groups = <String, AccountGroupInfo>{};
  final groupRoster = <String, List<GroupMember>>{};
  final groupLog = <String>[];
  final groupSharedIn = <String, List<({String id, String name})>>{};
  GroupReach? groupReachResult;

  // ── a conversation's details and marks ──
  final details = <String, ConversationDetails>{};
  final adminChanges = <({String conversation, String member, bool admin})>[];
  MessageReach? reach;

  /// Marks by `<context wire>|<context id>`; the fake also records writes.
  final marksByContext = <String, MessageMarks>{};
  final reactions = <({MessageKind kind, String id, String? emoji})>[];
  final edits = <({MessageKind kind, String id, String body})>[];
  final starredIds = <String>{};

  /// The workspaces shared with a person (0381), by user id.
  final shared = <String, List<({String id, String name})>>{};

  /// Messages per `<context kind>|<context id>`, newest first.
  final threads = <String, List<ContextMessage>>{};
  final roster = <String, List<HostRosterEntry>>{};
  final inquiries = <InquirySummary>[];
  final events = <String, List<MessageEvent>>{};
  final reads = <String>[];
  final captures = <String>[];
  final forwards = <({String messageId, String target})>[];
  final deleted = <String>[];
  final closed = <String>[];
  bool fail = false;

  /// The server's refusal for the next forward, word for word (0316).
  String? refuseForward;

  /// The requests waiting for an answer and the answers given (0388).
  final requests = <MessageRequest>[];
  final requestLog = <String>[];

  /// The flags the fake keeps per workspace conversation, and the calls made.
  final flagLog = <String>[];

  int _ids = 0;

  /// The next number of the server's one counter: message ids and their minutes after [now].
  int nextNumber() => ++_ids;

  /// Every call refuses while the messenger is down.
  void guard() {
    if (fail) throw StateError('messenger unavailable');
  }

  /// A message of mine, numbered from the counter and stamped that many minutes after [now].
  ContextMessage message(
    String body, {
    required MessageKind kind,
    ForwardOrigin? origin,
    MessageNotice? notice,
  }) {
    final n = nextNumber();
    return ContextMessage(
      id: 'msg-$n',
      kind: kind,
      body: body,
      mine: true,
      authorName: me,
      createdAt: now.add(Duration(minutes: n)),
      forwardedFrom: origin,
      notice: notice,
    );
  }

  /// The sends that were carried out, by their request id: to whom and with which text.
  final _sent = <String, ({String to, String body})>{};

  /// Whether [request] was carried out before; if not, it is remembered now. Refused as the server refuses it when the
  /// request stands for another person, group or text.
  bool sentBefore(String request, String to, String body) {
    final stands = _sent[request];
    if (stands == null) {
      _sent[request] = (to: to, body: body);
      return false;
    }
    if (stands != (to: to, body: body)) {
      throw const PostgrestException(message: 'request id already used for another message', code: DkCode.dkg07);
    }
    return true;
  }

  /// [message] posted at the top of the thread [key].
  void post(String key, ContextMessage message) =>
      (threads[key] ??= []).insert(0, message);

  /// The messages of the context [kind]/[id], newest first.
  List<ContextMessage> thread(MessageContextKind kind, String id) =>
      threads[demoThreadKey(kind, id)] ?? const [];

  ({String key, int index})? find(String messageId) =>
      demoFindMessage(threads, messageId);
}
