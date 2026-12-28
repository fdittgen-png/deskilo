// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person sees of a ready-made configuration: its page, the last page of the creation, the tags of the library and
// the sheet before it is applied.
import 'package:deskilo/core/demo/data/fake_workspace_templates.dart';
import 'package:deskilo/features/workspace/domain/template_preview.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/screens/template_detail_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_apply_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_gallery.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_gallery/template_tag_row.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/ready_made_templates.dart';
import '../../helpers/screens/onboarding_flow.dart';

const _german = Locale('de');

Finder _key(String key) => find.byKey(ValueKey(key));

/// Opens the page of the studio in German, [width] wide with text at [scale].
Future<void> _openStudio(WidgetTester tester, {double width = 390, double scale = 1}) async {
  final repo = FakeWorkspaceRepository()
    ..seedReadyMade()
    ..readerLanguage = () => 'de';
  await pumpApp(
    tester,
    TemplateDetailScreen(template: repo.templates.firstWhere((t) => t.key == 'ready_studio')),
    overrides: standardTestOverrides(workspace: repo),
    locale: _german,
    size: Size(width, 3000),
    textScale: scale,
  );
  await tester.pumpAndSettle();
}

/// Opens the sheet that says what [preview] of the studio would change.
Future<void> _openSheet(WidgetTester tester, TemplatePreview preview) async {
  final studio = readyMade('studio');
  final repo = FakeWorkspaceRepository()
    ..templates.add(studio)
    ..templatePreviews[studio.id] = preview;
  await pumpApp(
    tester,
    Scaffold(body: TemplateApplySheet(workspaceId: 'ws-1', template: studio)),
    overrides: standardTestOverrides(workspace: repo),
    locale: _german,
    size: const Size(390, 900),
  );
  await tester.pumpAndSettle();
}

/// One change of the server: [row] would arrive, or stands here already as [before].
Map<String, Object?> _item(String entity, Map<String, Object?> row, {Object? before}) => {
  'scope': 'row', 'op': before == null ? 'add' : 'change', 'entity': entity, 'key': '${row['name'] ?? row['unit']}',
  'before': before, 'after': row, 'attention': false,
};

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('the page of the studio at ${width.toInt()} px, text 200 %: words first, nothing cut', (tester) async {
      await _openStudio(tester, width: width, scale: 2);
      expect(tester.takeException(), isNull);
      expect(find.text('3 Unterrichtsstunden'), findsOneWidget);
      expect(find.text('60 min · 12 Plätze · Übungsraum'), findsOneWidget);
      expect(find.text('Preise legen Sie selbst fest.'), findsOneWidget);
      for (final raw in ['half_day', '480', '1, 2, 3, 4, 5, 6', 'eine weitere Angabe']) {
        expect(find.textContaining(raw), findsNothing);
      }
      expect(_key('template-detail-search'), findsNothing, reason: 'the list of all settings is closed');
    });
  }

  testWidgets('all settings open beneath it with their search, and close again', (tester) async {
    await _openStudio(tester);
    await tester.ensureVisible(_key('template-detail-all'));
    await tester.tap(_key('template-detail-all'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Granularität');
    await tester.pumpAndSettle();
    expect(find.textContaining('half_day'), findsWidgets);
    expect(find.textContaining(RegExp('r[0-9a-f]{32}')), findsNothing, reason: 'the key of a row says nothing');
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(_key('template-detail-none'), findsOneWidget);
    await tester.tap(_key('template-detail-all'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('the last page of the creation: one line of prices, beneath the configuration', (tester) async {
    await pumpWithoutWorkspace(tester, templates: [readyMade('studio')]);
    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
    await tester.pumpAndSettle();
    await goToConfirm(tester, kind: 'studio', plan: 'ready_studio');

    expect(find.textContaining('Your prices: '), findsOneWidget);
    expect(tester.widget<Text>(find.textContaining('Your prices: ')).data, allOf(contains('Yoga class'), contains('Pass for 10 classes')));
    final chosen = tester.getRect(_key('onboarding-confirm-template'));
    final needs = tester.getRect(_key('template-local-needs'));
    expect(needs.top, closeTo(chosen.bottom, 1), reason: 'the needs speak of the row above them');
    await tester.ensureVisible(_key('onboarding-change-plan'));
    await tester.tap(_key('onboarding-change-plan'));
    await tester.pumpAndSettle();
    expect(_key('template-ready_studio'), findsOneWidget, reason: 'the page where it is chosen');
  });

  testWidgets('a tag that is a kind of business reads as its name, any other as it was written', (tester) async {
    final l10n = lookupAppLocalizations(_german);
    const own = WorkspaceTemplate(id: 'o', key: 'o', name: 'Eigene', tags: ['salon', 'Hinterhof']);
    await pumpApp(
      tester,
      Scaffold(
        body: Column(
          children: [
            TemplateTagRow(tags: const ['salon', 'Hinterhof'], chosen: const {}, onToggle: (_, {required on}) {}),
            const TemplateCard(template: own),
          ],
        ),
      ),
      overrides: standardTestOverrides(),
      locale: _german,
    );
    final name = l10n.businessKindNameSalon;
    expect(find.descendant(of: _key('template-tag-salon'), matching: find.text(name)), findsOneWidget);
    expect(find.text('Hinterhof'), findsOneWidget);
    expect(find.textContaining('$name, Hinterhof'), findsOneWidget);
    expect(name, isNot('salon'));
    for (final word in [name, 'salon', 'Hinterhof']) {
      expect(TemplateGallery.matches(l10n, own, word, const {}), isTrue, reason: word);
    }
    expect(TemplateGallery.matches(l10n, own, 'zzz', const {}), isFalse);
  });

  testWidgets('the sheet says what arrives, without the rows that stand here already', (tester) async {
    Map<String, Object?> sold(String name, String? as) => {'name': name, 'offered_as': as};
    await _openSheet(tester, TemplatePreview.fromJson(<String, dynamic>{
      'compatibility': 'supported',
      'groups': [
        {
          'group': 'pricing_credits', 'state': 'new',
          'items': [
            _item('services', sold('Yoga', 'class')),
            _item('services', sold('Pilates', 'class')),
            _item('services', sold('Kurs', 'course')),
            _item('services', sold('Hier', 'class'), before: sold('Hier', null)),
            _item('services', {'item': 'x', 'unit': 'box'}),
            _item('passes', {'name': 'Zehnerkarte', 'sessions': 10}),
          ],
        },
        {'group': 'space', 'state': 'matching', 'items': <Object?>[]},
      ],
    }));
    expect(find.text('Was „Yoga- und Bewegungsstudio“ ändern würde'), findsOneWidget);
    expect(find.textContaining('2 Unterrichtsstunden, 1 Kurs, 1 Karte'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the sheet of the Demo says the same as the card', (tester) async {
    final repo = FakeWorkspaceRepository()..seedReadyMade();
    await _openSheet(tester, repo.templatePreviews['tpl-ready_studio']!);
    expect(find.textContaining('3 Unterrichtsstunden, 1 Kurs, 1 Termin, 2 Karten'), findsOneWidget);
  });
}
