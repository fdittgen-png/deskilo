// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The entry of a change of a role's rights names the role, what was added and what was taken away, in the reader's language and
// with the names the roles page has. An older entry reads by what it holds, and one that says nothing keeps its general line.
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/roles_screen_labels.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The line of a change of a role that holds [payload].
String _line(AppLocalizations l10n, Map<String, dynamic> payload) => eventLine(
  l10n,
  WorkspaceEvent(
    id: 'e1',
    workspaceId: 'ws-1',
    type: EventType.matrixChange,
    action: EventAction.submitted,
    actorMemberId: 'owner',
    subjectMemberId: 'owner',
    payload: payload,
    status: EventStatus.applied,
    createdAt: DateTime.utc(2026, 12, 29),
  ),
  const {'owner': 'Ana'},
  const {},
  MoneyFormat('EUR', locale: null),
);

/// The words of [locale].
Future<AppLocalizations> _words(String locale) => AppLocalizations.delegate.load(Locale(locale));

void main() {
  const own = {
    'role': 'desk',
    'role_key': 'desk',
    'role_id': 'r1',
    'role_names': {'en': 'Front desk', 'de': 'Empfang'},
    'added': ['viewFinances', 'viewStock'],
    'removed': ['issueInvoices'],
    'before': ['issueInvoices'],
    'after': ['viewFinances', 'viewStock'],
    'active_before': true,
    'active_after': true,
    'holders': 2,
  };

  for (final locale in ['en', 'fr', 'de', 'es', 'it']) {
    test('a role of the business is named with what it got and lost, in $locale', () async {
      final l10n = await _words(locale);
      String name(WorkspacePermission p) => permissionLabel(l10n, p);
      expect(
        _line(l10n, own),
        [
          l10n.eventRoleRightsChanged('Ana', locale == 'de' ? 'Empfang' : 'Front desk'),
          l10n.eventRoleRightsAdded('${name(WorkspacePermission.viewFinances)}, ${name(WorkspacePermission.viewStock)}'),
          l10n.eventRoleRightsTaken(name(WorkspacePermission.issueInvoices)),
        ].join('\n'),
      );
    });
  }

  test('a new role, one put aside and one used again say so', () async {
    final l10n = await _words('en');
    expect(_line(l10n, {...own, 'before': null, 'active_before': null, 'removed': <String>[]}), startsWith('Ana sets up the role Front desk\nAdded: '));
    const same = {'added': <String>[], 'removed': <String>[]};
    expect(_line(l10n, {...own, ...same, 'active_after': false}), 'Ana changes what the role Front desk may do\nThe role is no longer in use.');
    expect(_line(l10n, {...own, ...same, 'active_before': false}), 'Ana changes what the role Front desk may do\nThe role is in use again.');
  });

  test('a base role has its own name, by one switch or by a whole list', () async {
    final l10n = await _words('en');
    final stock = permissionLabel(l10n, WorkspacePermission.viewStock);
    expect(_line(l10n, {'role': 'member', 'added': ['viewStock'], 'removed': <String>[], 'permission': 'viewStock', 'enabled': true}),
        'Ana changes what the role User may do\nAdded: $stock');
    // as older entries hold it
    expect(_line(l10n, {'role': 'co_owner', 'permission': 'viewStock', 'enabled': false}),
        'Ana changes what the role Co-owner may do\nTaken away: $stock');
    expect(_line(l10n, {'role': 'admin', 'before': ['viewStock'], 'after': ['viewStock', 'aNewerRight']}),
        'Ana changes what the role Administrator may do\nAdded: aNewerRight');
  });

  test('an entry that does not say what changed keeps its general line', () async {
    final l10n = await _words('en');
    final general = _line(l10n, const {});
    expect(general, isNotEmpty);
    expect(_line(l10n, {'role': 'member', 'before': null, 'after': ['viewStock']}), general);
    expect(_line(l10n, {'role': 5, 'added': 'viewStock'}), general);
  });
}
