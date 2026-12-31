// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The address the app was opened with, as the platform gives it. It says whether somebody asked for a page (a link, a
// reload of a browser tab) or only started the app, which then opens on the person's start page (start_page.dart).
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The address the platform opened the app with, its hash read as the address where it holds one.
Uri platformOpeningRoute() {
  final uri = Uri.tryParse(WidgetsBinding.instance.platformDispatcher.defaultRouteName) ?? Uri();
  return uri.fragment.startsWith('/') ? Uri.tryParse(uri.fragment) ?? uri : uri;
}

/// The address the sign-in in front of the app hands over (front_door.dart), or null where the app opened itself.
final handedOverRouteProvider = Provider<Uri?>((ref) => null);

/// The address the app was opened with: the bare address, or none at all, when nobody asked for a page.
final openingRouteProvider = Provider<Uri>((ref) => ref.watch(handedOverRouteProvider) ?? platformOpeningRoute());
