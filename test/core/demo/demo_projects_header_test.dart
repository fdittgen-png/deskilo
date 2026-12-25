// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's projects door keeps who leads a project, its kind of service, its VAT rate and its cost budget as the
// server does: checked, answered with the revision, on the lines of its drafts, and the cost budget only to a person who
// manages purchases.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show vatRatesProvider;
import 'package:deskilo/features/projects/application/project_refusal.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart' show PinnedDayBoundaries;

/// The Demo of one visit as a person with [more] sees it.
ProviderContainer _demo(DemoFixture fixture, [List<Override> more = const []]) {
  final container = ProviderContainer(
    overrides: [
      ...demoOverrides(fixture),
      dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
      ...more,
    ],
  )..listen(currentWorkspaceProvider, (_, _) {});
  addTearDown(container.dispose);
  return container;
}

/// The field [send] was refused for, and why.
Future<(RefusedField?, String?)> _refused(Future<Object?> Function() send) async {
  try {
    await send();
  } on Object catch (e) {
    final refusal = projectRefusalOf(e);
    return (refusal?.field, refusal?.reason);
  }
  return (null, null);
}

void main() {
  test('the four are kept, checked and answered, and the drafts carry the service and the rate', () async {
    final fixture = DemoFixture.build();
    final container = _demo(
      fixture,
      [myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet())],
    );
    final w = (await container.read(currentWorkspaceProvider.future))!.id;
    final members = await container.read(workspaceMembersProvider.future);
    final person = members.firstWhere((m) => m.status == MemberStatus.active && !m.isKiosk).id;
    final rates = await container.read(vatRatesProvider.future);
    final rate = rates.firstWhere((r) => r.active && !r.isDefault).id;
    final door = container.read(projectCommandProvider);
    final asked = <String, Object?>{
      'id': 'p-1',
      'title': 'Website',
      'category': null,
      'category_id': null,
      'customer': person,
      'starts': '2026-11-01',
      'ends': null,
      'hours': 10,
      'budget': '1000',
    };

    for (final (key, value, field, reason) in [
      ('lead', 'nobody-here', RefusedField.lead, 'unknown'),
      ('supply', 'goods', RefusedField.supply, 'unknown'),
      ('vat_rate_id', 'no-rate', RefusedField.vatRate, 'unknown'),
      ('cost_budget', '0', RefusedField.costBudget, 'not_positive'),
      ('cost_budget', '1.005', RefusedField.costBudget, 'precision'),
      ('cost_budget', '1000000000000', RefusedField.costBudget, 'too_large'),
    ]) {
      expect(await _refused(() => door(w, 'create', {...asked, key: value})), (field, reason));
    }

    await door(w, 'create', {
      ...asked,
      'lead': person,
      'supply': 'property',
      'vat_rate_id': rate,
      'cost_budget': '750.5',
    });
    Future<Map<String, Object?>> held(ProjectCommand from) async =>
        ((await from(w, 'list', {}))['projects']! as List<Map<String, Object?>>).firstWhere((p) => p['id'] == 'p-1');
    var kept = await held(door);
    expect(
      [for (final k in ['lead', 'supply', 'vat_rate_id', 'cost_budget', 'revision']) kept[k]],
      [person, 'property', rate, 750.5, 1],
    );

    // a change leaves what it does not name, and is refused on an older state
    final changed = {...asked, 'title': 'Shop', 'expected_revision': 1};
    expect(await door(w, 'update', changed), {'revision': 2});
    expect(await door(w, 'update', changed), {'replayed': true, 'revision': 2});
    await expectLater(
      door(w, 'update', {...changed, 'title': 'Other'}),
      throwsA(predicate((e) => serverErrorCode(e!) == DkCode.dk409)),
    );
    kept = await held(door);
    expect((kept['title'], kept['supply'], kept['revision']), ('Shop', 'property', 2));

    // an invoice of the whole project, and one of a single entry
    for (final id in ['t-1', 't-2']) {
      await door(w, 'add', {
        'id': id, 'project': 'p-1', 'kind': 'Time', 'label': 'Draft', 'day': '2026-11-10', 'minutes': 60, 'sell': '80',
      });
      if (id == 't-1') await door(w, 'bill', {'id': id, 'project': 'p-1'});
    }
    for (final draft in [
      await door(w, 'draft', {'id': 't-1', 'project': 'p-1'}),
      await door(w, 'invoice', {'project': 'p-1', 'request_id': 'r-1'}),
    ]) {
      final line = (draft['lines']! as List).single as Map;
      expect((line['supply'], line['vat_rate_id']), ('property', rate));
    }

    // the same visit, looked at by a person who does not manage purchases
    final other = _demo(
      fixture,
      [myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices})],
    );
    await other.read(currentWorkspaceProvider.future);
    final narrow = other.read(projectCommandProvider);
    final seen = await held(narrow);
    expect(seen['lead'], person);
    expect(seen.containsKey('cost_budget'), isFalse);
    await expectLater(
      narrow(w, 'update', {...asked, 'cost_budget': '5'}),
      throwsA(predicate((e) => serverErrorCode(e!) == DkCode.dkn01)),
    );
  });
}
