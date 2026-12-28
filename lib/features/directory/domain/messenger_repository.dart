// SPDX-License-Identifier: AGPL-3.0-or-later
import 'account_group.dart';
import 'group_details.dart';
import 'inbox_sources.dart';
import 'message_marks.dart';
import 'messenger.dart';

/// #1824 — the context-bound messenger on ONE server.
///
/// One instance per server: the unified inbox asks every connected
/// server's instance and merges the answers (`mergeInboxes`). A forward
/// never crosses servers — the source and the target are written in one
/// transaction on the server both live on.
abstract interface class MessengerRepository {
  /// `my_inbox`: every conversation I take part in on this server.
  Future<List<Map<String, dynamic>>> inbox();

  /// #2556 — one page of this server's inbox in [role], newest first:
  /// `my_account_inbox_v1` at a personal home, `my_workspace_inbox_v1` at a
  /// workspace host. Throws [InboxSourceRefused] when the server has no such
  /// reader, does not play the role, refuses the cursor or answers
  /// something that is not a page of [role].
  Future<InboxSourcePage> inboxPage(InboxSourceRole role, {InboxCursor? before});

  // ── message requests (0388) ─────────────────────────────────────────
  /// The first messages waiting for my answer.
  Future<List<MessageRequest>> myMessageRequests();
  Future<void> respondToMessageRequest(String conversation, {required bool accept});

  // ── blocks (0387) ───────────────────────────────────────────────────
  /// The accounts I blocked on this server.
  Future<List<BlockedAccount>> myBlocks();
  Future<void> blockAccount(String user);
  Future<void> unblockAccount(String user);

  /// Pin / mute / archive of a workspace conversation, kept by the server
  /// (`set_conversation_prefs`); null leaves a flag as it is.
  Future<void> setConversationFlags(
    String conversation, {
    bool? pinned,
    bool? muted,
    bool? archived,
  });

  /// Marks a workspace conversation unread again (`mark_conversation_unread`).
  Future<void> markConversationUnread(String conversation);

  /// The workspaces I share with [user] (both active members): where the
  /// references of a conversation with them may point (0381).
  Future<List<({String id, String name})>> sharedWorkspaces(String user);

  // ── inquiries ─────────────────────────────────────────────────────
  Future<List<HostRosterEntry>> hostRoster(String workspace);
  /// Starts or continues my inquiry of [workspace]. [requestId] (#3745) is
  /// kept by the app until the outcome is known: a repeat with it answers
  /// the first outcome and writes nothing.
  Future<String> startInquiry(
    String workspace,
    String body, {
    String? requestId,
  });

  /// Replies in [inquiry]; [requestId] as for [startInquiry].
  Future<String> sendInquiryMessage(
    String inquiry,
    String body, {
    String? requestId,
  });
  Future<List<InquirySummary>> myInquiries();
  Future<List<InquirySummary>> workspaceInquiries(String workspace);
  Future<List<ContextMessage>> inquiryMessages(
    String inquiry, {
    DateTime? beforeAt,
    String? beforeId,
  });
  Future<void> markInquiryRead(String inquiry);
  Future<void> closeInquiry(String inquiry);

  // ── what a chat does besides words (0382) ─────────────────────────
  /// Reactions, my stars and the edited messages of one context
  /// ([contextWire]: `conversation | account_conversation | inquiry`).
  Future<MessageMarks> marks(String contextWire, String contextId);
  Future<void> react(MessageKind kind, String messageId, String? emoji);
  Future<bool> toggleStar(MessageKind kind, String messageId);
  Future<void> edit(MessageKind kind, String messageId, String body);
  Future<List<StarredMessage>> starred();

  // ── groups of people (0384) ───────────────────────────────────────
  Future<String> createGroup(String title, List<String> users);
  Future<AccountGroupInfo> groupInfo(String group);
  Future<List<GroupMember>> groupMembers(String group);
  Future<void> addGroupMember(String group, String user);
  Future<void> removeGroupMember(String group, String user);
  Future<void> leaveGroup(String group);
  Future<void> setGroupMeta(
    String group, {
    String? title,
    String? description,
    bool? announceOnly,
  });
  Future<void> setGroupAdmin(String group, String user, {required bool admin});
  Future<List<ContextMessage>> groupMessages(
    String group, {
    DateTime? beforeAt,
    String? beforeId,
  });

  /// Sends [body] into [group] and answers the group. [requestId] is the send's own: repeated with it after a lost
  /// answer, the message is there once.
  Future<String> sendGroupMessage(String group, String body, {required String requestId});
  Future<void> markGroupRead(String group);
  Future<void> deleteGroupMessage(String message);
  Future<GroupReach> groupReach(String message);
  Future<List<({String id, String name})>> groupSharedWorkspaces(String group);

  // ── running a group (0383) ────────────────────────────────────────
  Future<ConversationDetails> conversationDetails(String conversationId);
  Future<void> setConversationDetails(
    String conversationId, {
    required String description,
    required bool announceOnly,
  });
  Future<void> setParticipantAdmin(
    String conversationId,
    String memberId, {
    required bool admin,
  });
  Future<MessageReach> messageReach(String messageId);

  // ── forwarding and history ────────────────────────────────────────
  Future<String> forward({
    required MessageKind kind,
    required String messageId,
    required MessageContextKind targetKind,
    required String targetId,
  });
  Future<void> setForwardLock(MessageKind kind, String messageId, {required bool locked});
  Future<List<MessageEvent>> history(MessageKind kind, String messageId);

  /// [kind] names the CONTEXT (`conversation | account_conversation |
  /// inquiry`), the words a forward target uses.
  Future<void> recordScreenCapture(MessageContextKind kind, String contextId);

  /// Whether the two of a conversation can go on in WhatsApp, and with which number; null when the installation that holds
  /// the conversation does not know the question yet. The answer also says which of [messages] may go along now, and with
  /// which words.
  Future<WhatsappHandover?> whatsappHandover(MessageContextKind kind, String contextId, {List<String>? messages});

  /// Shares the own WhatsApp number with the other one of the conversation, or takes it back.
  Future<void> shareWhatsapp(MessageContextKind kind, String contextId, {required bool on});

  /// With whom the person shares the own WhatsApp number; nobody on an installation that does not know such shares.
  Future<List<WhatsappShare>> whatsappShares();

  /// Takes the own WhatsApp number back from [user].
  Future<void> endWhatsappShare(String user);

  /// Leaves the line "went on in WhatsApp" in the conversation.
  Future<void> noteWhatsappHandover(MessageContextKind kind, String contextId);

  /// Asks the other one for a number with the message [body]; [requestId] makes a repeated call the same message.
  Future<void> askForWhatsapp(MessageContextKind kind, String contextId, String body, {required String requestId});

  // ── account messages ──────────────────────────────────────────────
  Future<List<ContextMessage>> accountMessages(
    String conversation, {
    DateTime? beforeAt,
    String? beforeId,
  });

  /// Sends [body] to [recipient] and answers the conversation it landed in. [requestId] is the send's own: repeated
  /// with it after a lost answer, the message is there once.
  Future<String> sendAccountMessage(String recipient, String body, {required String requestId});
  Future<void> markAccountConversationRead(String conversation);
  Future<void> deleteAccountMessage(String message);

  // ── a space conversation read from the unified inbox ──────────────
  Future<List<ContextMessage>> spaceMessages(String conversation);
  /// #5153 -- [requestId]: a send repeated after a lost answer is one message.
  Future<void> sendSpaceMessage(String conversation, String body, {String? requestId});
  Future<void> markSpaceConversationRead(String conversation);
}
