// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Orders of linked businesses that nobody answered wait for a person as the other lists do.
import 'package:deskilo/features/me/domain/my_waiting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('orders of linked businesses are counted, and the oldest of all lists is kept', () {
    final waiting = BusinessWaiting.fromJson(const {
      'workspace_id': 'ws',
      'invoices': {'count': 1, 'since': '2026-12-20T09:00:00Z'},
      'orders': {'count': 2, 'since': '2026-12-18T09:00:00Z'},
    });
    expect(waiting.count, 3);
    expect(waiting.since, DateTime.utc(2026, 12, 18, 9));
  });

  test('a connection with a business on another server is counted, also without a day', () {
    final waiting = BusinessWaiting.fromJson(const {
      'workspace_id': 'ws',
      'other_servers': {'count': 2, 'since': null},
    });
    expect(waiting.count, 2);
    expect(waiting.since, isNull);
  });
}
