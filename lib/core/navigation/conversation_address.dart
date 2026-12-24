// SPDX-License-Identifier: AGPL-3.0-or-later

/// The address of the conversation [id] between two accounts of this installation, in the person's own messages. The
/// messenger reads it as its link to one conversation: this server, the kind of the conversation, its id.
String accountConversationAddress(String id) =>
    Uri(path: '/me/messages', queryParameters: {'conversation': '|account|$id'}).toString();
