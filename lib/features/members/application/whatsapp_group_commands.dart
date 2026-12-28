// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Everything a person or a manager does with a WhatsApp group: the one way from the pages to the server.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ids/request_id.dart';
import '../domain/whatsapp_group.dart';
import '../providers/whatsapp_group_providers.dart';

/// The commands about the groups of the business the app works with.
final whatsappGroupCommandsProvider = Provider<WhatsappGroupCommands>(
  (ref) => WhatsappGroupCommands(ref.watch(whatsappGroupRepositoryProvider)),
  name: 'whatsappGroupCommandsProvider',
);

/// What can be done with the groups. A refusal comes as the error the domain names; the pages say it in words.
class WhatsappGroupCommands {
  const WhatsappGroupCommands(this._groups);

  final WhatsappGroupRepository _groups;

  /// The invitation of a group as it is at this moment, or null when it is no address: the address itself is never part of an error.
  Future<Uri?> invitation(String workspaceId, String groupId) async => Uri.tryParse((await _groups.open(workspaceId, groupId)).link);

  /// Says or takes back that the person is in the group.
  Future<void> sayJoined(String workspaceId, String groupId, {required bool joined}) =>
      _groups.markJoined(workspaceId, groupId, requestId: newRequestId(), joined: joined);

  /// Says or takes back that the link [linkVersion] does not work; false when the group has another link by now.
  Future<bool> sayBroken(String workspaceId, String groupId, {required bool broken, required int linkVersion}) =>
      _groups.markBroken(workspaceId, groupId, requestId: newRequestId(), broken: broken, linkVersion: linkVersion);

  /// Saves the [changes] of a group, each of which was [seen] so. The form keeps [requestId] for the same content sent again.
  Future<WhatsappGroupSaved> save(
    String workspaceId, {
    required String? groupId,
    required String requestId,
    required Map<String, Object?> seen,
    required Map<String, Object?> changes,
  }) => _groups.save(workspaceId, groupId: groupId, requestId: requestId, seen: seen, changes: changes);

  /// Puts all groups in the order of [groupIds].
  Future<void> arrange(String workspaceId, List<String> groupIds) => _groups.arrange(workspaceId, groupIds);

  /// Chooses the group older versions of the app show; none with null.
  Future<void> chooseForOlderApps(String workspaceId, String? groupId) => _groups.chooseForOlderApps(workspaceId, groupId);

  /// Deletes a group with what people said of it.
  Future<void> delete(String workspaceId, String groupId) => _groups.delete(workspaceId, groupId);

  /// Ties a conversation to [groupId], or to none, when it is still tied to [seen].
  Future<void> tieConversation(String conversationId, {required String? groupId, required String? seen}) =>
      _groups.tieConversation(conversationId, groupId: groupId, seen: seen);

  /// The words of those of [messageIds] that may go along to WhatsApp, as they are at this moment.
  Future<Map<String, String>> wordsAlong(String conversationId, List<String> messageIds) => _groups.wordsAlong(conversationId, messageIds);

  /// Says that somebody was taken out of a group in WhatsApp.
  Future<void> takenOut(String workspaceId, String leaverId) => _groups.takenOut(workspaceId, leaverId);
}
