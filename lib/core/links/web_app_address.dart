// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The web address of the app, for a link that somebody opens in a browser.
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backend/backend_config.dart';
import '../demo/demo_entry.dart';
import '../instance/instance_builder.dart';

/// The page of the browser the app runs in; null outside a browser.
@visibleForTesting
final browserPageProvider = Provider<Uri?>((ref) => kIsWeb ? Uri.base : null, name: 'browserPageProvider');

/// Where the web app stands: in a browser the address the person uses it at, on a device the web address the sign-in of
/// this build is set to. Null where none is known: a build that was given no installation, a page that no browser of
/// somebody else opens, and the Demo, whose codes exist nowhere else.
final webAppAddressProvider = Provider<Uri?>((ref) {
  if (ref.watch(demoEntryProvider)) return null;
  final page = ref.watch(browserPageProvider);
  if (page == null) return BackendConfig.hasDefault ? Uri.parse(InstanceAuthConfig.siteUrl) : null;
  if ((!page.isScheme('https') && !page.isScheme('http')) || page.host.isEmpty) return null;
  return Uri.parse('${page.origin}${page.path.isEmpty ? '/' : page.path}');
}, name: 'webAppAddressProvider');
