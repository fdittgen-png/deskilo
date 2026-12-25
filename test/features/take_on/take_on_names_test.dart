// SPDX-License-Identifier: AGPL-3.0-or-later
//
// No word of the page is cut on a phone, in any language, measured in the app's own font and look.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/features/take_on/data/in_memory_take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/presentation/take_on_screen.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

/// Six files in six states, the names as long as the ones people give.
List<TakeOnBatch> _files() => [
  for (final (i, (name, kind, state, counts, waiting)) in const [
    ('Kundenstamm Export 2026-12-18 (Kopie 2).xlsx', TakeOnKind.customers, TakeOnState.staged, TakeOnCounts(rows: 1195, accepted: 1180, refused: 15), null),
    ('artikel.csv', TakeOnKind.items, TakeOnState.applying, TakeOnCounts(rows: 1200, accepted: 1180, refused: 15, known: 5), 780),
    ('lieferanten.xlsx', TakeOnKind.suppliers, TakeOnState.applied, TakeOnCounts(rows: 1200, accepted: 1180, refused: 15, known: 5), null),
    ('kunden-alt.xlsx', TakeOnKind.customers, TakeOnState.staged, TakeOnCounts(rows: 800), null),
    ('bestand.xlsx', TakeOnKind.stock, TakeOnState.undoing, TakeOnCounts(rows: 40, accepted: 40), null),
    ('kunden-test.xlsx', TakeOnKind.customers, TakeOnState.undone, TakeOnCounts(rows: 40, accepted: 40), null),
  ].indexed)
    TakeOnBatch(
      id: '$i',
      kind: kind,
      fileName: name,
      state: state,
      counts: counts,
      waiting: waiting,
      broughtAt: DateTime.utc(2026, 12, 20 - i, 9, 12),
    ),
];

/// A business that brought [files].
class _Files extends InMemoryTakeOnRepository {
  _Files(this.files);

  final List<TakeOnBatch> files;

  @override
  Future<List<TakeOnBatch>> batches(String workspaceId) async => files;
}

/// The page of a business with [files] for whoever may bring every kind, in the app's own look.
Future<void> _pump(WidgetTester tester, Locale locale, Size size, List<TakeOnBatch> files) async {
  await pumpApp(
    tester,
    Theme(data: DeskiloTheme.light(), child: const TakeOnScreen()),
    size: size,
    locale: locale,
    overrides: [
      ...standardTestOverrides(),
      takeOnRepositoryProvider.overrideWithValue(_Files(files)),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadRealFonts);

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('${locale.languageCode}: no word is cut at 390', (tester) async {
      await _pump(tester, locale, const Size(390, 2400), _files());
      expect([
        for (final e in find.byType(RichText).evaluate())
          if (e.renderObject case final RenderParagraph box when box.hasSize && box.didExceedMaxLines)
            box.text.toPlainText(),
      ], isEmpty);
      expect(find.textContaining('Kundenstamm'), findsOneWidget);
    });
  }
}
