// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup guide tells an owner what an administrator holds before anything
// is changed. The table is written by hand, in groups that read well; this
// holds it to the app's own list, right by right, in the app's own words: a
// right added to the usual ones and not to the guide fails here, and so does
// one the guide still promises.
import 'dart:io';

import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/roles_screen_labels.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

const _anchor = '<!-- anchor: setup.people.matrix -->';

/// The bold labels in the one table of the guide's section on the role
/// matrix, in the order they stand there.
List<String> _labelsInTable(String chapter) {
  final from = chapter.indexOf(_anchor);
  expect(from, isNonNegative, reason: 'the section on the role matrix moved');
  final section = chapter
      .substring(from + _anchor.length)
      .split('<!-- anchor: ')
      .first;
  return [
    for (final line in section.split('\n'))
      if (line.startsWith('|'))
        for (final bold in RegExp(r'\*\*(.+?)\*\*').allMatches(line))
          bold.group(1)!,
  ];
}

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    final language = locale.languageCode;
    test('the table of an administrator\'s usual rights is the app\'s list '
        '($language)', () {
      final l10n = lookupAppLocalizations(locale);
      final chapter = File('docs/guide/setup/04-people.$language.md');
      expect(
        _labelsInTable(chapter.readAsStringSync()),
        unorderedEquals([
          for (final right in defaultPermissionsFor(PermissionRole.admin))
            permissionLabel(l10n, right),
        ]),
        reason: 'correct the table in ${chapter.path}',
      );
    });
  }
}
