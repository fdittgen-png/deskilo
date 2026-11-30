// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3828 -- what the rest of the app needs from the help without the help screen itself: the asset names of the bundled
// guide and the support bundle's page. The help screen is a deferred library (help_gate.dart); whatever imports it
// plainly would bring its Markdown renderer back into the first download.
import 'package:flutter/foundation.dart';

import '../../../core/navigation/page_spec.dart';
import 'screens/support_bundle_screen.dart';

/// Locales the bundled help exists in; anything else falls back to English.
@visibleForTesting
const helpLocales = {'en', 'fr', 'de', 'es', 'it'};

/// The asset holding the compiled help for [languageCode]. The files are
/// generated from the wiki user guides by `tool/build_help.dart` — the
/// wiki is the single source of truth, the app ships an offline copy.
String helpAssetFor(String languageCode) =>
    'assets/help/${helpLocales.contains(languageCode) ? languageCode : 'en'}.md';

/// #1016 — the anchor map beside that guide.
String helpAnchorAssetFor(String languageCode) =>
    'assets/help/${helpLocales.contains(languageCode) ? languageCode : 'en'}'
    '.anchors.json';

/// #2388 — the support bundle as a page with a path.
final supportBundlePage = PageSpec<Null>(
  '/help/support-bundle',
  (_) => const SupportBundleScreen(),
  fallback: '/help',
);
