// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1330 — the apply preview shows a group's feature flips under their
// business process, from the server's own change-set.
import 'package:deskilo/features/workspace/domain/template_preview.dart';
import 'package:deskilo/features/workspace/domain/template_process_view.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_apply_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _template = WorkspaceTemplate(
  id: 'tpl-1',
  key: 'assoc',
  name: 'Association',
  entities: ['floor_plan', 'features'],
);

Future<void> _pump(WidgetTester tester, TemplatePreview preview,
    {String? country, TemplateApplyResult? result}) async {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final workspace = (country == null
      ? FakeWorkspaceRepository()
      : FakeWorkspaceRepository.withWorkspace())
    ..templates.add(_template)
    ..templatePreviews['tpl-1'] = preview;
  if (result != null) workspace.templateApplyResult = result;
  if (country != null) {
    workspace.workspaces[0] = workspace.workspaces[0].copyWith(countryCode: country);
  }
  await pumpApp(tester, const Scaffold(
          body: TemplateApplySheet(workspaceId: 'ws-1', template: _template),
        ), overrides: standardTestOverrides(workspace: workspace));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a group that flips features lists them by process; a group '
      'that does not shows no process', (tester) async {
    await _pump(
      tester,
      TemplatePreview.fromJson(<String, dynamic>{
        'compatibility': 'supported',
        'groups': [
          {
            'group': 'documents_operations',
            'state': 'change',
            'items': [
              {
                'scope': 'workspace',
                'op': 'change',
                'key': 'feature_flags',
                'before': {'kioskMode': false, 'invoicing': true},
                'after': {'kioskMode': true, 'invoicing': false},
              },
            ],
          },
          {
            'group': 'space',
            'state': 'new',
            'items': [<String, Object?>{}, <String, Object?>{}],
          },
        ],
      }),
    );

    expect(
      find.byKey(
        const ValueKey('template-process-documents_operations-workspaceAccess'),
      ),
      findsOneWidget,
    );
    expect(find.text('Kiosk mode on'), findsOneWidget);
    expect(find.text('Invoices off'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('template-process-feature-kioskMode')),
      findsOneWidget,
    );
    // The space group carries rows, not flags: nothing by process there.
    expect(
      find.byKey(const ValueKey('template-process-space-workspaceAccess')),
      findsNothing,
    );
    // The button still counts the server's items — the view adds none.
    expect(find.text('Apply 2 changes'), findsOneWidget);
  });

  testWidgets('#4028 — a template from a business in another currency: '
      'the sheet says its prices were not applied before it closes', (tester) async {
    await _pump(
      tester,
      TemplatePreview.fromJson(<String, dynamic>{
        'compatibility': 'supported',
        'groups': [
          {
            'group': 'space',
            'state': 'new',
            'items': [<String, Object?>{}, <String, Object?>{}],
          },
        ],
      }),
      result: TemplateApplyResult.fromResult({
        'refused': [
          {'entity': 'services', 'code': 'currency', 'source': 'EUR', 'target': 'GBP'},
        ],
      }),
    );
    await tester.tap(find.text('Apply 2 changes'));
    await tester.pumpAndSettle();

    expect(
        find.text('Prices were not applied: this template is in EUR and this '
            'business counts in GBP.'),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('configurationRefusalsOk')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('configurationRefusals')), findsNothing);
  });

  testWidgets('what stays as the business said it, and the holidays the app does not have, are named before', (tester) async {
    await _pump(
      tester,
      TemplatePreview.fromJson(<String, dynamic>{
        'compatibility': 'supported',
        'groups': [
          {
            'group': 'wording',
            'state': 'needs_attention',
            'items': [
              for (final (key, here) in [('vat_regime', 'vat_registered'), ('default_locale', 'de')])
                {'entity': 'identity', 'key': key, 'scope': 'workspace', 'op': 'change', 'before': here, 'after': here, 'attention': true, 'reason': 'kept_here'},
            ],
          },
        ],
        'refused': [
          {'entity': 'closure_days', 'code': 'holidays', 'target': 'ES'},
        ],
      }),
    );
    expect(find.text('VAT status: what this business said itself stays as it is.'), findsOneWidget);
    expect(find.text('Workspace language: what this business said itself stays as it is.'), findsOneWidget);
    expect(find.textContaining('no public holidays for this country yet'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing, reason: 'nothing to add before it is used');
  });

  testWidgets('no feature item, no process view', (tester) async {
    await _pump(
      tester,
      TemplatePreview.fromJson(<String, dynamic>{
        'compatibility': 'supported',
        'groups': [
          {
            'group': 'space',
            'state': 'new',
            'items': [<String, Object?>{}],
          },
        ],
      }),
    );
    expect(
      find.byWidgetPredicate((w) {
        final k = w.key;
        return k is ValueKey<String> && k.value.startsWith('template-process-');
      }),
      findsNothing,
    );
  });

  test(
    'a feature switched on whose prerequisite stays off is unmet (#1657)',
    () {
      // invoicing requires moneyTab.
      expect(
        unmetPrerequisites({'invoicing': true, 'moneyTab': false}, const {}),
        {WorkspaceFeature.invoicing: WorkspaceFeature.moneyTab},
      );
      expect(
        unmetPrerequisites({'invoicing': true}, {WorkspaceFeature.moneyTab}),
        isEmpty,
        reason: 'the prerequisite already on here',
      );
      expect(
        unmetPrerequisites({'invoicing': true, 'moneyTab': true}, const {}),
        isEmpty,
        reason: 'the same change-set switches it on',
      );
      expect(
        unmetPrerequisites({'invoicing': false}, const {}),
        isEmpty,
        reason: 'switching off needs nothing',
      );
      expect(unmetPrerequisites({'notAFeature': true}, const {}), isEmpty);
    },
  );

  testWidgets('the preview says which prerequisite blocks a feature (#1657)', (
    tester,
  ) async {
    await _pump(
      tester,
      TemplatePreview.fromJson(<String, dynamic>{
        'compatibility': 'supported',
        'groups': [
          {
            'group': 'documents_operations',
            'state': 'change',
            'items': [
              {
                'scope': 'workspace',
                'op': 'change',
                'key': 'feature_flags',
                'before': {'invoicing': false, 'moneyTab': true},
                'after': {'invoicing': true, 'moneyTab': false},
              },
            ],
          },
        ],
      }),
    );
    expect(
      find.byKey(const ValueKey('template-feature-blocked-invoicing')),
      findsOneWidget,
    );
  });

  group('availability by country (#2454)', () {
    test('a feature switched on that the country cannot have is named', () {
      const on = {'recapitulativeStatement': true, 'invoicing': true};
      expect(unavailableInCountry(on, 'GB'), {WorkspaceFeature.recapitulativeStatement});
      expect(unavailableInCountry(on, 'FR'), isEmpty);
      expect(unavailableInCountry(on, null), isEmpty, reason: 'no country, no restriction');
      expect(
        unavailableInCountry({'recapitulativeStatement': false}, 'GB'),
        isEmpty,
        reason: 'switching a feature off needs no country',
      );
      expect(unavailableInCountry({'notAFeature': true}, 'GB'), isEmpty);
    });

    TemplatePreview preview() => TemplatePreview.fromJson(<String, dynamic>{
      'compatibility': 'supported',
      'groups': [
        {
          'group': 'documents_operations',
          'state': 'change',
          'items': [
            {
              'scope': 'workspace',
              'op': 'change',
              'key': 'feature_flags',
              'before': {'recapitulativeStatement': false},
              'after': {'recapitulativeStatement': true},
            },
          ],
        },
      ],
    });

    testWidgets('the preview says it does nothing in a British space', (tester) async {
      await _pump(tester, preview(), country: 'GB');
      expect(find.byKey(const ValueKey('template-feature-unavailable-recapitulativeStatement')), findsOneWidget);
    });

    testWidgets('and says nothing of it in a French one', (tester) async {
      await _pump(tester, preview(), country: 'FR');
      expect(find.byKey(const ValueKey('template-process-feature-recapitulativeStatement')), findsOneWidget);
      expect(find.byKey(const ValueKey('template-feature-unavailable-recapitulativeStatement')), findsNothing);
    });
  });

  testWidgets('#4020 — a group already the same is read as text: no box to '
      'tick, not a control switched off', (tester) async {
    await _pump(
      tester,
      TemplatePreview.fromJson(<String, dynamic>{
        'compatibility': 'supported',
        'groups': [
          {'group': 'documents_operations', 'state': 'matching', 'items': <Object>[]},
        ],
      }),
    );
    final row = find.byKey(const ValueKey('template-group-documents_operations'));
    expect(row, findsOneWidget);
    final tile = find.descendant(of: row, matching: find.byType(ListTile));
    expect(tester.widget<ListTile>(tile).enabled, isTrue);
    expect(tester.widget<ListTile>(tile).onTap, isNull);
    expect(
      find.descendant(of: row, matching: find.byType(Checkbox)),
      findsNothing,
    );
  });
}
