// SPDX-License-Identifier: AGPL-3.0-or-later
import 'browser_notices.dart';

/// The answer the browser keeps for this page; null where there is no page, or where the browser knows no notifications.
BrowserNoticeAnswer? readBrowserNoticeAnswer() => null;

/// Lets the browser ask the person; nothing to ask without a page.
Future<void> askBrowserForNotices() async {}
