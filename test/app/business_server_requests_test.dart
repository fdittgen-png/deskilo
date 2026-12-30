// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business on a connected server is asked on that server, also when the person's own server holds a business of the same
// id: its public page, its inquiries, its groups, what is shown of the administrators and who is employed.
import 'package:deskilo/features/directory/providers/directory_providers.dart';
import 'package:deskilo/features/directory/providers/message_marks_providers.dart';
import 'package:deskilo/features/directory/providers/messenger_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/two_servers.dart';

/// What each page asks: the function on the server, and the request as the page makes it.
final _asks = <String, (String, Future<Object?> Function(TwoServers))>{
  'the public page': (
    'my_workspace_public_page',
    (s) => s.container.read(publicationActionsProvider(sameBusiness)).ownPage(sameBusiness),
  ),
  'the inquiries': ('workspace_inquiries', (s) => s.container.read(workspaceInquiriesProvider(sameBusiness).future)),
  'whether administrators are shown': ('my_admin_visibility', (s) => s.container.read(adminVisibilityProvider(sameBusiness).future)),
  'what a group of the business says of itself': (
    'conversation_details',
    (s) => s.container.read(conversationDetailsProvider('conversation-1').future),
  ),
  'whom a message in the business reached': ('message_info', (s) => s.container.read(messageReachProvider('message-1').future)),
  'who is employed': ('member_employment_status', (s) => s.container.read(employmentStatusProvider('member-1').future)),
};

/// The names of the servers that were asked [function].
List<String> _askedAt(TwoServers s, String function) => [for (final server in s.all) if (server.of(function).isNotEmpty) server.name];

/// Makes the request; an answer the played server cannot give in full is not what is asked here.
Future<void> _ask(TwoServers s, Future<Object?> Function(TwoServers) request) async {
  try {
    await request(s);
  } on Object catch (_) {
    // the server that was reached is the answer
  }
}

void main() {
  for (final MapEntry(key: page, value: (function, request)) in _asks.entries) {
    test('$page of a business on a connected server is asked there', () async {
      final s = await TwoServers.start();
      await s.open(s.two);
      await _ask(s, request);
      expect(_askedAt(s, function), ['two']);
    });

    test('$page of a business on the own server is asked there', () async {
      final s = await TwoServers.start();
      await _ask(s, request);
      expect(_askedAt(s, function), ['root']);
    });
  }
}
