// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:web/web.dart' as web;

/// Whether the browser says it is online.
bool pageIsOnline() => web.window.navigator.onLine;

/// Reloads the page, which fetches the build now published, whole.
bool reloadPage() {
  web.window.location.reload();
  return true;
}
