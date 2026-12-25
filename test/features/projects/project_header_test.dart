// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who leads a project, what kind of service it is, its VAT rate and its cost budget: chosen in the project's form, sent
// only when the person changed them, and said at their field when the server refuses them.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_projects.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart' show businessChargesVatProvider;
import 'package:deskilo/features/money/providers/money_providers.dart' show vatRatesProvider;
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'projects_fixture.dart';

/// The keys only a server that knows the four fields is sent.
const _four = ['lead', 'supply', 'vat_rate_id', 'cost_budget'];

const _rates = [
  VatRate(id: 'r-20', label: 'Standard', percent: 20, isDefault: true),
  VatRate(id: 'r-10', label: 'Reduced', percent: 10),
  VatRate(id: 'r-7', label: 'Before', percent: 7, active: false),
];

/// A member of the business called [id].
Member _member(String id, {MemberStatus status = MemberStatus.active}) =>
    Member(id: id, workspaceId: ws, userId: 'u-$id', isAdmin: false, isOwner: false, status: status);

/// A project as a server that knows the four answers it.
ProjectRow _known({Map<String, Object?> holds = const {}}) => {
  ...project(),
  'lead': null,
  'supply': null,
  'vat_rate_id': null,
  'cost_budget': null,
  'revision': 3,
  ...holds,
};

/// The Demo's book as a door: what is saved is there when it is read again.
class _BookDoor extends FakeProjectDoor {
  _BookDoor() : super(projects: [], entries: []);

  final _server = demoProjects(
    () => throw StateError('no sales in this test'),
    () => throw StateError('no purchases in this test'),
  );

  @override
  Future<ProjectRow> call(String w, String op, ProjectRow data) {
    calls.add((op, data));
    return _server(w, op, data);
  }
}

/// The projects over [door], for a business of Mia, Noah and Ada, who left; [members] is who belongs to it.
Future<void> _pump(
  WidgetTester tester,
  FakeProjectDoor door, {
  Size size = const Size(1440, 1600),
  List<Member>? members,
  bool vat = true,
  bool buys = true,
}) => pumpProjects(
  tester,
  door,
  size: size,
  permissions: {WorkspacePermission.issueInvoices, if (buys) WorkspacePermission.managePurchases},
  features: const {WorkspaceFeature.standaloneInvoicing},
  more: [
    workspaceMembersProvider.overrideWith(
      (ref) async => members ?? [_member('m-1'), _member('m-2'), _member('m-3', status: MemberStatus.exited)],
    ),
    memberNamesProvider.overrideWith((ref) async => const {'m-1': 'Mia', 'm-2': 'Noah', 'm-3': 'Ada'}),
    vatRatesProvider.overrideWith((ref) async => _rates),
    businessChargesVatProvider.overrideWithValue(vat),
  ],
);

Finder _field(String key) => find.byKey(ValueKey('project-field-$key'));

/// Taps the control under [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  final it = find.byKey(ValueKey(key));
  await tester.ensureVisible(it);
  await settle(tester);
  await tester.tap(it);
  await settle(tester);
}

/// Picks the choice that reads [text] in the list [field].
Future<void> _pick(WidgetTester tester, String field, String text) async {
  await _tap(tester, 'project-field-$field');
  await tester.tap(find.text(text).last);
  await settle(tester);
}

Future<void> _type(WidgetTester tester, String field, String text) =>
    tester.enterText(find.descendant(of: _field(field), matching: find.byType(TextField)), text);

/// The form of the first project of the list.
Future<void> _edit(WidgetTester tester) async {
  await tester.tap(find.text('Website').first);
  await settle(tester);
  await _tap(tester, 'project-edit');
}

/// Says that [field] shows [text].
void _shows(String field, String text) =>
    expect(find.descendant(of: _field(field), matching: find.text(text)), findsWidgets, reason: '$field: $text');

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    testWidgets('on a $name, each of the four is chosen, saved and read again', (tester) async {
      final door = _BookDoor();
      await _pump(tester, door, size: size);
      await _tap(tester, 'projects-new');
      await _type(tester, 'label', 'Website');
      await _pick(tester, 'customer', 'Atelier Lumi');
      await _tap(tester, 'project-more');
      expect(find.text('Ada'), findsNothing);
      await _pick(tester, 'lead', 'Noah');
      await _type(tester, 'cost-budget', '750.50');
      await _pick(tester, 'supply', 'Work on a building or land');
      await _pick(tester, 'vat-rate', '10% · Reduced');
      await _tap(tester, 'project-editor-save');

      final filed = door.callsOf('create').single.$2;
      expect({for (final k in _four) k: filed[k]}, {
        'lead': 'm-2',
        'supply': 'property',
        'vat_rate_id': 'r-10',
        'cost_budget': '750.50',
      });

      await _edit(tester);
      _shows('lead', 'Noah');
      _shows('supply', 'Work on a building or land');
      _shows('vat-rate', '10% · Reduced');
      _shows('cost-budget', '750.5');
    });
  }

  testWidgets('a new project sends none of the four that nobody chose', (tester) async {
    final door = FakeProjectDoor(projects: []);
    await _pump(tester, door);
    await _tap(tester, 'projects-new');
    await _type(tester, 'label', 'Website');
    await _pick(tester, 'customer', 'Atelier Lumi');
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('create').single.$2.keys, isNot(anyElement(isIn(_four))));
  });

  testWidgets('a changed title alone sends none of the four, whoever left and whatever was switched off', (tester) async {
    final door = FakeProjectDoor(
      projects: [
        _known(holds: {'lead': 'm-3', 'supply': 'property', 'vat_rate_id': 'r-7', 'cost_budget': 500}),
      ],
    );
    await _pump(tester, door);
    await _edit(tester);
    _shows('lead', 'Ada');
    _shows('vat-rate', '7% · Before');
    await _type(tester, 'label', 'Website relaunch');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('update').single.$2;
    expect(filed['title'], 'Website relaunch');
    expect(filed.keys, isNot(anyElement(isIn(_four))));
  });

  testWidgets('only what was changed is sent, also when it is taken away', (tester) async {
    final door = FakeProjectDoor(
      projects: [
        _known(holds: {'lead': 'm-1', 'supply': 'property', 'cost_budget': 500}),
      ],
    );
    await _pump(tester, door);
    await _edit(tester);
    await _pick(tester, 'lead', 'Nobody');
    await _type(tester, 'cost-budget', '');
    await _tap(tester, 'project-editor-save');
    final filed = door.callsOf('update').single.$2;
    expect({for (final k in _four) if (filed.containsKey(k)) k: filed[k]}, {'lead': null, 'cost_budget': null});
  });

  testWidgets('a word for the service this app does not know reads as general and is left alone', (tester) async {
    final door = FakeProjectDoor(
      projects: [
        _known(holds: {'supply': 'space_travel', 'lead': 'm-1'}),
      ],
    );
    await _pump(tester, door);
    await _edit(tester);
    _shows('supply', 'General services');
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('update').single.$2.keys, isNot(anyElement(isIn(_four))));
  });

  testWidgets('without the right to manage purchases there is no cost budget', (tester) async {
    final door = FakeProjectDoor(projects: [_known(holds: {'lead': 'm-1'})]);
    await _pump(tester, door, buys: false);
    await _edit(tester);
    expect(_field('lead'), findsOneWidget);
    expect(_field('cost-budget'), findsNothing);
  });

  testWidgets('one active member: no lead, unless the project has one', (tester) async {
    final alone = [_member('m-1'), _member('m-3', status: MemberStatus.exited)];
    await _pump(tester, FakeProjectDoor(projects: [_known(holds: {'cost_budget': 5})]), members: alone);
    await _edit(tester);
    expect(_field('cost-budget'), findsOneWidget);
    expect(_field('lead'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, FakeProjectDoor(projects: [_known(holds: {'lead': 'm-3'})]), members: alone);
    await _edit(tester);
    _shows('lead', 'Ada');
  });

  testWidgets('no VAT: neither the kind of service nor the rate, unless the project holds one', (tester) async {
    await _pump(tester, FakeProjectDoor(projects: [_known(holds: {'lead': 'm-1'})]), vat: false);
    await _edit(tester);
    expect(_field('supply'), findsNothing);
    expect(_field('vat-rate'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, FakeProjectDoor(projects: [_known(holds: {'supply': 'property'})]), vat: false);
    await _edit(tester);
    _shows('supply', 'Work on a building or land');
    expect(_field('vat-rate'), findsOneWidget);
  });

  testWidgets('one member, no VAT and no purchases: nothing is folded away', (tester) async {
    await _pump(tester, FakeProjectDoor(projects: [_known()]), members: [_member('m-1')], vat: false, buys: false);
    await _edit(tester);
    expect(find.byKey(const ValueKey('project-more')), findsNothing);
  });

  testWidgets('a server without the four is shown none of them', (tester) async {
    final door = FakeProjectDoor();
    await _pump(tester, door);
    await _tap(tester, 'projects-new');
    expect(find.byKey(const ValueKey('project-more')), findsNothing);
    for (final field in ['lead', 'supply', 'vat-rate', 'cost-budget']) {
      expect(_field(field), findsNothing);
    }
  });

  testWidgets('a cost budget that is no amount is said at its field, also when the fold was closed', (tester) async {
    final door = FakeProjectDoor(projects: [_known(holds: {'cost_budget': 500})]);
    await _pump(tester, door);
    await _edit(tester);
    await _type(tester, 'cost-budget', '1.005');
    await tester.tap(find.text(en.projectsMore));
    await settle(tester);
    expect(_field('cost-budget'), findsNothing);
    await _tap(tester, 'project-editor-save');
    expect(door.callsOf('update'), isEmpty);
    expect(find.descendant(of: _field('cost-budget'), matching: find.text(en.projectsAmount(2))), findsOneWidget);
  });

  for (final (wire, reason, field, words) in [
    ('lead', 'unknown', 'lead', 'This person is no longer active here. Choose someone else, or Nobody.'),
    ('supply', 'unknown', 'supply', 'Choose one of the two kinds of service.'),
    ('vat_rate_id', 'unknown', 'vat-rate', 'This rate is no longer in use. Choose another one, or the usual rate.'),
    ('cost_budget', 'not_positive', 'cost-budget', 'Enter a positive amount with at most 2 decimals'),
    ('cost_budget', 'precision', 'cost-budget', 'Enter a positive amount with at most 2 decimals'),
    ('cost_budget', 'too_large', 'cost-budget', 'This number is too large'),
  ]) {
    testWidgets('$wire refused as $reason is said at its field', (tester) async {
      final door = FakeProjectDoor(projects: [_known(holds: {'lead': 'm-1', 'cost_budget': 500})])
        ..failures['update'] = Refusal(
          code: DkCode.dkg11,
          message: 'refused',
          details: jsonEncode({'field': wire, 'reason': reason}),
        );
      await _pump(tester, door);
      await _edit(tester);
      await _tap(tester, 'project-editor-save');
      expect(find.descendant(of: _field(field), matching: find.text(words)), findsOneWidget);
      expect(find.byKey(const ValueKey('form-sheet-error')), findsNothing);
      expect(find.byKey(const ValueKey('project-editor-save')), findsOneWidget);
    });
  }
}
