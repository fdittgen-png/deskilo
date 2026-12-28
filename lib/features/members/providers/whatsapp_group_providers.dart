// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups of the selected business: where they are read and written, and the ones meant for the person.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/whatsapp_group.dart';

/// The table of the groups, for whoever has written one.
const whatsappGroupsTable = 'whatsapp_groups';

/// Where the groups are read and written: the app puts the server of the selected business here, the Demo its own memory.
final whatsappGroupRepositoryProvider = Provider<WhatsappGroupRepository>(
  (ref) => throw UnimplementedError('the WhatsApp groups are wired by the app'),
  name: 'whatsappGroupRepositoryProvider',
);

/// The groups of a business meant for the person who is signed in.
final myWhatsappGroupsProvider = FutureProvider.autoDispose.family<List<MyWhatsappGroup>, String>(
  (ref, workspaceId) => ref.watch(whatsappGroupRepositoryProvider).mine(workspaceId),
  name: 'myWhatsappGroupsProvider',
);

/// One group as the server gives it now: asked again each time its page is opened, and never kept after it.
final openedWhatsappGroupProvider = FutureProvider.autoDispose.family<OpenedWhatsappGroup, ({String workspaceId, String groupId})>(
  (ref, key) => ref.watch(whatsappGroupRepositoryProvider).open(key.workspaceId, key.groupId),
  name: 'openedWhatsappGroupProvider',
);

/// The business whose choices are asked for, and the language its roles are named in.
typedef WhatsappChoicesOf = ({String workspaceId, String language});

/// What a group can be for in a business; the app reads it from the roles, activities, classes, courses and sites there are.
final whatsappAudienceChoicesProvider = FutureProvider.autoDispose.family<WhatsappAudienceChoices, WhatsappChoicesOf>(
  (ref, of) => throw UnimplementedError('what a WhatsApp group can be for is wired by the app'),
  name: 'whatsappAudienceChoicesProvider',
);

/// All groups of a business, for those who manage them.
final managedWhatsappGroupsProvider = FutureProvider.autoDispose.family<List<ManagedWhatsappGroup>, String>(
  (ref, workspaceId) => ref.watch(whatsappGroupRepositoryProvider).all(workspaceId),
  name: 'managedWhatsappGroupsProvider',
);

/// The group a conversation goes on in, as the person may know of it.
final conversationWhatsappProvider = FutureProvider.autoDispose.family<ConversationWhatsapp, String>(
  (ref, conversationId) => ref.watch(whatsappGroupRepositoryProvider).ofConversation(conversationId),
  name: 'conversationWhatsappProvider',
);

/// Who is to be taken out of a group of a business, for those who manage the groups.
final whatsappLeaversProvider = FutureProvider.autoDispose.family<List<WhatsappLeaver>, String>(
  (ref, workspaceId) => ref.watch(whatsappGroupRepositoryProvider).toTakeOut(workspaceId),
  name: 'whatsappLeaversProvider',
);
