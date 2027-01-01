// SPDX-License-Identifier: AGPL-3.0-or-later
import '../core/notifications/deferred_notification_service.dart';
import '../core/notifications/notification_taps.dart';

/// What the start hands to the whole app.
typedef AppStart = ({DeferredNotificationService notifications, NotificationTaps taps, Uri? address});
