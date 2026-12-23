// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'notice_device.g.dart';

/// What shows the notifications to the person, and so whose setting lets them through. A browser is one of its own,
/// whatever it runs on: it keeps an answer per page and does not ask twice.
enum NoticeDevice { browser, android, iphone, desktop }

/// The device this build runs on. The only place that decides it; a test sets it here.
@Riverpod(keepAlive: true)
NoticeDevice noticeDevice(Ref ref) => kIsWeb
    ? NoticeDevice.browser
    : switch (defaultTargetPlatform) {
        TargetPlatform.android || TargetPlatform.fuchsia => NoticeDevice.android,
        TargetPlatform.iOS => NoticeDevice.iphone,
        TargetPlatform.macOS || TargetPlatform.windows || TargetPlatform.linux => NoticeDevice.desktop,
      };
