// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/core/notifications/notification_service.dart';

/// Captures reminder scheduling for assertions.
class FakeNotificationService implements NotificationService {
  final rescheduleCalls = <List<ReminderRequest>>[];

  List<ReminderRequest> get lastReminders =>
      rescheduleCalls.isEmpty ? const [] : rescheduleCalls.last;

  @override
  Future<void> rescheduleCheckInReminders(
    List<ReminderRequest> reminders,
  ) async {
    rescheduleCalls.add(reminders);
  }

  final shown = <({String title, String body})>[];

  /// The payload of each shown notification, in the same order (#2559).
  final payloads = <String?>[];

  @override
  Future<void> showNow({
    required String title,
    required String body,
    String? payload,
  }) async {
    shown.add((title: title, body: body));
    payloads.add(payload);
  }

  int permissionRequests = 0;

  @override
  Future<bool?> requestPermission() async {
    permissionRequests++;
    return true;
  }

  @override
  Future<bool?> notificationsEnabled() async => enabled;

  /// What the device answers when asked whether it shows notifications.
  bool? enabled = true;

  /// Whether the device can still be asked.
  bool askable = true;

  @override
  Future<bool> canAskForPermission() async => askable;

  /// Every syncPendingNotifications call (#432); last = current mirror.
  final pendingSyncs = <List<PendingNotice>>[];

  @override
  Future<void> syncPendingNotifications(List<PendingNotice> notices) async {
    pendingSyncs.add(notices);
  }
}
