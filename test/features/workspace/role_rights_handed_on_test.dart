// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Only what one holds can be handed on, as the roles page, its desk and the editor of one role show it: a right the person may
// not give is locked and says why, one that is on can be taken away after a question, and the server's refusal has words. On a
// phone and at the desk, in German, with the text twice as large.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/core/validation/pending_validation.dart';
import 'package:deskilo/features/workspace/domain/configuration_refusal.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/domain/workspace_role.dart';
import 'package:deskilo/features/workspace/presentation/configuration_words.dart';
import 'package:deskilo/features/workspace/presentation/screens/roles_of_space_screen.dart';
import 'package:deskilo/features/workspace/presentation/screens/roles_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/role_editor_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/role_right_lock.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

final _de = AppLocalizationsDe();

/// What the person of these tests may give: they manage the roles and hold the stock and the members.
const _mayGive = {WorkspacePermission.viewStock, WorkspacePermission.manageMembers};

/// [child] in German with the text twice as large, [width] wide.
Future<void> _pump(WidgetTester tester, Widget child, {required double width, List<Object> overrides = const []}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp(
        locale: const Locale('de'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, page) =>
            MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)), child: page!),
        home: child,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The roles page of a business whose members have the stock and the finances, for an administrator who manages the roles.
Future<FakeWorkspaceRepository> _pumpPage(WidgetTester tester, {required double width}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace
    ..myMember = workspace.myMember.copyWith(isOwner: false, isAdmin: true)
    ..workspaces[0] = workspace.workspaces[0].copyWith(rolePermissions: {
      'admin': ['manageRoles', 'viewStock', 'manageMembers'],
      'member': ['viewFinances'],
    });
  await _pump(
    tester,
    const RolesScreen(),
    width: width,
    overrides: standardTestOverrides(workspace: workspace, roles: FakeWorkspaceRoles()..mayGive = _mayGive),
  );
  return workspace;
}

/// The line of [right] for the members.
Finder _line(WorkspacePermission right) => find.byKey(ValueKey('perm-member-${right.wireName}'));

/// The tick of [finder].
CheckboxListTile _tile(WidgetTester tester, Finder finder) => tester.widget<CheckboxListTile>(finder);

/// Brings [finder] into view.
Future<void> _show(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

/// The rights kept for the members of [workspace].
Object? _members(FakeWorkspaceRepository workspace) => workspace.workspaces[0].rolePermissions['member'];

/// Taps [what] and waits until the page stands still.
Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// A business that asks a second person before a role changes.
class _Waits extends FakeWorkspaceRoles {
  @override
  Future<String> setRole(String workspaceId, WorkspaceRole role) async => throw const PendingValidationException('e1');
}

void main() {
  testWidgets('a role whose change waits for a second person says so when it is saved', (tester) async {
    final roles = _Waits()
      ..roles.add(const WorkspaceRole(id: 'r1', key: 'desk', names: {'en': 'Desk', 'de': 'Empfang'}, permissions: {WorkspacePermission.viewStock}));
    final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {
      WorkspaceFeature.customRoles.dbKey: true,
      WorkspaceFeature.roleAssignment.dbKey: true,
    });
    await _pump(tester, const RolesOfSpaceScreen(), width: 390, overrides: standardTestOverrides(workspace: workspace, roles: roles));
    await _tap(tester, find.byKey(RolesOfSpaceScreen.rowKeyFor('desk')));
    // an owner gives everything
    expect(find.text(_de.roleRightLockedOff), findsNothing);
    final right = find.byKey(RoleEditorSheet.permissionKeyFor(WorkspacePermission.viewFinances));
    await _show(tester, right);
    await tester.tap(right);
    await _show(tester, find.byKey(RoleEditorSheet.saveKey));
    await _tap(tester, find.byKey(RoleEditorSheet.saveKey));
    expect(find.text(_de.validationSentForApproval), findsOneWidget);
    expect(find.text(_de.billingSaved), findsNothing);
  });

  testWidgets('leaving the question about a right that cannot be put back keeps it', (tester) async {
    bool? taken;
    await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => taken = await RoleRightTakeAway.confirm(context, WorkspacePermission.viewFinances),
          child: const Text('ask'),
        ),
      ),
      width: 390,
      overrides: standardTestOverrides(),
    );
    await _tap(tester, find.text('ask'));
    expect(find.text(_de.roleRightTakeAwayTitle(_de.permViewFinances)), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(taken, isFalse);
  });

  test('a setup names the roles that wait and the right this server does not know', () {
    final l10n = AppLocalizationsEn();
    final left = ConfigurationRefusal.listFrom({
      'refused': [
        {'entity': 'workspace_roles', 'code': 'waits', 'name': 'desk'},
        {'entity': 'roles', 'code': 'unknown_here', 'name': 'aNewerRight', 'field': 'member'},
      ],
    });
    expect(left.map((r) => (r.code, r.isToDo)), [(ConfigurationRefusalCode.waits, true), (ConfigurationRefusalCode.unknownHere, false)]);
    expect(configurationReasonTitle(l10n, left.first.code), l10n.configurationLeftWaits);
    expect(configurationLeftRows(l10n, [left.first]).single.text, endsWith(': desk'));
    expect(configurationLeftRows(l10n, [left.last]).single.text, endsWith(': aNewerRight'));
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('a right one does not hold is locked, and one that is on can only be taken away, at $width', (tester) async {
      final workspace = await _pumpPage(tester, width: width);
      if (width > 1000) {
        await _tap(tester, find.byKey(const ValueKey('roles-desk-role-member')));
      }

      // off and not one's own: locked, with the reason
      await _show(tester, _line(WorkspacePermission.issueInvoices));
      expect(_tile(tester, _line(WorkspacePermission.issueInvoices)).onChanged, isNull);
      expect(
        find.descendant(of: _line(WorkspacePermission.issueInvoices), matching: find.textContaining(_de.roleRightLockedOff)),
        findsOneWidget,
      );
      // managing the roles is held and still not handed on
      expect(_tile(tester, _line(WorkspacePermission.manageRoles)).onChanged, isNull);

      // one's own: free, without a word
      await _show(tester, _line(WorkspacePermission.viewStock));
      expect(find.descendant(of: _line(WorkspacePermission.viewStock), matching: find.textContaining(_de.roleRightLockedOff)), findsNothing);
      await _tap(tester, _line(WorkspacePermission.viewStock));
      expect(_members(workspace), ['viewFinances', 'viewStock']);

      // on and not one's own: the line says it cannot be put back, and a question comes first
      await _show(tester, _line(WorkspacePermission.viewFinances));
      expect(
        find.descendant(of: _line(WorkspacePermission.viewFinances), matching: find.textContaining(_de.roleRightLockedOn)),
        findsOneWidget,
      );
      await _tap(tester, _line(WorkspacePermission.viewFinances));
      expect(find.text(_de.roleRightTakeAwayBody), findsOneWidget);
      await _tap(tester, find.byKey(RoleRightTakeAway.cancelKey));
      expect(_members(workspace), ['viewFinances', 'viewStock']);
      await _tap(tester, _line(WorkspacePermission.viewFinances));
      await _tap(tester, find.byKey(RoleRightTakeAway.confirmKey));
      expect(_members(workspace), ['viewStock']);
      await _show(tester, _line(WorkspacePermission.viewFinances));
      expect(_tile(tester, _line(WorkspacePermission.viewFinances)).onChanged, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the editor of a role locks the same rights, at $width', (tester) async {
      final saved = <WorkspaceRole>[];
      await _pump(
        tester,
        Scaffold(
          body: RoleEditorSheet(
            initial: const WorkspaceRole(
              id: 'r1',
              key: 'desk',
              names: {'de': 'Empfang'},
              permissions: {WorkspacePermission.viewFinances},
            ),
            workspaceLocale: 'de',
            mayGive: _mayGive,
            onSave: (role) async => saved.add(role),
          ),
        ),
        width: width,
      );
      Finder row(WorkspacePermission p) => find.byKey(RoleEditorSheet.permissionKeyFor(p));
      SwitchListTile tile(WorkspacePermission p) =>
          tester.widget<SwitchListTile>(find.descendant(of: row(p), matching: find.byType(SwitchListTile)));

      expect(tile(WorkspacePermission.issueInvoices).onChanged, isNull);
      expect(find.descendant(of: row(WorkspacePermission.issueInvoices), matching: find.text(_de.roleRightLockedOff)), findsOneWidget);
      expect(find.descendant(of: row(WorkspacePermission.viewFinances), matching: find.text(_de.roleRightLockedOn)), findsOneWidget);
      await _show(tester, row(WorkspacePermission.viewFinances));
      await _tap(tester, row(WorkspacePermission.viewFinances));
      // until it is saved it can come back, and the line still says what saving means
      expect(tile(WorkspacePermission.viewFinances).onChanged, isNotNull);
      expect(find.descendant(of: row(WorkspacePermission.viewFinances), matching: find.text(_de.roleRightLockedOn)), findsOneWidget);
      await _show(tester, find.byKey(RoleEditorSheet.saveKey));
      await tester.tap(find.byKey(RoleEditorSheet.saveKey));
      expect(saved.single.permissions, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a role put aside comes back only for somebody who may give what it holds', (tester) async {
    Future<void> pump(Set<WorkspacePermission> mayGive) => _pump(
      tester,
      Scaffold(
        body: RoleEditorSheet(
          key: ValueKey(mayGive),
          initial: const WorkspaceRole(
            id: 'r1',
            key: 'desk',
            names: {'de': 'Empfang'},
            permissions: {WorkspacePermission.viewFinances},
            active: false,
          ),
          workspaceLocale: 'de',
          mayGive: mayGive,
          onSave: (_) async {},
        ),
      ),
      width: 390,
    );
    SwitchListTile active() => tester.widget<SwitchListTile>(
      find.descendant(of: find.byKey(RoleEditorSheet.activeKey), matching: find.byType(SwitchListTile)),
    );
    await pump(_mayGive);
    expect(active().onChanged, isNull);
    expect(find.text(_de.roleActiveLocked), findsOneWidget);
    await pump({..._mayGive, WorkspacePermission.viewFinances});
    expect(active().onChanged, isNotNull);
    expect(find.text(_de.roleActiveLocked), findsNothing);
  });

  testWidgets('somebody who may give a role but not change it sees it as it is', (tester) async {
    await _pump(
      tester,
      Scaffold(
        body: RoleEditorSheet(
          initial: const WorkspaceRole(
            id: 'r1',
            key: 'desk',
            names: {'de': 'Empfang'},
            permissions: {WorkspacePermission.viewFinances},
          ),
          workspaceLocale: 'de',
          mayGive: _mayGive,
          readOnly: true,
          onSave: (_) async {},
        ),
      ),
      width: 390,
    );
    expect(find.byKey(RoleEditorSheet.readOnlyNoteKey), findsOneWidget);
    expect(find.byKey(RoleEditorSheet.saveKey), findsNothing);
    for (final tile in tester.widgetList<SwitchListTile>(find.byType(SwitchListTile))) {
      expect(tile.onChanged, isNull);
    }
  });

  test('each refusal of the server has its own sentence', () {
    final l10n = AppLocalizationsEn();
    PostgrestException refused(String code, String reason) =>
        PostgrestException(message: 'no', code: code, details: '{"reason": "$reason", "rights": ["viewFinances"]}');
    expect(knownRefusalText(l10n, refused(DkCode.dkn01, 'rights_not_handed_on')), l10n.refusalRightsNotHandedOn);
    expect(knownRefusalText(l10n, refused(DkCode.dk409, 'asker_may_no_longer')), l10n.refusalRoleAskerMayNoLonger);
    expect(knownRefusalText(l10n, refused(DkCode.dk409, 'role_changed')), l10n.refusalRoleChangedSince);
    expect(knownRefusalText(l10n, refused(DkCode.dkn01, 'something_else')), l10n.refusalPermission);
  });
}
