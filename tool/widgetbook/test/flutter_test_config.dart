// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:deskilo/l10n/app_localizations.dart';

/// Every language is in memory before a test begins, as in the app's own tests: they are deferred libraries (#3828).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  for (final locale in AppLocalizations.supportedLocales) {
    await loadAppLocalizations(locale);
  }
  await testMain();
}
