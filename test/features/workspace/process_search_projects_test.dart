// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever looks for projects among the features finds the one that opens them, invoicing without members, in every
// language of the app.
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/process_search.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    test('searching for projects finds them (${locale.languageCode})', () {
      final l10n = lookupAppLocalizations(locale);
      final found = searchProcesses(l10n, l10n.projectsMenu).map((hit) => hit.feature);
      expect(found, contains(WorkspaceFeature.standaloneInvoicing));
    });
  }
}
