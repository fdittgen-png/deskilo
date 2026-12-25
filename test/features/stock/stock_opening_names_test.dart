// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An empty line of the opening stock says in every language what to type: no name of a field is cut inside a word, on a
// phone, with larger text and in the table of a wide page. Measured in the app's own font and look.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/theme/app_spacing.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart' show lineUnitPiece;
import 'package:deskilo/features/stock/domain/item_group_params.dart';
import 'package:deskilo/features/stock/domain/stock_opening.dart';
import 'package:deskilo/features/stock/presentation/stock_opening_line.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

/// The widths of a page and the size of its text; from [StockOpeningLineTile.tableFrom] on the lines are a table.
const _pages = [
  (width: 390.0, text: 1.0),
  (width: 360.0, text: 1.0),
  (width: 320.0, text: 1.0),
  (width: 390.0, text: 1.3),
  (width: StockOpeningLineTile.tableFrom, text: 1.0),
  (width: StockOpeningLineTile.tableFrom * 1.3, text: 1.3),
];

void main() {
  setUpAll(loadRealFonts);

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('${locale.languageCode}: the names of an empty line stand whole', (tester) async {
      final drafts = [
        for (final unit in const [lineUnitPiece, 'KGM'])
          StockOpeningDraft(
            StockOpeningItem(itemId: unit, name: 'Chair', unit: unit, tracking: ItemTracking.lot),
            placeId: null,
            onEdit: () {},
          ),
      ];
      for (final draft in drafts) {
        addTearDown(draft.dispose);
      }
      for (final page in _pages) {
        await pumpApp(
          tester,
          Theme(
            data: DeskiloTheme.light(),
            child: Scaffold(
              body: ListView(
                // the margins of the page
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  for (final (i, draft) in drafts.indexed)
                    StockOpeningLineTile(
                      draft: draft,
                      no: i + 1,
                      places: const [('a', 'MAIN'), ('b', 'SHOP')],
                      currency: 'EUR',
                      asTable: page.width >= StockOpeningLineTile.tableFrom * page.text,
                      enabled: true,
                      onNext: () {},
                      onPiece: (_) {},
                    ),
                ],
              ),
            ),
          ),
          size: Size(page.width, 1200),
          textScale: page.text,
          locale: locale,
          overrides: standardTestOverrides(),
        );
        await tester.pump(const Duration(seconds: 1));

        expect(find.byType(TextField), findsNWidgets(6), reason: 'quantity, cost and lot of two lines');
        expect([
          for (final e in find.byType(RichText).evaluate())
            if (e.renderObject case final RenderParagraph box when box.hasSize && box.didExceedMaxLines) box.text.toPlainText(),
        ], isEmpty, reason: 'at $page');
      }
    });
  }
}
