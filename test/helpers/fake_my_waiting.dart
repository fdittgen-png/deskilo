// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/me/domain/my_waiting.dart';

/// What waits in the person's businesses, from memory: [rows], or [failure] while one is set. [reads] counts how often
/// it was asked.
class FakeMyWaiting implements MyWaitingPort {
  FakeMyWaiting([this.rows = const []]);

  List<BusinessWaiting> rows;
  Exception? failure;
  int reads = 0;

  @override
  Future<List<BusinessWaiting>> read() async {
    reads++;
    final refused = failure;
    if (refused != null) throw refused;
    return rows;
  }
}
