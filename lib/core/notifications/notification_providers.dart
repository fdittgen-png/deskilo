// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'notification_service.dart';

part 'notification_providers.g.dart';

/// Overridden in main() with the initialized [LocalNotificationService]
/// and in tests with a fake — there is no safe synchronous default.
@Riverpod(keepAlive: true)
NotificationService notificationService(Ref ref) =>
    throw UnimplementedError('override notificationServiceProvider');

/// System-level notification permission truth (#436): false = the device
/// suppresses every notification of this app; Settings names the fix.
@Riverpod(keepAlive: true)
Future<bool?> systemNotificationsEnabled(Ref ref) =>
    ref.watch(notificationServiceProvider).notificationsEnabled();

/// Whether asking the person can still change that; false after a browser was told no.
@Riverpod(keepAlive: true)
Future<bool> notificationsAskable(Ref ref) =>
    ref.watch(notificationServiceProvider).canAskForPermission();
