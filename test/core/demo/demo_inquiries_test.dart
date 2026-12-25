// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A stranger's inquiry stands in the inbox of a host and in the list of the business it was sent to: one letter, two places
// to find it.
import 'package:deskilo/core/demo/seed/demo_network_seed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the inquiry in the inbox is one of the inquiries of its business', () async {
    final messenger = demoMessenger(DateTime.utc(2026, 5, 13, 9));
    final inbox = messenger.inboxRows.singleWhere((row) => row['context_kind'] == 'inquiry_in');
    final listed = (await messenger.workspaceInquiries(inbox['workspace_id'] as String)).single;
    expect(listed.id, inbox['context_id']);
    expect(listed.requesterName, inbox['title']);
    expect(listed.lastBody, inbox['last_body']);
    expect(listed.unread, 1);
    expect(await messenger.workspaceInquiries('another'), isEmpty);
  });
}
