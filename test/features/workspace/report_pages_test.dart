// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3617 — the reports that are pages are declared once (the decision on
// #3617): for the same person the desk's table and the phone's tabs list
// exactly the reports of `reportPagesFor`, and a report whose feature is
// off or whose right the person lacks is in neither. (The search reads the
// same function: search_palette_test proves it finds them.)
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/report_pages.dart';
import 'package:deskilo/features/workspace/presentation/widgets/reports_table.dart';
import 'package:deskilo/features/workspace/presentation/widgets/workspace_reports.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _admin = Member(
  id: 'm1',
  workspaceId: 'ws-1',
  userId: 'u1',
  isAdmin: true,
  isOwner: true,
  status: MemberStatus.active,
);

Future<void> _pump(
  WidgetTester tester, {
  required Size size,
  required Set<WorkspaceFeature> features,
  required Set<WorkspacePermission> permissions,
  List<Widget> documents = const [],
  String? section,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        enabledFeaturesSyncProvider.overrideWithValue(features),
        myPermissionsProvider.overrideWithValue(permissions),
        myMemberProvider.overrideWith((ref) async => _admin),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: WorkspaceReports(workspaceName: 'Space', documents: documents, initialSection: section),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The report ids on screen: the desk's rows, or the phone's links in
/// every tab.
Future<Set<String>> _shown(WidgetTester tester, {required bool desk}) async {
  final ids = <String>{};
  for (final id in ['overview', 'register', 'status', 'vat', 'analysis']) {
    if (desk) {
      if (find.byKey(ValueKey('records-row-$id')).evaluate().isNotEmpty) {
        ids.add(id);
      }
      continue;
    }
    for (final tab
        in find
            .byWidgetPredicate(
              (w) =>
                  w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith(
                    'workspace-section-',
                  ),
            )
            .evaluate()
            .toList()) {
      // The tab bar scrolls on a phone: the tab is brought into view.
      await tester.ensureVisible(find.byWidget(tab.widget));
      await tester.pumpAndSettle();
      await tester.tap(find.byWidget(tab.widget));
      await tester.pumpAndSettle();
      if (find.byKey(ValueKey('reports-$id')).evaluate().isNotEmpty) {
        ids.add(id);
      }
    }
  }
  return ids;
}

void main() {
  testWidgets('at the desk the documents entry opens the documents, and finance only its own reports', (tester) async {
    Future<void> open(String section) => _pump(
      tester,
      size: const Size(1440, 900),
      features: WorkspaceFeature.values.toSet(),
      permissions: WorkspacePermission.values.toSet(),
      documents: const [ListTile(title: Text('a document'))],
      section: section,
    );
    await open('documents');
    expect(find.text('a document'), findsOneWidget);
    expect(find.byType(ReportsTable), findsNothing);
    await open('finance');
    expect(find.byType(ReportsTable), findsOneWidget);
    expect(find.byKey(const ValueKey('reports-tools')), findsNothing);
  });

  final everyFeature = WorkspaceFeature.values.toSet();
  final cases = <String, Set<WorkspacePermission>>{
    'a finance reader': {WorkspacePermission.viewFinances},
    'an issuer': {WorkspacePermission.issueInvoices},
    'every right': WorkspacePermission.values.toSet(),
  };

  for (final MapEntry(key: who, value: rights) in cases.entries) {
    final declared = {
      for (final p in reportPagesFor(
        features: everyFeature,
        permissions: rights,
        isAdmin: true,
        actsAsOwner: true,
      ))
        p.id,
    };

    testWidgets('$who: the desk table lists the declared reports', (
      tester,
    ) async {
      await _pump(
        tester,
        size: const Size(1440, 900),
        features: everyFeature,
        permissions: rights,
      );
      expect(await _shown(tester, desk: true), declared);
    });

    testWidgets('$who: the phone\'s tabs list the same reports', (
      tester,
    ) async {
      await _pump(
        tester,
        size: const Size(390, 844),
        features: everyFeature,
        permissions: rights,
      );
      expect(await _shown(tester, desk: false), declared);
    });
  }

  const design = WorkspacePermission.designDocuments;
  const links = WorkspacePermission.manageDocuments;
  for (final (who, rights, offered) in const [
    ('who designs documents', {design}, true),
    ('who keeps the links of the document library', {links}, false),
    ('who does both', {design, links}, true),
    ('who does neither', <WorkspacePermission>{}, false),
  ]) {
    test('$who: the page Reporting and its section of the designs agree', () {
      final sections = reportingSections(features: everyFeature, permissions: rights);
      expect(sections, offered ? ['templates'] : isEmpty);
      expect(workspaceReportsAvailable(everyFeature, rights), offered);
    });

    for (final (place, size) in const [
      ('desk', Size(1440, 900)),
      ('phone', Size(390, 844)),
    ]) {
      testWidgets('$who: the way to the designer at the $place', (tester) async {
        // With a report to read, so that the page itself opens for everybody.
        await _pump(
          tester,
          size: size,
          features: everyFeature,
          permissions: {...rights, WorkspacePermission.viewFinances},
        );
        final tab = find.byKey(const ValueKey('workspace-section-templates'));
        if (place == 'phone') {
          expect(tab, offered ? findsOneWidget : findsNothing);
          if (offered) {
            await tester.ensureVisible(tab);
            await tester.pumpAndSettle();
            await tester.tap(tab);
            await tester.pumpAndSettle();
          }
        } else if (find.byKey(const ValueKey('reports-tools')).evaluate().isNotEmpty) {
          await tester.tap(find.byKey(const ValueKey('reports-tools')));
          await tester.pumpAndSettle();
        }
        expect(
          find.byKey(const ValueKey('reports-templates')),
          offered ? findsOneWidget : findsNothing,
        );
      });
    }
  }

  test('a report whose feature is off is in no list', () {
    final ids = {
      for (final p in reportPagesFor(
        features: WorkspaceFeature.values.toSet()
          ..remove(WorkspaceFeature.workspaceOverview),
        permissions: WorkspacePermission.values.toSet(),
        isAdmin: true,
        actsAsOwner: true,
      ))
        p.id,
    };
    expect(ids, isNot(contains('overview')));
  });
}
