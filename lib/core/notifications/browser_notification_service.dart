// SPDX-License-Identifier: AGPL-3.0-or-later
import '../browser/browser_notices.dart';
import 'notification_service.dart';

/// The notifications of the web build. A page schedules no reminders and mirrors no pending requests, so those calls do
/// nothing; whether the browser lets DesKilo through, and whether it can still be asked, comes from the browser itself.
class BrowserNotificationService implements NotificationService {
  /// Reads and asks the page's browser; a test hands in its own two functions.
  const BrowserNotificationService({
    this._answer = readBrowserNoticeAnswer,
    this._ask = askBrowserForNotices,
  });

  final BrowserNoticeAnswer? Function() _answer;
  final Future<void> Function() _ask;

  @override
  Future<void> rescheduleCheckInReminders(List<ReminderRequest> reminders) async {}

  @override
  Future<void> syncPendingNotifications(List<PendingNotice> notices) async {}

  @override
  Future<void> showNow({required String title, required String body, String? payload}) async {}

  @override
  Future<bool?> requestPermission() async {
    if (_answer() == BrowserNoticeAnswer.notAsked) await _ask();
    return notificationsEnabled();
  }

  @override
  Future<bool?> notificationsEnabled() async => switch (_answer()) {
    null => null,
    final answer => answer == BrowserNoticeAnswer.allowed,
  };

  @override
  Future<bool> canAskForPermission() async => _answer() == BrowserNoticeAnswer.notAsked;
}
