// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two sides of a business are called Test and Real. Who learned the words they had before still finds the functions
// by them, in each language. That such words lead the search to a function is held by search_settings_test.dart.
import 'dart:ui';

import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/search_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (language, before) in [
    ('en', ['development', 'production']),
    ('de', ['Entwicklung', 'Produktion']),
    ('fr', ['développement', 'production']),
    ('es', ['desarrollo', 'producción']),
    ('it', ['sviluppo', 'produzione']),
  ]) {
    test('the former words still lead to what a pair of test and real can do ($language)', () {
      final l10n = lookupAppLocalizations(Locale(language));
      for (final function in [
        WorkspaceFeature.environmentPairs,
        WorkspaceFeature.deployments,
        WorkspaceFeature.memberEnvironments,
      ]) {
        final words = featureWords(l10n, function)?.split(', ') ?? const [];
        expect(words, containsAll(['DEV', 'PROD', ...before]), reason: function.name);
      }
    });
  }
}
