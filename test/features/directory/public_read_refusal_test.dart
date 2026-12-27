// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A public page that is refused says so in its own words, in every language,
// and sends nobody to an administrator; every other failure keeps its words.
import 'dart:async';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/directory/domain/discovery_paging.dart';
import 'package:deskilo/features/directory/presentation/public_read_refusal.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('a refused read and a list of others that could not be read have the '
      'words of a public page', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      for (final error in const [
        PostgrestException(
          message: 'permission denied',
          code: PgCode.insufficientPrivilege,
        ),
        OtherSourcesUnread(),
      ]) {
        expect(publicReadRefusal(l10n, error), l10n.publicReadRefused);
      }
      expect(l10n.publicReadRefused, isNot(l10n.readStateDenied));
    }
  });

  test('no answer in time, no network and a server fault keep their usual '
      'words', () {
    final l10n = lookupAppLocalizations(AppLocalizations.supportedLocales.first);
    for (final error in <Object>[
      TimeoutException('late'),
      Exception('offline'),
      const PostgrestException(message: 'fault', code: '500'),
    ]) {
      expect(publicReadRefusal(l10n, error), isNull);
    }
  });
}
