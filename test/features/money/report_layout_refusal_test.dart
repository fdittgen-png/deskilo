// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A refused layout is refused in one sentence for each cause, with the place, in every language of the app.
import 'package:deskilo/features/money/presentation/report_layout_design_actions.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every cause has its own sentence with the place in every language', () {
    expect(AppLocalizations.supportedLocales, hasLength(greaterThanOrEqualTo(5)));
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final sentences = {
        for (final error in LayoutError.values)
          layoutErrorText(l10n, LayoutException(error, 'words of a parser', place: 'report-layout/body/x')),
      };
      expect(sentences, hasLength(LayoutError.values.length), reason: '$locale');
      expect(sentences, everyElement(allOf(contains('report-layout/body/x'), isNot(contains('parser')))),
          reason: '$locale');
    }
  });
}
