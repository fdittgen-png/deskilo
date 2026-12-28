// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A newer version of a configuration is announced where a business meets it, and a configuration is shared with a linked
// business, the own organisation or an address.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/fake_workspace_templates.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/workspace/domain/template_preview.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_share_sheet.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// Gives the view [width] and the text [scale], until the test ends.
void _view(WidgetTester tester, double width, {double scale = 1}) {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Taps [target], brought into view, and waits for what follows.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// The help symbol that opens the guide at [anchor].
Finder _help(String anchor) => find.byWidgetPredicate((w) => w is HelpDot && w.anchor == anchor);

/// Opens the library of a business that used the small space in version [used]; null: it never did.
Future<({FakeWorkspaceRepository workspace, FakeTemplateSharing sharing})> _library(
  WidgetTester tester, {
  int? used,
  Exception? failure,
  double width = 800,
  double scale = 1,
  Future<List<WorkspaceTemplate>> Function()? templates,
}) async {
  _view(tester, width, scale: scale);
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'workspaceLibrary': true});
  final sharing = FakeTemplateSharing(
    source: () => workspace.templates,
    applied: (_) => [for (final a in workspace.appliedTemplates) a.templateId],
    usedBefore: {'tpl-tiny': ?used},
  )..failure = failure;
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(workspace: workspace, templateSharing: sharing),
        if (templates != null) workspaceTemplatesProvider.overrideWith((ref) => templates()),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/library'));
  await tester.pumpAndSettle();
  return (workspace: workspace, sharing: sharing);
}

/// Shows the sheet that shares one own configuration through [sharing].
Future<FakeWorkspaceRepository> _sheet(WidgetTester tester, FakeTemplateSharing sharing, {double width = 390, double scale = 1}) async {
  _view(tester, width, scale: scale);
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'workspaceLibrary': true});
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: workspace, templateSharing: sharing),
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: TemplateShareSheet(
            template: WorkspaceTemplate(id: 'tpl-mine', key: 'mine', name: 'Mine', ownerWorkspaceId: 'ws-1'),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return workspace;
}

FakeTemplateSharing _sharing({bool organisation = true}) => FakeTemplateSharing(
  source: () => const [],
  linked: [(id: 'ws-roaster', name: 'Roastery')],
  organisation: organisation ? (id: 'org-1', name: 'Two houses') : null,
);

final _notice = find.byKey(const ValueKey('newer-version-tiny'));
final _unread = find.byKey(const ValueKey('newer-versions-unread'));

void main() {
  group('a newer version', () {
    test('is there in the Demo, also once its ready-made configurations are laid out', () async {
      final space = FakeWorkspaceRepository()..seedReadyMade();
      final newer = await demoTemplateSharing(space).newerVersions('ws-1');
      expect(newer.map((v) => (v.templateId, v.used, v.version)), [('tpl-tiny', 1, 2)]);
    });

    for (final (width, scale) in [(390.0, 1.0), (390.0, 2.0), (1440.0, 2.0)]) {
      testWidgets('is named on the card at $width px and text at $scale', (tester) async {
        await _library(tester, used: 1, width: width, scale: scale);
        expect(_notice, findsOneWidget);
        expect(find.text('Version 2 is there, you use version 1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('opens the preview, applies nothing by itself, and is gone once taken in', (tester) async {
      final (:workspace, sharing: _) = await _library(tester, used: 1);
      await _tap(tester, find.byKey(const ValueKey('newer-version-open-tiny')));
      expect(find.byKey(const ValueKey('template-group-space')), findsOneWidget);
      expect(workspace.appliedTemplates, isEmpty);
      await _tap(tester, find.descendant(of: find.byKey(const ValueKey('template-apply-sheet')), matching: find.byType(FilledButton)).last);
      expect(workspace.appliedTemplates, hasLength(1));
      expect(_notice, findsNothing);
    });

    testWidgets('is named on the page of the configuration', (tester) async {
      await _library(tester, used: 1);
      await _tap(tester, find.byKey(const ValueKey('template-details-tiny')));
      expect(find.byKey(const ValueKey('template-detail')), findsOneWidget);
      expect(_notice, findsOneWidget);
    });

    testWidgets('that is not there adds nothing to the library or the page', (tester) async {
      await _library(tester, used: 2);
      expect(_notice, findsNothing);
      expect(_unread, findsNothing);
      await _tap(tester, find.byKey(const ValueKey('template-details-tiny')));
      expect(find.byKey(const ValueKey('template-detail')), findsOneWidget);
      expect(_notice, findsNothing);
    });

    testWidgets('that could not be read is said once, breaks nothing, and is read again', (tester) async {
      final (workspace: _, :sharing) = await _library(tester, used: 1, failure: Exception('no answer'));
      expect(_unread, findsOneWidget);
      expect(_notice, findsNothing);
      expect(find.byKey(const ValueKey('library-template-tiny')), findsOneWidget);
      sharing.failure = null;
      await _tap(tester, find.descendant(of: _unread, matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first);
      expect(_unread, findsNothing);
      expect(_notice, findsOneWidget);
    });
  });

  group('the preview', () {
    test('leaves a part changed here unticked and names what would come again', () {
      final group = TemplatePreview.fromJson({
        'compatibility': 'supported',
        'groups': [
          {
            'group': 'space',
            'state': 'new',
            'customized': true,
            'items': [
              for (final key in ['O:Ground/Hall', 'D:Ground/Hall/T1', 'S:Ground/Hall/T1/S1'])
                {'op': 'add', 'entity': 'floor_plan', 'key': key, 'customized': true},
              {'op': 'add', 'entity': 'floor_plan', 'key': 'O:Ground/Annex'},
              {'op': 'add', 'entity': 'class_rooms', 'key': 'Garden room', 'customized': true},
            ],
          },
        ],
      }).groups.single;
      expect(group.selectedByDefault, isFalse);
      expect(group.comesAgain, ['Garden room', 'Hall']);
    });

    testWidgets('says what taking such a part in does', (tester) async {
      final (:workspace, sharing: _) = await _library(tester, used: 1, width: 390, scale: 2);
      workspace.templatePreviews['tpl-tiny'] = const TemplatePreview(
        compatibility: TemplateCompatibility.supported,
        groups: [
          TemplateGroupPreview(
            group: TemplateGroup.space,
            wire: 'space',
            state: TemplateGroupState.isNew,
            itemCount: 1,
            customized: true,
            comesAgain: ['Hall'],
          ),
        ],
      );
      await _tap(tester, find.byKey(const ValueKey('newer-version-open-tiny')));
      expect(find.textContaining('Renamed or removed here: Hall.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('sharing', () {
    for (final (width, scale) in [(390.0, 2.0), (1440.0, 2.0)]) {
      testWidgets('shows all three kinds at $width px with large text', (tester) async {
        await _sheet(tester, _sharing(), width: width, scale: scale);
        expect(find.text('All houses of Two houses'), findsOneWidget);
        expect(find.byKey(const ValueKey('share-business-ws-roaster')), findsOneWidget);
        expect(find.byKey(const ValueKey('share-email')), findsOneWidget);
        expect(find.textContaining('Whoever configures the other business'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('gives and takes back a business, the organisation and an address', (tester) async {
      final sharing = _sharing();
      final workspace = await _sheet(tester, sharing);
      await _tap(tester, find.byKey(const ValueKey('share-business-ws-roaster')));
      await _tap(tester, find.byKey(const ValueKey('share-organisation')));
      expect(sharing.given['tpl-mine'], hasLength(2));
      expect(find.text('Nobody invited yet.'), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('share-email')), 'ada@example.org');
      await _tap(tester, find.byKey(const ValueKey('share-add')));
      expect(await workspace.workspaceTemplateGrantees('tpl-mine'), ['ada@example.org']);
      await _tap(tester, find.byKey(const ValueKey('share-organisation')));
      await _tap(tester, find.byKey(const ValueKey('share-revoke-given-ws-roaster')));
      expect(sharing.given['tpl-mine'], isEmpty);
    });

    testWidgets('says that a link has ended, and lets the business be removed', (tester) async {
      final sharing = _sharing(organisation: false);
      await sharing.shareWithBusiness('tpl-mine', 'ws-roaster');
      sharing.linked.clear();
      await _sheet(tester, sharing);
      expect(find.byKey(const ValueKey('share-organisation')), findsNothing);
      expect(find.text('The link has ended: it can no longer read this'), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('share-revoke-given-ws-roaster')));
      expect(find.text('Roastery'), findsNothing);
      expect(find.text('Linked businesses'), findsNothing);
    });

    testWidgets('of a configuration for its owner alone says so, and opens it after the confirmation', (tester) async {
      final workspace = await _sheet(tester, _sharing());
      workspace.templates.add(const WorkspaceTemplate(id: 'tpl-mine', key: 'mine', name: 'Mine', ownerWorkspaceId: 'ws-1'));
      expect(find.byKey(const ValueKey('share-private')), findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('share-open')));
      await _tap(tester, find.byKey(const ValueKey('template-widen-confirm')));
      expect(workspace.templates.singleWhere((t) => t.id == 'tpl-mine').visibility, TemplateVisibility.shared);
      expect(find.byKey(const ValueKey('share-private')), findsNothing);
    });

    testWidgets('that could not be read is a failure with a way to try again, never "nobody"', (tester) async {
      final sharing = _sharing()..failure = Exception('no answer');
      await _sheet(tester, sharing);
      expect(find.byKey(const ValueKey('share-unread')), findsOneWidget);
      expect(find.text('Nobody invited yet.'), findsNothing);
      sharing.failure = null;
      await _tap(
        tester,
        find.descendant(
          of: find.byKey(const ValueKey('share-unread')),
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      expect(find.byKey(const ValueKey('share-unread')), findsNothing);
      expect(find.byKey(const ValueKey('share-email')), findsOneWidget);
    });
  });

  group('saving again under the same name', () {
    final save = find.byKey(const ValueKey('save-template-confirm'));

    /// Opens the form and names the configuration.
    Future<void> open(WidgetTester tester) async {
      await _tap(tester, find.byKey(const ValueKey('library-save')));
      await tester.enterText(find.byKey(const ValueKey('save-template-name')), 'Our loft');
      await tester.pump();
    }

    testWidgets('keeps who may see it, and says that a next version is made', (tester) async {
      final space = (await _library(tester)).workspace;
      final next = find.byKey(const ValueKey('save-template-next-version'));
      await open(tester);
      expect(next, findsNothing);
      await _tap(tester, find.byKey(const ValueKey('save-template-shared')));
      await _tap(tester, save);
      await open(tester);
      expect(next, findsOneWidget);
      await _tap(tester, save);
      final mine = space.templates.singleWhere((t) => t.key == 'our_loft');
      expect((mine.visibility, mine.templateVersion), (TemplateVisibility.shared, 2));
    });

    testWidgets('never reaches more people than the form showed', (tester) async {
      final space = (await _library(tester)).workspace;
      await open(tester);
      await _tap(tester, save);
      await open(tester);
      final id = space.templates.singleWhere((t) => t.key == 'our_loft').id;
      await space.setWorkspaceTemplateVisibility(id, TemplateVisibility.public);
      await _tap(tester, save);
      expect(space.templates.singleWhere((t) => t.id == id).visibility, TemplateVisibility.private);
    });

    testWidgets('leaves it closed where another owner closed it meanwhile', (tester) async {
      final space = (await _library(tester)).workspace;
      await open(tester);
      await _tap(tester, find.byKey(const ValueKey('save-template-shared')));
      await _tap(tester, save);
      await open(tester);
      final id = space.templates.singleWhere((t) => t.key == 'our_loft').id;
      await space.setWorkspaceTemplateVisibility(id, TemplateVisibility.private);
      await _tap(tester, save);
      expect(space.templates.singleWhere((t) => t.id == id).visibility, TemplateVisibility.private);
    });

    testWidgets('waits for a choice where the configurations could not be read', (tester) async {
      await _library(tester, templates: () => Future.error(Exception('no answer')));
      await open(tester);
      expect(find.byKey(const ValueKey('save-template-unread')), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(save).onPressed, isNull);
      await _tap(tester, find.byKey(const ValueKey('save-template-private')));
      expect(tester.widget<ButtonStyleButton>(save).onPressed, isNotNull);
    });
  });

  group('the guide', () {
    testWidgets('opens at the library from its page', (tester) async {
      await _library(tester);
      expect(_help('user.workspace.export.library'), findsOneWidget);
    });

    testWidgets('opens at the sharing from the sheet, also while nothing could be read', (tester) async {
      await _sheet(tester, _sharing()..failure = Exception('no answer'));
      expect(_help('user.workspace.export.library-share'), findsOneWidget);
    });
  });
}
