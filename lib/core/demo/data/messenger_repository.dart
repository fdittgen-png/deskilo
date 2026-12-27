// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1824 -- the messenger on one in-memory server. It keeps the rules the server keeps, because the widget tests read
// their outcome from here. #2556: [DemoInboxPages] pages it.
//
// #4718 -- the facade over small units under messenger/: the pure rules (demo_messenger_rules.dart), the server's
// state (demo_messenger_book.dart, which this class extends), and one class per concern: the groups
// (demo_messenger_groups.dart), a conversation's details and marks (demo_messenger_conversations.dart), the inbox
// (demo_messenger_inbox.dart), the inquiries (demo_messenger_inquiries.dart), the forwards
// (demo_messenger_forwards.dart) and the direct conversations (demo_messenger_direct.dart). The directory's domain
// comes in through one door (demo_messenger_domain.dart).
import '../../../features/directory/domain/whatsapp_handover.dart';
import 'demo_account_blocks.dart';
import 'demo_inbox_pages.dart';
import 'messenger/demo_messenger_book.dart';
import 'messenger/demo_messenger_conversations.dart';
import 'messenger/demo_messenger_direct.dart';
import 'messenger/demo_messenger_domain.dart';
import 'messenger/demo_messenger_forwards.dart';
import 'messenger/demo_messenger_groups.dart';
import 'messenger/demo_messenger_inbox.dart';
import 'messenger/demo_messenger_inquiries.dart';
import 'messenger/demo_messenger_rules.dart';

class FakeMessengerRepository extends DemoMessengerBook
    with DemoInboxPages, DemoAccountBlocks
    implements MessengerRepository {
  FakeMessengerRepository({super.now, super.me, super.actingName});

  /// Where a context's messages are kept: `<context kind>|<context id>`.
  static String threadKey(MessageContextKind kind, String id) => demoThreadKey(kind, id);

  late final _groups = DemoMessengerGroups(this);
  late final _talk = DemoMessengerConversations(this);
  late final _inbox = DemoMessengerInbox(this);
  late final _inquiries = DemoMessengerInquiries(this);
  late final _forwards = DemoMessengerForwards(this);
  late final _direct = DemoMessengerDirect(this);

  @override
  void checkAvailable() => guard();

  // ── groups of people (messenger/demo_messenger_groups.dart) ──

  @override
  Future<String> createGroup(String title, List<String> users) async => _groups.create(title, users);

  @override
  Future<AccountGroupInfo> groupInfo(String group) async => _groups.info(group);

  @override
  Future<List<GroupMember>> groupMembers(String group) async => _groups.members(group);

  @override
  Future<void> addGroupMember(String group, String user) async => _groups.add(group, user);

  @override
  Future<void> removeGroupMember(String group, String user) async => _groups.remove(group, user);

  @override
  Future<void> leaveGroup(String group) async => _groups.leave(group);

  @override
  Future<void> setGroupMeta(String group, {String? title, String? description, bool? announceOnly}) async =>
      _groups.setMeta(group, title: title, description: description, announceOnly: announceOnly);

  @override
  Future<void> setGroupAdmin(String group, String user, {required bool admin}) async =>
      _groups.setAdmin(group, user, admin: admin);

  @override
  Future<List<ContextMessage>> groupMessages(String group, {DateTime? beforeAt, String? beforeId}) async =>
      _groups.messages(group);

  @override
  Future<String> sendGroupMessage(String group, String body, {required String requestId}) async =>
      _groups.send(group, body, requestId);

  @override
  Future<void> markGroupRead(String group) async => _groups.markRead(group);

  @override
  Future<void> deleteGroupMessage(String message) async => _groups.deleteMessage(message);

  @override
  Future<GroupReach> groupReach(String message) async => _groups.reach(message);

  @override
  Future<List<({String id, String name})>> groupSharedWorkspaces(String group) async =>
      _groups.sharedWorkspaces(group);

  // ── a conversation's details and marks (messenger/demo_messenger_conversations.dart) ──

  @override
  Future<ConversationDetails> conversationDetails(String id) async => _talk.details(id);

  @override
  Future<void> setConversationDetails(String id, {required String description, required bool announceOnly}) async =>
      _talk.setDetails(id, description: description, announceOnly: announceOnly);

  @override
  Future<void> setParticipantAdmin(String id, String memberId, {required bool admin}) async =>
      _talk.setAdmin(id, memberId, admin: admin);

  @override
  Future<MessageReach> messageReach(String messageId) async => _talk.reach(messageId);

  @override
  Future<MessageMarks> marks(String contextWire, String contextId) async => _talk.marks(contextWire, contextId);

  @override
  Future<void> react(MessageKind kind, String messageId, String? emoji) async => _talk.react(kind, messageId, emoji);

  @override
  Future<bool> toggleStar(MessageKind kind, String messageId) async => _talk.toggleStar(messageId);

  @override
  Future<void> edit(MessageKind kind, String messageId, String body) async => _talk.edit(kind, messageId, body);

  @override
  Future<List<StarredMessage>> starred() async => _talk.starred();

  @override
  Future<List<({String id, String name})>> sharedWorkspaces(String user) async => _talk.sharedWorkspaces(user);

  // ── the inbox (messenger/demo_messenger_inbox.dart) ──

  @override
  Future<List<Map<String, dynamic>>> inbox() async => _inbox.rows();

  @override
  Future<void> setConversationFlags(String conversation, {bool? pinned, bool? muted, bool? archived}) async =>
      _inbox.setFlags(conversation, pinned: pinned, muted: muted, archived: archived);

  @override
  Future<void> markConversationUnread(String conversation) async => _inbox.markUnread(conversation);

  @override
  Future<List<MessageRequest>> myMessageRequests() async => _inbox.requests();

  @override
  Future<void> respondToMessageRequest(String conversation, {required bool accept}) async =>
      _inbox.respond(conversation, accept: accept);

  @override
  Future<List<HostRosterEntry>> hostRoster(String workspace) async => _inbox.hostRoster(workspace);

  // ── the inquiries (messenger/demo_messenger_inquiries.dart) ──

  @override
  Future<String> startInquiry(String workspace, String body, {String? requestId}) async =>
      _inquiries.start(workspace, body, requestId: requestId);

  @override
  Future<String> sendInquiryMessage(String inquiry, String body, {String? requestId}) async =>
      _inquiries.reply(inquiry, body, requestId: requestId);

  @override
  Future<List<InquirySummary>> myInquiries() async => inquiries;

  @override
  Future<List<InquirySummary>> workspaceInquiries(String workspace) async => _inquiries.ofWorkspace(workspace);

  @override
  Future<List<ContextMessage>> inquiryMessages(String inquiry, {DateTime? beforeAt, String? beforeId}) async =>
      _inquiries.messages(inquiry);

  @override
  Future<void> markInquiryRead(String inquiry) async => reads.add(inquiry);

  @override
  Future<void> closeInquiry(String inquiry) async => closed.add(inquiry);

  // ── the forwards (messenger/demo_messenger_forwards.dart) ──

  @override
  Future<String> forward({
    required MessageKind kind,
    required String messageId,
    required MessageContextKind targetKind,
    required String targetId,
  }) async => _forwards.forward(kind, messageId, targetKind, targetId);

  @override
  Future<void> setForwardLock(MessageKind kind, String messageId, {required bool locked}) async =>
      _forwards.setLock(messageId, locked: locked);

  @override
  Future<List<MessageEvent>> history(MessageKind kind, String messageId) async => _forwards.history(messageId);

  @override
  Future<void> recordScreenCapture(MessageContextKind kind, String contextId) async =>
      _forwards.recordCapture(kind, contextId);

  /// What the Demo answers for every conversation; a number nobody has. A test sets another answer.
  WhatsappHandover whatsappAnswer = const WhatsappHandover(WhatsappState.ready, number: '+33639980001');

  @override
  Future<WhatsappHandover?> whatsappHandover(MessageContextKind kind, String contextId) async => whatsappAnswer;

  @override
  Future<void> noteWhatsappHandover(MessageContextKind kind, String contextId) async =>
      _forwards.noteWhatsapp(kind, contextId);

  @override
  Future<void> askForWhatsapp(
    MessageContextKind kind,
    String contextId,
    String body, {
    required String requestId,
  }) async =>
      _forwards.askWhatsapp(kind, contextId, body);

  // ── the direct conversations (messenger/demo_messenger_direct.dart) ──

  @override
  Future<List<ContextMessage>> accountMessages(String conversation, {DateTime? beforeAt, String? beforeId}) async =>
      _direct.accountMessages(conversation);

  /// Sends [body] to [person]; the first message opens their conversation under [title].
  Future<String> sendFirstMessage(String person, {required String title, required String body}) async =>
      _direct.sendFirst(person, title, body);

  @override
  Future<String> sendAccountMessage(String recipient, String body, {required String requestId}) async =>
      _direct.sendAccount(recipient, body, requestId);

  @override
  Future<void> markAccountConversationRead(String conversation) async => reads.add(conversation);

  @override
  Future<void> deleteAccountMessage(String message) async => _direct.deleteAccount(message);

  @override
  Future<List<ContextMessage>> spaceMessages(String conversation) async => _direct.spaceMessages(conversation);

  @override
  Future<void> sendSpaceMessage(String conversation, String body, {String? requestId}) async {
    // #5153 -- as send_conversation_message_v2: a request already answered is not written again.
    if (requestId != null && !_answeredSpaceRequests.add(requestId)) return;
    _direct.sendSpace(conversation, body);
  }

  final _answeredSpaceRequests = <String>{};

  @override
  Future<void> markSpaceConversationRead(String conversation) async => reads.add(conversation);
}
