// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

import 'browser_notices.dart';

/// The answer the browser keeps for this page; null where the browser knows no notifications (Safari on a phone, for a
/// page that is not on the home screen).
BrowserNoticeAnswer? readBrowserNoticeAnswer() => !_known
    ? null
    : switch (web.Notification.permission) {
        'granted' => BrowserNoticeAnswer.allowed,
        'denied' => BrowserNoticeAnswer.refused,
        _ => BrowserNoticeAnswer.notAsked,
      };

/// Lets the browser ask the person. Call it from a tap: browsers drop the question otherwise.
Future<void> askBrowserForNotices() async {
  if (_known) await web.Notification.requestPermission().toDart;
}

/// Whether this browser has notifications at all; touching the class where it is missing throws.
bool get _known => globalContext.has('Notification');
