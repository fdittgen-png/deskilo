// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages of a saved configuration say, row by row, what arrives and what does not: before it is applied, after it,
// and when a save is refused because a text names a person.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_configuration_fence.dart';
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/workspace/domain/configuration_refusal.dart';
import 'package:deskilo/features/workspace/domain/local_setup.dart';
import 'package:deskilo/features/workspace/domain/template_preview.dart';
import 'package:deskilo/features/workspace/domain/template_publication.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/configuration_words.dart';
import 'package:deskilo/features/workspace/presentation/widgets/configuration_refusals_dialog.dart';
import 'package:deskilo/features/workspace/presentation/widgets/deployment_preview_task.dart';
import 'package:deskilo/features/workspace/presentation/widgets/save_template_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_apply_sheet.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _template = WorkspaceTemplate(
  id: 'tpl-1',
  key: 'studio',
  name: 'Studio',
  entities: ['services', 'activities'],
);

/// One item of the server's change set.
Map<String, Object?> _item(
  String entity,
  String key, {
  String op = 'change',
  Object? before = const {'name': 'x'},
  Object? after = const {'name': 'x'},
  String? reason,
  List<String>? fields,
}) => {
  'scope': 'row',
  'op': op,
  'entity': entity,
  'key': key,
  'before': before,
  'after': after,
  'attention': reason != null,
  'reason': ?reason,
  'fields': ?fields,
};

/// The preview the server answers with one group of [items] that needs a look, after one that is new.
TemplatePreview _previewOf(List<Map<String, Object?>> items) =>
    TemplatePreview.fromJson({
      'compatibility': 'supported',
      'groups': [
        {
          'group': 'space',
          'state': 'new',
          'items': [_item('class_rooms', 'Studio 1', op: 'add', before: null)],
        },
        {
          'group': 'pricing_credits',
          'state': 'needs_attention',
          'reason': 'changed_here,clash',
          'items': items,
        },
      ],
    });

/// Shows the apply sheet with [preview], and [result] as the answer of the apply.
Future<FakeWorkspaceRepository> _pumpApply(
  WidgetTester tester,
  TemplatePreview preview, {
  TemplateApplyResult? result,
  FakeLocalSetupRepository? localSetup,
}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final workspace = FakeWorkspaceRepository()
    ..templates.add(_template)
    ..templatePreviews['tpl-1'] = preview;
  if (result != null) workspace.templateApplyResult = result;
  await pumpApp(
    tester,
    const Scaffold(
      body: TemplateApplySheet(workspaceId: 'ws-1', template: _template),
    ),
    overrides: standardTestOverrides(workspace: workspace, localSetup: localSetup),
  );
  await tester.pumpAndSettle();
  return workspace;
}

/// Taps the control with [key] and waits for what it opens.
Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// A server that refuses the save because a text of the configuration names a person.
class _RefusingSave extends FakeWorkspaceRepository {
  _RefusingSave(this.field);

  final String field;

  @override
  Future<String> saveWorkspaceAsTemplate(
    String workspaceId, {
    required String key,
    required String name,
    String description = '',
    TemplateVisibility visibility = TemplateVisibility.private,
    List<String> tags = const [],
    List<String>? groups,
    String? requestId,
  }) async => throw PostgrestException(
    message: 'a text of services names a person',
    code: DkCode.dkg11,
    details: '{"field": "$field", "reason": "names_a_person"}',
  );
}

void main() {
  test('what a configuration brings has a word for every part', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final key in ['business_kinds', 'setup_answers', 'business_settings', 'units', 'class_rooms', 'activities', 'passes']) {
      expect(deploymentEntityName(l10n, key), isNot(key));
    }
  });

  test('the needs name their rows, and a teacher is chosen in the timetable', () {
    final needs = LocalSlot.listFromJson([
      {'slot': 'class_teacher', 'required': true, 'route': '/services', 'names': ['Yoga', 'Dance']},
      {'slot': 'prices', 'required': true, 'route': '/services', 'currency': 'GBP', 'names': ['Yoga']},
    ]);
    expect([for (final n in needs) n.route], [Routes.sessionTimetable, Routes.services]);
    expect(needs.first.names, ['Yoga', 'Dance']);
    expect(needs.last.currency, 'GBP');
  });

  test('the Demo takes rows of another currency without their prices, each named', () {
    final fenced = fenceDemoConfiguration(
      {
        'workspace': {'currency_code': 'GBP', 'country_code': 'FR'},
        'tables': {
          'services': [
            {'row_key': 'r1', 'name': 'Yoga', 'price_cents': 1200, 'active': true},
          ],
          'packages': [
            {'name': 'Old'},
          ],
        },
      },
      currency: 'EUR',
      country: 'FR',
    );
    expect([for (final r in fenced.refused) (r.entity, r.name)], [('packages', ''), ('services', 'Yoga')]);
    final rows = (fenced.configuration['tables']! as Map)['services'] as List;
    expect(rows.single, {'row_key': 'r1', 'name': 'Yoga', 'active': false});
  });

  testWidgets('after a restore the way beside a row leads to the page where it is completed', (tester) async {
    String? chosen;
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () async => chosen = await showConfigurationRefusals(
            context,
            const [
              ConfigurationRefusal(entity: 'passes', code: ConfigurationRefusalCode.price, name: 'Month', field: 'price'),
              ConfigurationRefusal(entity: 'services', code: ConfigurationRefusalCode.clash, name: 'Yoga'),
            ],
            ConfigurationOrigin.file,
          ),
          child: const Text('go'),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await _tap(tester, const ValueKey('open'));
    expect(find.text('Passes: Month'), findsOneWidget);
    expect(find.byType(TextButton).evaluate().length, 3, reason: 'a row that stays has nothing to complete');
    await _tap(tester, const ValueKey('configuration-left-open-/sessions/products'));
    expect(chosen, Routes.sessionProducts);
  });

  testWidgets('a price to fill in is something to do, never called not applied', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          key: const ValueKey('open'),
          onPressed: () => showConfigurationRefusals(
            context,
            const [ConfigurationRefusal(entity: 'services', code: ConfigurationRefusalCode.price, name: 'Yoga', field: 'price')],
            ConfigurationOrigin.template,
          ),
          child: const Text('go'),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await _tap(tester, const ValueKey('open'));
    expect(find.text('Not applied'), findsNothing);
    expect(find.text('Still to be done here'), findsOneWidget);
    expect(find.textContaining('Yoga'), findsOneWidget);
  });

  testWidgets('after the apply the classes without a teacher are named, with the way to the page', (tester) async {
    final localSetup = FakeLocalSetupRepository(
      needs: {
        'tpl-1': LocalSlot.listFromJson([
          {'slot': 'class_teacher', 'names': ['Yoga']},
        ]),
      },
    );
    await _pumpApply(
      tester,
      TemplatePreview.fromJson({
        'compatibility': 'supported',
        'groups': [
          {
            'group': 'pricing_credits',
            'state': 'new',
            'items': [_item('services', 'Yoga', op: 'add', before: null)],
          },
        ],
      }),
      localSetup: localSetup,
    );
    await _tap(tester, const ValueKey('library-apply-confirm'));
    await _tap(tester, const ValueKey('library-apply-sensitive-confirm'));
    expect(find.text('Still to be done here'), findsOneWidget);
    expect(find.text('Who teaches: Yoga'), findsOneWidget);
    expect(find.byKey(const ValueKey('configuration-left-open-/sessions/timetable')), findsOneWidget);
  });

  testWidgets('the preview says in a sentence what stays as it is here, and that group stands first', (tester) async {
    await _pumpApply(tester, _previewOf([
      _item('services', 'Yoga', reason: 'clash'),
      _item('passes', 'Ten classes', reason: 'changed_here', fields: ['name', 'price_minor']),
      _item('services', 'Pilates', op: 'add', before: null),
    ]));
    expect(find.text('Services: “Yoga” stays as it is. This business has its own of this name.'), findsOneWidget);
    expect(find.text('Passes: “Ten classes” was changed here. These stay as they are: Name, Price.'), findsOneWidget);
    final first = tester.getTopLeft(find.byKey(const ValueKey('template-group-pricing_credits'))).dy;
    final second = tester.getTopLeft(find.byKey(const ValueKey('template-group-space'))).dy;
    expect(first, lessThan(second));
  });

  testWidgets('one name that clashes does not hold back the rest of its group', (tester) async {
    final workspace = await _pumpApply(tester, _previewOf([
      _item('services', 'Yoga', reason: 'clash'),
      _item('services', 'Pilates', op: 'add', before: null),
    ]));
    expect(find.text('Apply 1 change'), findsOneWidget);
    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey('template-group-pricing_credits')),
      matching: find.byType(Checkbox),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Apply 2 changes'), findsOneWidget);
    await _tap(tester, const ValueKey('library-apply-confirm'));
    await _tap(tester, const ValueKey('library-apply-sensitive-confirm'));
    expect(workspace.appliedTemplates.single.groups, containsAll(['space', 'pricing_credits']));
  });

  testWidgets('a number series that could issue a number twice is said beforehand, and its group cannot be chosen', (tester) async {
    await _pumpApply(
      tester,
      _previewOf([
        _item('number_sequences', 'invoice', reason: 'number_date'),
        _item('number_sequences', 'quote', reason: 'number_pair'),
      ]),
    );
    expect(find.textContaining('Number sequences, Invoices: numbers issued here show more of the date'), findsOneWidget);
    expect(find.textContaining('Number sequences, Quotations: in the configuration the numbers start again'), findsOneWidget);
    expect(
      find.descendant(of: find.byKey(const ValueKey('template-group-pricing_credits')), matching: find.byType(CheckboxListTile)),
      findsNothing,
    );
  });

  test('the list of a file names the series and the page where the prefix is changed', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final [refused] = ConfigurationRefusal.ofItem('number_sequences', _item('number_sequences', 'invoice', reason: 'number_date'));
    expect(configurationReasonTitle(l10n, refused.code), contains('one could come twice'));
    final [row] = configurationLeftRows(l10n, [refused]);
    expect(row.text, 'Number sequences: Invoices');
    expect(row.route, Routes.settingsNumberSequences);
  });

  testWidgets('after the apply every code is told, by reason and with the names', (tester) async {
    await _pumpApply(
      tester,
      _previewOf([_item('services', 'Pilates', op: 'add', before: null)]),
      result: TemplateApplyResult.fromResult({
        'refused': [
          {'entity': 'services', 'code': 'currency', 'source': 'GBP', 'target': 'EUR'},
          {'entity': 'services', 'code': 'clash', 'name': 'Yoga'},
          {'entity': 'activities', 'code': 'clash', 'name': 'Dance'},
          {'entity': 'passes', 'code': 'changed_here', 'name': 'Ten classes', 'field': 'price_minor'},
          {'entity': 'business_kinds', 'code': 'kept_here', 'name': 'studio'},
          {'entity': 'business_kinds', 'code': 'unknown_here', 'name': 'circus'},
          {'entity': 'services', 'code': 'currency', 'name': 'Pilates', 'field': 'price'},
          {'entity': 'services', 'code': 'price', 'name': 'Trial', 'field': 'price'},
          {'entity': 'services', 'code': 'vat_rate', 'name': 'Course', 'field': 'vat_rate'},
          {'entity': 'passes', 'code': 'unlinked', 'name': 'Month', 'field': 'activities'},
          {'entity': 'class_rooms', 'code': 'feature'},
          {'entity': 'business_settings', 'code': 'permission', 'name': 'booking.a'},
          {'entity': 'business_settings', 'code': 'value', 'name': 'booking.b'},
          {'entity': 'business_settings', 'code': 'not_carried', 'name': 'booking.c'},
          {'entity': 'services', 'code': 'from_a_newer_server', 'name': 'Later'},
        ],
      }),
    );
    await _tap(tester, const ValueKey('library-apply-confirm'));
    final dialog = find.byKey(const Key('configurationRefusals'));
    expect(dialog, findsOneWidget);
    final said = tester
        .widgetList<Text>(find.descendant(of: dialog, matching: find.byType(Text)))
        .map((t) => t.data ?? '')
        .join('\n');
    for (final name in [
      'GBP', 'Yoga', 'Dance', 'Ten classes', 'circus', 'Pilates', 'Trial', 'Course', 'Month',
      'Rooms for classes', 'booking.a', 'booking.b', 'booking.c', 'Later',
    ]) {
      expect(said, contains(name), reason: 'nothing the server left out is dropped');
    }
    expect('This business has its own of this name'.allMatches(said), hasLength(1), reason: 'one reason, one group');
  });

  testWidgets('a save refused for a name says where it stands, and what was typed stays', (tester) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final workspace = _RefusingSave('services.description')
      ..publication = const TemplatePublication(
        published: [PublishedEntity(entity: 'services', group: TemplateGroup.pricingCredits)],
        neverPublished: [],
        planNames: [],
      );
    await pumpApp(
      tester,
      Consumer(
        builder: (context, ref, _) => Scaffold(
          body: TextButton(
            onPressed: () => showSaveTemplateSheet(context, ref, 'ws-1'),
            child: const Text('go'),
          ),
        ),
      ),
      overrides: standardTestOverrides(workspace: workspace),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('save-template-name')), 'My studio');
    await tester.pumpAndSettle();
    await _tap(tester, const ValueKey('save-template-confirm'));
    final said = tester.widget<Text>(find.byKey(const ValueKey('save-template-names-a-person'))).data!;
    expect(said, contains('Services'));
    expect(said, contains('Description'));
    expect(find.text('My studio'), findsOneWidget);
  });
}
