// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5830 -- the whole app as a separate download on the web: every page, and everything the app is wired from
// (whole_app.dart). The first download holds what a start needs before anybody is signed in, and the sign-in
// (front_door.dart). On the other platforms a deferred library is part of the binary and the fetch completes at once.
//
// The one place that imports whole_app.dart; a plain import of a page or of the wiring from lib/main.dart would put it
// back into the first download (test/app/front_door_test.dart reads the imports).
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'whole_app.dart' deferred as whole;
import 'whole_app_start.dart';

bool _loaded = false;
Future<void>? _loading;

/// Fetches the whole app and what it needs before its first page, once; a fetch that failed is asked for again.
Future<void> loadWholeApp() async {
  // A flag, not the finished future: a future keeps the zone it completed in, and a test's zone is gone by the next
  // test.
  if (_loaded) return;
  try {
    await (_loading ??= whole.loadLibrary().then((_) => whole.prepareWholeApp()));
    _loaded = true;
  } on Object {
    _loading = null;
    rethrow;
  }
}

/// How the sign-in fetches the whole app. A test overrides it to hold or fail the fetch.
final wholeAppLoaderProvider = Provider<Future<void> Function()>((ref) => loadWholeApp);

/// Shows the whole app, once [loadWholeApp] has completed.
void openWholeApp(AppStart start) => whole.openWholeApp(start);

/// Asks which server to use, once [loadWholeApp] has completed; [onChosen] hears that one was chosen.
void openServerChoice(VoidCallback onChosen) => whole.openServerChoice(onChosen);
